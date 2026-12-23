import test from "node:test";
import assert from "node:assert/strict";
import { createHash, generateKeyPairSync } from "node:crypto";
import { purchasePremiumRoomEntry } from "../src/premium-entry-transaction-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const env = {
  FIREBASE_PROJECT_ID: "hum-live-premium-test",
  SUPER_OWNER_UID: "super-owner",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: "hum-live-premium-test",
    client_email: "worker-test@hum-live-premium-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};
const prefix = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/`;
const docName = (collection, id) => `${prefix}${collection}/${id}`;
const sha256 = (value) => createHash("sha256").update(value).digest("hex");

function encode(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  if (typeof value === "object") return { mapValue: { fields: encodeFields(value) } };
  throw new TypeError("Unsupported test value.");
}
function encodeFields(fields) { return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, encode(v)])); }
function decode(value) {
  if ("stringValue" in value) return value.stringValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return value.doubleValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) return decodeFields(value.mapValue.fields || {});
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(decode);
  return null;
}
function decodeFields(fields) { return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, decode(v)])); }

function makeHarness({ coinPrice = 100, balance = coinPrice, hostUid = "streamer-user" } = {}) {
  const documents = new Map();
  documents.set(docName("live_rooms", "room-1"), {
    roomId: "room-1", hostUid, status: "live", premiumEntryEnabled: true, premiumEntryPrice: coinPrice,
  });
  documents.set(docName("wallet_accounts", "viewer-user"), { coinBalance: balance, totalCoinsSpent: 0 });
  let committedWrites = null;
  let commitCount = 0;
  let rollbackCount = 0;
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (url === "https://oauth2.googleapis.com/token") return Response.json({ access_token: "premium-test-token" });
    if (url.endsWith(":beginTransaction")) return Response.json({ transaction: "premium-test-transaction" });
    if (url.endsWith("/documents:batchGet")) {
      const request = JSON.parse(options.body);
      const rows = request.documents.map((name) => {
        const value = documents.get(name);
        return value ? { found: { name, fields: encodeFields(value) } } : { missing: name };
      });
      return new Response(JSON.stringify(rows), { headers: { "content-type": "application/json" } });
    }
    if (url.endsWith(":commit")) {
      committedWrites = JSON.parse(options.body).writes;
      commitCount += 1;
      for (const write of committedWrites) {
        const name = write.update.name;
        const fields = decodeFields(write.update.fields || {});
        documents.set(name, { ...(documents.get(name) || {}), ...fields });
      }
      return Response.json({ writeResults: committedWrites.map(() => ({})) });
    }
    if (url.endsWith(":rollback")) { rollbackCount += 1; return Response.json({}); }
    throw new Error(`Unexpected Firestore test request: ${url}`);
  };
  return {
    documents,
    get committedWrites() { return committedWrites; },
    get commitCount() { return commitCount; },
    get rollbackCount() { return rollbackCount; },
    restore() { globalThis.fetch = originalFetch; },
  };
}

test("Premium entry accepts the full approved custom price range and debits once", async () => {
  const harness = makeHarness({ coinPrice: 1_000_000, balance: 1_000_000 });
  try {
    const result = await purchasePremiumRoomEntry({ uid: "viewer-user", roomId: "room-1", idempotencyKey: "premium-entry-request-0001", env });
    assert.equal(result.status, "completed");
    assert.equal(result.coinPrice, 1_000_000);
    assert.equal(result.grossAmountMinor, 20_000_000);
    assert.equal(result.remainingCoinBalance, 0);
    const wallet = harness.committedWrites.find((write) => write.update?.name.endsWith("/wallet_accounts/viewer-user"));
    assert.equal(wallet.update.fields.coinBalance.integerValue, "0");
    assert.equal(wallet.update.fields.totalCoinsSpent.integerValue, "1000000");
    const roomWrite = harness.committedWrites.find((write) =>
      write.update?.name.endsWith("/live_rooms/room-1"));
    assert.equal(roomWrite.update.fields.sessionHostEarningsMinor.integerValue, "10000000");
    const ledger = harness.committedWrites.filter((write) => write.update?.name.includes("/revenue_ledger/"));
    const total = ledger.reduce((sum, write) => sum + Number(write.update.fields.amountMinor.integerValue), 0);
    assert.equal(total, 20_000_000);
    assert.equal(harness.commitCount, 1);
  } finally { harness.restore(); }
});

test("Premium entry accepts the minimum custom price of one Coin", async () => {
  const harness = makeHarness({ coinPrice: 1, balance: 1 });
  try {
    const result = await purchasePremiumRoomEntry({ uid: "viewer-user", roomId: "room-1", idempotencyKey: "premium-entry-request-0002", env });
    assert.equal(result.coinPrice, 1);
    assert.equal(result.grossAmountMinor, 20);
    assert.equal(result.remainingCoinBalance, 0);
  } finally { harness.restore(); }
});

test("Premium entry accepts manually entered prices such as 20, 30, 40, 50, and 75 Coins", async () => {
  for (const price of [20, 30, 40, 50, 75, 125]) {
    const harness = makeHarness({ coinPrice: price, balance: price });
    try {
      const result = await purchasePremiumRoomEntry({
        uid: "viewer-user", roomId: "room-1",
        idempotencyKey: "premium-entry-price-" + String(price).padStart(4, "0"), env,
      });
      assert.equal(result.status, "completed");
      assert.equal(result.coinPrice, price);
      assert.equal(result.remainingCoinBalance, 0);
      assert.equal(harness.commitCount, 1);
    } finally { harness.restore(); }
  }
});
test("Premium entry rejects a price above one million Coins without financial writes", async () => {
  const harness = makeHarness({ coinPrice: 1_000_001, balance: 2_000_000 });
  try {
    await assert.rejects(
      purchasePremiumRoomEntry({ uid: "viewer-user", roomId: "room-1", idempotencyKey: "premium-entry-request-0003", env }),
      (error) => error.status === 409,
    );
    assert.equal(harness.committedWrites, null);
    assert.equal(harness.commitCount, 0);
    assert.equal(harness.rollbackCount, 1);
  } finally { harness.restore(); }
});

test("Premium entry rejects insufficient balance without committing", async () => {
  const harness = makeHarness({ coinPrice: 500, balance: 499 });
  try {
    await assert.rejects(
      purchasePremiumRoomEntry({ uid: "viewer-user", roomId: "room-1", idempotencyKey: "premium-entry-request-0004", env }),
      (error) => error.status === 409,
    );
    assert.equal(harness.committedWrites, null);
    assert.equal(harness.commitCount, 0);
  } finally { harness.restore(); }
});

test("Premium entry retry with the same idempotency key never debits twice", async () => {
  const harness = makeHarness({ coinPrice: 200, balance: 500 });
  try {
    const request = { uid: "viewer-user", roomId: "room-1", idempotencyKey: "premium-entry-request-0005", env };
    const first = await purchasePremiumRoomEntry(request);
    const second = await purchasePremiumRoomEntry(request);
    assert.equal(first.remainingCoinBalance, 300);
    assert.equal(second.alreadyProcessed, true);
    assert.equal(second.transactionId, first.transactionId);
    assert.equal(harness.commitCount, 1);
    assert.equal(harness.documents.get(docName("wallet_accounts", "viewer-user")).coinBalance, 300);
  } finally { harness.restore(); }
});
