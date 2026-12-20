import { getFirestoreAccessToken, queryFirestoreCollection } from "./firestore-admin.js";

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) {
    const number = Number(value.integerValue);
    return Number.isSafeInteger(number) ? number : NaN;
  }
  if ("doubleValue" in value) return value.doubleValue;
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) {
    return Object.fromEntries(Object.entries(value.mapValue.fields || {})
      .map(([key, item]) => [key, decodeValue(item)]));
  }
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(decodeValue);
  return null;
}

function decodeDocument(document) {
  return Object.fromEntries(Object.entries(document.fields || {})
    .map(([key, value]) => [key, decodeValue(value)]));
}

function requiredUid(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError("A valid authenticated user ID is required.");
  }
  return value;
}

function safeTransaction(document, uid) {
  const fields = decodeDocument(document);
  const id = document.name?.split("/").pop();
  if (!id || (fields.senderUid !== uid && fields.receiverUid !== uid) ||
      typeof fields.type !== "string" || typeof fields.status !== "string" ||
      typeof fields.createdAt !== "string" ||
      !Number.isSafeInteger(fields.coinAmount) || fields.coinAmount < 0 ||
      !Number.isSafeInteger(fields.grossAmountMinor) || fields.grossAmountMinor < 0 ||
      fields.currency !== "PKR") {
    throw new Error("Wallet transaction record is invalid and needs review.");
  }
  return {
    transactionId: id,
    type: fields.type,
    status: fields.status,
    direction: fields.senderUid === uid ? "debit" : "credit",
    coinAmount: fields.coinAmount,
    amountMinor: fields.grossAmountMinor,
    currency: fields.currency,
    createdAt: fields.createdAt,
  };
}

/** Read-only, participant-scoped wallet history. No client writes are performed. */
export async function listWalletTransactions({
  uid,
  env,
  limit = 50,
  getAccessToken = getFirestoreAccessToken,
  queryCollection = queryFirestoreCollection,
}) {
  const userId = requiredUid(uid);
  if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
    throw new TypeError("Wallet history limit must be between 1 and 50.");
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Wallet history service is not configured."), { status: 503 });
  }
  const accessToken = await getAccessToken(env);
  const [sent, received] = await Promise.all([
    queryCollection(env, accessToken, "wallet_transactions",
      [{ field: "senderUid", value: userId }], limit),
    queryCollection(env, accessToken, "wallet_transactions",
      [{ field: "receiverUid", value: userId }], limit),
  ]);
  const unique = new Map();
  for (const document of [...sent, ...received]) {
    const transaction = safeTransaction(document, userId);
    unique.set(transaction.transactionId, transaction);
  }
  const transactions = [...unique.values()]
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
    .slice(0, limit);
  return {
    transactions,
    hasMore: sent.length === limit || received.length === limit ||
      unique.size > limit,
  };
}
