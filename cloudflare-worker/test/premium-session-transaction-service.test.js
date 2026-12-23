import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { endPremiumLiveRoom } from "../src/premium-session-transaction-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const projectId = "hum-live-settlement-test";
const hostUid = "host-123";
const roomId = "room-123";
const env = {
  FIREBASE_PROJECT_ID: projectId,
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: projectId,
    client_email: "worker-test@hum-live-settlement-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};

function encodeValue(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (value && typeof value === "object") {
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, encodeValue(item)]),
    ) } };
  }
  return { timestampValue: value };
}

function firestoreDocument(collection, id, fields) {
  return {
    name: `projects/${projectId}/databases/(default)/documents/${collection}/${id}`,
    fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [
      key, key === "createdAt" ? { timestampValue: value } : encodeValue(value),
    ])),
  };
}

function installFetch(t, { earnings = 10000, balance = 2000, createdAt, priorSettlement = null } = {}) {
  const originalFetch = globalThis.fetch;
  const writes = [];
  const roomName = `projects/${projectId}/databases/(default)/documents/live_rooms/${roomId}`;
  const settlementName = `projects/${projectId}/databases/(default)/documents/premium_session_settlements/${roomId}`;
  const accountName = `projects/${projectId}/databases/(default)/documents/revenue_accounts/${hostUid}`;
  globalThis.fetch = async (url, options = {}) => {
    const target = String(url);
    if (target === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-access-token", expires_in: 3600 });
    }
    if (target.endsWith(":beginTransaction")) {
      return Response.json({ transaction: "test-transaction" });
    }
    if (target.endsWith("/documents:batchGet")) {
      const requested = JSON.parse(options.body).documents;
      return Response.json(requested.map((name) => {
        if (name === roomName) {
          return { found: firestoreDocument("live_rooms", roomId, {
            roomId, hostUid, status: "live", premiumEntryEnabled: true,
            createdAt, sessionHostEarningsMinor: earnings,
          }) };
        }
        if (name === settlementName) {
          return priorSettlement
            ? { found: firestoreDocument("premium_session_settlements", roomId, priorSettlement) }
            : { missing: name };
        }
        if (name === accountName) {
          return { found: firestoreDocument("revenue_accounts", hostUid, {
            balanceMinor: balance, penaltyOutstandingMinor: 0, penaltyObligations: {},
          }) };
        }
        return { missing: name };
      }));
    }
    if (target.endsWith(":commit")) {
      writes.push(...JSON.parse(options.body).writes);
      return Response.json({ writeResults: [] });
    }
    if (target.endsWith(":rollback")) return Response.json({});
    throw new Error(`Unexpected test fetch: ${target}`);
  };
  t.after(() => { globalThis.fetch = originalFetch; });
  return { writes };
}

test("intentional early Premium end deducts 30% and carries any uncovered amount forward", async (t) => {
  const now = Date.parse("2026-01-01T00:14:59.000Z");
  const { writes } = installFetch(t, {
    earnings: 10000,
    balance: 2000,
    createdAt: "2026-01-01T00:00:00.000Z",
  });
  const result = await endPremiumLiveRoom({
    uid: hostUid, roomId, env, now: () => now,
  });
  assert.equal(result.durationSeconds, 899);
  assert.equal(result.penaltyAmountMinor, 3000);
  assert.equal(result.balanceDeductedMinor, 2000);
  assert.equal(result.penaltyOutstandingMinor, 1000);
  assert.equal(result.hostNetEarningsMinor, 7000);
  assert.equal(result.alreadyProcessed, false);
  assert.ok(writes.some((write) =>
    write.update?.name.endsWith(`/live_rooms/${roomId}`) &&
    write.update.fields.status.stringValue === "ended",
  ));
  assert.ok(writes.some((write) =>
    write.update?.name.endsWith(`/revenue_accounts/${hostUid}`) &&
    write.update.fields.balanceMinor.integerValue === "0" &&
    write.update.fields.penaltyOutstandingMinor.integerValue === "1000" &&
    write.update.fields.penaltyObligations.mapValue.fields[roomId].integerValue === "1000",
  ));
  assert.ok(writes.some((write) =>
    write.update?.name.endsWith(`/premium_session_settlements/${roomId}`),
  ));
  const fundWrite = writes.find((write) =>
    write.update?.name.endsWith("/revenue_accounts/HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND"));
  assert.equal(fundWrite.update.fields.balanceMinor.integerValue, "2000");
  const fundLedger = writes.find((write) =>
    write.update?.name.endsWith(`/revenue_ledger/premium_penalty_${roomId}`));
  assert.equal(fundLedger.update.fields.amountMinor.integerValue, "2000");
});

test("Premium end at fifteen minutes has no penalty", async (t) => {
  const now = Date.parse("2026-01-01T00:15:00.000Z");
  const { writes } = installFetch(t, {
    earnings: 10000,
    balance: 10000,
    createdAt: "2026-01-01T00:00:00.000Z",
  });
  const result = await endPremiumLiveRoom({
    uid: hostUid, roomId, env, now: () => now,
  });
  assert.equal(result.durationSeconds, 900);
  assert.equal(result.penaltyAmountMinor, 0);
  assert.equal(result.hostNetEarningsMinor, 10000);
  assert.equal(writes.some((write) =>
    write.update?.name.endsWith(`/revenue_accounts/${hostUid}`),
  ), false);
});

test("a repeated end request returns the existing settlement without another write", async (t) => {
  const now = Date.parse("2026-01-01T00:15:00.000Z");
  const storedResult = {
    roomId, hostUid, premium: true, durationSeconds: 900,
    hostEarningsMinor: 10000, penaltyAmountMinor: 0,
    balanceDeductedMinor: 0, penaltyOutstandingMinor: 0,
    hostNetEarningsMinor: 10000, reason: "minimum_duration_met",
    reviewRequired: false, currency: "PKR", endedAt: "2026-01-01T00:15:00.000Z",
  };
  const { writes } = installFetch(t, {
    earnings: 10000,
    createdAt: "2026-01-01T00:00:00.000Z",
    priorSettlement: { hostUid, result: storedResult },
  });
  const result = await endPremiumLiveRoom({
    uid: hostUid, roomId, env, now: () => now,
  });
  assert.equal(result.alreadyProcessed, true);
  assert.equal(result.penaltyAmountMinor, 0);
  assert.equal(writes.length, 0);
});
