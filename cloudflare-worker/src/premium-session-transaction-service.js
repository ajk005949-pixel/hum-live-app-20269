import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";
import {
  evaluatePremiumEarlyEnd,
} from "./premium-session-policy.js";
import { PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID } from "./finance-policy.js";

function documentName(projectId, collection, id) {
  if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(id)) {
    throw new TypeError("Invalid Firestore document identifier.");
  }
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) {
    const number = Number(value.integerValue);
    return Number.isSafeInteger(number) ? number : NaN;
  }
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) {
    return Object.fromEntries(Object.entries(value.mapValue.fields || {})
      .map(([key, item]) => [key, decodeValue(item)]));
  }
  return null;
}

function decodeDocument(document) {
  if (!document) return null;
  return Object.fromEntries(Object.entries(document.fields || {})
    .map(([key, value]) => [key, decodeValue(value)]));
}

function encodeValue(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return { integerValue: String(value) };
  }
  if (value && typeof value === "object" && !Array.isArray(value)) {
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, encodeValue(item)]),
    ) } };
  }
  throw new TypeError("Unsupported Firestore settlement value.");
}

function encodeFields(fields) {
  return Object.fromEntries(Object.entries(fields)
    .map(([key, value]) => [key, encodeValue(value)]));
}

function updateWrite(name, fields, fieldPaths = Object.keys(fields)) {
  return {
    update: { name, fields: encodeFields(fields) },
    updateMask: { fieldPaths },
    currentDocument: { exists: true },
  };
}

function createWrite(name, fields) {
  return {
    update: { name, fields: encodeFields(fields) },
    currentDocument: { exists: false },
  };
}

function readBatchDocuments(responses) {
  const documents = new Map();
  for (const response of responses) {
    if (response?.found?.name) documents.set(response.found.name, response.found);
    else if (response?.missing) documents.set(response.missing, null);
  }
  return documents;
}

function requiredUid(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`${field} is invalid.`);
  }
  return value;
}

/**
 * Ends a Premium room and settles its host's session-specific gift earnings.
 * The endpoint represents an intentional host action; clients cannot submit
 * their own duration, earnings, or exemption classification.
 */
export async function endPremiumLiveRoom({ uid, roomId, env, now = () => Date.now() }) {
  const hostUid = requiredUid(uid, "uid");
  const roomKey = requiredUid(roomId, "roomId");
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Premium session settlement is not configured."), { status: 503 });
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  const roomName = documentName(projectId, "live_rooms", roomKey);
  const settlementName = documentName(projectId, "premium_session_settlements", roomKey);
  const accessToken = await getFirestoreAccessToken(env);
  const transaction = await beginFirestoreTransaction(env, accessToken);
  const transactionToken = transaction?.transaction;
  if (!transactionToken) throw new Error("Firestore did not start a transaction.");

  try {
    const initial = readBatchDocuments(await batchGetFirestoreDocuments(
      env, accessToken, [roomName, settlementName], transactionToken,
    ));
    const existingSettlement = decodeDocument(initial.get(settlementName));
    if (existingSettlement) {
      if (existingSettlement.hostUid !== hostUid) {
        throw Object.assign(new Error("Settlement belongs to another host."), { status: 403 });
      }
      await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
      return { ...existingSettlement.result, alreadyProcessed: true };
    }

    const roomDocument = initial.get(roomName);
    if (!roomDocument) throw Object.assign(new Error("Live room not found."), { status: 404 });
    const room = decodeDocument(roomDocument);
    if (room.hostUid !== hostUid) {
      throw Object.assign(new Error("Only the room host can end this live room."), { status: 403 });
    }
    if (room.status !== "live") {
      throw Object.assign(new Error("Live room is not active."), { status: 409 });
    }

    const hostEarningsMinor = room.sessionHostEarningsMinor ?? 0;
    const isPremium = room.premiumEntryEnabled === true ||
      typeof room.premiumStartedAt === "string" ||
      typeof room.premiumSessionStartedAt === "string" || hostEarningsMinor > 0;
    const premiumStartedAt = isPremium
      ? (room.premiumStartedAt || room.premiumSessionStartedAt || room.createdAt)
      : room.createdAt;
    const startedAtMs = typeof premiumStartedAt === "string" ? Date.parse(premiumStartedAt) : NaN;
    if (!Number.isFinite(startedAtMs) || startedAtMs > now()) {
      throw Object.assign(new Error("Premium session start time is missing or invalid; settlement requires review."), { status: 409 });
    }
    const endedAt = new Date(now()).toISOString();
    const durationSeconds = Math.floor((Date.parse(endedAt) - startedAtMs) / 1000);
    if (!Number.isSafeInteger(hostEarningsMinor) || hostEarningsMinor < 0) {
      throw Object.assign(new Error("Session earnings are invalid; settlement requires review."), { status: 409 });
    }

    const policy = isPremium
      ? evaluatePremiumEarlyEnd({
          sessionDurationSeconds: durationSeconds,
          hostEarningsMinor,
          endClassification: "intentional_host_end",
        })
      : {
          applies: false,
          reason: "not_a_premium_room",
          penaltyBasisPoints: 0,
          penaltyAmountMinor: 0,
          hostNetEarningsMinor: hostEarningsMinor,
          reviewRequired: false,
        };

    const writes = [];
    let balanceDeductedMinor = 0;
    let penaltyOutstandingMinor = 0;
    if (policy.penaltyAmountMinor > 0) {
      const accountName = documentName(projectId, "revenue_accounts", hostUid);
      const accountDocument = (await batchGetFirestoreDocuments(
        env, accessToken, [accountName], transactionToken,
      )).find((item) => item?.found?.name === accountName)?.found;
      if (!accountDocument) {
        throw Object.assign(new Error("Host revenue account is missing; settlement requires review."), { status: 409 });
      }
      const account = decodeDocument(accountDocument);
      const balanceMinor = account.balanceMinor ?? 0;
      const existingOutstanding = account.penaltyOutstandingMinor ?? 0;
      const existingObligations = account.penaltyObligations ?? {};
      if (![balanceMinor, existingOutstanding].every((value) =>
        Number.isSafeInteger(value) && value >= 0) ||
        !existingObligations || typeof existingObligations !== "object" ||
        Array.isArray(existingObligations) ||
        Object.entries(existingObligations).some(([id, amount]) =>
          !/^[A-Za-z0-9_-]{1,128}$/.test(id) ||
          !Number.isSafeInteger(amount) || amount < 0)) {
        throw Object.assign(new Error("Host revenue account is invalid; settlement requires review."), { status: 409 });
      }
      balanceDeductedMinor = Math.min(balanceMinor, policy.penaltyAmountMinor);
      penaltyOutstandingMinor = policy.penaltyAmountMinor - balanceDeductedMinor;
      const nextOutstanding = existingOutstanding + penaltyOutstandingMinor;
      if (!Number.isSafeInteger(nextOutstanding)) {
        throw new Error("Penalty outstanding amount exceeds the safe integer limit.");
      }
      const nextObligations = { ...existingObligations };
      if (penaltyOutstandingMinor > 0) {
        if (Object.prototype.hasOwnProperty.call(nextObligations, roomKey)) {
          throw Object.assign(new Error("A penalty obligation already exists for this room."), { status: 409 });
        }
        nextObligations[roomKey] = penaltyOutstandingMinor;
      }
      let fundName = null;
      let fundDocument = null;
      let fundFields = null;
      if (balanceDeductedMinor > 0) {
        fundName = documentName(projectId, "revenue_accounts", PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID);
        fundDocument = (await batchGetFirestoreDocuments(
          env, accessToken, [fundName], transactionToken,
        )).find((item) => item?.found?.name === fundName)?.found ?? null;
        const fund = decodeDocument(fundDocument);
        const fundBalance = fund?.balanceMinor ?? 0;
        if (!Number.isSafeInteger(fundBalance) || fundBalance < 0 ||
            !Number.isSafeInteger(fundBalance + balanceDeductedMinor)) {
          throw Object.assign(new Error("Premium Reward & Penalty Fund balance is invalid."), { status: 409 });
        }
        fundFields = {
          balanceMinor: fundBalance + balanceDeductedMinor,
          currency: "PKR",
          updatedAt: endedAt,
        };
      }
      writes.push(updateWrite(accountName, {
        balanceMinor: balanceMinor - balanceDeductedMinor,
        penaltyOutstandingMinor: nextOutstanding,
        penaltyObligations: nextObligations,
        updatedAt: endedAt,
      }));
      if (balanceDeductedMinor > 0) {
        writes.push(fundDocument
          ? updateWrite(fundName, fundFields)
          : createWrite(fundName, fundFields));
        writes.push(createWrite(
          documentName(projectId, "revenue_ledger", `premium_penalty_${roomKey}`),
          {
            transactionId: `premium_penalty_${roomKey}`,
            accountId: PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID,
            recipient: "premiumPenaltyRewardFund",
            sourceUid: hostUid,
            roomId: roomKey,
            amountMinor: balanceDeductedMinor,
            currency: "PKR",
            type: "premium_early_end_penalty",
            createdAt: endedAt,
          },
        ));
      }
    }

    const result = {
      roomId: roomKey,
      hostUid,
      premium: isPremium,
      durationSeconds,
      hostEarningsMinor,
      penaltyAmountMinor: policy.penaltyAmountMinor,
      balanceDeductedMinor,
      penaltyOutstandingMinor,
      hostNetEarningsMinor: policy.hostNetEarningsMinor,
      reason: policy.reason,
      reviewRequired: policy.reviewRequired,
      currency: "PKR",
      endedAt,
    };

    writes.push(updateWrite(roomName, {
      status: "ended",
      endedAt,
      premiumSettlementStatus: policy.reviewRequired ? "review_required" : "settled",
      premiumSessionDurationSeconds: durationSeconds,
      premiumSessionHostEarningsMinor: hostEarningsMinor,
      premiumSessionPenaltyMinor: policy.penaltyAmountMinor,
    }, [
      "status", "endedAt", "premiumSettlementStatus",
      "premiumSessionDurationSeconds", "premiumSessionHostEarningsMinor",
      "premiumSessionPenaltyMinor",
    ]));

    writes.push(createWrite(settlementName, {
      ...result,
      endClassification: "intentional_host_end",
      createdAt: endedAt,
    }));

    await commitFirestoreTransaction(env, accessToken, transactionToken, writes);
    return { ...result, alreadyProcessed: false };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}
