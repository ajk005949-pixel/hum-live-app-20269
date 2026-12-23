import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { sendGiftTransaction } from "../src/gift-transaction-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});

const env = {
  FIREBASE_PROJECT_ID: "hum-live-test",
  SUPER_OWNER_UID: "super-owner",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: "hum-live-test",
    client_email: "worker-test@hum-live-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};

function firestoreFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => {
    if (typeof value === "string") return [key, { stringValue: value }];
    if (typeof value === "number") return [key, { integerValue: String(value) }];
    if (typeof value === "boolean") return [key, { booleanValue: value }];
    if (value === null) return [key, { nullValue: null }];
    if (typeof value === "object") {
      return [key, { mapValue: { fields: firestoreFields(value) } }];
    }
    throw new TypeError("Unsupported test value.");
  }));
}

function makeFirestoreHarness({
  senderBalance = 100,
  senderUid = "sender-user",
  hostUid = "streamer-user",
  membership = null,
  agency = null,
  idempotencyResult = null,
  idempotencyRequestHash = null,
  premiumEntryEnabled = false,
  premiumStartedAt = null,
  sessionHostEarningsMinor = 0,
  streamerRevenueAccount = null,
} = {}) {
  const project = env.FIREBASE_PROJECT_ID;
  const prefix = `projects/${project}/databases/(default)/documents/`;
  const documents = new Map();
  const name = (collection, id) => `${prefix}${collection}/${id}`;
  documents.set(name("live_rooms", "room-1"), {
    hostUid,
    roomId: "room-1",
    status: "live",
    premiumEntryEnabled,
    ...(premiumStartedAt ? { premiumStartedAt } : {}),
    sessionHostEarningsMinor,
  });
  if (streamerRevenueAccount) {
    documents.set(name("revenue_accounts", hostUid), streamerRevenueAccount);
    for (const [obligationRoomId, amount] of Object.entries(streamerRevenueAccount.penaltyObligations || {})) {
      documents.set(name("premium_session_settlements", obligationRoomId), {
        roomId: obligationRoomId, hostUid, penaltyOutstandingMinor: amount,
        penaltyRecoveredMinor: 0,
      });
    }
  }
  documents.set(name("wallet_accounts", senderUid), {
    coinBalance: senderBalance,
    totalCoinsSpent: 0,
  });
  if (membership) documents.set(name("agency_members", hostUid), membership);
  if (agency && membership?.agencyId) {
    documents.set(name("agencies", membership.agencyId), agency);
  }
  if (idempotencyResult) {
    const keyHash = idempotencyResult.keyHash;
    documents.set(name("wallet_idempotency", keyHash), {
      result: idempotencyResult.result,
      ...(idempotencyRequestHash ? { requestHash: idempotencyRequestHash } : {}),
    });
  }

  let committedWrites = null;
  let rollbackCount = 0;
  const originalFetch = globalThis.fetch;

  globalThis.fetch = async (url, options = {}) => {
    if (url === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-google-token" });
    }
    if (url.endsWith(":beginTransaction")) {
      return Response.json({ transaction: "test-transaction" });
    }
    if (url.endsWith("/documents:batchGet")) {
      const request = JSON.parse(options.body);
      const results = request.documents.map((documentName) => {
        const path = documentName.slice(prefix.length);
        const [collection, id] = path.split("/");
        const value = documents.get(name(collection, id));
        if (!value) return { missing: documentName };
        return { found: { name: documentName, fields: firestoreFields(value) } };
      });
      return new Response(JSON.stringify(results), {
        headers: { "content-type": "application/json" },
      });
    }
    if (url.endsWith(":commit")) {
      committedWrites = JSON.parse(options.body).writes;
      return Response.json({ writeResults: committedWrites.map(() => ({})) });
    }
    if (url.endsWith(":rollback")) {
      rollbackCount += 1;
      return Response.json({});
    }
    throw new Error(`Unexpected fetch URL: ${url}`);
  };

  return {
    restore() { globalThis.fetch = originalFetch; },
    get committedWrites() { return committedWrites; },
    get rollbackCount() { return rollbackCount; },
  };
}

test("gift transaction debits coins and writes balanced no-agency revenue entries atomically", async () => {
  const harness = makeFirestoreHarness();
  try {
    const result = await sendGiftTransaction({
      uid: "sender-user",
      roomId: "room-1",
      giftId: "rose",
      idempotencyKey: "gift-request-000001",
      env,
    });
    assert.equal(result.status, "completed");
    assert.equal(result.coinPrice, 20);
    assert.equal(result.remainingCoinBalance, 80);
    assert.equal(result.grossAmountMinor, 400);
    assert.equal(harness.rollbackCount, 0);

    const writes = harness.committedWrites;
    assert.ok(writes);
    const walletWrite = writes.find((write) =>
      write.update?.name.endsWith("/wallet_accounts/sender-user"));
    assert.equal(walletWrite.update.fields.coinBalance.integerValue, "80");
    assert.equal(walletWrite.update.fields.totalCoinsSpent.integerValue, "20");

    const ledgerWrites = writes.filter((write) =>
      write.update?.name.includes("/revenue_ledger/"));
    assert.equal(ledgerWrites.length, 3);
    const amounts = ledgerWrites.map((write) =>
      Number(write.update.fields.amountMinor.integerValue)).sort((a, b) => a - b);
    assert.deepEqual(amounts, [80, 120, 200]);
    assert.equal(amounts.reduce((sum, value) => sum + value, 0), 400);
    assert.ok(writes.some((write) =>
      write.update?.name.includes("/wallet_idempotency/")));
  } finally {
    harness.restore();
  }
});

test("approved agency membership receives its separate ten-percent ledger share", async () => {
  const harness = makeFirestoreHarness({
    membership: { status: "approved", agencyId: "agency-1", version: 3 },
    agency: { ownerUid: "agency-owner" },
  });
  try {
    const result = await sendGiftTransaction({
      uid: "sender-user",
      roomId: "room-1",
      giftId: "rose",
      idempotencyKey: "gift-request-000002",
      env,
    });
    assert.equal(result.status, "completed");
    const ledgerWrites = harness.committedWrites.filter((write) =>
      write.update?.name.includes("/revenue_ledger/"));
    assert.equal(ledgerWrites.length, 4);
    const agencyEntry = ledgerWrites.find((write) =>
      write.update.fields.recipient.stringValue === "agencyOwner");
    assert.equal(agencyEntry.update.fields.accountId.stringValue, "agency-owner");
    assert.equal(agencyEntry.update.fields.amountMinor.integerValue, "40");
  } finally {
    harness.restore();
  }
});

test("insufficient balance never commits wallet or revenue writes", async () => {
  const harness = makeFirestoreHarness({ senderBalance: 10 });
  try {
    await assert.rejects(
      sendGiftTransaction({
        uid: "sender-user",
        roomId: "room-1",
        giftId: "rose",
        idempotencyKey: "gift-request-000003",
        env,
      }),
      (error) => error.status === 409,
    );
    assert.equal(harness.committedWrites, null);
    assert.equal(harness.rollbackCount, 1);
  } finally {
    harness.restore();
  }
});

test("self-gifting is rejected before any financial write", async () => {
  const harness = makeFirestoreHarness({
    senderUid: "streamer-user",
    hostUid: "streamer-user",
  });
  try {
    await assert.rejects(
      sendGiftTransaction({
        uid: "streamer-user",
        roomId: "room-1",
        giftId: "rose",
        idempotencyKey: "gift-request-000004",
        env,
      }),
      (error) => error.status === 400,
    );
    assert.equal(harness.committedWrites, null);
    assert.equal(harness.rollbackCount, 1);
  } finally {
    harness.restore();
  }
});

test("repeated idempotency key returns the prior result without committing twice", async () => {
  const keyHash = "a".repeat(64);
  const previousResult = {
    transactionId: "gift_existing",
    giftId: "rose",
    coinPrice: 20,
    status: "completed",
  };
  const harness = makeFirestoreHarness({
    idempotencyResult: { keyHash, result: previousResult },
  });
  try {
    // The service hashes the sender UID and key; use a matching key hash in
    // the mocked Firestore document by observing the first deterministic run.
    harness.restore();
    const firstHarness = makeFirestoreHarness();
    const originalFetch = globalThis.fetch;
    let generatedHash;
    globalThis.fetch = async (url, options = {}) => {
      if (url === "https://oauth2.googleapis.com/token") {
        return Response.json({ access_token: "test-google-token" });
      }
      if (url.endsWith(":beginTransaction")) {
        return Response.json({ transaction: "test-transaction" });
      }
      if (url.endsWith("/documents:batchGet")) {
        const request = JSON.parse(options.body);
        const idem = request.documents.find((documentName) =>
          documentName.includes("/wallet_idempotency/"));
        if (idem) {
          generatedHash = idem.split("/").pop();
          return new Response(JSON.stringify(request.documents.map((documentName) =>
            documentName === idem
              ? { found: { name: idem, fields: firestoreFields({ result: previousResult }) } }
              : documentName.includes("/live_rooms/")
                ? { found: { name: documentName, fields: firestoreFields({ hostUid: "streamer-user", roomId: "room-1", status: "live" }) } }
                : documentName.includes("/wallet_accounts/")
                  ? { found: { name: documentName, fields: firestoreFields({ coinBalance: 100, totalCoinsSpent: 0 }) } }
                  : { missing: documentName }
          )), { headers: { "content-type": "application/json" } });
        }
        return new Response(JSON.stringify(request.documents.map((documentName) => ({
          missing: documentName,
        }))));
      }
      if (url.endsWith(":rollback")) return Response.json({});
      if (url.endsWith(":commit")) throw new Error("Duplicate request must not commit.");
      throw new Error(`Unexpected fetch URL: ${url}`);
    };
    const result = await sendGiftTransaction({
      uid: "sender-user",
      roomId: "room-1",
      giftId: "rose",
      idempotencyKey: "gift-request-000005",
      env,
    });
    assert.deepEqual(result, { ...previousResult, alreadyProcessed: true });
    assert.ok(generatedHash);
    globalThis.fetch = originalFetch;
    firstHarness.restore();
  } finally {
    harness.restore();
  }
});


test("reusing an idempotency key for a different gift intent is rejected", async () => {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode("sender-user:gift-request-000006"),
  );
  const keyHash = Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0"),
  ).join("");
  const requestDigest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(JSON.stringify({ roomId: "room-1", giftId: "heart" })),
  );
  const priorRequestHash = Array.from(new Uint8Array(requestDigest), (byte) =>
    byte.toString(16).padStart(2, "0"),
  ).join("");
  const harness = makeFirestoreHarness({
    idempotencyResult: {
      keyHash,
      result: { transactionId: "gift_existing", status: "completed" },
    },
    idempotencyRequestHash: priorRequestHash,
  });

  try {
    await assert.rejects(
      sendGiftTransaction({
        uid: "sender-user",
        roomId: "room-1",
        giftId: "rose",
        idempotencyKey: "gift-request-000006",
        env,
      }),
      (error) => error.status === 409,
    );
    assert.equal(harness.committedWrites, null);
    assert.equal(harness.rollbackCount, 1);
  } finally {
    harness.restore();
  }
});


test("Premium gifts accrue host session earnings and recover outstanding penalty from later credits", async () => {
  const harness = makeFirestoreHarness({
    premiumEntryEnabled: true,
    premiumStartedAt: "2026-01-01T00:00:00.000Z",
    sessionHostEarningsMinor: 100,
    streamerRevenueAccount: { balanceMinor: 1000, penaltyOutstandingMinor: 50 },
  });
  try {
    const result = await sendGiftTransaction({
      uid: "sender-user",
      roomId: "room-1",
      giftId: "rose",
      idempotencyKey: "gift-request-000007",
      env,
    });
    assert.equal(result.status, "completed");
    const writes = harness.committedWrites;
    const roomWrite = writes.find((write) =>
      write.update?.name.endsWith("/live_rooms/room-1"));
    assert.equal(roomWrite.update.fields.sessionHostEarningsMinor.integerValue, "200");
    const hostAccountWrite = writes.find((write) =>
      write.update?.name.endsWith("/revenue_accounts/streamer-user"));
    assert.equal(hostAccountWrite.update.fields.balanceMinor.integerValue, "1150");
    assert.equal(hostAccountWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
    const fundWrite = writes.find((write) =>
      write.update?.name.endsWith("/revenue_accounts/HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND"));
    assert.equal(fundWrite.update.fields.balanceMinor.integerValue, "50");
    const fundLedger = writes.find((write) =>
      write.update?.name.includes("/revenue_ledger/premium_penalty_recovery_"));
    assert.equal(fundLedger.update.fields.amountMinor.integerValue, "50");
  } finally {
    harness.restore();
  }
});

test("later Premium gift credits recover the matching room-level obligation and update its settlement", async () => {
  const harness = makeFirestoreHarness({
    streamerRevenueAccount: {
      balanceMinor: 1000,
      penaltyOutstandingMinor: 50,
      penaltyObligations: { "prior-room": 50 },
    },
  });
  try {
    await sendGiftTransaction({
      uid: "sender-user",
      roomId: "room-1",
      giftId: "rose",
      idempotencyKey: "gift-request-000008",
      env,
    });
    const writes = harness.committedWrites;
    const hostAccountWrite = writes.find((write) =>
      write.update?.name.endsWith("/revenue_accounts/streamer-user"));
    assert.equal(hostAccountWrite.update.fields.balanceMinor.integerValue, "1150");
    assert.equal(hostAccountWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
    assert.deepEqual(hostAccountWrite.update.fields.penaltyObligations.mapValue.fields, {});
    const settlementWrite = writes.find((write) =>
      write.update?.name.endsWith("/premium_session_settlements/prior-room"));
    assert.equal(settlementWrite.update.fields.penaltyOutstandingMinor.integerValue, "0");
    assert.equal(settlementWrite.update.fields.penaltyRecoveredMinor.integerValue, "50");
    const fundWrite = writes.find((write) =>
      write.update?.name.endsWith("/revenue_accounts/HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND"));
    assert.equal(fundWrite.update.fields.balanceMinor.integerValue, "50");
  } finally {
    harness.restore();
  }
});
