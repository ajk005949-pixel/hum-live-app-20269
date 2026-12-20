import {
  getFirestoreAccessToken,
  getFirestoreDocument,
  queryFirestoreCollection,
} from "./firestore-admin.js";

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

function requiredUid(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError("A valid authenticated user ID is required.");
  }
  return value;
}

function withdrawalAmountMinor(fields) {
  if (Number.isSafeInteger(fields.amountMinor) && fields.amountMinor >= 0) {
    return fields.amountMinor;
  }
  if (typeof fields.amount === "number" && Number.isFinite(fields.amount) && fields.amount >= 0) {
    const minor = Math.round(fields.amount * 100);
    if (Number.isSafeInteger(minor) && Math.abs(fields.amount * 100 - minor) < 0.00001) {
      return minor;
    }
  }
  throw Object.assign(new Error("A withdrawal request has an invalid amount and needs review."), { status: 409 });
}

/**
 * Returns a server-derived earnings balance after reserving all pending,
 * approved, and processing withdrawal requests. No client-supplied amount or
 * account data is trusted.
 */
export async function getWalletEarnings({
  uid,
  env,
  getAccessToken = getFirestoreAccessToken,
  getDocument = getFirestoreDocument,
  queryCollection = queryFirestoreCollection,
}) {
  const userId = requiredUid(uid);
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Wallet earnings service is not configured."), { status: 503 });
  }
  const accessToken = await getAccessToken(env);
  let account = null;
  try {
    account = decodeDocument(await getDocument(
      env, accessToken, `revenue_accounts/${userId}`,
    ));
  } catch (error) {
    if (error.status !== 404) throw error;
  }

  const balanceMinor = account?.balanceMinor ?? 0;
  const penaltyOutstandingMinor = account?.penaltyOutstandingMinor ?? 0;
  if (![balanceMinor, penaltyOutstandingMinor].every((value) =>
    Number.isSafeInteger(value) && value >= 0)) {
    throw Object.assign(new Error("Revenue account contains invalid earnings data."), { status: 409 });
  }

  let reservedWithdrawalMinor = 0;
  const requests = await queryCollection(
    env,
    accessToken,
    "withdrawal_requests",
    [{ field: "userId", value: userId }],
    200,
  );
  if (requests.length >= 200) {
    throw Object.assign(new Error("Withdrawal reservations exceed the safe review limit."), { status: 409 });
  }
  for (const document of requests) {
    const fields = decodeDocument(document);
    if (fields.userId !== userId) {
      throw Object.assign(new Error("Withdrawal request ownership needs review."), { status: 409 });
    }
    if (!["pending", "approved", "processing"].includes(fields.status)) continue;
    if (fields.currency !== undefined && fields.currency !== "PKR") {
      throw Object.assign(new Error("Withdrawal request currency needs review."), { status: 409 });
    }
    reservedWithdrawalMinor += withdrawalAmountMinor(fields);
    if (!Number.isSafeInteger(reservedWithdrawalMinor)) {
      throw Object.assign(new Error("Reserved withdrawal amount exceeds safe limits."), { status: 409 });
    }
  }

  const availableEarningsMinor = balanceMinor - reservedWithdrawalMinor;
  if (availableEarningsMinor < 0) {
    throw Object.assign(new Error("Reserved withdrawals exceed the recorded earnings balance."), { status: 409 });
  }
  return {
    availableEarningsMinor,
    totalEarningsBalanceMinor: balanceMinor,
    reservedWithdrawalMinor,
    penaltyOutstandingMinor,
    currency: "PKR",
  };
}
