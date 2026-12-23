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
import { endPremiumLiveRoom } from "./premium-session-transaction-service.js";
import {
  submitPremiumSessionAppeal,
  listPremiumSessionAppeals,
  decidePremiumSessionAppeal,
} from "./premium-technical-review-service.js";
import { reconcilePremiumAppeal } from "./premium-appeal-reconciliation-service.js";
import { assignNumericUserId } from "./profile-id-service.js";
import { seedApprovedDiscoverGames } from "./discover-game-seed-service.js";
import {
  countFirestoreCollection,
  getFirestoreAccessToken,
  getFirestoreDocument,
  createFirestoreDocument,
  queryFirestoreCollection,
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

    if (request.method === "POST" && url.pathname === "/api/profile/user-id") {
      try {
        const { uid } = await verifyFirebaseToken(request, env);
        const result = await assignNumericUserId({ uid, env });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 404 ? "User profile does not exist." :
            status === 503 ? "Profile ID service is not configured." :
            "Could not assign a numeric User ID. Please retry.",
        }, status);
      }
    }

    if (request.method === "POST" && url.pathname === "/api/super-owner/discover/seed-games") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON ||
            !env.SUPER_OWNER_UID) {
          return json({ error: "Discover game seed service is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const accessToken = await getFirestoreAccessToken(env);
        const result = await seedApprovedDiscoverGames({ env, accessToken });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error.message?.includes("not configured") ? 503 : 500);
        return json({
          error: status === 401 ? "Authentication required." :
            status === 403 ? "Super Owner access is required." :
            status === 409 ? "An existing game record needs administrator review." :
            status === 503 ? "Discover game seed service is not configured." :
            "Could not seed Discover games.",
        }, status);
      }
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


    if (request.method === "POST" && url.pathname === "/api/live-room/end") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Live room settlement service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const rawBody = await request.text();
        if (rawBody.length > 2048) return json({ error: "Request is too large." }, 413);
        let body;
        try { body = JSON.parse(rawBody); }
        catch { return json({ error: "A valid JSON request is required." }, 400); }
        const result = await endPremiumLiveRoom({
          uid,
          roomId: body.roomId,
          env,
        });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error instanceof TypeError ? 400 : 500);
        return json({ error: status === 401 ? "Authentication required." :
          status === 400 ? "Live room request is invalid." :
          status === 403 ? "Only the room host can end this live room." :
          status === 404 ? "Live room not found." :
          status === 409 ? "Live room settlement requires review before it can finish." :
          status === 503 ? "Live room settlement service is not configured." :
          "Could not safely end the live room." }, status);
      }
    }

    if (request.method === "POST" && url.pathname === "/api/premium-session/appeal") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
          return json({ error: "Premium appeal service is not configured." }, 503);
        }
        const { uid } = await verifyFirebaseToken(request, env);
        const rawBody = await request.text();
        if (rawBody.length > 4096) return json({ error: "Request is too large." }, 413);
        let body;
        try { body = JSON.parse(rawBody); }
        catch { return json({ error: "A valid JSON request is required." }, 400); }
        const result = await submitPremiumSessionAppeal({
          uid, roomId: body.roomId, category: body.category,
          description: body.description, env,
        });
        return json({ ok: true, ...result }, 201);
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error instanceof TypeError ? 400 : 500);
        return json({ error: status === 401 ? "Authentication required." :
          status === 400 ? "Premium appeal details are invalid." :
          status === 403 ? "Only the session host can submit this appeal." :
          status === 404 ? "Completed Premium session not found." :
          status === 409 ? "An appeal already exists or the session is not eligible." :
          status === 503 ? "Premium appeal service is not configured." :
          "Could not submit Premium appeal." }, status);
      }
    }

    if (request.method === "GET" && url.pathname === "/api/super-owner/premium-session-appeals") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
          return json({ error: "Super Owner appeal review is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const rawLimit = Number(url.searchParams.get("limit") || "50");
        const appeals = await listPremiumSessionAppeals({ env, limit: rawLimit });
        return json({ ok: true, count: appeals.length, appeals });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error instanceof TypeError ? 400 : 500);
        return json({ error: status === 401 ? "Authentication required." :
          status === 403 ? "Super Owner access is required." :
          status === 503 ? "Super Owner appeal review is not configured." :
          "Could not load Premium appeals." }, status);
      }
    }

    if (request.method === "POST" && url.pathname === "/api/super-owner/premium-session-appeals/decision") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
          return json({ error: "Super Owner appeal review is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const rawBody = await request.text();
        if (rawBody.length > 4096) return json({ error: "Request is too large." }, 413);
        let body;
        try { body = JSON.parse(rawBody); }
        catch { return json({ error: "A valid JSON request is required." }, 400); }
        const result = await decidePremiumSessionAppeal({
          adminUid: uid, appealId: body.appealId, decision: body.decision,
          note: body.note, env,
        });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error instanceof TypeError ? 400 : 500);
        return json({ error: status === 401 ? "Authentication required." :
          status === 400 ? "Review decision is invalid." :
          status === 403 ? "Super Owner access is required." :
          status === 404 ? "Appeal or settlement not found." :
          status === 409 ? "Appeal has already been reviewed or records do not match." :
          status === 503 ? "Super Owner appeal review is not configured." :
          "Could not save Premium appeal decision." }, status);
      }
    }

    if (request.method === "POST" && url.pathname === "/api/super-owner/premium-session-appeals/reconcile") {
      try {
        if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
          return json({ error: "Premium financial reconciliation is not configured." }, 503);
        }
        const { uid, role } = await verifyFirebaseToken(request, env);
        if (uid !== env.SUPER_OWNER_UID || role !== "Super Owner") {
          return json({ error: "Super Owner access is required." }, 403);
        }
        const rawBody = await request.text();
        if (rawBody.length > 4096) return json({ error: "Request is too large." }, 413);
        let body;
        try { body = JSON.parse(rawBody); }
        catch { return json({ error: "A valid JSON request is required." }, 400); }
        const result = await reconcilePremiumAppeal({
          adminUid: uid, appealId: body.appealId, incidentId: body.incidentId,
          note: body.note, env,
        });
        return json({ ok: true, ...result });
      } catch (error) {
        const status = error.message?.includes("Firebase ID token") ? 401 :
          error.status || (error instanceof TypeError ? 400 : 500);
        return json({ error: status === 401 ? "Authentication required." :
          status === 400 ? "Reconciliation details are invalid." :
          status === 403 ? "Super Owner access is required." :
          status === 404 ? "Premium appeal not found." :
          status === 409 ? "Verified incident or eligible financial records are required." :
          status === 503 ? "Premium financial reconciliation is not configured." :
          "Could not safely reconcile Premium finances." }, status);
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
