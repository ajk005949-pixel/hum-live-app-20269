import test from "node:test";
import assert from "node:assert/strict";
import { listWalletTransactions } from "../src/wallet-history-service.js";

function document(id, fields) {
  const encoded = Object.fromEntries(Object.entries(fields).map(([key, value]) => {
    if (typeof value === "string") return [key, { stringValue: value }];
    if (typeof value === "number") return [key, { integerValue: String(value) }];
    return [key, { booleanValue: value }];
  }));
  return {
    name: `projects/test/databases/(default)/documents/wallet_transactions/${id}`,
    fields: encoded,
  };
}

const env = {
  FIREBASE_PROJECT_ID: "test-project",
  FIREBASE_SERVICE_ACCOUNT_JSON: "{}",
};

test("wallet history returns only transactions involving the authenticated account", async () => {
  const calls = [];
  const rows = {
    sender: [
      document("sent-1", {
        senderUid: "user-a", receiverUid: "streamer", type: "gift",
        status: "completed", coinAmount: 20, grossAmountMinor: 400,
        currency: "PKR", createdAt: "2026-12-20T10:00:00.000Z",
      }),
      document("shared-1", {
        senderUid: "user-a", receiverUid: "user-a", type: "refund",
        status: "completed", coinAmount: 10, grossAmountMinor: 200,
        currency: "PKR", createdAt: "2026-12-20T09:00:00.000Z",
      }),
    ],
    receiver: [
      document("received-1", {
        senderUid: "viewer", receiverUid: "user-a", type: "gift",
        status: "completed", coinAmount: 50, grossAmountMinor: 1000,
        currency: "PKR", createdAt: "2026-12-20T11:00:00.000Z",
      }),
      document("shared-1", {
        senderUid: "user-a", receiverUid: "user-a", type: "refund",
        status: "completed", coinAmount: 10, grossAmountMinor: 200,
        currency: "PKR", createdAt: "2026-12-20T09:00:00.000Z",
      }),
    ],
  };
  const result = await listWalletTransactions({
    uid: "user-a",
    env,
    getAccessToken: async () => "trusted-token",
    queryCollection: async (_env, token, collection, filters, limit) => {
      calls.push({ token, collection, filters, limit });
      return filters[0].field === "senderUid" ? rows.sender : rows.receiver;
    },
  });

  assert.equal(calls.length, 2);
  assert.ok(calls.every((call) => call.token === "trusted-token"));
  assert.ok(calls.every((call) => call.collection === "wallet_transactions"));
  assert.deepEqual(result.transactions.map((item) => item.transactionId),
    ["received-1", "sent-1", "shared-1"]);
  assert.deepEqual(result.transactions.map((item) => item.direction),
    ["credit", "debit", "debit"]);
  assert.equal(result.hasMore, false);
});

test("wallet history enforces a bounded page size and configured service", async () => {
  await assert.rejects(
    listWalletTransactions({ uid: "user-a", env, limit: 51 }),
    /between 1 and 50/,
  );
  await assert.rejects(
    listWalletTransactions({ uid: "user-a", env: { FIREBASE_PROJECT_ID: "test" } }),
    (error) => error.status === 503,
  );
});

test("wallet history rejects malformed or unrelated transaction records", async () => {
  await assert.rejects(
    listWalletTransactions({
      uid: "user-a",
      env,
      getAccessToken: async () => "trusted-token",
      queryCollection: async (_env, _token, _collection, filters) =>
        filters[0].field === "senderUid"
          ? [document("bad-1", {
              senderUid: "someone-else", receiverUid: "someone-else",
              type: "gift", status: "completed", coinAmount: 20,
              grossAmountMinor: 400, currency: "PKR",
              createdAt: "2026-12-20T10:00:00.000Z",
            })]
          : [],
    }),
    /invalid/,
  );
});
