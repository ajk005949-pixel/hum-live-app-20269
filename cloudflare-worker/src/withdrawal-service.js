import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  queryFirestoreCollection,
} from "./firestore-admin.js";

const ACTIVE_STATUSES = new Set(["pending", "approved", "processing"]);
const METHODS = new Set(["JazzCash", "Easypaisa", "Bank Account / Bank Transfer"]);

function documentName(projectId, collection, id) {
  if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(id)) {
    throw new TypeError("Invalid withdrawal document identifier.");
  }
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) {
    const number = Number(value.integerValue);
    return Number.isSafeInteger(number) ? number : NaN;
  }
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decodeValue(item)]),
  );
  return null;
}

function decodeDocument(document) {
  return document ? Object.fromEntries(
    Object.entries(document.fields || {}).map(([key, value]) => [key, decodeValue(value)]),
  ) : null;
}

function encodeValue(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return { integerValue: String(value) };
  }
  if (value && typeof value === "object" && !Array.isArray(value)) {
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, encodeValue(item)]),
    ) } };
  }
  throw new TypeError("Unsupported withdrawal value.");
}

function encodeFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encodeValue(value)]));
}

function updateWrite(name, fields, fieldPaths = Object.keys(fields)) {
  return {
    update: { name, fields: encodeFields(fields) },
    updateMask: { fieldPaths },
    currentDocument: { exists: true },
  };
}

function createWrite(name, fields) {
  return { update: { name, fields: encodeFields(fields) }, currentDocument: { exists: false } };
}

function readBatchDocuments(responses) {
  const documents = new Map();
  for (const response of responses) {
    if (response?.found?.name) documents.set(response.found.name, response.found);
    else if (response?.missing) documents.set(response.missing, null);
  }
  return documents;
}

function requiredUid(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`${field} is invalid.`);
  }
  return value;
}

function validatePayoutDetails(method, details) {
  if (!METHODS.has(method) || !details || typeof details !== "object" || Array.isArray(details)) {
    throw new TypeError("Withdrawal method or payout details are invalid.");
  }
  const clean = Object.fromEntries(Object.entries(details).map(([key, value]) =>
    [key, typeof value === "string" ? value.trim() : value]));
  const holder = clean.accountHolderName;
  if (typeof holder !== "string" || holder.length < 2 || holder.length > 80) {
    throw new TypeError("Account holder name is required.");
  }
  if (method === "JazzCash" || method === "Easypaisa") {
    if (typeof clean.mobileNumber !== "string" ||
        !/^03\d{9}$/.test(clean.mobileNumber)) {
      throw new TypeError("Enter a valid Pakistani mobile wallet number.");
    }
    return { accountHolderName: holder, mobileNumber: clean.mobileNumber };
  }
  if (typeof clean.bankName !== "string" || clean.bankName.length < 2 ||
      clean.bankName.length > 80 ||
      typeof clean.iban !== "string" ||
      !/^PK\d{2}[A-Z0-9]{20,22}$/.test(clean.iban.replace(/\s+/g, "").toUpperCase())) {
    throw new TypeError("Enter a valid bank name and Pakistani IBAN.");
  }
  return {
    accountHolderName: holder,
    bankName: clean.bankName,
    iban: clean.iban.replace(/\s+/g, "").toUpperCase(),
  };
}

function base64(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

async function encryptPayoutDetails(details, env) {
  let raw;
  try {
    raw = Uint8Array.from(atob(env.WITHDRAWAL_ENCRYPTION_KEY || ""), (char) => char.charCodeAt(0));
  } catch {
    throw Object.assign(new Error("Withdrawal encryption is not configured."), { status: 503 });
  }
  if (raw.length !== 32) {
    throw Object.assign(new Error("Withdrawal encryption is not configured."), { status: 503 });
  }
  const key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt"]);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ciphertext = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv }, key, new TextEncoder().encode(JSON.stringify(details)),
  );
  return { ciphertext: base64(new Uint8Array(ciphertext)), iv: base64(iv), keyVersion: "v1" };
}

async function decryptPayoutDetails(fields, env) {
  if (fields.payoutDetailsKeyVersion !== "v1" ||
      typeof fields.payoutDetailsCiphertext !== "string" ||
      typeof fields.payoutDetailsIv !== "string") {
    throw Object.assign(new Error("Encrypted payout details require manual review."), { status: 409 });
  }
  let raw;
  try {
    raw = Uint8Array.from(atob(env.WITHDRAWAL_ENCRYPTION_KEY || ""), (char) => char.charCodeAt(0));
    const iv = Uint8Array.from(atob(fields.payoutDetailsIv), (char) => char.charCodeAt(0));
    const ciphertext = Uint8Array.from(atob(fields.payoutDetailsCiphertext), (char) => char.charCodeAt(0));
    if (raw.length !== 32 || iv.length !== 12) throw new Error("Invalid key or IV.");
    const key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["decrypt"]);
    const plaintext = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, key, ciphertext);
    const parsed = JSON.parse(new TextDecoder().decode(plaintext));
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("Invalid details.");
    return parsed;
  } catch {
    throw Object.assign(new Error("Payout details cannot be decrypted; review is blocked."), { status: 409 });
  }
}

async function digest(value) {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(bytes)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function activeReservations(uid, env, accessToken, queryCollection) {
  const docs = await queryCollection(
    env, accessToken, "withdrawal_requests", [{ field: "userId", value: uid }], 200,
  );
  if (docs.length >= 200) {
    throw Object.assign(new Error("Withdrawal queue requires manual review."), { status: 409 });
  }
  let total = 0;
  for (const document of docs) {
    const fields = decodeDocument(document);
    if (fields.userId !== uid) {
      throw Object.assign(new Error("Withdrawal ownership requires review."), { status: 409 });
    }
    if (!ACTIVE_STATUSES.has(fields.status)) continue;
    const amount = fields.amountMinor;
    if (!Number.isSafeInteger(amount) || amount <= 0 || fields.currency !== "PKR") {
      throw Object.assign(new Error("Existing withdrawal record requires review."), { status: 409 });
    }
    total += amount;
    if (!Number.isSafeInteger(total)) {
      throw Object.assign(new Error("Withdrawal reservations exceed safe limits."), { status: 409 });
    }
  }
  return total;
}

export async function createWithdrawalRequest({
  uid, amountMinor, paymentMethod, payoutDetails, idempotencyKey, env,
  getAccessToken = getFirestoreAccessToken,
  queryCollection = queryFirestoreCollection,
  beginTransaction = beginFirestoreTransaction,
  batchGet = batchGetFirestoreDocuments,
  commitTransaction = commitFirestoreTransaction,
  abortTransaction = abortFirestoreTransaction,
  now = () => new Date().toISOString(),
}) {
  const userId = requiredUid(uid, "uid");
  if (!Number.isSafeInteger(amountMinor) || amountMinor < 10000 || amountMinor > 100000000) {
    throw new TypeError("Withdrawal amount must be between PKR 100 and PKR 1,000,000.");
  }
  if (typeof idempotencyKey !== "string" || !/^[A-Za-z0-9_-]{16,128}$/.test(idempotencyKey)) {
    throw new TypeError("A valid withdrawal request key is required.");
  }
  const details = validatePayoutDetails(paymentMethod, payoutDetails);
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Withdrawal service is not configured."), { status: 503 });
  }
  const encrypted = await encryptPayoutDetails(details, env);
  const projectId = env.FIREBASE_PROJECT_ID;
  const requestId = await digest(`${userId}:${idempotencyKey}`);
  const accountName = documentName(projectId, "revenue_accounts", userId);
  const requestName = documentName(projectId, "withdrawal_requests", requestId);
  const auditName = documentName(projectId, "withdrawal_audit", requestId);
  const accessToken = await getAccessToken(env);
  const queriedReservations = await activeReservations(userId, env, accessToken, queryCollection);
  const transaction = await beginTransaction(env, accessToken);
  const transactionToken = transaction?.transaction;
  if (!transactionToken) throw new Error("Firestore did not start a withdrawal transaction.");
  try {
    const docs = readBatchDocuments(await batchGet(
      env, accessToken, [accountName, requestName], transactionToken,
    ));
    const existing = decodeDocument(docs.get(requestName));
    if (existing) {
      if (existing.userId !== userId || existing.idempotencyKeyHash !== await digest(idempotencyKey)) {
        throw Object.assign(new Error("Withdrawal request key conflicts with an existing record."), { status: 409 });
      }
      await abortTransaction(env, accessToken, transactionToken).catch(() => {});
      return { requestId, status: existing.status, alreadyProcessed: true };
    }
    const account = decodeDocument(docs.get(accountName));
    if (!account || !Number.isSafeInteger(account.balanceMinor) || account.balanceMinor < 0) {
      throw Object.assign(new Error("Verified earnings account is unavailable."), { status: 409 });
    }
    const storedReserved = account.reservedWithdrawalMinor ?? 0;
    if (!Number.isSafeInteger(storedReserved) || storedReserved < 0) {
      throw Object.assign(new Error("Withdrawal reservation ledger requires review."), { status: 409 });
    }
    const currentReserved = Math.max(storedReserved, queriedReservations);
    const nextReserved = currentReserved + amountMinor;
    if (!Number.isSafeInteger(nextReserved) || nextReserved > account.balanceMinor) {
      throw Object.assign(new Error("Requested amount exceeds available earnings."), { status: 409 });
    }
    const timestamp = now();
    const request = {
      userId, amountMinor, currency: "PKR", paymentMethod,
      status: "pending", requestedAt: timestamp, createdAt: timestamp,
      idempotencyKeyHash: await digest(idempotencyKey),
      payoutDetailsCiphertext: encrypted.ciphertext,
      payoutDetailsIv: encrypted.iv,
      payoutDetailsKeyVersion: encrypted.keyVersion,
    };
    await commitTransaction(env, accessToken, transactionToken, [
      updateWrite(accountName, {
        reservedWithdrawalMinor: nextReserved,
        updatedAt: timestamp,
      }),
      createWrite(requestName, request),
      createWrite(auditName, {
        requestId, userId, event: "requested", actorUid: userId,
        amountMinor, currency: "PKR", eventAt: timestamp,
      }),
    ]);
    return { requestId, status: "pending", availableReservedMinor: nextReserved };
  } catch (error) {
    await abortTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}

export async function listPendingWithdrawals({
  uid, role, env, getAccessToken = getFirestoreAccessToken,
  queryCollection = queryFirestoreCollection,
}) {
  if (role !== "Super Owner" || uid !== env.SUPER_OWNER_UID) {
    throw Object.assign(new Error("Super Owner access is required."), { status: 403 });
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Withdrawal service is not configured."), { status: 503 });
  }
  const accessToken = await getAccessToken(env);
  const docs = await queryCollection(
    env, accessToken, "withdrawal_requests", [{ field: "status", value: "pending" }], 100,
  );
  if (docs.length >= 100) {
    throw Object.assign(new Error("Pending withdrawal queue exceeds the review limit."), { status: 409 });
  }
  const results = [];
  for (const document of docs) {
    const data = decodeDocument(document);
    const requestId = document.name?.split("/").pop();
    if (!requestId || typeof data.userId !== "string" ||
        !Number.isSafeInteger(data.amountMinor) || data.amountMinor <= 0 ||
        data.currency !== "PKR" || !METHODS.has(data.paymentMethod) ||
        data.status !== "pending") {
      throw Object.assign(new Error("A pending withdrawal requires manual review."), { status: 409 });
    }
    results.push({
      requestId, userId: data.userId, amountMinor: data.amountMinor,
      paymentMethod: data.paymentMethod, status: data.status,
      requestedAt: data.requestedAt,
      payoutDetails: await decryptPayoutDetails(data, env),
    });
  }
  return results;
}

export async function decideWithdrawalRequest({
  uid, role, requestId, decision, reason, env,
  getAccessToken = getFirestoreAccessToken,
  beginTransaction = beginFirestoreTransaction,
  batchGet = batchGetFirestoreDocuments,
  commitTransaction = commitFirestoreTransaction,
  abortTransaction = abortFirestoreTransaction,
  now = () => new Date().toISOString(),
}) {
  const adminUid = requiredUid(uid, "uid");
  if (role !== "Super Owner" || adminUid !== env.SUPER_OWNER_UID) {
    throw Object.assign(new Error("Super Owner access is required."), { status: 403 });
  }
  const id = requiredUid(requestId, "requestId");
  if (!["approved", "rejected"].includes(decision) ||
      (decision === "rejected" && (typeof reason !== "string" || !reason.trim() || reason.trim().length > 300))) {
    throw new TypeError("Withdrawal decision or reason is invalid.");
  }
  const projectId = env.FIREBASE_PROJECT_ID;
  const requestName = documentName(projectId, "withdrawal_requests", id);
  const auditName = documentName(projectId, "withdrawal_audit", `${id}_${decision}`);
  const accessToken = await getAccessToken(env);
  const transaction = await beginTransaction(env, accessToken);
  const transactionToken = transaction?.transaction;
  if (!transactionToken) throw new Error("Firestore did not start a withdrawal review transaction.");
  try {
    const docs = readBatchDocuments(await batchGet(env, accessToken, [requestName], transactionToken));
    const request = decodeDocument(docs.get(requestName));
    if (!request) throw Object.assign(new Error("Withdrawal request not found."), { status: 404 });
    if (request.status !== "pending") {
      await abortTransaction(env, accessToken, transactionToken).catch(() => {});
      return { requestId: id, status: request.status, alreadyProcessed: true };
    }
    if (!Number.isSafeInteger(request.amountMinor) || request.amountMinor <= 0) {
      throw Object.assign(new Error("Withdrawal amount requires manual review."), { status: 409 });
    }
    const timestamp = now();
    const writes = [
      updateWrite(requestName, {
        status: decision, adminNote: decision === "rejected" ? reason.trim() : "",
        processedAt: timestamp, processedBy: adminUid,
      }),
      createWrite(auditName, {
        requestId: id, userId: request.userId, event: decision,
        actorUid: adminUid, reason: decision === "rejected" ? reason.trim() : "",
        amountMinor: request.amountMinor, currency: "PKR", eventAt: timestamp,
      }),
    ];
    if (decision === "rejected") {
      const accountName = documentName(projectId, "revenue_accounts", request.userId);
      const accountDoc = await batchGet(env, accessToken, [accountName], transactionToken);
      const account = decodeDocument(readBatchDocuments(accountDoc).get(accountName));
      const reserved = account?.reservedWithdrawalMinor;
      if (!account || !Number.isSafeInteger(reserved) || reserved < request.amountMinor) {
        throw Object.assign(new Error("Withdrawal reservation ledger requires manual review."), { status: 409 });
      }
      writes.push(updateWrite(accountName, {
        reservedWithdrawalMinor: reserved - request.amountMinor,
        updatedAt: timestamp,
      }));
    }
    await commitTransaction(env, accessToken, transactionToken, writes);
    return { requestId: id, status: decision, alreadyProcessed: false };
  } catch (error) {
    await abortTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}
