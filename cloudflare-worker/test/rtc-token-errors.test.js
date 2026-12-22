import test from "node:test";
import assert from "node:assert/strict";
import { createRtcTokenFailureResponse } from "../src/rtc-token-errors.js";

function capture(error, requestId = "test-request") {
  const calls = [];
  const json = (payload, status) => {
    calls.push({ payload, status });
    return { payload, status };
  };
  return { response: createRtcTokenFailureResponse(json, error, requestId), calls };
}

test("invalid Firebase credentials return 401 without leaking details", () => {
  const secretLikeError = new Error("Invalid Firebase ID token: private JWT contents");
  const { response, calls } = capture(secretLikeError);
  assert.equal(response.status, 401);
  assert.equal(response.payload.error, "Authentication required. Please sign in again.");
  assert.equal(JSON.stringify(response).includes("private JWT"), false);
  assert.equal(calls.length, 1);
});

test("missing Worker configuration returns 503", () => {
  const { response } = capture(new Error("Agora certificate not configured"));
  assert.equal(response.status, 503);
  assert.equal(response.payload.error, "Streaming service is not configured.");
});

test("Firestore missing room remains a 404", () => {
  const { response } = capture(Object.assign(new Error("Firestore lookup failed"), { status: 404 }));
  assert.equal(response.status, 404);
  assert.equal(response.payload.error, "Live room not found or not active.");
});

test("Firestore permission failures return a useful safe 403", () => {
  const { response } = capture(Object.assign(new Error("Firestore internal response"), { status: 403 }));
  assert.equal(response.status, 403);
  assert.match(response.payload.error, /Firestore read permissions/);
});

test("upstream service failures become 503 and never expose internals", () => {
  const internalError = Object.assign(new Error("private Firestore endpoint and token"), { status: 500 });
  const { response } = capture(internalError);
  assert.equal(response.status, 503);
  assert.equal(JSON.stringify(response).includes("private Firestore"), false);
});

test("malformed JSON returns 400", () => {
  const { response } = capture(new SyntaxError("Unexpected token in private payload"));
  assert.equal(response.status, 400);
  assert.equal(JSON.stringify(response).includes("private payload"), false);
});
