/**
 * HUM LIVE Premium session early-end policy.
 *
 * This pure policy helper is intentionally separate from Firestore writes.
 * A production caller must establish session duration and host earnings from
 * trusted server records. Disputed technical exits must be classified only
 * after review; never trust client-supplied financial or timing data.
 */
export const PREMIUM_MINIMUM_SESSION_SECONDS = 15 * 60;
export const PREMIUM_EARLY_END_PENALTY_BASIS_POINTS = 3000;

const END_CLASSIFICATIONS = new Set([
  "intentional_host_end",
  "verified_platform_failure",
  "technical_issue_pending_review",
  "confirmed_genuine_technical_issue",
]);

/**
 * hostEarningsMinor is the host's gross earnings for this Premium session,
 * expressed in the currency's smallest unit (PKR paisa for HUM LIVE).
 * The 30% penalty is rounded down to a whole minor unit. This helper does not
 * transfer or destroy funds; a trusted transaction must apply the result.
 */
export function evaluatePremiumEarlyEnd({
  sessionDurationSeconds,
  hostEarningsMinor,
  endClassification,
}) {
  if (!Number.isSafeInteger(sessionDurationSeconds) || sessionDurationSeconds < 0) {
    throw new RangeError("sessionDurationSeconds must be a non-negative safe integer.");
  }
  if (!Number.isSafeInteger(hostEarningsMinor) || hostEarningsMinor < 0) {
    throw new RangeError("hostEarningsMinor must be a non-negative safe integer.");
  }
  if (!END_CLASSIFICATIONS.has(endClassification)) {
    throw new TypeError("endClassification is not an approved classification.");
  }

  const noPenalty = (reason, reviewRequired = false) => Object.freeze({
    applies: false, reason, penaltyBasisPoints: 0, penaltyAmountMinor: 0,
    hostNetEarningsMinor: hostEarningsMinor, reviewRequired,
  });

  if (sessionDurationSeconds >= PREMIUM_MINIMUM_SESSION_SECONDS) {
    return noPenalty("minimum_duration_met");
  }
  if (endClassification === "verified_platform_failure") {
    return noPenalty("verified_platform_failure");
  }
  if (endClassification === "confirmed_genuine_technical_issue") {
    return noPenalty("confirmed_genuine_technical_issue");
  }
  if (endClassification === "technical_issue_pending_review") {
    return noPenalty("technical_issue_pending_review", true);
  }

  const penaltyAmountMinor = Number(
    (BigInt(hostEarningsMinor) * BigInt(PREMIUM_EARLY_END_PENALTY_BASIS_POINTS)) / 10000n,
  );
  return Object.freeze({
    applies: penaltyAmountMinor > 0,
    reason: "intentional_host_end_before_minimum",
    penaltyBasisPoints: PREMIUM_EARLY_END_PENALTY_BASIS_POINTS,
    penaltyAmountMinor,
    hostNetEarningsMinor: hostEarningsMinor - penaltyAmountMinor,
    reviewRequired: false,
  });
}
