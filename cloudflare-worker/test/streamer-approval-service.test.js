import test from "node:test";
import assert from "node:assert/strict";
import { setStreamerCapability } from "../src/streamer-approval-service.js";

const env = { FIREBASE_PROJECT_ID: "hum-live-streamer-test", FIREBASE_SERVICE_ACCOUNT_JSON: "{configured}", SUPER_OWNER_UID: "owner-1" };
const root = "projects/hum-live-streamer-test/databases/(default)/documents/";
const userName = root + "users/streamer-1";
const auditName = root + "streamer_capability_audit/audit-1";

function harness() {
  let committed = []; let aborted = 0;
  const userDoc = { name: userName, updateTime: "2026-12-20T00:00:00.000000Z",
    fields: { role: { stringValue: "User" }, isStreamer: { booleanValue: false } } };
  return {
    get committed() { return committed; }, get aborted() { return aborted; },
    run(overrides = {}) { return setStreamerCapability({
      actorUid: "owner-1", role: "Super Owner", targetUid: "streamer-1", approved: true, env,
      getAccessToken: async () => "token",
      beginTransaction: async () => ({ transaction: "tx-1" }),
      batchGet: async () => [{ found: userDoc }, { missing: auditName }],
      commitTransaction: async (_e, _t, _tx, writes) => { committed = writes; },
      abortTransaction: async () => { aborted += 1; },
      createAuditId: () => "audit-1", now: () => "2026-12-20T00:00:00.000Z",
      ...overrides,
    }); },
  };
}

test("only configured Super Owner can grant streamer capability", async () => {
  const h = harness();
  await assert.rejects(h.run({ actorUid: "other", role: "Super Owner" }), { status: 403 });
  await assert.rejects(h.run({ actorUid: "owner-1", role: "Agency Owner" }), { status: 403 });
  assert.equal(h.committed.length, 0);
});

test("approval changes only isStreamer on a User account and writes an audit event", async () => {
  const h = harness();
  assert.deepEqual(await h.run(), { targetUid: "streamer-1", isStreamer: true, alreadyApplied: false });
  assert.equal(h.committed.length, 2);
  assert.deepEqual(h.committed[0].updateMask.fieldPaths, ["isStreamer"]);
  assert.deepEqual(h.committed[0].update.fields, { isStreamer: { booleanValue: true } });
  assert.equal(h.committed[1].update.fields.action.stringValue, "streamer_approved");
  assert.equal(h.committed[1].update.fields.actorUid.stringValue, "owner-1");
  assert.equal(h.committed[1].update.fields.targetUid.stringValue, "streamer-1");
});

test("privileged role profiles cannot receive streamer capability", async () => {
  const h = harness();
  await assert.rejects(h.run({ batchGet: async () => [{ found: { name: userName, updateTime: "t", fields: { role: { stringValue: "Agency Owner" } } } }, { missing: auditName }] }), { status: 409 });
  assert.equal(h.committed.length, 0);
});

test("already approved capability is idempotent", async () => {
  const h = harness();
  const result = await h.run({ batchGet: async () => [{ found: { name: userName, updateTime: "t", fields: { role: { stringValue: "User" }, isStreamer: { booleanValue: true } } } }, { missing: auditName }] });
  assert.equal(result.alreadyApplied, true); assert.equal(h.committed.length, 0); assert.equal(h.aborted, 1);
});

test("invalid target and non-boolean approval are rejected", async () => {
  const h = harness();
  await assert.rejects(h.run({ targetUid: "../owner" }), /valid target User/);
  await assert.rejects(h.run({ approved: "yes" }), /must be true or false/);
});