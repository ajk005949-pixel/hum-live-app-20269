import test from "node:test";
import assert from "node:assert/strict";
import {
  evaluatePremiumEarlyEnd,
  PREMIUM_EARLY_END_PENALTY_BASIS_POINTS,
  PREMIUM_MINIMUM_SESSION_SECONDS,
} from "../src/premium-session-policy.js";

test("Premium session minimum is exactly fifteen minutes", () => {
  assert.equal(PREMIUM_MINIMUM_SESSION_SECONDS, 900);
});

test("intentional host end before fifteen minutes deducts 30% of session earnings", () => {
  const result = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 899,
    hostEarningsMinor: 10001,
    endClassification: "intentional_host_end",
  });
  assert.deepEqual(result, {
    applies: true,
    reason: "intentional_host_end_before_minimum",
    penaltyBasisPoints: 3000,
    penaltyAmountMinor: 3000,
    hostNetEarningsMinor: 7001,
    reviewRequired: false,
  });
  assert.equal(PREMIUM_EARLY_END_PENALTY_BASIS_POINTS, 3000);
});

test("no penalty applies at or after the fifteen-minute minimum", () => {
  const result = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 900,
    hostEarningsMinor: 10000,
    endClassification: "intentional_host_end",
  });
  assert.equal(result.applies, false);
  assert.equal(result.reason, "minimum_duration_met");
  assert.equal(result.penaltyAmountMinor, 0);
  assert.equal(result.hostNetEarningsMinor, 10000);
});

test("verified platform failures never trigger the penalty", () => {
  const result = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 120,
    hostEarningsMinor: 5000,
    endClassification: "verified_platform_failure",
  });
  assert.equal(result.applies, false);
  assert.equal(result.penaltyAmountMinor, 0);
  assert.equal(result.hostNetEarningsMinor, 5000);
});

test("genuine technical issues are held for review and not penalized automatically", () => {
  const result = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 120,
    hostEarningsMinor: 5000,
    endClassification: "technical_issue_pending_review",
  });
  assert.equal(result.applies, false);
  assert.equal(result.reviewRequired, true);
  assert.equal(result.penaltyAmountMinor, 0);
});

test("confirmed genuine technical issues receive no penalty", () => {
  const result = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 120,
    hostEarningsMinor: 5000,
    endClassification: "confirmed_genuine_technical_issue",
  });
  assert.equal(result.applies, false);
  assert.equal(result.reviewRequired, false);
  assert.equal(result.hostNetEarningsMinor, 5000);
});

test("invalid duration, earnings, and classification are rejected", () => {
  assert.throws(() => evaluatePremiumEarlyEnd({
    sessionDurationSeconds: -1, hostEarningsMinor: 1000,
    endClassification: "intentional_host_end",
  }), /sessionDurationSeconds/);
  assert.throws(() => evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 10, hostEarningsMinor: Number.MAX_SAFE_INTEGER + 1,
    endClassification: "intentional_host_end",
  }), /hostEarningsMinor/);
  assert.throws(() => evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 10, hostEarningsMinor: 1000,
    endClassification: "client_says_so",
  }), /classification/);
});

test("zero or very small earnings cannot create a negative host balance", () => {
  const zero = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 1, hostEarningsMinor: 0,
    endClassification: "intentional_host_end",
  });
  const tiny = evaluatePremiumEarlyEnd({
    sessionDurationSeconds: 1, hostEarningsMinor: 2,
    endClassification: "intentional_host_end",
  });
  assert.equal(zero.penaltyAmountMinor, 0);
  assert.equal(zero.hostNetEarningsMinor, 0);
  assert.equal(tiny.penaltyAmountMinor, 0);
  assert.equal(tiny.hostNetEarningsMinor, 2);
});
