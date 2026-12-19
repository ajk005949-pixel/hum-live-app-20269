import test from "node:test";
import assert from "node:assert/strict";
import { countFirestoreCollection, queryFirestoreCollection } from "../src/firestore-admin.js";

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


test("agency member counts apply server-side equality filters", async () => {
  let captured;
  const response = await countFirestoreCollection(
    env,
    "token",
    "agency_members",
    async (url, options) => {
      captured = { url, body: JSON.parse(options.body) };
      return Response.json([{
        result: { aggregateFields: { documentCount: { integerValue: "3" } } },
      }]);
    },
    [{ field: "agencyId", value: "agency-1" }, { field: "status", value: "approved" }],
  );
  assert.equal(response, 3);
  assert.equal(captured.body.structuredAggregationQuery.structuredQuery.where.compositeFilter.op, "AND");
  assert.deepEqual(
    captured.body.structuredAggregationQuery.structuredQuery.where.compositeFilter.filters.map(
      (item) => [item.fieldFilter.field.fieldPath, item.fieldFilter.value.stringValue],
    ),
    [["agencyId", "agency-1"], ["status", "approved"]],
  );
});

test("agency ownership query filters by authenticated owner and caps results", async () => {
  let captured;
  const response = await queryFirestoreCollection(
    env,
    "token",
    "agencies",
    [{ field: "ownerUid", value: "owner-1" }],
    2,
    async (url, options) => {
      captured = { url, body: JSON.parse(options.body) };
      return Response.json([
        { document: { name: "agencies/agency-1" } },
        { document: { name: "agencies/agency-2" } },
      ]);
    },
  );
  assert.match(captured.url, /documents:runQuery$/);
  assert.equal(captured.body.structuredQuery.limit, 2);
  assert.equal(captured.body.structuredQuery.where.fieldFilter.field.fieldPath, "ownerUid");
  assert.equal(response.length, 2);
});

test("Firestore equality filters reject invalid field names and non-string values", async () => {
  await assert.rejects(
    queryFirestoreCollection(env, "token", "agencies", [{ field: "ownerUid;drop", value: "x" }]),
    /Invalid Firestore equality filters/,
  );
  await assert.rejects(
    countFirestoreCollection(env, "token", "agency_members", fetch, [{ field: "agencyId", value: 12 }]),
    /Invalid Firestore equality filters/,
  );
});


test("agency directory query applies a bounded page offset", async () => {
  let captured;
  const response = await queryFirestoreCollection(
    env, "token", "agencies", [], 10,
    async (url, options) => {
      captured = JSON.parse(options.body).structuredQuery;
      return Response.json([{ document: { name: "agencies/agency-11" } }]);
    },
    10,
  );
  assert.equal(captured.limit, 10);
  assert.equal(captured.offset, 10);
  assert.equal(response.length, 1);
});

test("Firestore collection query rejects unsafe offsets", async () => {
  await assert.rejects(
    queryFirestoreCollection(env, "token", "agencies", [], 10, fetch, 10001),
    /Invalid Firestore collection query/,
  );
});

test("agency streamer query is constrained to the authenticated owner's resolved agency", async () => {
  let captured;
  const rows = await queryFirestoreCollection(
    env,
    "token",
    "agency_members",
    [{ field: "agencyId", value: "agency-owned-by-authenticated-owner" }],
    50,
    async (_url, options) => {
      captured = JSON.parse(options.body).structuredQuery;
      return Response.json([
        { document: { name: "agency_members/streamer-1", fields: {
          agencyId: { stringValue: "agency-owned-by-authenticated-owner" },
          status: { stringValue: "approved" },
        } } },
      ]);
    },
    50,
  );
  assert.equal(captured.from[0].collectionId, "agency_members");
  assert.equal(captured.limit, 50);
  assert.equal(captured.offset, 50);
  assert.deepEqual(
    [captured.where.fieldFilter.field.fieldPath, captured.where.fieldFilter.value.stringValue],
    ["agencyId", "agency-owned-by-authenticated-owner"],
  );
  assert.equal(rows[0].name, "agency_members/streamer-1");
});
