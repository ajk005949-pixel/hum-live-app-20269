import test from "node:test";
import assert from "node:assert/strict";
import { getWalletEarnings } from "../src/wallet-earnings-service.js";

const env = {
  FIREBASE_PROJECT_ID: "hum-live-wallet-test",
  FIREBASE_SERVICE_ACCOUNT_JSON: "configured-for-test",
};
function doc(fields) {
  const encode = (value) => {
    if (typeof value === "string") return { stringValue: value };
    if (typeof value === "number" && Number.isSafeInteger(value)) return { integerValue: String(value) };
    if (typeof value === "number") return { doubleValue: value };
    if (typeof value === "boolean") return { booleanValue: value };
    return { nullValue: null };
  };
  return { fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encode(value)])) };
}

test("earnings balance reserves pending, approved, and processing withdrawals", async () => {
  const result = await getWalletEarnings({
    uid: "host-user",
    env,
    getAccessToken: async () => "token",
    getDocument: async () => doc({ balanceMinor: 100000, penaltyOutstandingMinor: 2500 }),
    queryCollection: async (_env, _token, _collection, filters) => {
      const status = filters.find((filter) => filter.field === "status").value;
      const amounts = { pending: 1200, approved: 2300, processing: 500 };
      return [doc({ userId: "host-user", status, amountMinor: amounts[status], currency: "PKR" })];
    },
  });
  assert.deepEqual(result, {
    availableEarningsMinor: 96000,
    totalEarningsBalanceMinor: 100000,
    reservedWithdrawalMinor: 4000,
    penaltyOutstandingMinor: 2500,
    currency: "PKR",
  });
});

test("legacy decimal-PKR withdrawal amount is converted to minor units", async () => {
  const result = await getWalletEarnings({
    uid: "host-user",
    env,
    getAccessToken: async () => "token",
    getDocument: async () => doc({ balanceMinor: 50000 }),
    queryCollection: async (_env, _token, _collection, filters) =>
      filters[1].value === "pending"
        ? [doc({ userId: "host-user", status: "pending", amount: 125.5 })]
        : [],
  });
  assert.equal(result.reservedWithdrawalMinor, 12550);
  assert.equal(result.availableEarningsMinor, 37450);
});

test("missing revenue account returns zero earnings", async () => {
  const result = await getWalletEarnings({
    uid: "new-user",
    env,
    getAccessToken: async () => "token",
    getDocument: async () => { throw Object.assign(new Error("missing"), { status: 404 }); },
    queryCollection: async () => [],
  });
  assert.equal(result.availableEarningsMinor, 0);
  assert.equal(result.totalEarningsBalanceMinor, 0);
});

test("withdrawal reservations exceeding balance are rejected", async () => {
  await assert.rejects(getWalletEarnings({
    uid: "host-user",
    env,
    getAccessToken: async () => "token",
    getDocument: async () => doc({ balanceMinor: 1000 }),
    queryCollection: async (_env, _token, _collection, filters) =>
      filters[1].value === "pending"
        ? [doc({ userId: "host-user", status: "pending", amountMinor: 1200 })]
        : [],
  }), (error) => error.status === 409);
});

test("invalid withdrawal records fail closed", async () => {
  await assert.rejects(getWalletEarnings({
    uid: "host-user",
    env,
    getAccessToken: async () => "token",
    getDocument: async () => doc({ balanceMinor: 10000 }),
    queryCollection: async (_env, _token, _collection, filters) =>
      filters[1].value === "pending"
        ? [doc({ userId: "another-user", status: "pending", amountMinor: 100 })]
        : [],
  }), (error) => error.status === 409);
});
