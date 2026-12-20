import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import {
  createWithdrawalRequest,
  decideWithdrawalRequest,
  listPendingWithdrawals,
} from "../src/withdrawal-service.js";

const cryptoApi = globalThis.crypto || webcrypto;
const env = {
  FIREBASE_PROJECT_ID: "hum-live-test",
  FIREBASE_SERVICE_ACCOUNT_JSON: "configured",
  SUPER_OWNER_UID: "super-owner",
  WITHDRAWAL_ENCRYPTION_KEY: btoa(String.fromCharCode(...new Uint8Array(32).fill(7))),
};
function encode(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "number") return { integerValue: String(value) };
  if (typeof value === "boolean") return { booleanValue: value };
  return { nullValue: null };
}
function doc(name, fields) {
  return { name, fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encode(value)])) };
}
function harness({ account, request } = {}) {
  const writes = [];
  const docs = new Map();
  const root = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;
  if (account) docs.set(`${root}/revenue_accounts/user-1`, doc(`${root}/revenue_accounts/user-1`, account));
  return {
    writes,
    queryCollection: async (_env, _token, collection, filters) => {
      if (collection !== "withdrawal_requests") return [];
      const status = filters.find((filter) => filter.field === "status")?.value;
      if (status) return request && request.status === status
        ? [doc(`${root}/withdrawal_requests/request-old`, request)] : [];
      return request ? [doc(`${root}/withdrawal_requests/request-old`, request)] : [];
    },
    beginTransaction: async () => ({ transaction: "tx" }),
    batchGet: async (_env, _token, names) => names.map((name) => {
      const value = docs.get(name);
      return value ? { found: value } : { missing: name };
    }),
    commitTransaction: async (_env, _token, _tx, changes) => { writes.push(...changes); },
    abortTransaction: async () => {},
  };
}
const payout = { accountHolderName: "Test Person", mobileNumber: "03001234567" };
async function encryptedPayout(details) {
  const raw = Uint8Array.from(atob(env.WITHDRAWAL_ENCRYPTION_KEY), (char) => char.charCodeAt(0));
  const key = await cryptoApi.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt"]);
  const iv = cryptoApi.getRandomValues(new Uint8Array(12));
  const ciphertext = await cryptoApi.subtle.encrypt(
    { name: "AES-GCM", iv }, key, new TextEncoder().encode(JSON.stringify(details)),
  );
  const encode = (bytes) => btoa(String.fromCharCode(...bytes));
  return {
    payoutDetailsCiphertext: encode(new Uint8Array(ciphertext)),
    payoutDetailsIv: encode(iv),
    payoutDetailsKeyVersion: "v1",
  };
}

test("withdrawal request encrypts payout details and atomically reserves earnings", async () => {
  const h = harness({ account: { balanceMinor: 50000, reservedWithdrawalMinor: 0 } });
  const result = await createWithdrawalRequest({
    uid: "user-1", amountMinor: 15000, paymentMethod: "JazzCash",
    payoutDetails: payout, idempotencyKey: "withdrawal-request-0001",
    env, getAccessToken: async () => "token", queryCollection: h.queryCollection,
    beginTransaction: h.beginTransaction, batchGet: h.batchGet,
    commitTransaction: h.commitTransaction, abortTransaction: h.abortTransaction,
  });
  assert.equal(result.status, "pending");
  assert.equal(h.writes.length, 3);
  const requestWrite = h.writes.find((write) => write.update?.name.includes("/withdrawal_requests/"));
  assert.ok(requestWrite.update.fields.payoutDetailsCiphertext.stringValue.length > 20);
  assert.equal(requestWrite.update.fields.mobileNumber, undefined);
  assert.equal(requestWrite.update.fields.amountMinor.integerValue, "15000");
  const accountWrite = h.writes.find((write) => write.update?.name.endsWith("/revenue_accounts/user-1"));
  assert.equal(accountWrite.update.fields.reservedWithdrawalMinor.integerValue, "15000");
});

test("withdrawal requests cannot exceed available balance", async () => {
  const h = harness({ account: { balanceMinor: 20000, reservedWithdrawalMinor: 15000 } });
  await assert.rejects(createWithdrawalRequest({
    uid: "user-1", amountMinor: 10000, paymentMethod: "JazzCash",
    payoutDetails: payout, idempotencyKey: "withdrawal-request-0002",
    env, getAccessToken: async () => "token", queryCollection: h.queryCollection,
    beginTransaction: h.beginTransaction, batchGet: h.batchGet,
    commitTransaction: h.commitTransaction, abortTransaction: h.abortTransaction,
  }), (error) => error.status === 409);
  assert.equal(h.writes.length, 0);
});

test("withdrawal decision is Super Owner only", async () => {
  await assert.rejects(listPendingWithdrawals({
    uid: "user-1", role: "User", env, getAccessToken: async () => "token",
    queryCollection: async () => [],
  }), (error) => error.status === 403);
});

test("rejection releases reserved earnings and creates an audit event", async () => {
  const h = harness({ account: { balanceMinor: 50000, reservedWithdrawalMinor: 15000 } });
  const root = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;
  const requestName = `${root}/withdrawal_requests/request-123`;
  h.batchGet = async (_env, _token, names) => names.map((name) => {
    if (name === requestName) return { found: doc(requestName, {
      userId: "user-1", amountMinor: 15000, currency: "PKR", status: "pending",
    }) };
    const value = h._accountDoc;
    return value ? { found: value } : { missing: name };
  });
  h._accountDoc = doc(`${root}/revenue_accounts/user-1`, {
    balanceMinor: 50000, reservedWithdrawalMinor: 15000,
  });
  const result = await decideWithdrawalRequest({
    uid: "super-owner", role: "Super Owner", requestId: "request-123",
    decision: "rejected", reason: "Invalid payout details", env,
    getAccessToken: async () => "token", beginTransaction: h.beginTransaction,
    batchGet: h.batchGet, commitTransaction: h.commitTransaction,
    abortTransaction: h.abortTransaction,
  });
  assert.equal(result.status, "rejected");
  assert.equal(h.writes.length, 3);
  const accountWrite = h.writes.find((write) => write.update?.name.endsWith("/revenue_accounts/user-1"));
  assert.equal(accountWrite.update.fields.reservedWithdrawalMinor.integerValue, "0");
});

test("Super Owner pending list decrypts payout details without returning ciphertext", async () => {
  const encrypted = await encryptedPayout(payout);
  const result = await listPendingWithdrawals({
    uid: "super-owner", role: "Super Owner", env,
    getAccessToken: async () => "token",
    queryCollection: async () => [doc("withdrawal_requests/request-1", {
      userId: "user-1", amountMinor: 12000, currency: "PKR",
      paymentMethod: "JazzCash", status: "pending",
      requestedAt: "2026-12-20T10:00:00.000Z",
      ...encrypted,
    })],
  });
  assert.equal(result.length, 1);
  assert.equal(result[0].amountMinor, 12000);
  assert.equal(result[0].payoutDetails.mobileNumber, "03001234567");
  assert.equal("payoutDetailsCiphertext" in result[0], false);
});

test("a Super Owner role claim without the configured UID cannot view or decide withdrawals", async () => {
  let accessTokenCalls = 0;
  const getAccessToken = async () => { accessTokenCalls += 1; return "token"; };

  await assert.rejects(listPendingWithdrawals({
    uid: "different-admin", role: "Super Owner", env,
    getAccessToken, queryCollection: async () => [],
  }), (error) => error.status === 403);

  await assert.rejects(decideWithdrawalRequest({
    uid: "different-admin", role: "Super Owner", requestId: "request-123",
    decision: "approved", env, getAccessToken,
  }), (error) => error.status === 403);

  assert.equal(accessTokenCalls, 0);
});
