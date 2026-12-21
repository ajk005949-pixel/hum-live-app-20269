import { createRemoteJWKSet, jwtVerify } from "jose";
import { RtcTokenBuilder, RtcRole } from "agora-token";
import {
  getWalletBalance,
  sendGiftTransaction,
} from "./gift-transaction-service.js";
import {
  hasPremiumRoomAccess,
  purchasePremiumRoomEntry,
} from "./premium-entry-transaction-service.js";
import {
  countFirestoreCollection,
  getFirestoreAccessToken,
  getFirestoreDocument,
  createFirestoreDocument,
  queryFirestoreCollection,
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  abortFirestoreTransaction,
} from "./firestore-admin.js";

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "access-control-allow-origin": "*",
      "access-control-allow-methods": "GET, POST, OPTIONS",
      "access-control-allow-headers": "Authorization, Content-Type"
    }
  });

function firestoreValue(value) {
  if (!value) return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return Number(value.doubleValue);
  if ("nullValue" in value) return null;
  if ("mapValue" in value) {
    const fields = value.mapValue.fields || {};
    return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, firestoreValue(v)]));
  }
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(firestoreValue);
  return null;
}


function firestoreValueForWrite(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new TypeError("Firestore values must be finite numbers.");
    return Number.isInteger(value)
      ? { integerValue: String(value) }
      : { doubleValue: value };
  }
  if (Array.isArray(value)) {
    return { arrayValue: { values: value.map(firestoreValueForWrite) } };
  }
  if (typeof value === "object" && value !== null) {
    return {
      mapValue: {
        fields: Object.fromEntries(
          Object.entries(value)
            .filter(([, nested]) => nested !== undefined)
            .map(([key, nested]) => [key, firestoreValueForWrite(nested)]),
        ),
      },
    };
  }
  throw new TypeError("Unsupported Firestore value type.");
}

function firestoreMap(fields) {
  return {
    mapValue: {
      fields: Object.fromEntries(
        Object.entries(fields)
          .filter(([, value]) => value !== undefined)
          .map(([key, value]) => [key, firestoreValueForWrite(value)]),
      ),
    },
  };
}

async function verifyFirebaseToken(request, env) {
  const auth = request.headers.get("authorization") || "";
  const match = auth.match(/^Bearer\s+(.+)$/i);
  if (!match) throw new Error("Missing Firebase ID token.");
  const projectId = env.FIREBASE_PROJECT_ID;
  const jwks = createRemoteJWKSet(
    new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com")
  );
  let payload;
  try {
    ({ payload } = await jwtVerify(match[1], jwks, {
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
      algorithms: ["RS256"]
    }));
  } catch {
    throw new Error("Invalid Firebase ID token.");
  }
  if (!payload.sub) throw new Error("Invalid Firebase user.");
  return { uid: payload.sub, idToken: match[1], role: payload.role || null, authTime: payload.auth_time, signInProvider: payload.firebase?.sign_in_provider || "unknown" };
}

async function getRevenueBalance(env, accessToken, accountId) {
  try {
    const document = await getFirestoreDocument(env, accessToken, "revenue_accounts/" + accountId);
    const raw = document.fields?.balanceMinor?.integerValue;
    if (raw === undefined) throw new Error("Revenue account is missing its integer balance.");
    const balance = Number(raw);
    if (!Number.isSafeInteger(balance) || balance < 0) {
      throw new Error("Revenue account contains invalid balance data.");
    }
    return balance;
  } catch (error) {
    if (error.status === 404) return 0;
    throw error;
  }
}
async function getRoom(channelName, idToken, env) {
  const url = `https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_rooms/${encodeURIComponent(channelName)}`;
  const response = await fetch(url, {
    headers: { authorization: `Bearer ${idToken}` }
  });
  if (!response.ok) return null;
  const document = await response.json();
  const fields = document.fields || {};
  return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, firestoreValue(v)]));
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, {
      status: 204,
      headers: {
        "access-control-allow-origin": "*",
        "access-control-allow-methods": "GET, POST, OPTIONS",
        "access-control-allow-headers": "Authorization, Content-Type"
      }
    });

    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "HUM LIVE API Worker" });
    }

    if (request.method === "POST" && url.pathname === "/api/account/deletion-request") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Account deletion request service is not configured." }, 503);
        }
        const { uid, authTime, signInProvider } = await verifyFirebaseToken(request, env);
        const now = Math.floor(Date.now() / 1000);
        if (typeof authTime !== "number" || authTime > now + 30 || now - authTime > 300) {
          return json({
            error: "Recent sign-in required.",
            code: "reauthentication-required",
          }, 428);
        }
        const accessToken = await getFirestoreAccessToken(env);
        try {
          await createFirestoreDocument(env, accessToken, "deletion_requests", uid, {
            uid: { stringValue: uid },
            status: { stringValue: "pending" },
            authProvider: { stringValue: String(signInProvider).slice(0, 80) },
            requestedAt: { timestampValue: new Date().toISOString() },
          });
        } catch (error) {
          if (error.status === 409) {
            return json({ error: "An account deletion request already exists." }, 409);
          }
          throw error;
        }
        return json({
          ok: true,
          status: "pending",
          message: "Your deletion request was securely submitted for review.",
        }, 202);
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 503 ? "Account deletion request service is not configured." :
            "Could not submit the account deletion request.",
        }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/super-owner/overview") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON ||
            !env.SUPER_OWNER_UID) {
          return json({ error: "Super Owner overview is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const accessToken = await getFirestoreAccessToken(env);
        const collections = [
          "users",
          "agencies",
          "agency_members",
          "wallet_accounts",
          "live_rooms",
          "withdrawal_requests",
          "revenue_ledger",
        ];
        const results = await Promise.all([
          Promise.all(collections.map((name) => countFirestoreCollection(env, accessToken, name))),
          getRevenueBalance(env, accessToken, env.SUPER_OWNER_UID),
          getRevenueBalance(env, accessToken, "HUM-LIVE-APPLICATION-FUND"),
        ]);
        const counts = results[0];
        return json({
          ok: true,
          generatedAt: new Date().toISOString(),
          counts: Object.fromEntries(collections.map((name, index) => [name, counts[index]])),
          balances: { superOwnerRevenueMinor: results[1], applicationFundBalanceMinor: results[2] },
        });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 403 ? "Super Owner access is required." :
            status === 503 ? "Super Owner overview is not configured." :
            "Could not load Super Owner overview.",
        }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/agency/overview") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Agency dashboard service is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (role !== "Agency Owner") {
          return json({ error: "Verified Agency Owner access is required." }, 403);
        }
        const accessToken = await getFirestoreAccessToken(env);
        const ownedAgencies = await queryFirestoreCollection(
          env, accessToken, "agencies",
          [{ field: "ownerUid", value: uid }], 2,
        );
        if (ownedAgencies.length === 0) {
          return json({ error: "No agency is assigned to this account." }, 404);
        }
        if (ownedAgencies.length !== 1) {
          return json({ error: "Agency ownership records require administrator review." }, 409);
        }
        const agencyDocument = ownedAgencies[0];
        const agencyFields = Object.fromEntries(
          Object.entries(agencyDocument.fields || {}).map(([key, value]) => [key, firestoreValue(value)]),
        );
        const agencyId = agencyDocument.name?.split("/").pop();
        if (!agencyId || agencyFields.ownerUid !== uid) {
          return json({ error: "Agency ownership record is invalid." }, 409);
        }
        const [totalMembers, approvedMembers, pendingMembers, earningsMinor] = await Promise.all([
          countFirestoreCollection(env, accessToken, "agency_members", fetch, [
            { field: "agencyId", value: agencyId },
          ]),
          countFirestoreCollection(env, accessToken, "agency_members", fetch, [
            { field: "agencyId", value: agencyId },
            { field: "status", value: "approved" },
          ]),
          countFirestoreCollection(env, accessToken, "agency_members", fetch, [
            { field: "agencyId", value: agencyId },
            { field: "status", value: "pending" },
          ]),
          getRevenueBalance(env, accessToken, uid),
        ]);
        return json({
          ok: true,
          generatedAt: new Date().toISOString(),
          agency: {
            id: agencyId,
            name: typeof agencyFields.name === "string" ? agencyFields.name : "HUM LIVE Agency",
          },
          counts: {
            totalMembers,
            activeStreamers: approvedMembers,
            pendingRequests: pendingMembers,
          },
          earnings: { amountMinor: earningsMinor, currency: "PKR" },
        });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 403 ? "Verified Agency Owner access is required." :
            status === 404 ? "No agency is assigned to this account." :
            status === 409 ? "Agency ownership records require administrator review." :
            status === 503 ? "Agency dashboard service is not configured." :
            "Could not load agency dashboard.",
        }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/agency/portfolio") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON ||
            !env.SUPER_OWNER_UID) {
          return json({ error: "Agency portfolio service is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const pageSize = 10;
        const rawPage = Number(url.searchParams.get("page") || "0");
        if (!Number.isSafeInteger(rawPage) || rawPage < 0 || rawPage > 1000) {
          return json({ error: "A valid agency page is required." }, 400);
        }
        const page = rawPage;
        const accessToken = await getFirestoreAccessToken(env);
        const [agencyDocuments, totalAgencyCount] = await Promise.all([
          queryFirestoreCollection(env, accessToken, "agencies", [], pageSize, fetch, page * pageSize),
          countFirestoreCollection(env, accessToken, "agencies"),
        ]);
        const agencies = await Promise.all(agencyDocuments.map(async (document) => {
          const fields = Object.fromEntries(
            Object.entries(document.fields || {}).map(([key, value]) => [key, firestoreValue(value)]),
          );
          const id = document.name?.split("/").pop();
          if (!id || typeof fields.ownerUid !== "string" || !fields.ownerUid) {
            throw Object.assign(new Error("Agency ownership record is invalid."), { status: 409 });
          }
          const [members, activeStreamers, pendingRequests, earningsMinor] = await Promise.all([
            countFirestoreCollection(env, accessToken, "agency_members", fetch, [
              { field: "agencyId", value: id },
            ]),
            countFirestoreCollection(env, accessToken, "agency_members", fetch, [
              { field: "agencyId", value: id }, { field: "status", value: "approved" },
            ]),
            countFirestoreCollection(env, accessToken, "agency_members", fetch, [
              { field: "agencyId", value: id }, { field: "status", value: "pending" },
            ]),
            getRevenueBalance(env, accessToken, fields.ownerUid),
          ]);
          return {
            id,
            name: typeof fields.name === "string" ? fields.name : "HUM LIVE Agency",
            ownerUid: fields.ownerUid,
            totalMembers: members,
            activeStreamers,
            pendingRequests,
            earningsMinor,
          };
        }));
        const totals = agencies.reduce((sum, agency) => ({
          totalMembers: sum.totalMembers + agency.totalMembers,
          activeStreamers: sum.activeStreamers + agency.activeStreamers,
          pendingRequests: sum.pendingRequests + agency.pendingRequests,
          earningsMinor: sum.earningsMinor + agency.earningsMinor,
        }), { totalMembers: 0, activeStreamers: 0, pendingRequests: 0, earningsMinor: 0 });
        return json({
          ok: true,
          generatedAt: new Date().toISOString(),
          totalAgencyCount,
          page,
          pageSize,
          returnedAgencyCount: agencies.length,
          hasMore: (page + 1) * pageSize < totalAgencyCount,
          truncated: totalAgencyCount > agencies.length,
          agencies,
          totals,
        });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 403 ? "Super Owner access is required." :
            status === 409 ? "Agency ownership records require administrator review." :
            status === 503 ? "Agency portfolio service is not configured." :
            "Could not load agency portfolio.",
        }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/wallet/balance") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Wallet backend is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const balance = await getWalletBalance({ uid, env });
        return json({ ok: true, ...balance });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 503 ? "Wallet backend is not configured." :
            "Could not load wallet balance.",
        }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/premium-room/access") {
      try {
        const { uid } = await verifyFirebaseToken(request, env);
        const roomId = (url.searchParams.get("roomId") || "").trim();
        if (!/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) {
          return json({ error: "A valid roomId is required." }, 400);
        }
        const idToken = request.headers.get("authorization").replace(/^Bearer\s+/i, "");
        const room = await getRoom(roomId, idToken, env);
        if (!room || room.status !== "live") return json({ error: "Live room not found or not active." }, 404);
        const isHost = room.hostUid === uid;
        const isGuest = Object.values(room.seats || {}).some((seat) => seat && seat.uid === uid);
        if (isHost || isGuest || room.premiumEntryEnabled !== true) {
          return json({ ok: true, hasAccess: true, requiresPayment: false });
        }
        if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Premium Room access verification is unavailable." }, 503);
        }
        const accessToken = await getFirestoreAccessToken(env);
        const hasAccess = await hasPremiumRoomAccess({ roomId, uid, env, accessToken });
        return json({
          ok: true,
          hasAccess,
          requiresPayment: !hasAccess,
          coinPrice: room.premiumEntryPrice,
        });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 : error.status || 500;
        return json({ error: status === 401 ? "Authentication required." :
          status === 404 ? "Live room not found or not active." :
          "Could not verify Premium Room access." }, status);
      }
    }

    if (request.method === "POST" && url.pathname === "/api/premium-room/enter") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON ||
            !env.SUPER_OWNER_UID) {
          return json({ error: "Premium Room payment backend is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const rawBody = await request.text();
        if (rawBody.length > 4096) return json({ error: "Request is too large." }, 413);
        let body;
        try { body = JSON.parse(rawBody); }
        catch { return json({ error: "A valid JSON request is required." }, 400); }
        const result = await purchasePremiumRoomEntry({
          uid,
          roomId: body.roomId,
          idempotencyKey: body.idempotencyKey,
          env,
        });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 :
            error instanceof TypeError ? 400 : 500);
        const safeMessage = status === 401 ? "Authentication required." :
          status === 400 ? "Premium Room request is invalid." :
          status === 404 ? "Live room not found or not active." :
          status === 409 ? "Premium Room entry could not be completed. Check your balance or existing access." :
          status === 503 ? "Premium Room payment backend is not configured." :
          "Premium Room payment could not be completed.";
        return json({ error: safeMessage }, status);
      }
    }


    if (request.method === "POST" && url.pathname === "/api/gifts/send") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON ||
            !env.SUPER_OWNER_UID) {
          return json({ error: "Gift transaction backend is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const rawBody = await request.text();
        if (rawBody.length > 4096) {
          return json({ error: "Request is too large." }, 413);
        }
        let body;
        try {
          body = JSON.parse(rawBody);
        } catch {
          return json({ error: "A valid JSON request is required." }, 400);
        }
        const result = await sendGiftTransaction({
          uid,
          roomId: body.roomId,
          giftId: body.giftId,
          idempotencyKey: body.idempotencyKey,
          env,
        });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 :
            error instanceof TypeError ? 400 : 500);
        const safeMessage = status === 401 ? "Authentication required." :
          status === 400 ? "Gift request is invalid." :
          status === 404 ? "Live room not found or not active." :
          status === 409 ? "Gift could not be completed. Check your balance and retry safely." :
          status === 503 ? "Gift transaction backend is not configured." :
          "Gift transaction could not be completed.";
        return json({ error: safeMessage }, status);
      }
    }



    if (url.pathname === "/api/live-room/my-invites" && request.method === "GET") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Guest invitation service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const accessToken = await getFirestoreAccessToken(env);
        const rows = await queryFirestoreCollection(env, accessToken, "live_room_invites", [
          { field: "inviteeUid", value: uid }
        ], 50);
        const invites = rows
          .map(doc => Object.fromEntries(Object.entries(doc.fields || {}).map(([k,v]) => [k, firestoreValue(v)])))
          .filter(invite => invite.status === "pending");
        return json({ ok: true, invites });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 : error.status || 500;
        return json({ error: status === 401 ? "Authentication required." : "Could not load your guest invitations." }, status);
      }
    }

    // Multi-Guest invitations are server-authoritative. Clients never write room seats.
    if (url.pathname === "/api/live-room/invites" && request.method === "GET") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Guest invitation service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const roomId = String(url.searchParams.get("roomId") || "").trim();
        if (!/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) return json({ error: "A valid roomId is required." }, 400);
        const accessToken = await getFirestoreAccessToken(env);
        const roomDoc = await getFirestoreDocument(env, accessToken, "live_rooms/" + roomId);
        const room = Object.fromEntries(Object.entries(roomDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
        if (room.hostUid !== uid) return json({ error: "Only the live host can view guest invitations." }, 403);
        const rows = await queryFirestoreCollection(env, accessToken, "live_room_invites", [{ field: "roomId", value: roomId }], 20);
        const invites = rows.map(doc => Object.fromEntries(Object.entries(doc.fields || {}).map(([k,v]) => [k, firestoreValue(v)])));
        return json({ ok: true, invites });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 : error.status || 500;
        return json({ error: status === 401 ? "Authentication required." : "Could not load guest invitations." }, status);
      }
    }

    if (url.pathname === "/api/live-room/invite" && request.method === "POST") {
      let transaction;
      let accessToken;
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Guest invitation service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const body = await request.json();
        const roomId = String(body.roomId || "").trim();
        const inviteeUid = String(body.inviteeUid || "").trim();
        const seatId = String(body.seatId || "").trim();
        if (!/^[A-Za-z0-9_-]{1,64}$/.test(roomId) ||
            !/^[A-Za-z0-9_-]{1,128}$/.test(inviteeUid) ||
            !/^seat[1-5]$/.test(seatId) || inviteeUid === uid) {
          return json({ error: "Room, guest, or seat selection is invalid." }, 400);
        }
        accessToken = await getFirestoreAccessToken(env);
        transaction = await beginFirestoreTransaction(env, accessToken);
        const roomPath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_rooms/${roomId}`;
        const profilePath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/public_profiles/${inviteeUid}`;
        const inviteId = crypto.randomUUID().replaceAll("-", "");
        const invitePath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_room_invites/${inviteId}`;
        const docs = await batchGetFirestoreDocuments(env, accessToken, [roomPath, profilePath, invitePath], transaction.transaction);
        const byName = new Map(docs.filter(x => x.found).map(x => [x.found.name, x.found]));
        const roomDoc = byName.get(roomPath);
        const profileDoc = byName.get(profilePath);
        if (!roomDoc || !profileDoc) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "Live room or public guest profile was not found." }, 404);
        }
        const room = Object.fromEntries(Object.entries(roomDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
        const profile = Object.fromEntries(Object.entries(profileDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
        if (room.hostUid !== uid || room.status !== "live") {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "Only the host of an active room can invite guests." }, 403);
        }
        if (profile.isPrivate !== false || profile.uid !== inviteeUid) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "This user is not available for guest invitations." }, 404);
        }
        const seats = room.seats && typeof room.seats === "object" ? room.seats : {};
        const seat = seats[seatId];
        const alreadyInRoom = Object.values(seats).some(
          existing => existing && (existing.uid === inviteeUid || existing.inviteUid === inviteeUid),
        );
        if (alreadyInRoom) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "This user already has a seat or pending invitation in this room." }, 409);
        }
        if (!seat || (seat.uid && seat.uid !== "") || (seat.inviteUid && seat.inviteUid !== "")) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "That guest seat is already occupied or has a pending invitation." }, 409);
        }
        if (byName.has(invitePath)) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "An invitation for this guest and seat already exists." }, 409);
        }
        const guestName = String(profile.name || "HUM LIVE User").slice(0, 50);
        seats[seatId] = { ...seat, uid: null, name: null, inviteUid: inviteeUid, inviteId, status: "invited" };
        const timestamp = new Date().toISOString();
        await commitFirestoreTransaction(env, accessToken, transaction.transaction, [
          { update: { name: roomPath, fields: { seats: firestoreMap(seats) } }, updateMask: { fieldPaths: ["seats"] } },
          { create: { name: invitePath, fields: {
            inviteId: { stringValue: inviteId }, roomId: { stringValue: roomId }, seatId: { stringValue: seatId },
            hostUid: { stringValue: uid }, inviteeUid: { stringValue: inviteeUid },
            inviteeName: { stringValue: guestName }, status: { stringValue: "pending" },
            createdAt: { timestampValue: timestamp }
          } } }
        ]);
        return json({ ok: true, inviteId, seatId, inviteeName: guestName, status: "pending" }, 201);
      } catch (error) {
        if (transaction?.transaction && accessToken) {
          try { await abortFirestoreTransaction(env, accessToken, transaction.transaction); } catch {}
        }
        const status = error.message?.includes("Firebase ID token") ? 401 : error.status || 500;
        return json({ error: status === 401 ? "Authentication required." : "Could not send guest invitation." }, status);
      }
    }

    if (url.pathname === "/api/live-room/respond" && request.method === "POST") {
      let transaction;
      let accessToken;
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Guest invitation service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const body = await request.json();
        const inviteId = String(body.inviteId || "").trim();
        const decision = String(body.decision || "").trim();
        if (!/^[A-Za-z0-9_-]{1,128}$/.test(inviteId) || !["accept", "decline"].includes(decision)) {
          return json({ error: "Invitation response is invalid." }, 400);
        }
        accessToken = await getFirestoreAccessToken(env);
        transaction = await beginFirestoreTransaction(env, accessToken);
        const invitePath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_room_invites/${inviteId}`;
        const docs = await batchGetFirestoreDocuments(env, accessToken, [invitePath], transaction.transaction);
        const inviteDoc = docs.find(x => x.found)?.found;
        if (!inviteDoc) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "Invitation was not found." }, 404);
        }
        const invite = Object.fromEntries(Object.entries(inviteDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
        if (invite.inviteeUid !== uid || invite.status !== "pending") {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "This invitation is not available to your account." }, 403);
        }
        const roomPath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_rooms/${invite.roomId}`;
        const roomDocs = await batchGetFirestoreDocuments(env, accessToken, [roomPath], transaction.transaction);
        const roomDoc = roomDocs.find(x => x.found)?.found;
        if (!roomDoc) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "The live room is no longer available." }, 404);
        }
        const room = Object.fromEntries(Object.entries(roomDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
        const seats = room.seats && typeof room.seats === "object" ? room.seats : {};
        const seat = seats[invite.seatId];
        const alreadySeated = Object.entries(seats).some(
          ([key, existing]) => key !== invite.seatId && existing && existing.uid === uid,
        );
        if (alreadySeated) {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "You already occupy a guest seat in this room." }, 409);
        }
        if (room.status !== "live" || room.hostUid !== invite.hostUid ||
            !seat || seat.inviteId !== inviteId || seat.inviteUid !== uid || seat.status !== "invited") {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
          return json({ error: "This guest seat is no longer available." }, 409);
        }
        if (decision === "accept") {
          const profileDoc = await getFirestoreDocument(env, accessToken, "public_profiles/" + uid);
          const profile = Object.fromEntries(Object.entries(profileDoc.fields || {}).map(([k,v]) => [k, firestoreValue(v)]));
          seats[invite.seatId] = { uid, name: String(profile.name || invite.inviteeName || "HUM LIVE User").slice(0, 50), status: "occupied" };
        } else {
          seats[invite.seatId] = { uid: null, name: null, status: "empty" };
        }
        const decisionAt = new Date().toISOString();
        await commitFirestoreTransaction(env, accessToken, transaction.transaction, [
          { update: { name: roomPath, fields: { seats: firestoreMap(seats) } }, updateMask: { fieldPaths: ["seats"] } },
          { update: { name: invitePath, fields: { status: { stringValue: decision === "accept" ? "accepted" : "declined" }, respondedAt: { timestampValue: decisionAt } } }, updateMask: { fieldPaths: ["status", "respondedAt"] } }
        ]);
        return json({ ok: true, decision, roomId: invite.roomId, seatId: invite.seatId });
      } catch (error) {
        if (transaction?.transaction && accessToken) {
          try { await abortFirestoreTransaction(env, accessToken, transaction.transaction); } catch {}
        }
        const status = error.message?.includes("Firebase ID token") ? 401 : error.status || 500;
        return json({ error: status === 401 ? "Authentication required." : "Could not update guest invitation." }, status);
      }
    }

    if (request.method !== "POST" || url.pathname !== "/api/rtc-token") {
      return json({ error: "Not found" }, 404);
    }

    try {
      if (!env.AGORA_APP_ID || !env.AGORA_APP_CERTIFICATE || !env.FIREBASE_PROJECT_ID) {
        return json({ error: "Worker configuration is incomplete." }, 500);
      }

      const { uid, idToken } = await verifyFirebaseToken(request, env);
      const body = await request.json();
      const channelName = String(body.channelName || "").trim();

      if (!/^[A-Za-z0-9_-]{1,64}$/.test(channelName)) {
        return json({ error: "A valid channelName is required." }, 400);
      }

      const room = await getRoom(channelName, idToken, env);
      if (!room || room.status !== "live") {
        return json({ error: "Live room not found or not active." }, 404);
      }

      const isHost = room.hostUid === uid;
      const seats = room.seats || {};
      const isGuest = Object.values(seats).some(seat => seat && seat.uid === uid);

      // Premium viewers must have a server-verified paid access record before an RTC token is issued.
      if (room.premiumEntryEnabled === true && !isHost && !isGuest) {
        if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Premium Room access verification is unavailable." }, 503);
        }
        const accessToken = await getFirestoreAccessToken(env);
        const allowed = await hasPremiumRoomAccess({
          roomId: channelName, uid, env, accessToken,
        });
        if (!allowed) {
          return json({
            error: "Premium Room payment is required.",
            premiumEntryRequired: true,
            coinPrice: room.premiumEntryPrice,
          }, 403);
        }
      }

      // Only the host and users occupying a guest seat may publish audio/video.
      const role = (isHost || isGuest) ? RtcRole.PUBLISHER : RtcRole.SUBSCRIBER;
      const agoraUid = await numericUid(uid);
      const tokenExpirySeconds = 60 * 60;
      const now = Math.floor(Date.now() / 1000);
      const token = RtcTokenBuilder.buildTokenWithUid(
        env.AGORA_APP_ID,
        env.AGORA_APP_CERTIFICATE,
        channelName,
        agoraUid,
        role,
        now + tokenExpirySeconds,
        now + tokenExpirySeconds
      );

      return json({
        appId: env.AGORA_APP_ID,
        channelName,
        uid: agoraUid,
        token,
        role: isHost ? "host" : (isGuest ? "guest" : "viewer"),
        expiresIn: tokenExpirySeconds
      });
    } catch (error) {
      return json({ error: "Token request failed.", detail: error.message }, 401);
    }
  }
};

async function numericUid(value) {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const view = new DataView(digest);
  const uid = view.getUint32(0, false);
  return uid === 0 ? 1 : uid;
}
