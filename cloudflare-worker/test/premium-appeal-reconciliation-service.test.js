import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { reconcilePremiumAppeal } from "../src/premium-appeal-reconciliation-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const projectId = "hum-live-reconcile-test";
const env = {
  FIREBASE_PROJECT_ID: projectId,
  SUPER_OWNER_UID: "super-owner",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: projectId,
    client_email: "worker-test@hum-live-reconcile-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};
const appealId = "pa_test";
const incidentId = "incident_test";
const roomId = "room_test";
const hostUid = "host_test";
const name = (collection, id) =>
  `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
function value(v) {
  if (typeof v === "string") return { stringValue: v };
  if (typeof v === "boolean") return { booleanValue: v };
  if (Number.isSafeInteger(v)) return { integerValue: String(v) };
  if (v && typeof v === "object") return { mapValue: { fields: Object.fromEntries(
    Object.entries(v).map(([key, item]) => [key, value(item)]),
  ) } };
  return { nullValue: null };
}
function doc(collection, id, fields) {
  return { name: name(collection, id), fields: Object.fromEntries(
    Object.entries(fields).map(([k,v]) => [k,value(v)]),
  ) };
}
function installFetch(t, { incidentStatus = "verified", existingAdjustment = false, outstanding = 0, recovered = 0, attributed = false, fundBalance = 5000 } = {}) {
  const original = globalThis.fetch;
  const writes = [];
  globalThis.fetch = async (url, options = {}) => {
    const target = String(url);
    if (target === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-token", expires_in: 3600 });
    }
    if (target.endsWith(":beginTransaction")) return Response.json({ transaction: "test-tx" });
    if (target.endsWith("/documents:batchGet")) {
      const requested = JSON.parse(options.body).documents;
      return Response.json(requested.map((key) => {
        if (key === name("premium_session_appeals", appealId)) return { found: doc("premium_session_appeals", appealId, {
          appealId, roomId, hostUid, status: "approved_financial_review",
        }) };
        if (key === name("platform_incidents", incidentId)) return { found: doc("platform_incidents", incidentId, {
          incidentId, roomId, hostUid, status: incidentStatus, source: "platform_monitor",
        }) };
        if (key === name("premium_financial_adjustments", appealId)) {
          return existingAdjustment
            ? { found: doc("premium_financial_adjustments", appealId, { appealId }) }
            : { missing: key };
        }
        if (key === name("premium_session_settlements", roomId)) return { found: doc("premium_session_settlements", roomId, {
          roomId, hostUid, premiumReviewStatus: "financial_adjustment_required",
          balanceDeductedMinor: 2000, penaltyRecoveredMinor: recovered,
          penaltyAmountMinor: 2000 + recovered + outstanding,
          penaltyOutstandingMinor: outstanding,
        }) };
        if (key === name("revenue_accounts", hostUid)) return { found: doc("revenue_accounts", hostUid, {
          balanceMinor: 500, penaltyOutstandingMinor: outstanding,
          ...(attributed ? { penaltyObligations: { [roomId]: outstanding } } : {}),
        }) };
        if (key === name("revenue_accounts", "HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND")) {
          return { found: doc("revenue_accounts", "HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND", {
            balanceMinor: fundBalance, currency: "PKR",
          }) };
        }
        return { missing: key };
      }));
    }
    if (target.endsWith(":commit")) {
      writes.push(...JSON.parse(options.body).writes);
      return Response.json({ writeResults: [] });
    }
    if (target.endsWith(":rollback")) return Response.json({});
    throw new Error(`Unexpected request: ${target}`);
  };
  t.after(() => { globalThis.fetch = original; });
  return { writes };
}

test("verified platform incident refunds deducted penalty when no unpaid amount remains", async (t) => {
  const { writes } = installFetch(t);
  const result = await reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Verified platform incident matches the affected session.",
    env, now: () => new Date("2026-12-20T12:00:00.000Z"),
  });
  assert.equal(result.refundMinor, 2000);
  assert.equal(result.releasedOutstandingMinor, 0);
  assert.equal(result.status, "completed");
  const accountWrite = writes.find(x => x.update?.name.endsWith("/revenue_accounts/host_test"));
  assert.equal(accountWrite.update.fields.balanceMinor.integerValue, "2500");
  assert.equal(accountWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
  assert.equal(writes.length, 6);
  const fundWrite = writes.find(x => x.update?.name.endsWith("/revenue_accounts/HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND"));
  assert.equal(fundWrite.update.fields.balanceMinor.integerValue, "3000");
  const fundLedger = writes.find(x => x.update?.name.endsWith("/revenue_ledger/premium_penalty_refund_pa_test"));
  assert.equal(fundLedger.update.fields.amountMinor.integerValue, "2000");
});


test("unattributed legacy aggregate debt cannot be released by a session appeal", async (t) => {
  const { writes } = installFetch(t, { outstanding: 1000 });
  await assert.rejects(reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Verified incident but legacy debt cannot be attributed safely.",
    env,
  }), error => error.status === 409);
  assert.equal(writes.length, 0);
});

test("verified appeal releases only its matching room-level unpaid obligation", async (t) => {
  const { writes } = installFetch(t, { outstanding: 1000, attributed: true });
  const result = await reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Verified platform incident covers this room obligation.",
    env,
  });
  assert.equal(result.releasedOutstandingMinor, 1000);
  const accountWrite = writes.find(x => x.update?.name.endsWith("/revenue_accounts/host_test"));
  assert.equal(accountWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
  assert.equal(accountWrite.update.fields.penaltyObligations.mapValue.fields[roomId], undefined);
  const settlementWrite = writes.find(x => x.update?.name.endsWith("/premium_session_settlements/room_test"));
  assert.equal(settlementWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
});

test("host report without verified platform incident cannot trigger a refund", async (t) => {
  const { writes } = installFetch(t, { incidentStatus: "reported" });
  await assert.rejects(reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Review attempted without platform verification.",
    env,
  }), error => error.status === 409);
  assert.equal(writes.length, 0);
});

test("only Super Owner can reconcile and duplicate adjustments are blocked", async (t) => {
  installFetch(t);
  await assert.rejects(reconcilePremiumAppeal({
    adminUid: "agency-owner", appealId, incidentId,
    note: "This reviewer is not the Super Owner.",
    env,
  }), error => error.status === 403);
  const duplicate = installFetch(t, { existingAdjustment: true });
  await assert.rejects(reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Duplicate processing must be rejected safely.",
    env,
  }), error => error.status === 409);
  assert.equal(duplicate.writes.length, 0);
});

test("financial reconciliation refuses a refund larger than the Reward & Penalty Fund balance", async (t) => {
  const { writes } = installFetch(t, { fundBalance: 1000 });
  await assert.rejects(reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Verified incident but fund balance is insufficient.",
    env,
  }), error => error.status === 409);
  assert.equal(writes.length, 0);
});

test("verified appeal refunds penalties already recovered from later gifts as well as the original deduction", async (t) => {
  const { writes } = installFetch(t, { outstanding: 500, recovered: 500, attributed: true });
  const result = await reconcilePremiumAppeal({
    adminUid: "super-owner", appealId, incidentId,
    note: "Verified incident covers the remaining room penalty and prior recovery.",
    env,
  });
  assert.equal(result.refundMinor, 2500);
  assert.equal(result.releasedOutstandingMinor, 500);
  const fundWrite = writes.find(x => x.update?.name.endsWith("/revenue_accounts/HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND"));
  assert.equal(fundWrite.update.fields.balanceMinor.integerValue, "2500");
  const hostWrite = writes.find(x => x.update?.name.endsWith("/revenue_accounts/host_test"));
  assert.equal(hostWrite.update.fields.balanceMinor.integerValue, "3000");
});
