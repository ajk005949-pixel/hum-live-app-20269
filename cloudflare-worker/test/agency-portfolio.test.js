import test from "node:test";
import assert from "node:assert/strict";
import { buildAgencyPortfolioEntry } from "../src/agency-portfolio.js";

test("agency portfolio response omits internal owner UID", () => {
  const entry = buildAgencyPortfolioEntry({
    id: "agency-1", name: "North Agency", ownerUid: "firebase-private-uid",
    totalMembers: 8, activeStreamers: 6, pendingRequests: 2, earningsMinor: 12500,
  });
  assert.deepEqual(entry, {
    id: "agency-1", name: "North Agency", totalMembers: 8,
    activeStreamers: 6, pendingRequests: 2, earningsMinor: 12500,
  });
  assert.equal("ownerUid" in entry, false);
});

test("agency portfolio response rejects invalid financial totals", () => {
  assert.throws(() => buildAgencyPortfolioEntry({
    id: "agency-1", name: "North Agency", totalMembers: 1,
    activeStreamers: 1, pendingRequests: 0, earningsMinor: -1,
  }), /Invalid agency portfolio entry/);
});
