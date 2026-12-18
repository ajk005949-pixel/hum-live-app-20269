import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  getFirestoreDocument,
} from "./firestore-admin.js";
import {
  APPLICATION_FUND_ACCOUNT_ID,
  calculateRevenueAllocation,
  buildGiftRevenueLedgerEntries,
} from "./finance-policy.js";

const APPROVED_ENTRY_PRICES = new Set([
  10, 20, 30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1500, 2000,
]);

function documentName(projectId, collection, id) {
  if (!/^[A-Za-z0-9_-]{1,150}$/.test(id)) {
    throw new TypeError("Invalid Firestore document identifier.");
  }
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) {
    const n = Number(value.integerValue);
    return Number.isSafeInteger(n) ? n : NaN;
  }
  if ("doubleValue" in value) return value.doubleValue;
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([k, v]) => [k, decodeValue(v)]),
  );
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(decodeValue);
  return null;
}

function decodeDocument(document) {
  if (!document) return null;
  return Object.fromEntries(
    Object.entries(document.fields || {}).map(([k, v]) => [k, decodeValue(v)]),
  );
}

function encodeValue(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return { integerValue: String(value) };
  }
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encodeValue) } };
  if (typeof value === "object") return {
    mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encodeValue(v)])) },
  };
  throw new TypeError("Unsupported Firestore value.");
}

function encodeFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, encodeValue(v)]));
}

function readBatchDocuments(responses) {
  const documents = new Map();
  for (const response of responses) {
    if (response?.found?.name) documents.set(response.found.name, response.found);
    else if (response?.missing) documents.set(response.missing, null);
  }
  return documents;
}

async function getDocuments(env, accessToken, names, transaction) {
  const response = await batchGetFirestoreDocuments(env, accessToken, names, transaction);
  return readBatchDocuments(response);
}

function updateWrite(name, fields, exists, fieldPaths = Object.keys(fields)) {
  return {
    update: { name, fields: encodeFields(fields) },
    updateMask: { fieldPaths },
    currentDocument: { exists },
  };
}

function createWrite(name, fields) {
  return { update: { name, fields: encodeFields(fields) }, currentDocument: { exists: false } };
}

async function sha256Hex(value) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

function requiredUid(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`${field} is invalid.`);
  }
  return value;
}

function storedResult(document) {
  const fields = decodeDocument(document);
  if (!fields?.result || typeof fields.result !== "object") {
    throw new Error("Stored idempotency record is invalid.");
  }
  return fields.result;
}

export async function premiumRoomAccessDocumentId(roomId, uid) {
  return sha256Hex(`${roomId}:${uid}`);
}

export async function hasPremiumRoomAccess({ roomId, uid, env, accessToken }) {
  const id = await premiumRoomAccessDocumentId(roomId, uid);
  try {
    const doc = await getFirestoreDocument(env, accessToken, `premium_room_access/${id}`);
    const fields = decodeDocument(doc);
    return fields?.status === "paid" && fields.roomId === roomId &&
      fields.viewerUid === uid && fields.expiresAtRoomEnd === true;
  } catch (error) {
    if (error.status === 404) return false;
    throw error;
  }
}

export async function purchasePremiumRoomEntry({ uid, roomId, idempotencyKey, env }) {
  const viewerUid = requiredUid(uid, "uid");
  const roomKey = requiredUid(roomId, "roomId");
  if (!/^[A-Za-z0-9_-]{16,128}$/.test(idempotencyKey || "")) {
    throw new TypeError("idempotencyKey must contain 16 to 128 safe characters.");
  }
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
    throw new Error("Premium Room payment backend is not configured.");
  }
  const superOwnerUid = requiredUid(env.SUPER_OWNER_UID, "SUPER_OWNER_UID");
  const projectId = env.FIREBASE_PROJECT_ID;
  const keyHash = await sha256Hex(`${viewerUid}:${idempotencyKey}`);
  const requestHash = await sha256Hex(JSON.stringify({ roomId: roomKey, operation: "premium-room-entry" }));
  const transactionId = `premium_entry_${keyHash}`;
  const roomName = documentName(projectId, "live_rooms", roomKey);
  const walletName = documentName(projectId, "wallet_accounts", viewerUid);
  const idempotencyName = documentName(projectId, "wallet_idempotency", keyHash);
  const accessId = await premiumRoomAccessDocumentId(roomKey, viewerUid);
  const accessName = documentName(projectId, "premium_room_access", accessId);
  const accessToken = await getFirestoreAccessToken(env);
  const transaction = await beginFirestoreTransaction(env, accessToken);
  const transactionToken = transaction?.transaction;
  if (!transactionToken) throw new Error("Firestore did not start a transaction.");

  try {
    const initial = await getDocuments(
      env, accessToken, [roomName, walletName, idempotencyName, accessName], transactionToken,
    );
    const prior = initial.get(idempotencyName);
    if (prior) {
      const priorFields = decodeDocument(prior);
      if (priorFields.requestHash !== requestHash) {
        throw Object.assign(new Error("Idempotency key was used for another request."), { status: 409 });
      }
      const result = storedResult(prior);
      await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
      return { ...result, alreadyProcessed: true };
    }

    const roomDocument = initial.get(roomName);
    if (!roomDocument) throw Object.assign(new Error("Live room not found."), { status: 404 });
    const room = decodeDocument(roomDocument);
    if (room.roomId !== roomKey || room.status !== "live") {
      throw Object.assign(new Error("Live room is not active."), { status: 404 });
    }
    if (room.hostUid === viewerUid) {
      throw Object.assign(new Error("The host does not need to purchase entry."), { status: 400 });
    }
    if (room.premiumEntryEnabled !== true ||
        !APPROVED_ENTRY_PRICES.has(room.premiumEntryPrice)) {
      throw Object.assign(new Error("This room does not have an active Premium Entry price."), { status: 409 });
    }

    const existingAccess = initial.get(accessName);
    if (existingAccess) {
      const access = decodeDocument(existingAccess);
      if (access.status === "paid" && access.roomId === roomKey && access.viewerUid === viewerUid) {
        const result = {
          transactionId: access.transactionId,
          roomId: roomKey,
          coinPrice: access.coinPrice,
          remainingCoinBalance: null,
          status: "already_unlocked",
        };
        await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
        return { ...result, alreadyProcessed: true };
      }
    }

    const walletDocument = initial.get(walletName);
    if (!walletDocument) throw Object.assign(new Error("Wallet has no funded coin balance."), { status: 409 });
    const wallet = decodeDocument(walletDocument);
    const balance = wallet.coinBalance;
    const spent = wallet.totalCoinsSpent ?? 0;
    const coinPrice = room.premiumEntryPrice;
    if (!Number.isSafeInteger(balance) || balance < 0 ||
        !Number.isSafeInteger(spent) || spent < 0) {
      throw new Error("Wallet account contains invalid balance data.");
    }
    if (balance < coinPrice) {
      throw Object.assign(new Error("Insufficient coin balance."), { status: 409 });
    }
    if (!Number.isSafeInteger(spent + coinPrice)) throw new Error("Wallet spend total is too large.");

    const membershipName = documentName(projectId, "agency_members", room.hostUid);
    const membershipDocs = await getDocuments(env, accessToken, [membershipName], transactionToken);
    const membershipDocument = membershipDocs.get(membershipName);
    let agencyOwnerUid = null;
    if (membershipDocument) {
      const membership = decodeDocument(membershipDocument);
      if (membership.status === "approved") {
        const agencyId = requiredUid(membership.agencyId, "agency_members.agencyId");
        const agencyName = documentName(projectId, "agencies", agencyId);
        const agencyDocs = await getDocuments(env, accessToken, [agencyName], transactionToken);
        const agencyDocument = agencyDocs.get(agencyName);
        if (!agencyDocument) throw new Error("Approved agency membership has no agency record.");
        const agency = decodeDocument(agencyDocument);
        agencyOwnerUid = requiredUid(agency.ownerUid, "agencies.ownerUid");
      }
    }

    // Approved conversion: 1 PKR = 5 coins; Firestore ledger stores paisa.
    const grossAmountMinor = coinPrice * 20;
    const allocation = calculateRevenueAllocation({ grossAmountMinor, agencyOwnerUid });
    const ledgerEntries = buildGiftRevenueLedgerEntries({
      transactionId,
      streamerUid: room.hostUid,
      agencyOwnerUid,
      superOwnerUid,
      allocation,
      currency: "PKR",
    });
    const accountTotals = new Map();
    for (const entry of ledgerEntries) {
      accountTotals.set(entry.accountId, (accountTotals.get(entry.accountId) || 0) + entry.amountMinor);
    }
    const revenueNames = [...accountTotals.keys()].map((id) =>
      documentName(projectId, "revenue_accounts", id),
    );
    const revenueDocs = await getDocuments(env, accessToken, revenueNames, transactionToken);
    const writes = [];
    writes.push(updateWrite(walletName, {
      coinBalance: balance - coinPrice,
      totalCoinsSpent: spent + coinPrice,
      updatedAt: new Date().toISOString(),
    }, true, ["coinBalance", "totalCoinsSpent", "updatedAt"]));

    for (const [accountId, creditMinor] of accountTotals) {
      const name = documentName(projectId, "revenue_accounts", accountId);
      const existing = revenueDocs.get(name);
      const oldBalance = decodeDocument(existing)?.balanceMinor ?? 0;
      if (!Number.isSafeInteger(oldBalance) || oldBalance < 0 ||
          !Number.isSafeInteger(oldBalance + creditMinor)) {
        throw new Error("Revenue account contains invalid balance data.");
      }
      const fields = {
        balanceMinor: oldBalance + creditMinor,
        currency: "PKR",
        updatedAt: new Date().toISOString(),
      };
      writes.push(existing ? updateWrite(name, fields, true) : createWrite(name, fields));
    }

    const createdAt = new Date().toISOString();
    const result = {
      transactionId,
      roomId: roomKey,
      hostUid: room.hostUid,
      coinPrice,
      grossAmountMinor,
      remainingCoinBalance: balance - coinPrice,
      currency: "PKR",
      status: "completed",
    };
    writes.push(createWrite(accessName, {
      roomId: roomKey,
      viewerUid,
      hostUid: room.hostUid,
      coinPrice,
      transactionId,
      status: "paid",
      expiresAtRoomEnd: true,
      createdAt,
    }));
    writes.push(createWrite(documentName(projectId, "wallet_transactions", transactionId), {
      type: "premium_room_entry",
      status: "completed",
      senderUid: viewerUid,
      receiverUid: room.hostUid,
      coinAmount: coinPrice,
      grossAmountMinor,
      currency: "PKR",
      referenceId: transactionId,
      createdAt,
    }));
    writes.push(createWrite(documentName(projectId, "premium_room_transactions", transactionId), {
      ...result,
      viewerUid,
      revenueShareConfigVersion: allocation.configVersion,
      revenueAllocation: allocation,
      createdAt,
    }));
    for (const entry of ledgerEntries) {
      writes.push(createWrite(documentName(projectId, "revenue_ledger", entry.id), {
        ...entry,
        createdAt,
      }));
    }
    writes.push(createWrite(idempotencyName, {
      userId: viewerUid,
      operation: "premium_room_entry",
      keyHash,
      requestHash,
      transactionId,
      result,
      createdAt,
    }));
    await commitFirestoreTransaction(env, accessToken, transactionToken, writes);
    return { ...result, alreadyProcessed: false };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}


export async function savePremiumRoomSettings({ uid, roomId, enabled, coinPrice, roomName, description, env }) {
  const hostUid = requiredUid(uid, "uid");
  const roomKey = requiredUid(roomId, "roomId");
  if (typeof enabled !== "boolean") throw new TypeError("enabled must be boolean.");
  if (!APPROVED_ENTRY_PRICES.has(coinPrice)) throw new TypeError("coinPrice is not an approved entry price.");
  if (typeof roomName !== "string" || roomName.trim().length < 1 || roomName.trim().length > 50) {
    throw new TypeError("Room name must contain 1 to 50 characters.");
  }
  if (typeof description !== "string" || description.length > 160) {
    throw new TypeError("Room description must be 160 characters or less.");
  }
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) throw new Error("Premium Room settings backend is not configured.");
  const projectId = env.FIREBASE_PROJECT_ID;
  const roomNamePath = documentName(projectId, "live_rooms", roomKey);
  const accessToken = await getFirestoreAccessToken(env);
  const started = await beginFirestoreTransaction(env, accessToken);
  const tx = started?.transaction;
  if (!tx) throw new Error("Firestore did not start a transaction.");
  try {
    const docs = await getDocuments(env, accessToken, [roomNamePath], tx);
    const document = docs.get(roomNamePath);
    if (!document) throw Object.assign(new Error("Live room not found."), { status: 404 });
    const room = decodeDocument(document);
    if (room.hostUid !== hostUid || room.status !== "live") {
      throw Object.assign(new Error("Only the active room host can change Premium Room settings."), { status: 403 });
    }
    const fields = {
      premiumEntryEnabled: enabled,
      premiumEntryPrice: coinPrice,
      premiumRoomName: roomName.trim(),
      premiumRoomDescription: description.trim(),
      premiumEntryUpdatedAt: new Date().toISOString(),
    };
    await commitFirestoreTransaction(env, accessToken, tx, [
      updateWrite(roomNamePath, fields, true, Object.keys(fields)),
    ]);
    return { ok: true, ...fields };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx).catch(() => {});
    throw error;
  }
}
