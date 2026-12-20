import test from "node:test";
import assert from "node:assert/strict";
import { ensureNumericUserId } from "../src/numeric-user-id-service.js";

const env = { FIREBASE_PROJECT_ID: "hum-live-id-test" };
const root = "projects/hum-live-id-test/databases/(default)/documents/";
const doc = (path) => root + path;

function harness() {
  const oldReverse = doc("user_ids/575");
  const batches = [];
  let writes = [];
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (url.endsWith(":beginTransaction")) {
      return Response.json({ transaction: "tx-id-test" });
    }
    if (url.endsWith("/documents:batchGet")) {
      const requested = JSON.parse(options.body).documents;
      batches.push(requested);
      const docs = new Map([
        [doc("users/alice"), { userId: { integerValue: "575" } }],
        [doc("user_id_counters/global"), { lastIssued: { integerValue: "100000123" } }],
        [oldReverse, { uid: { stringValue: "alice" }, userId: { integerValue: "575" } }],
      ]);
      return Response.json(requested.map((name) =>
        docs.has(name) ? { found: { name, fields: docs.get(name) } } : { missing: name }
      ));
    }
    if (url.endsWith(":commit")) {
      writes = JSON.parse(options.body).writes;
      return Response.json({ writeResults: writes.map(() => ({})) });
    }
    if (url.endsWith(":rollback")) return Response.json({});
    throw new Error("Unexpected Firestore request: " + url);
  };
  return {
    restore() { globalThis.fetch = originalFetch; },
    get batches() { return batches; },
    get writes() { return writes; },
    oldReverse,
  };
}

test("legacy short User ID is upgraded once to a unique nine-digit ID", async () => {
  const h = harness();
  try {
    const result = await ensureNumericUserId({
      uid: "alice", env, accessToken: "test",
      candidateFactory: () => 684291735,
    });
    assert.deepEqual(result, { userId: 684291735, alreadyAssigned: false });
    assert.deepEqual(h.batches[0], [
      doc("users/alice"), doc("public_profiles/alice"), doc("user_id_counters/global"),
    ]);
    assert.deepEqual(h.batches[1], [doc("user_ids/684291735"), h.oldReverse]);
    assert.equal(h.writes.find((write) => write.update?.name === doc("users/alice"))
      .update.fields.userId.integerValue, "684291735");
    assert.equal(h.writes.find((write) => write.update?.name === doc("public_profiles/alice"))
      .update.fields.userId.integerValue, "684291735");
    assert.ok(h.writes.some((write) => write.delete?.name === h.oldReverse));
    assert.ok(h.writes.some((write) => write.update?.name === doc("user_ids/684291735")));
    assert.ok(h.writes.some((write) => write.update?.name === doc("user_id_counters/global")));
  } finally {
    h.restore();
  }
});


test("existing nine-digit ID repairs a missing public profile and reverse index", async () => {
  const originalFetch = globalThis.fetch;
  const root = "projects/hum-live-id-test/databases/(default)/documents/";
  const userName = root + "users/bob";
  const publicName = root + "public_profiles/bob";
  const reverseName = root + "user_ids/234567891";
  const docs = new Map([[userName, {
    name: userName,
    updateTime: "2026-12-20T00:00:00.000000Z",
    fields: {
      userId: { integerValue: "234567891" },
      name: { stringValue: "Bob" },
      country: { stringValue: "Pakistan" },
    },
  }]]);
  let committed = [];
  globalThis.fetch = async (url, options = {}) => {
    if (String(url).endsWith(":beginTransaction")) {
      return Response.json({ transaction: "tx-existing" });
    }
    if (String(url).endsWith("/documents:batchGet")) {
      const requested = JSON.parse(options.body).documents;
      return Response.json(requested.map((name) =>
        docs.has(name) ? { found: docs.get(name) } : { missing: name }
      ));
    }
    if (String(url).endsWith(":commit")) {
      committed = JSON.parse(options.body).writes;
      return Response.json({ writeResults: committed.map(() => ({})) });
    }
    if (String(url).endsWith(":rollback")) return Response.json({});
    throw new Error("Unexpected Firestore request: " + url);
  };
  try {
    const result = await ensureNumericUserId({ uid: "bob", env, accessToken: "test" });
    assert.deepEqual(result, { userId: 234567891, alreadyAssigned: true });
    assert.ok(committed.some((write) => write.update?.name === publicName &&
      write.update.fields?.userId?.integerValue === "234567891"));
    assert.ok(committed.some((write) => write.update?.name === reverseName));
  } finally {
    globalThis.fetch = originalFetch;
  }
});
