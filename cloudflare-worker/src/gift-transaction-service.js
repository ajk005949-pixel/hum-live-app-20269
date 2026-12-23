import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  getFirestoreDocument,
} from "./firestore-admin.js";
import {
  APPLICATION_FUND_ACCOUNT_ID,
  PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID,
  buildGiftRevenueLedgerEntries,
  calculateRevenueAllocation,
  validateGiftIntent,
} from "./finance-policy.js";

function documentName(projectId, collection, id) {
  if (!/^[A-Za-z0-9_-]{1,150}$/.test(id)) {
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
  if ("doubleValue" in value) return value.doubleValue;
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  if ("mapValue" in value) {
    return Object.fromEntries(
      Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decodeValue(item)]),
    );
  }
  if ("arrayValue" in value) {
    return (value.arrayValue.values || []).map(decodeValue);
  }
  return null;
}

function decodeDocument(document) {
  if (!document) return null;
  return Object.fromEntries(
    Object.entries(document.fields || {}).map(([key, value]) => [key, decodeValue(value)]),
  );
}

function encodeValue(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) {
    return { integerValue: String(value) };
  }
  if (typeof value === "number" && Number.isFinite(value)) {
    return { doubleValue: value };
  }
  if (Array.isArray(value)) {
    return { arrayValue: { values: value.map(encodeValue) } };
  }
  if (typeof value === "object") {
    return {
      mapValue: {
        fields: Object.fromEntries(
          Object.entries(value).map(([key, item]) => [key, encodeValue(item)]),
        ),
      },
    };
  }
  throw new TypeError("Unsupported Firestore value.");
}

function encodeFields(fields) {
  return Object.fromEntries(
    Object.entries(fields).map(([key, value]) => [key, encodeValue(value)]),
  );
}

function readBatchDocuments(responses) {
  const documents = new Map();
  for (const response of responses) {
    if (response?.found?.name) {
      documents.set(response.found.name, response.found);
    } else if (response?.missing) {
      documents.set(response.missing, null);
    }
  }
  return documents;
}

async function getDocuments(env, accessToken, names, transaction) {
  const response = await batchGetFirestoreDocuments(
    env, accessToken, names, transaction,
  );
  return readBatchDocuments(response);
}

function updateWrite(name, fields, exists, fieldPaths = Object.keys(fields)) {
  return {
    update: { name, fields: encodeFields(fields) },
    updateMask: { fieldPaths },
    currentDocument: { exists },
  };
}

function createWrite(name, fields) {
  return {
    update: { name, fields: encodeFields(fields) },
    currentDocument: { exists: false },
  };
}

async function sha256Hex(value) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(value),
  );
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0"),
  ).join("");
}

function requiredUid(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`${field} is invalid.`);
  }
  return value;
}

function storedResult(document) {
  const fields = decodeDocument(document);
  if (!fields || !fields.result || typeof fields.result !== "object") {
    throw new Error("Stored idempotency record is invalid.");
  }
  return fields.result;
}

export async function getWalletBalance({ uid, env }) {
  const userId = requiredUid(uid, "uid");
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw new Error("Wallet backend is not configured.");
  }
  const accessToken = await getFirestoreAccessToken(env);
  const name = `wallet_accounts/${userId}`;
  try {
    const document = await getFirestoreDocument(env, accessToken, name);
    const fields = decodeDocument(document);
    const coinBalance = fields.coinBalance ?? 0;
    const totalCoinsPurchased = fields.totalCoinsPurchased ?? 0;
    const totalCoinsSpent = fields.totalCoinsSpent ?? 0;
    if (![coinBalance, totalCoinsPurchased, totalCoinsSpent].every(
      (value) => Number.isSafeInteger(value) && value >= 0,
    )) {
      throw new Error("Wallet account contains invalid balance data.");
    }
    return { coinBalance, totalCoinsPurchased, totalCoinsSpent };
  } catch (error) {
    if (error.status === 404) {
      return { coinBalance: 0, totalCoinsPurchased: 0, totalCoinsSpent: 0 };
    }
    throw error;
  }
}

export async function sendGiftTransaction({
  uid,
  roomId,
  giftId,
  idempotencyKey,
  env,
}) {
  const senderUid = requiredUid(uid, "uid");
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
    throw new Error("Gift transaction backend is not configured.");
  }
  const superOwnerUid = requiredUid(env.SUPER_OWNER_UID, "SUPER_OWNER_UID");
  const roomKey = requiredUid(roomId, "roomId");
  if (typeof giftId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(giftId)) {
    throw new TypeError("giftId is invalid.");
  }
  if (typeof idempotencyKey !== "string" ||
      !/^[A-Za-z0-9_-]{16,128}$/.test(idempotencyKey)) {
    throw new TypeError("idempotencyKey must contain 16 to 128 safe characters.");
  }

  const keyHash = await sha256Hex(`${senderUid}:${idempotencyKey}`);
  // Bind an idempotency key to the original gift intent so accidental key
  // reuse for a different room or gift cannot be mistaken for a successful retry.
  const requestHash = await sha256Hex(JSON.stringify({ roomId: roomKey, giftId }));
  const transactionId = `gift_${keyHash}`;
  const projectId = env.FIREBASE_PROJECT_ID;
  const roomName = documentName(projectId, "live_rooms", roomKey);
  const senderWalletName = documentName(projectId, "wallet_accounts", senderUid);
  const idempotencyName = documentName(projectId, "wallet_idempotency", keyHash);
  const accessToken = await getFirestoreAccessToken(env);
  const transaction = await beginFirestoreTransaction(env, accessToken);
  const transactionToken = transaction?.transaction;
  if (!transactionToken) {
    throw new Error("Firestore did not start a transaction.");
  }

  try {
    const initial = await getDocuments(
      env,
      accessToken,
      [roomName, senderWalletName, idempotencyName],
      transactionToken,
    );
    const prior = initial.get(idempotencyName);
    if (prior) {
      const priorFields = decodeDocument(prior);
      if (priorFields.requestHash && priorFields.requestHash !== requestHash) {
        throw Object.assign(
          new Error("Idempotency key was already used for a different gift request."),
          { status: 409 },
        );
      }
      const result = storedResult(prior);
      await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
      return { ...result, alreadyProcessed: true };
    }

    const roomDocument = initial.get(roomName);
    const senderWalletDocument = initial.get(senderWalletName);
    if (!roomDocument) throw Object.assign(new Error("Live room not found."), { status: 404 });
    if (!senderWalletDocument) {
      throw Object.assign(new Error("Wallet has no funded coin balance."), { status: 409 });
    }

    const room = decodeDocument(roomDocument);
    if (room.roomId !== roomKey) {
      throw Object.assign(new Error("Live room identity does not match its document."), { status: 404 });
    }
    let intent;
    try {
      intent = validateGiftIntent({
        senderUid,
        giftId,
        idempotencyKey,
        room,
      });
    } catch (error) {
      const status = error.message?.includes("not active") ? 404 : 400;
      throw Object.assign(error, { status });
    }

    const senderWallet = decodeDocument(senderWalletDocument);
    const senderBalance = senderWallet.coinBalance;
    const totalCoinsSpent = senderWallet.totalCoinsSpent ?? 0;
    if (!Number.isSafeInteger(senderBalance) || senderBalance < 0 ||
        !Number.isSafeInteger(totalCoinsSpent) || totalCoinsSpent < 0) {
      throw new Error("Wallet account contains invalid balance data.");
    }
    if (senderBalance < intent.coinPrice) {
      throw Object.assign(new Error("Insufficient coin balance."), { status: 409 });
    }
    if (!Number.isSafeInteger(totalCoinsSpent + intent.coinPrice)) {
      throw new Error("Wallet spend total exceeds the safe integer limit.");
    }

    const membershipName = documentName(projectId, "agency_members", intent.receiverUid);
    const membershipResults = await getDocuments(
      env, accessToken, [membershipName], transactionToken,
    );
    const membershipDocument = membershipResults.get(membershipName);
    let agencyId = null;
    let agencyOwnerUid = null;
    let membershipVersion = null;

    if (membershipDocument) {
      const membership = decodeDocument(membershipDocument);
      if (membership.status === "approved") {
        agencyId = requiredUid(membership.agencyId, "agency_members.agencyId");
        membershipVersion = Number.isSafeInteger(membership.version) ? membership.version : 1;
        const agencyName = documentName(projectId, "agencies", agencyId);
        const agencyResults = await getDocuments(
          env, accessToken, [agencyName], transactionToken,
        );
        const agencyDocument = agencyResults.get(agencyName);
        if (!agencyDocument) {
          throw new Error("Approved agency membership has no agency record.");
        }
        const agency = decodeDocument(agencyDocument);
        agencyOwnerUid = requiredUid(agency.ownerUid, "agencies.ownerUid");
      }
    }

    const allocation = calculateRevenueAllocation({
      grossAmountMinor: intent.coinPrice * 20,
      agencyOwnerUid,
    });
    const ledgerEntries = buildGiftRevenueLedgerEntries({
      transactionId,
      streamerUid: intent.receiverUid,
      agencyOwnerUid,
      superOwnerUid,
      allocation,
      currency: "PKR",
    });

    const accountTotals = new Map();
    for (const entry of ledgerEntries) {
      accountTotals.set(
        entry.accountId,
        (accountTotals.get(entry.accountId) || 0) + entry.amountMinor,
      );
    }
    const revenueAccountNames = [...accountTotals.keys()].map((accountId) =>
      documentName(projectId, "revenue_accounts", accountId),
    );
    const revenueDocuments = await getDocuments(
      env, accessToken, revenueAccountNames, transactionToken,
    );
    const hostAccountName = documentName(projectId, "revenue_accounts", intent.receiverUid);
    const hostAccountFields = decodeDocument(revenueDocuments.get(hostAccountName));
    const hostObligations = hostAccountFields?.penaltyObligations ?? {};
    if (!hostObligations || typeof hostObligations !== "object" || Array.isArray(hostObligations) ||
        Object.entries(hostObligations).some(([id, amount]) =>
          !/^[A-Za-z0-9_-]{1,128}$/.test(id) ||
          !Number.isSafeInteger(amount) || amount < 0)) {
      throw new Error("Host penalty obligation ledger is invalid.");
    }
    const obligationRoomIds = Object.keys(hostObligations).filter((id) => hostObligations[id] > 0);
    const obligationSettlementNames = obligationRoomIds.map((id) =>
      documentName(projectId, "premium_session_settlements", id),
    );
    const obligationSettlements = obligationSettlementNames.length
      ? await getDocuments(env, accessToken, obligationSettlementNames, transactionToken)
      : new Map();
    const fundName = documentName(projectId, "revenue_accounts", PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID);
    const currentPenaltyOutstanding = hostAccountFields?.penaltyOutstandingMinor ?? 0;
    if (!Number.isSafeInteger(currentPenaltyOutstanding) || currentPenaltyOutstanding < 0) {
      throw new Error("Host penalty outstanding balance is invalid.");
    }
    const fundDocument = currentPenaltyOutstanding > 0
      ? (await getDocuments(env, accessToken, [fundName], transactionToken)).get(fundName)
      : null;

    const writes = [];
    let totalPenaltyRecoveryMinor = 0;
    const penaltyRecoveryEntries = [];
    const nowIso = new Date().toISOString();
    // Keep a per-room running total for Premium sessions so settlement uses
    // the exact streamer share earned in this room, not lifetime earnings.
    if (room.premiumEntryEnabled === true || room.premiumStartedAt != null ||
        room.premiumSessionStartedAt != null) {
      const sessionEarnings = room.sessionHostEarningsMinor ?? 0;
      const hostEarningsIncrement = allocation.streamerAmountMinor +
        (agencyOwnerUid === intent.receiverUid ? allocation.agencyOwnerAmountMinor : 0);
      if (!Number.isSafeInteger(sessionEarnings) || sessionEarnings < 0 ||
          !Number.isSafeInteger(sessionEarnings + hostEarningsIncrement)) {
        throw new Error("Premium session earnings contain invalid data.");
      }
      writes.push(updateWrite(
        roomName,
        { sessionHostEarningsMinor: sessionEarnings + hostEarningsIncrement },
        true,
        ["sessionHostEarningsMinor"],
      ));
    }
    writes.push(updateWrite(
      senderWalletName,
      {
        coinBalance: senderBalance - intent.coinPrice,
        totalCoinsSpent: totalCoinsSpent + intent.coinPrice,
        updatedAt: nowIso,
      },
      true,
      ["coinBalance", "totalCoinsSpent", "updatedAt"],
    ));

    for (const [accountId, creditMinor] of accountTotals) {
      const accountName = documentName(projectId, "revenue_accounts", accountId);
      const existing = revenueDocuments.get(accountName);
      const existingFields = decodeDocument(existing);
      const balanceMinor = existingFields?.balanceMinor ?? 0;
      const penaltyOutstandingMinor = existingFields?.penaltyOutstandingMinor ?? 0;
      if (![balanceMinor, penaltyOutstandingMinor].every(
        (value) => Number.isSafeInteger(value) && value >= 0,
      )) {
        throw new Error("Revenue account contains invalid balance data.");
      }
      let recoverable = 0;
      const fields = {
        balanceMinor: balanceMinor + creditMinor,
        penaltyOutstandingMinor,
        currency: "PKR",
        updatedAt: nowIso,
      };
      if (accountId === intent.receiverUid) {
        const obligations = { ...hostObligations };
        const obligationTotal = Object.values(obligations).reduce((sum, amount) => sum + amount, 0);
        const legacyOutstanding = existingFields?.legacyPenaltyOutstandingMinor ??
          Math.max(0, penaltyOutstandingMinor - obligationTotal);
        if (!Number.isSafeInteger(legacyOutstanding) || legacyOutstanding < 0 ||
            legacyOutstanding + obligationTotal !== penaltyOutstandingMinor) {
          throw new Error("Host penalty ledger does not reconcile to the aggregate outstanding amount.");
        }
        let remainingCredit = creditMinor;
        const legacyRecovery = Math.min(remainingCredit, legacyOutstanding);
        remainingCredit -= legacyRecovery;
        recoverable += legacyRecovery;
        if (legacyRecovery > 0) {
          penaltyRecoveryEntries.push({ roomId: null, amountMinor: legacyRecovery, source: "legacy" });
        }
        let nextLegacyOutstanding = legacyOutstanding - legacyRecovery;
        for (const obligationRoomId of obligationRoomIds.sort()) {
          if (remainingCredit <= 0) break;
          const currentObligation = obligations[obligationRoomId] ?? 0;
          if (currentObligation <= 0) continue;
          const settlementName = documentName(projectId, "premium_session_settlements", obligationRoomId);
          const settlement = decodeDocument(obligationSettlements.get(settlementName));
          if (!settlement || settlement.hostUid !== intent.receiverUid ||
              settlement.roomId !== obligationRoomId ||
              settlement.penaltyOutstandingMinor !== currentObligation) {
            throw new Error("A per-session penalty obligation has no matching settlement record.");
          }
          const recoveredForRoom = Math.min(remainingCredit, currentObligation);
          const nextRoomOutstanding = currentObligation - recoveredForRoom;
          remainingCredit -= recoveredForRoom;
          recoverable += recoveredForRoom;
          if (recoveredForRoom > 0) {
            penaltyRecoveryEntries.push({
              roomId: obligationRoomId,
              amountMinor: recoveredForRoom,
              source: "session",
            });
          }
          if (nextRoomOutstanding === 0) delete obligations[obligationRoomId];
          else obligations[obligationRoomId] = nextRoomOutstanding;
          writes.push(updateWrite(
            settlementName,
            {
              penaltyOutstandingMinor: nextRoomOutstanding,
              penaltyRecoveredMinor: (settlement.penaltyRecoveredMinor ?? 0) + recoveredForRoom,
              penaltyLastRecoveredAt: nowIso,
            },
            true,
            ["penaltyOutstandingMinor", "penaltyRecoveredMinor", "penaltyLastRecoveredAt"],
          ));
        }
        totalPenaltyRecoveryMinor += recoverable;
        fields.balanceMinor = balanceMinor + creditMinor - recoverable;
        fields.penaltyOutstandingMinor = penaltyOutstandingMinor - recoverable;
        fields.penaltyObligations = obligations;
        fields.legacyPenaltyOutstandingMinor = nextLegacyOutstanding;
      }
      if (!Number.isSafeInteger(fields.balanceMinor) || fields.balanceMinor < 0 ||
          !Number.isSafeInteger(fields.penaltyOutstandingMinor) || fields.penaltyOutstandingMinor < 0 ||
          !Number.isSafeInteger(totalPenaltyRecoveryMinor)) {
        throw new Error("Revenue account totals exceed the safe integer limit.");
      }
      if (existing) {
        writes.push(updateWrite(accountName, fields, true));
      } else {
        writes.push(createWrite(accountName, fields));
      }
    }

    // Every recovered penalty is credited to the separate HUM LIVE Reward &
    // Penalty Fund in the same transaction as the host credit recovery.
    if (totalPenaltyRecoveryMinor > 0) {
      const recordedRecoveryTotal = penaltyRecoveryEntries.reduce(
        (sum, entry) => sum + entry.amountMinor, 0,
      );
      if (!Number.isSafeInteger(recordedRecoveryTotal) ||
          recordedRecoveryTotal !== totalPenaltyRecoveryMinor) {
        throw new Error("Premium penalty recovery ledger does not reconcile.");
      }
      const fundFields = decodeDocument(fundDocument);
      const fundBalance = fundFields?.balanceMinor ?? 0;
      if (!Number.isSafeInteger(fundBalance) || fundBalance < 0 ||
          !Number.isSafeInteger(fundBalance + totalPenaltyRecoveryMinor)) {
        throw new Error("Premium Reward & Penalty Fund balance is invalid.");
      }
      const nextFundFields = {
        balanceMinor: fundBalance + totalPenaltyRecoveryMinor,
        currency: "PKR",
        updatedAt: nowIso,
      };
      writes.push(fundDocument
        ? updateWrite(fundName, nextFundFields, true)
        : createWrite(fundName, nextFundFields));
      penaltyRecoveryEntries.forEach((entry, index) => {
        const recoveryId = `premium_penalty_recovery_${transactionId}_${index}`;
        writes.push(createWrite(documentName(projectId, "revenue_ledger", recoveryId), {
          transactionId: recoveryId,
          sourceTransactionId: transactionId,
          accountId: PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID,
          recipient: "premiumPenaltyRewardFund",
          sourceUid: intent.receiverUid,
          roomId: entry.roomId,
          amountMinor: entry.amountMinor,
          recoverySource: entry.source,
          currency: "PKR",
          type: "premium_early_end_penalty_recovery",
          createdAt: nowIso,
        }));
      });
    }

    const createdAt = new Date().toISOString();
    const result = {
      transactionId,
      giftId: intent.giftId,
      giftName: intent.giftName,
      coinPrice: intent.coinPrice,
      senderUid,
      receiverUid: intent.receiverUid,
      roomId: intent.roomId,
      remainingCoinBalance: senderBalance - intent.coinPrice,
      grossAmountMinor: allocation.grossAmountMinor,
      currency: "PKR",
      status: "completed",
    };

    const walletTransactionName = documentName(projectId, "wallet_transactions", transactionId);
    const giftTransactionName = documentName(projectId, "gift_transactions", transactionId);
    const idempotencyRecordName = idempotencyName;

    writes.push(createWrite(walletTransactionName, {
      type: "gift",
      status: "completed",
      senderUid,
      receiverUid: intent.receiverUid,
      coinAmount: intent.coinPrice,
      grossAmountMinor: allocation.grossAmountMinor,
      currency: "PKR",
      referenceId: transactionId,
      createdAt,
    }));
    writes.push(createWrite(giftTransactionName, {
      transactionId,
      senderUid,
      receiverUid: intent.receiverUid,
      roomId: intent.roomId,
      giftId: intent.giftId,
      giftName: intent.giftName,
      coinPrice: intent.coinPrice,
      agencyId,
      agencyOwnerUid,
      membershipVersion,
      revenueShareConfigVersion: allocation.configVersion,
      revenueAllocation: allocation,
      createdAt,
    }));

    for (const entry of ledgerEntries) {
      const entryName = documentName(projectId, "revenue_ledger", entry.id);
      writes.push(createWrite(entryName, {
        ...entry,
        createdAt,
      }));
    }

    writes.push(createWrite(idempotencyRecordName, {
      userId: senderUid,
      operation: "gift",
      keyHash,
      requestHash,
      transactionId,
      result,
      createdAt,
    }));

    await commitFirestoreTransaction(env, accessToken, transactionToken, writes);
    return { ...result, alreadyProcessed: false };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}
