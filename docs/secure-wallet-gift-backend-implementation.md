# HUM LIVE Secure Wallet and Gift Backend

## Scope

This implementation replaces client-side demo balances and in-memory gift records with authenticated, durable, server-authoritative transactions. No client may directly credit coins, deduct gifts, create earnings, or approve withdrawals.

## Approved business rules

- Coin conversion: PKR 1 = 5 coins.
- Recharge presets: PKR 100, 300, 500, 750, 1,000, 2,000, 5,000 and 10,000. Larger amounts use a validated custom amount.
- Gift minimum: 10 coins. Approved tiers include 10 (two designs), 20 (two designs), 30 (one or two designs), 50, 100, 200, every 100 coins from 300 through 1,000, then 1,500 and 2,000.
- Gift revenue allocation: 50% streamer, 10% agency owner, 20% Super Owner, 20% Application Fund.
- Unused Application Fund balance rolls forward. Application expenses and owner-profit transfers must be separately authorized and ledgered.
- Premium Live Room entry pricing remains separate from Profile Premium Membership.

## Required transaction guarantees

1. Firebase ID token is verified on the trusted backend; the acting UID is taken only from the verified token.
2. Gift ID, active status, price, room status, host UID, agency owner UID, and current revenue-share configuration are loaded from trusted server-side records. Client-supplied prices and recipient roles are ignored.
3. Gift send uses a Firestore transaction with reads before writes. It checks sufficient sender balance and writes the sender debit, receiver earning/coin credit, four separate revenue ledger entries, gift history, and an idempotency record atomically.
4. A caller-provided idempotency key is scoped to the authenticated sender. Replays return the original result and cannot debit twice.
5. All amounts use integer minor units / integer coins. The four allocation entries must sum exactly to the gross amount; rounding remainder is assigned to the Application Fund.
6. No real withdrawal or recharge is marked complete without a verified payment-provider callback or an authorized administrative action. A client request alone never credits coins or transfers money.
7. Firestore rules deny direct client writes to wallet balances, revenue ledgers, payment confirmations, and administrative records.

## Proposed Firestore collections

- `wallets/{uid}`: coinBalance, totalSpentCoins, totalEarnedCoins, withdrawableBalanceMinor, currency, updatedAt.
- `gift_catalog/{giftId}`: name, coinPrice, isActive, design metadata.
- `live_rooms/{roomId}`: existing live room data; hostUid and status are authoritative.
- `gift_transactions/{transactionId}`: senderId, receiverId, roomId, giftId, coinPrice, createdAt, idempotencyKey.
- `wallet_transactions/{transactionId}`: accountId, type, coinDelta, amountMinor, referenceId, createdAt.
- `revenue_ledger/{entryId}`: transactionId, accountId, recipient, type, amountMinor, currency, configVersion, createdAt.
- `revenue_share_configs/{version}`: approved basis-point configuration and audit metadata.
- `application_fund_periods/{periodId}`: opening balance, credits, approved expenses, closing balance.
- `owner_profit_transfers/{transferId}`: separate approval and record; never an implicit payout.

Before implementation, existing production document shapes must be reconciled with these proposed fields rather than overwritten or migrated blindly.

## External configuration required before live financial writes

- A dedicated Firebase service account with least-privilege Firestore access, stored only as Cloudflare Worker secrets (never in Flutter, GitHub source, or chat).
- Firebase project ID and deployed Worker origin.
- Firestore security rules deployed and tested to prevent client-side financial writes.
- Payment-provider credentials and verified webhook configuration before real-money recharge or payout can be enabled.

## Delivery sequence

- [ ] Inspect existing Firestore document shapes and role/agency ownership records.
- [ ] Add and test server-side Firebase service-account authentication and Firestore transaction helpers.
- [ ] Implement idempotent gift-send endpoint and four-way ledger posting.
- [ ] Connect Flutter gift and wallet screens to authenticated endpoints; remove all fake demo balances.
- [ ] Add rules tests and backend unit/integration tests.
- [ ] Run Cloudflare dry-run, Flutter tests, and APK build.
- [ ] Deploy only after secrets, rules, and end-to-end checks are confirmed.

This document is an implementation contract, not a claim that financial endpoints are already deployed or active.
