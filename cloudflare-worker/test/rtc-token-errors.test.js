import test from "node:test";
import assert from "node:assert/strict";
import { createRtcTokenFailureResponse } from "../src/rtc-token-errors.js";

test("RTC token failures return only the generic client error", () => {
  const calls = [];
  const json = (payload, status) => {
    calls.push({ payload, status });
    return { payload, status };
  };

  const internalError = new Error("Firestore JWT and Agora certificate details");
  const response = createRtcTokenFailureResponse(json, internalError);

  assert.deepEqual(response, {
    payload: { error: "Token request failed." },
    status: 401,
  });
  assert.equal(JSON.stringify(response).includes(internalError.message), false);
  assert.equal(calls.length, 1);
});
