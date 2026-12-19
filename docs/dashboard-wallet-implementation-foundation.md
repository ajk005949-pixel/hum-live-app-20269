# HUM LIVE Dashboard and Wallet implementation foundation

This work is isolated on `feat/dashboard-wallet-foundation`. It is based on the current live-chat branch and does not merge or deploy anything.

## Existing code verified

- `lib/screens/wallet_page.dart` already contains the wallet screen, PKR coin package presets (1 PKR = 5 coins), recharge/withdraw tabs, and payment method selection.
- Recharge is intentionally blocked because no verified payment provider/webhook is configured.
- Withdrawal currently writes a client-created request to Firestore. This must be replaced by a trusted server endpoint before treating it as production-ready.
- `lib/services/hum_live_wallet_api.dart` currently reads the authenticated user's coin balance and supports trusted gift transactions. It does not yet expose earnings, transaction history, recharge initiation, or withdrawal submission.
- Separate role dashboard screens already exist:
  - `lib/screens/super_owner_dashboard_page.dart`
  - `lib/screens/agency_dashboard_page.dart`
  - `lib/screens/streamer_dashboard_page.dart`
- Dashboard access checks use Firebase custom claims in the screens, but the data endpoints and role isolation must be verified together before production use.

## Approved wallet policy

- 1 PKR = 5 coins.
- Recharge packages: PKR 100, 300, 500, 750, 1,000, 2,000, 5,000, and 10,000; custom amounts only where the verified provider permits.
- Revenue split: Streamer 50%, Agency Owner 10%, Super Owner 20%, HUM LIVE Application Fund 20%.
- Payment methods: JazzCash, Easypaisa, bank transfer, Google Play, Visa debit card, and credit card.
- Payout details are entered for the individual transaction and must not be stored as reusable payout profiles.
- Balances, transactions, payment status, revenue shares, and withdrawal approvals must be server-authoritative. No client-side balance mutation or demo values.

## Implementation order

1. Wallet UI: clearly separate coin balance, earnings balance, recharge, withdraw, and transaction history. Keep recharge disabled until verified provider configuration exists.
2. Trusted Worker endpoints: authenticated balance/earnings/transaction-history reads; idempotent recharge intent; provider webhook verification; withdrawal request and Super Owner approval/rejection.
3. Wallet security: immutable ledger entries, duplicate prevention, audit records, and Firestore rules that deny client writes to balances and ledger records.
4. Dashboard: Super Owner global platform metrics and approval queue; Agency Owner only their own agency and its streamers; Streamer only their own live/gift/earnings metrics.
5. Tests: role-boundary tests, cross-agency denial tests, ledger split tests, idempotency tests, and UI empty/loading/error states.
6. Device QA: verify each role with separate accounts before enabling production financial actions.

## Safety boundary

No Firestore rules or Cloudflare Worker deployment is authorized by this foundation task. No payment provider is connected. Do not show simulated balances or claim that money has been charged, transferred, or withdrawn.

## Current branch progress

- The Wallet screen no longer writes withdrawal requests directly from the mobile client. Withdrawals remain blocked until a trusted endpoint and approval flow exist.
- Added an authenticated, read-only `GET /api/wallet/transactions` Worker endpoint. It returns only records where the signed-in UID is the sender or receiver, validates the record fields, merges duplicates, and caps each request at 50 records.
- Added the Flutter API client and connected the Wallet Transaction History section to this endpoint, including loading, empty, error, and refresh states.
- Added unit tests for participant scoping, sorting, duplicate removal, bounded limits, and malformed records. These tests have not yet been executed in CI.
- Earnings balance still needs its own verified read endpoint and Flutter connection. Recharge and withdrawal remain intentionally disabled.
- No APK build has been triggered for this branch. The existing PR #43 APK build is still running; this branch remains separate and has not been opened as a PR or merged.
