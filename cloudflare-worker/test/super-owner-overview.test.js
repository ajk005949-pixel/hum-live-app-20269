import test from "node:test";
import assert from "node:assert/strict";
import { countFirestoreCollection } from "../src/firestore-admin.js";

const env = { FIREBASE_PROJECT_ID: "hum-live-test" };

test("overview collection counts return safe integer values", async () => {
  const response = await countFirestoreCollection(env, "token", "agency_members", async (url) => {
    assert.ok(url.endsWith("/documents:runAggregationQuery"));
    return Response.json([{ result: { aggregateFields: { documentCount: { integerValue: "7" } } } }]);
  });
  assert.equal(response, 7);
});

test("missing aggregation result is treated as an empty collection", async () => {
  const response = await countFirestoreCollection(env, "token", "agencies", async () =>
    Response.json([{}]),
  );
  assert.equal(response, 0);
});
