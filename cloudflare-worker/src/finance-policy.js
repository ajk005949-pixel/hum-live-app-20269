/**
 * Server-side finance policy for HUM LIVE.
 *
 * This module is deliberately pure: it validates gift intent and calculates
 * immutable revenue allocations. It does not read balances, authenticate
 * users, write Firestore documents, or move money. Those operations must be
 * performed atomically by the trusted Worker endpoint.
 */

export const APPLICATION_FUND_ACCOUNT_ID = "HUM-LIVE-APPLICATION-FUND";

export const APPROVED_GIFT_CATALOG = Object.freeze({
  lollipop: Object.freeze({ name: "Lollipop", coinPrice: 10 }),
  tiny_flower: Object.freeze({ name: "Tiny Flower", coinPrice: 10 }),
  rose: Object.freeze({ name: "Rose", coinPrice: 20 }),
  mini_heart: Object.freeze({ name: "Mini Heart", coinPrice: 20 }),
  tulip: Object.freeze({ name: "Tulip", coinPrice: 30 }),
  star: Object.freeze({ name: "Shining Star", coinPrice: 30 }),
  bouquet: Object.freeze({ name: "Flower Bouquet", coinPrice: 50 }),
  heart: Object.freeze({ name: "Love Heart", coinPrice: 100 }),
  ring: Object.freeze({ name: "Diamond Ring", coinPrice: 200 }),
  teddy: Object.freeze({ name: "Teddy Bear", coinPrice: 300 }),
  cake: Object.freeze({ name: "Celebration Cake", coinPrice: 400 }),
  music_box: Object.freeze({ name: "Music Box", coinPrice: 500 }),
  swan: Object.freeze({ name: "Royal Swan", coinPrice: 600 }),
  sports_bike: Object.freeze({ name: "Sports Bike", coinPrice: 700 }),
  yacht: Object.freeze({ name: "Luxury Yacht", coinPrice: 800 }),
  royal_crown: Object.freeze({ name: "Royal Crown", coinPrice: 900 }),
  diamond: Object.freeze({ name: "Diamond", coinPrice: 1000 }),
  phoenix: Object.freeze({ name: "Golden Phoenix", coinPrice: 1500 }),
  super_car: Object.freeze({ name: "Super Car", coinPrice: 2000 }),
  golden_lion: Object.freeze({ name: "Golden Lion", coinPrice: 3000 }),
  royal_palace: Object.freeze({ name: "Royal Palace", coinPrice: 4000 }),
  dragon: Object.freeze({ name: "Golden Dragon", coinPrice: 5000 }),
  private_jet: Object.freeze({ name: "Private Jet", coinPrice: 6000 }),
  galaxy: Object.freeze({ name: "Galaxy", coinPrice: 7000 }),
  royal_ship: Object.freeze({ name: "Royal Ship", coinPrice: 8000 }),
  golden_unicorn: Object.freeze({ name: "Golden Unicorn", coinPrice: 9000 }),
  world_crown: Object.freeze({ name: "World Crown", coinPrice: 10000 }),
  eternal_love: Object.freeze({ name: "Eternal Love", coinPrice: 15000 }),
  hum_royal_universe: Object.freeze({ name: "HUM Royal Universe", coinPrice: 20000 }),
  // Planned category expansion. These remain server-disabled until prices are finalized.
  kiss: Object.freeze({ name: "Kiss", coinPrice: 20, active: false }),
  coffee: Object.freeze({ name: "Coffee", coinPrice: 20, active: false }),
  ice_cream: Object.freeze({ name: "Ice Cream", coinPrice: 30, active: false }),
  chocolate: Object.freeze({ name: "Chocolate", coinPrice: 30, active: false }),
  balloon: Object.freeze({ name: "Balloon", coinPrice: 50, active: false }),
  love_gift: Object.freeze({ name: "Love Gift", coinPrice: 100, active: false }),
  gift_box: Object.freeze({ name: "Gift Box", coinPrice: 200, active: false }),
  lucky_star: Object.freeze({ name: "Lucky Star", coinPrice: 300, active: false }),
  four_leaf_clover: Object.freeze({ name: "Four Leaf Clover", coinPrice: 300, active: false }),
  magic_ball: Object.freeze({ name: "Magic Ball", coinPrice: 500, active: false }),
  mystery_box: Object.freeze({ name: "Mystery Box", coinPrice: 500, active: false }),
  lucky_wheel: Object.freeze({ name: "Lucky Wheel", coinPrice: 1000, active: false }),
  treasure_chest: Object.freeze({ name: "Treasure Chest", coinPrice: 1000, active: false }),
  golden_fortune: Object.freeze({ name: "Golden Fortune", coinPrice: 2000, active: false }),
  jackpot_gift: Object.freeze({ name: "Jackpot Gift", coinPrice: 2000, active: false }),
  cute_bracelet: Object.freeze({ name: "Cute Bracelet", coinPrice: 300, active: false }),
  heart_bracelet: Object.freeze({ name: "Heart Bracelet", coinPrice: 500, active: false }),
  diamond_bracelet: Object.freeze({ name: "Diamond Bracelet", coinPrice: 3000, active: false }),
  royal_bracelet: Object.freeze({ name: "Royal Bracelet", coinPrice: 10000, active: false }),
  luxury_watch: Object.freeze({ name: "Luxury Watch", coinPrice: 3000, active: false }),
  handbag: Object.freeze({ name: "Luxury Handbag", coinPrice: 10000, active: false }),
  sports_car: Object.freeze({ name: "Sports Car", coinPrice: 5000, active: false }),
  helicopter: Object.freeze({ name: "Helicopter", coinPrice: 10000, active: false }),
  luxury_mansion: Object.freeze({ name: "Luxury Mansion", coinPrice: 30000, active: false }),
  golden_throne: Object.freeze({ name: "Golden Throne", coinPrice: 50000, active: false }),
  royal_tiara: Object.freeze({ name: "Royal Tiara", coinPrice: 10, active: false }),
  luxury_perfume: Object.freeze({ name: "Luxury Perfume", coinPrice: 10, active: false }),
  golden_dragon: Object.freeze({ name: "Golden Dragon", coinPrice: 100000, active: false }),
  royal_phoenix: Object.freeze({ name: "Royal Phoenix", coinPrice: 100000, active: false }),
  diamond_castle: Object.freeze({ name: "Diamond Castle", coinPrice: 200000, active: false }),
  king_of_hum_live: Object.freeze({ name: "King of HUM LIVE", coinPrice: 500000, active: false }),
});

const DEFAULT_REVENUE_SHARES = Object.freeze({
  streamerBasisPoints: 5000,
  agencyOwnerBasisPoints: 1000,
  superOwnerBasisPoints: 2000,
  applicationFundBasisPoints: 2000,
  version: 1,
});

function requireNonEmptyString(value, field) {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new TypeError(`${field} is required.`);
  }
  return value.trim();
}

/**
 * Validate client-supplied gift intent against server-owned room/catalog data.
 * The receiver is always derived from room.hostUid, never accepted from client.
 */
export function validateGiftIntent({
  senderUid,
  giftId,
  idempotencyKey,
  room,
}) {
  const sender = requireNonEmptyString(senderUid, "senderUid");
  const giftKey = requireNonEmptyString(giftId, "giftId");
  const key = requireNonEmptyString(idempotencyKey, "idempotencyKey");

  if (!/^[A-Za-z0-9_-]{16,128}$/.test(key)) {
    throw new TypeError("idempotencyKey must contain 16 to 128 safe characters.");
  }
  if (!room || room.status !== "live") {
    throw new Error("Live room not found or not active.");
  }

  const receiverUid = requireNonEmptyString(room.hostUid, "room.hostUid");
  if (sender === receiverUid) {
    throw new Error("You cannot send a gift to yourself.");
  }

  const gift = APPROVED_GIFT_CATALOG[giftKey];
  if (!gift || gift.active === false) throw new Error("Gift not found or inactive.");

  return Object.freeze({
    senderUid: sender,
    receiverUid,
    roomId: requireNonEmptyString(room.roomId, "room.roomId"),
    giftId: giftKey,
    giftName: gift.name,
    coinPrice: gift.coinPrice,
    idempotencyKey: key,
  });
}

/**
 * Calculate exact integer-paisa revenue shares. Any missing agency share is
 * redirected to the Application Fund. BigInt prevents intermediate overflow.
 */
export function calculateRevenueAllocation({
  grossAmountMinor,
  agencyOwnerUid = null,
  config = DEFAULT_REVENUE_SHARES,
}) {
  if (!Number.isSafeInteger(grossAmountMinor) || grossAmountMinor <= 0) {
    throw new RangeError("grossAmountMinor must be a positive safe integer.");
  }

  const shares = [
    config?.streamerBasisPoints,
    config?.agencyOwnerBasisPoints,
    config?.superOwnerBasisPoints,
    config?.applicationFundBasisPoints,
  ];
  if (
    !Number.isSafeInteger(config?.version) ||
    config.version <= 0 ||
    shares.some((value) => !Number.isSafeInteger(value) || value < 0) ||
    shares.reduce((sum, value) => sum + value, 0) !== 10000
  ) {
    throw new TypeError("Revenue share configuration is invalid.");
  }

  if (agencyOwnerUid !== null &&
      (typeof agencyOwnerUid !== "string" || agencyOwnerUid.trim().length === 0)) {
    throw new TypeError("agencyOwnerUid must be null or a non-empty string.");
  }

  const gross = BigInt(grossAmountMinor);
  const portion = (basisPoints) => Number(
    (gross * BigInt(basisPoints)) / 10000n
  );
  const streamerAmountMinor = portion(config.streamerBasisPoints);
  const agencyOwnerAmountMinor = agencyOwnerUid === null
    ? 0
    : portion(config.agencyOwnerBasisPoints);
  const superOwnerAmountMinor = portion(config.superOwnerBasisPoints);
  const applicationFundAmountMinor =
    grossAmountMinor -
    streamerAmountMinor -
    agencyOwnerAmountMinor -
    superOwnerAmountMinor;

  return Object.freeze({
    grossAmountMinor,
    streamerAmountMinor,
    agencyOwnerAmountMinor,
    superOwnerAmountMinor,
    applicationFundAmountMinor,
    configVersion: config.version,
  });
}

/**
 * Produce separate deterministic ledger entries, including when the streamer
 * and agency owner happen to share the same UID.
 */
export function buildGiftRevenueLedgerEntries({
  transactionId,
  streamerUid,
  agencyOwnerUid = null,
  superOwnerUid,
  allocation,
  currency = "PKR",
}) {
  const transaction = requireNonEmptyString(transactionId, "transactionId");
  const streamer = requireNonEmptyString(streamerUid, "streamerUid");
  const owner = requireNonEmptyString(superOwnerUid, "superOwnerUid");
  const moneyCode = requireNonEmptyString(currency, "currency");

  if (!allocation || allocation.configVersion <= 0 ||
      allocation.grossAmountMinor <= 0 ||
      allocation.streamerAmountMinor < 0 ||
      allocation.agencyOwnerAmountMinor < 0 ||
      allocation.superOwnerAmountMinor < 0 ||
      allocation.applicationFundAmountMinor < 0 ||
      allocation.streamerAmountMinor +
        allocation.agencyOwnerAmountMinor +
        allocation.superOwnerAmountMinor +
        allocation.applicationFundAmountMinor !== allocation.grossAmountMinor) {
    throw new TypeError("Revenue allocation is invalid or unbalanced.");
  }
  if ((agencyOwnerUid === null) !== (allocation.agencyOwnerAmountMinor === 0)) {
    throw new TypeError("Agency owner mapping does not match the allocation.");
  }

  const entries = [
    ["streamer", streamer, allocation.streamerAmountMinor],
  ];
  if (agencyOwnerUid !== null) {
    entries.push([
      "agencyOwner",
      requireNonEmptyString(agencyOwnerUid, "agencyOwnerUid"),
      allocation.agencyOwnerAmountMinor,
    ]);
  }
  entries.push(
    ["superOwner", owner, allocation.superOwnerAmountMinor],
    ["applicationFund", APPLICATION_FUND_ACCOUNT_ID, allocation.applicationFundAmountMinor],
  );

  return Object.freeze(entries.map(([recipient, accountId, amountMinor]) =>
    Object.freeze({
      id: `${transaction}_${recipient}`,
      transactionId: transaction,
      accountId,
      recipient,
      amountMinor,
      currency: moneyCode,
      configVersion: allocation.configVersion,
    })
  ));
}
