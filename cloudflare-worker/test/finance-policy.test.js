import test from "node:test";
import assert from "node:assert/strict";
import {
  APPROVED_GIFT_CATALOG,
  APPLICATION_FUND_ACCOUNT_ID,
  PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID,
  buildGiftRevenueLedgerEntries,
  calculateRevenueAllocation,
  validateGiftIntent,
} from "../src/finance-policy.js";

const key = "gift-request-000001";

test("server gift catalog keeps the approved minimum and exact price tiers", () => {
  const prices = Object.values(APPROVED_GIFT_CATALOG).map((gift) => gift.coinPrice);
  assert.equal(Math.min(...prices), 10);
  assert.ok(prices.every((price) => price >= 10));
  for (const price of [
    10, 20, 30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900,
    1000, 1500, 2000, 3000, 4000, 5000, 6000, 7000, 8000, 9000,
    10000, 15000, 20000,
  ]) {
    assert.ok(prices.includes(price), `missing approved gift tier ${price}`);
  }
});

test("gift intent derives recipient and price from the active room and server catalog", () => {
  const intent = validateGiftIntent({
    senderUid: "sender-1",
    giftId: "rose",
    idempotencyKey: key,
    room: { roomId: "room-1", hostUid: "host-1", status: "live" },
  });
  assert.deepEqual(intent, {
    senderUid: "sender-1",
    receiverUid: "host-1",
    roomId: "room-1",
    giftId: "rose",
    giftName: "Rose",
    coinPrice: 20,
    idempotencyKey: key,
  });
});

test("gift intent rejects inactive rooms, self-gifts, unknown gifts and bad keys", () => {
  const base = {
    senderUid: "sender-1",
    giftId: "rose",
    idempotencyKey: key,
    room: { roomId: "room-1", hostUid: "host-1", status: "live" },
  };
  assert.throws(() => validateGiftIntent({
    ...base, room: { ...base.room, status: "ended" },
  }), /not active/);
  assert.throws(() => validateGiftIntent({
    ...base, room: { ...base.room, hostUid: "sender-1" },
  }), /yourself/);
  assert.throws(() => validateGiftIntent({ ...base, giftId: "unapproved" }), /not found/);
  assert.throws(() => validateGiftIntent({ ...base, idempotencyKey: "short" }), /16 to 128/);
});

test("approved split is 50/10/20/20 and exactly balanced", () => {
  const allocation = calculateRevenueAllocation({
    grossAmountMinor: 10000,
    agencyOwnerUid: "agency-1",
  });
  assert.deepEqual(allocation, {
    grossAmountMinor: 10000,
    streamerAmountMinor: 5000,
    agencyOwnerAmountMinor: 1000,
    superOwnerAmountMinor: 2000,
    applicationFundAmountMinor: 2000,
    configVersion: 1,
  });
});

test("without an agency owner the unused ten percent goes to the Application Fund", () => {
  const allocation = calculateRevenueAllocation({ grossAmountMinor: 10000 });
  assert.equal(allocation.streamerAmountMinor, 5000);
  assert.equal(allocation.agencyOwnerAmountMinor, 0);
  assert.equal(allocation.superOwnerAmountMinor, 2000);
  assert.equal(allocation.applicationFundAmountMinor, 3000);
});

test("streamer and agency owner receive distinct ledger entries for the same UID", () => {
  const allocation = calculateRevenueAllocation({
    grossAmountMinor: 10000,
    agencyOwnerUid: "same-user",
  });
  const entries = buildGiftRevenueLedgerEntries({
    transactionId: "gift-1",
    streamerUid: "same-user",
    agencyOwnerUid: "same-user",
    superOwnerUid: "owner-1",
    allocation,
  });
  const sameUser = entries.filter((entry) => entry.accountId === "same-user");
  assert.deepEqual(sameUser.map((entry) => entry.recipient), ["streamer", "agencyOwner"]);
  assert.deepEqual(sameUser.map((entry) => entry.amountMinor), [5000, 1000]);
  assert.equal(entries.reduce((sum, entry) => sum + entry.amountMinor, 0), 10000);
  assert.equal(entries.at(-1).accountId, APPLICATION_FUND_ACCOUNT_ID);
});

test("no-agency ledger omits agency entry and preserves the fund allocation", () => {
  const allocation = calculateRevenueAllocation({ grossAmountMinor: 10000 });
  const entries = buildGiftRevenueLedgerEntries({
    transactionId: "gift-no-agency",
    streamerUid: "streamer-1",
    superOwnerUid: "owner-1",
    allocation,
  });
  assert.equal(entries.some((entry) => entry.recipient === "agencyOwner"), false);
  assert.equal(entries.find((entry) => entry.recipient === "applicationFund").amountMinor, 3000);
});

test("allocation rejects unsafe amounts and invalid share configurations", () => {
  assert.throws(() => calculateRevenueAllocation({ grossAmountMinor: Number.MAX_SAFE_INTEGER + 1 }), /safe integer/);
  assert.throws(() => calculateRevenueAllocation({
    grossAmountMinor: 100,
    config: { streamerBasisPoints: 5000, agencyOwnerBasisPoints: 1000,
      superOwnerBasisPoints: 2000, applicationFundBasisPoints: 1999, version: 1 },
  }), /invalid/);
});

test("ledger rejects an unbalanced allocation", () => {
  assert.throws(() => buildGiftRevenueLedgerEntries({
    transactionId: "gift-bad",
    streamerUid: "streamer-1",
    superOwnerUid: "owner-1",
    allocation: {
      grossAmountMinor: 100,
      streamerAmountMinor: 50,
      agencyOwnerAmountMinor: 0,
      superOwnerAmountMinor: 20,
      applicationFundAmountMinor: 20,
      configVersion: 1,
    },
  }), /unbalanced/);
});


test("Premium penalty proceeds have a dedicated fund, separate from regular revenue funds", () => {
  assert.equal(PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID, "HUM-LIVE-PREMIUM-PENALTY-REWARD-FUND");
  assert.notEqual(PREMIUM_PENALTY_REWARD_FUND_ACCOUNT_ID, APPLICATION_FUND_ACCOUNT_ID);
});
