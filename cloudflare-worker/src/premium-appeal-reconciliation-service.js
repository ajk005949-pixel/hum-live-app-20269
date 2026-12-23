import { PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID } from "./finance-policy.js";
import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";

function validId(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`Invalid ${field}.`);
  }
  return value;
}
function docName(projectId, collection, id) {
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}
function decode(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("booleanValue" in value) return value.booleanValue;
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(Object.entries(value.mapValue.fields || {}).map(([k,v]) => [k,decode(v)]));
  return null;
}
function decodeDoc(doc) {
  return doc ? Object.fromEntries(Object.entries(doc.fields || {}).map(([k,v]) => [k,decode(v)])) : null;
}
function encode(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (value && typeof value === "object" && !Array.isArray(value)) {
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, encode(item)]),
    ) } };
  }
  throw new TypeError("Unsupported financial reconciliation value.");
}
function write(name, values, create = false) {
  return {
    update: { name, fields: Object.fromEntries(Object.entries(values).map(([k,v]) => [k,encode(v)])) },
    ...(create ? { currentDocument: { exists: false } } : {
      updateMask: { fieldPaths: Object.keys(values) },
      currentDocument: { exists: true },
    }),
  };
}

/**
 * Refunds only amounts actually deducted or carried as an outstanding
 * Premium penalty. Requires a separately verified, platform-owned incident
 * record matching the exact room and host. Host-submitted appeal text is
 * never treated as incident evidence.
 */
export async function reconcilePremiumAppeal({
  adminUid, appealId, incidentId, note, env, now = () => new Date(),
}) {
  const reviewer = validId(adminUid, "adminUid");
  const caseId = validId(appealId, "appealId");
  const incidentKey = validId(incidentId, "incidentId");
  if (!env.SUPER_OWNER_UID || reviewer !== env.SUPER_OWNER_UID) {
    throw Object.assign(new Error("Super Owner access is required."), { status: 403 });
  }
  if (typeof note !== "string" || note.trim().length < 10 || note.trim().length > 1000) {
    throw new TypeError("A reconciliation note of 10 to 1000 characters is required.");
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Financial reconciliation is not configured."), { status: 503 });
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  const appealName = docName(projectId, "premium_session_appeals", caseId);
  const incidentName = docName(projectId, "platform_incidents", incidentKey);
  const adjustmentName = docName(projectId, "premium_financial_adjustments", caseId);
  const token = await getFirestoreAccessToken(env);
  const tx = await beginFirestoreTransaction(env, token);
  if (!tx?.transaction) throw new Error("Firestore did not start a reconciliation transaction.");
  try {
    const initial = await batchGetFirestoreDocuments(env, token,
      [appealName, incidentName, adjustmentName], tx.transaction);
    const found = new Map(initial.filter(x => x?.found?.name).map(x => [x.found.name, x.found]));
    const appeal = decodeDoc(found.get(appealName));
    const incident = decodeDoc(found.get(incidentName));
    if (!appeal) throw Object.assign(new Error("Appeal not found."), { status: 404 });
    if (appeal.status !== "approved_financial_review") {
      throw Object.assign(new Error("Appeal has not been approved for financial review."), { status: 409 });
    }
    if (found.has(adjustmentName)) {
      throw Object.assign(new Error("Financial adjustment has already been processed."), { status: 409 });
    }
    if (!incident || incident.status !== "verified" ||
        incident.roomId !== appeal.roomId || incident.hostUid !== appeal.hostUid ||
        incident.source !== "platform_monitor") {
      throw Object.assign(new Error("A verified matching platform incident is required."), { status: 409 });
    }

    const settlementName = docName(projectId, "premium_session_settlements", validId(appeal.roomId, "roomId"));
    const accountName = docName(projectId, "revenue_accounts", validId(appeal.hostUid, "hostUid"));
    const fundName = docName(projectId, "revenue_accounts", PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID);
    const related = await batchGetFirestoreDocuments(env, token, [settlementName, accountName, fundName], tx.transaction);
    const relatedFound = new Map(related.filter(x => x?.found?.name).map(x => [x.found.name, x.found]));
    const settlement = decodeDoc(relatedFound.get(settlementName));
    const account = decodeDoc(relatedFound.get(accountName));
    const fund = decodeDoc(relatedFound.get(fundName));
    if (!settlement || !account || settlement.hostUid !== appeal.hostUid ||
        settlement.roomId !== appeal.roomId || settlement.premiumReviewStatus !== "financial_adjustment_required") {
      throw Object.assign(new Error("Settlement or host account is not eligible for reconciliation."), { status: 409 });
    }
    const deductedMinor = settlement.balanceDeductedMinor ?? 0;
    const recoveredMinor = settlement.penaltyRecoveredMinor ?? 0;
    const refundMinor = deductedMinor + recoveredMinor;
    const outstandingMinor = settlement.penaltyOutstandingMinor ?? 0;
    const totalPenaltyMinor = settlement.penaltyAmountMinor ?? 0;
    const balanceMinor = account.balanceMinor ?? 0;
    const currentOutstanding = account.penaltyOutstandingMinor ?? 0;
    if (![deductedMinor, recoveredMinor, refundMinor, outstandingMinor,
      totalPenaltyMinor, balanceMinor, currentOutstanding].every(v => Number.isSafeInteger(v) && v >= 0) ||
      refundMinor + outstandingMinor !== totalPenaltyMinor) {
      throw Object.assign(new Error("Financial records failed reconciliation checks."), { status: 409 });
    }
    const obligations = account.penaltyObligations ?? {};
    if (!obligations || typeof obligations !== "object" || Array.isArray(obligations) ||
        Object.entries(obligations).some(([id, amount]) =>
          !/^[A-Za-z0-9_-]{1,128}$/.test(id) ||
          !Number.isSafeInteger(amount) || amount < 0)) {
      throw Object.assign(new Error("Per-session penalty ledger is invalid."), { status: 409 });
    }
    const obligationTotal = Object.values(obligations).reduce((sum, amount) => sum + amount, 0);
    const legacyOutstanding = account.legacyPenaltyOutstandingMinor ??
      Math.max(0, currentOutstanding - obligationTotal);
    if (!Number.isSafeInteger(legacyOutstanding) || legacyOutstanding < 0 ||
        legacyOutstanding + obligationTotal !== currentOutstanding) {
      throw Object.assign(new Error("Aggregate penalty balance does not reconcile to its ledgers."), { status: 409 });
    }
    const nextObligations = { ...obligations };
    if (outstandingMinor > 0) {
      if (nextObligations[appeal.roomId] !== outstandingMinor ||
          currentOutstanding < outstandingMinor) {
        throw Object.assign(new Error("This session's unpaid penalty is not safely attributable."), { status: 409 });
      }
      delete nextObligations[appeal.roomId];
    }
    const nextOutstanding = currentOutstanding - outstandingMinor;
    const nextBalance = balanceMinor + refundMinor;
    const fundBalance = fund?.balanceMinor ?? 0;
    if (!Number.isSafeInteger(nextBalance) || !Number.isSafeInteger(nextOutstanding) ||
        !Number.isSafeInteger(fundBalance) || fundBalance < 0 ||
        refundMinor > fundBalance) {
      throw Object.assign(new Error("Refund exceeds safe host or Reward & Penalty Fund balance limits."), { status: 409 });
    }
    const timestamp = now().toISOString();
    const refundResult = {
      appealId: caseId, incidentId: incidentKey, roomId: appeal.roomId,
      hostUid: appeal.hostUid, refundMinor, releasedOutstandingMinor: outstandingMinor,
      currency: "PKR", reviewerUid: reviewer, note: note.trim(), createdAt: timestamp,
    };
    const writes = [
      ...(refundMinor > 0 ? [
        write(fundName, {
          balanceMinor: fundBalance - refundMinor,
          currency: "PKR",
          updatedAt: timestamp,
        }),
        write(docName(projectId, "revenue_ledger", `premium_penalty_refund_${caseId}`), {
          transactionId: `premium_penalty_refund_${caseId}`,
          accountId: PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID,
          recipient: "premiumPenaltyRewardFund",
          sourceUid: reviewer,
          hostUid: appeal.hostUid,
          roomId: appeal.roomId,
          amountMinor: refundMinor,
          currency: "PKR",
          type: "premium_early_end_penalty_refund",
          createdAt: timestamp,
        }, true),
      ] : []),
      write(accountName, {
        balanceMinor: nextBalance,
        penaltyOutstandingMinor: nextOutstanding,
        penaltyObligations: nextObligations,
        legacyPenaltyOutstandingMinor: legacyOutstanding,
        updatedAt: timestamp,
      }),
      write(settlementName, {
        premiumReviewStatus: "financial_adjustment_completed",
        premiumReviewIncidentId: incidentKey,
        premiumReviewAdjustedAt: timestamp,
        premiumRefundMinor: refundMinor,
        penaltyOutstandingMinor: 0,
        premiumOutstandingReleasedMinor: outstandingMinor,
      }),
      write(appealName, {
        status: "financial_adjustment_completed",
        financialAdjustmentIncidentId: incidentKey,
        financialAdjustmentNote: note.trim(),
        financialAdjustmentBy: reviewer,
        financialAdjustmentAt: timestamp,
      }),
      write(adjustmentName, refundResult, true),
    ];
    await commitFirestoreTransaction(env, token, tx.transaction, writes);
    return { ...refundResult, status: "completed" };
  } catch (error) {
    await abortFirestoreTransaction(env, token, tx.transaction).catch(() => {});
    throw error;
  }
}
