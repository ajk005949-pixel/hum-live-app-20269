# HUM LIVE — Completion & QA Tracker

Last updated: 2026-12-20

This file records approved product decisions and the implementation/verification boundary so work can continue without changing settled requirements.

## Current implementation batch

Pull request: https://github.com/ajk005949-pixel/hum-live-app-20269/pull/57

- [x] Add trusted Worker routes for Multiple Guest seat request, host accept/reject, and guest leave.
- [x] Use server-side Firestore transactions to allocate at most five guest seats (six participants total including the host).
- [x] Deny direct client writes to guest request documents.
- [x] Add Flutter host/viewer controls and Agora publisher path for approved guests.
- [x] Add initial Worker validation tests.
- [ ] Complete the latest GitHub Actions Cloudflare validation and Android APK build.
- [ ] Merge only after checks pass.
- [ ] Deploy the Worker only after confirming production environment bindings/secrets.
- [ ] Test on a real Android device: host camera, viewer request, host approval/rejection, guest camera/mic, leave/rejoin, five-seat limit, and host-only room ending.

## Approved requirements — do not regress

- App roles are exactly Super Owner, Agency Owner, and User. A streamer dashboard/account capability does not introduce a fourth app role. Do not invent Main Admin, Finance, Moderator, or Agency Manager roles.
- Agency Owners can access only their own agency and its streamers. Super Owner can access platform-wide dashboards. Streamers see only their own dashboard.
- Revenue split: Streamer 50%, Agency Owner 10%, Super Owner 20%, HUM LIVE Application Fund 20%. Changes to the split affect future transactions only and must be audited.
- Coin conversion: 1 PKR = 5 coins. Approved recharge presets: PKR 100, 300, 500, 750, 1,000, 2,000, 5,000, and 10,000; larger custom amounts only within provider limits.
- Premium: one entry payment per viewer; no repeat entry charge while the same host session remains available. Minimum 15 minutes. Intentional early host ending incurs 30% of that session's host earnings; verified platform failure/genuine technical disconnect is exempt and reviewable.
- Multiple Guest: exactly six total participants — one host plus five guests. Group Party remains removed. PK Battle remains included.
- Keep the existing login screen/layout and Google + email sign-in flow.
- Public profile: editable display name and About Me; fixed signup country; numeric immutable app User ID; never expose email publicly.
- Settings must retain secure Log Out and Delete Account flows.
- Approved launcher icon: soft/light pink heart, HUM LIVE text and small video/play camera mark; no crown.
- Preserve the existing Agora certificate. Never generate or replace it as part of routine changes.

## Remaining implementation and release gates

### Wallet and money movement
- [x] Add authenticated, server-derived earnings balance; reserve pending, approved, and processing withdrawal requests before showing available earnings.
- [ ] Connect a real payment provider checkout for each approved method only after merchant credentials, webhook verification, and provider limits are available.
- [ ] Add server-verified recharge intents, signed/provider-verified payment callbacks, idempotency, and immutable ledger entries. Never credit coins from a client callback.
- [x] Connect Wallet withdrawal submission to the authenticated Worker API with transaction-time payout details, server-side available-earnings checks, idempotent retry protection, audit history, and Super Owner approval. (Request submission only; provider transfer remains disabled.)
- [ ] Connect earnings balances and the approved 50/10/20/20 split to the trusted ledger.
- [ ] Keep unsupported methods clearly unavailable; never imply that a displayed method is already processing payments.

### Live, Premium, PK Battle, and profile
- [ ] Verify host camera preview on-device (previous QA reported an invisible preview).
- [ ] Verify Premium minimum duration, early-end penalty, technical exception, appeals, refunds, and duplicate-payment prevention on the server.
- [ ] Verify PK Battle room entry, opponent flow, scoring, and settlement.
- [ ] Verify numeric User ID allocation at signup and display/search from a second account.
- [ ] Verify Agency Owner dashboard routing and strict cross-agency data isolation.
- [ ] Verify approved pink-heart launcher icon is actually packaged in the APK.

### Release
- [ ] Require successful Android build and retain the exact workflow artifact URL.
- [ ] Install and test the APK on the user's Android phone.
- [ ] Report separately what is code-complete, validated in CI, deployed, and device-tested.

## Safety and implementation rules

- Do not put payment secrets, Agora certificates, or service-account credentials in source code or chat.
- Do not claim payment processing, deployment, APK completion, or device QA until independently verified.
- Prefer small, testable changes and preserve the user's approved UI and product decisions.


## Premium settlement integration batch (current branch)

Branch: `integrate/premium-settlement-latest` (based on the latest 15-minute guard branch).

- [x] Add authenticated host-only Worker endpoint for ending a live room.
- [x] Derive duration and host earnings from server-owned Firestore records; reject client-supplied financial/timing values.
- [x] Create one settlement record per room and make repeated end requests idempotent.
- [x] Accumulate the streamer's Premium-session gift share atomically with gift transactions.
- [x] Carry uncovered early-end penalty forward and recover it from later streamer credits without negative balances.
- [x] Route Flutter host end through the Worker and deny direct client status-ending writes in Firestore rules.
- [x] Prevent edits to Premium settings from resetting the 15-minute clock.
- [ ] Run Cloudflare Worker tests and Android APK build for this integration branch.
- [ ] Review and integrate host-side technical appeal submission UI and Super Owner review only after financial settlement checks pass.
- [ ] Add trusted platform incident evidence and reconciled financial adjustment workflow; host reports remain unverified.
- [ ] Deploy Worker and verify end-to-end behavior only after environment secrets and production configuration are confirmed.
- [ ] Test on a real Android device before calling this release-ready.


## Premium technical appeal integration batch

Branch: `integrate/premium-appeals-latest` (stacked on the Premium settlement integration).

- [x] Add authenticated host-only technical report endpoint and create-only report record.
- [x] Add Super Owner-only pending appeal list and audited decision endpoint.
- [x] Add host-facing technical report form after an early-end deduction.
- [x] Add Super Owner review screen and dashboard navigation.
- [x] Keep host reports unverified; no automatic penalty cancellation or refund.
- [ ] Run full Worker tests and Android APK build for the combined branch.
- [ ] Add trusted platform incident evidence and separate financial reconciliation before applying technical exemptions.
- [ ] Deploy and end-to-end test only after server secrets and production configuration are verified.


## Premium appeal financial reconciliation batch

Branch: `feature/premium-appeal-financial-reconciliation` (stacked on `integrate/premium-appeals-latest`).

- [x] Add Super Owner-only reconciliation endpoint; require an already-approved financial review.
- [x] Require a verified `platform_incidents` record with `source=platform_monitor` matching the exact room and host; host-submitted appeal text is never accepted as proof.
- [x] Calculate refunds only from server-recorded penalty already deducted; never accept a client-supplied amount.
- [x] Initially block reconciliation of unattributed legacy aggregate debt; new sessions now use the per-session obligation ledger described below.
- [x] Atomically update revenue account, settlement, appeal, and create one adjustment record; duplicate adjustments are rejected.
- [x] Add Worker tests for verified incident refund, unverified incident rejection, Super Owner restriction, and duplicate protection.
- [ ] Connect a trusted platform monitor/operations process that writes verified incident records using a protected server identity. Do not create these records from the public app or host appeal endpoint.
- [ ] Run Cloudflare tests and combined Android APK build; merge only after checks pass.
- [ ] Deploy only after production bindings and trusted incident ingestion are configured; perform end-to-end financial audit before release.


## Premium per-session penalty ledger batch

Branch: `feature/premium-per-session-penalty-ledger` (stacked on the Premium appeal reconciliation batch).

- [x] Record each newly-created uncovered early-end penalty against its exact room ID in the host revenue account.
- [x] Preserve unattributed legacy aggregate debt separately during recovery; do not guess which historical room it belongs to.
- [x] Apply later host gift credits deterministically to legacy debt first, then room-attributed obligations.
- [x] Update each affected Premium settlement's outstanding and recovered amounts atomically with the gift and revenue-account writes.
- [x] Allow a verified Super Owner technical appeal to release only the matching room's remaining attributed obligation; keep unattributed legacy debt untouched.
- [x] Add tests for per-room obligation creation, credit recovery, matching appeal release, and legacy debt protection.
- [ ] Run Cloudflare Worker tests and bundle validation on this branch; fix any failures before merge.
- [ ] Run a combined Android APK build after the stacked changes are integrated.
- [ ] Keep production deployment blocked until platform incident ingestion and financial audit controls are configured.


## Wallet earnings read API batch

Branch: `feature/wallet-earnings-read-api` (stacked on the Premium per-session penalty ledger batch).

- [x] Add authenticated `GET /api/wallet/earnings`; the Worker reads the user's revenue account and does not accept client-supplied balances.
- [x] Subtract pending, approved, and processing withdrawal reservations before reporting available earnings.
- [x] Fail closed for malformed ownership/currency/amount records, oversized request queues, and reserved amounts exceeding the account balance.
- [x] Add typed Flutter API support and show the verified available earnings and reserved withdrawal amount in Wallet.
- [x] Add Worker unit tests for reservation math, legacy decimal PKR values, missing accounts, malformed records, and negative available balances.
- [ ] Run Cloudflare Worker tests and bundle validation; then run the combined Android build.
- [ ] Build authenticated withdrawal submission, encrypted transaction-time payout details, Super Owner approval, and immutable audit records.
- [ ] Do not enable live transfers until payout provider onboarding and server verification are complete.


## Secure withdrawal request and approval batch

Branch: `feature/secure-withdrawal-workflow` (stacked on `feature/wallet-earnings-read-api`).

- [x] Add authenticated Worker endpoint for withdrawal requests; reject amounts outside PKR 100–1,000,000 and unsupported payout methods.
- [x] Encrypt transaction-time JazzCash, Easypaisa, and bank payout details with AES-256-GCM; plaintext details are never written to Firestore.
- [x] Use an idempotent request key and a Firestore transaction to reserve earnings and create the request plus immutable audit event.
- [x] Add Super Owner-only pending-request listing and decision endpoints; decrypt payout details only for the verified Super Owner review API.
- [x] Release reserved earnings on rejection; approval keeps the reservation in place pending a separate verified payout process.
- [x] Route Flutter Wallet withdrawal submission and Super Owner review through the Worker instead of direct client-side Firestore writes.
- [x] Deny client-side create/update/delete of withdrawal requests and all client access to withdrawal audit records.
- [x] Add Worker tests for request encryption, reservation limits, role authorization, audit creation, and pending request projection.
- [x] Cloudflare Worker tests and bundle validation passed on the PR branch (latest check run 50594227283).
- [ ] Run the combined Android APK build and inspect artifacts.
- [ ] Configure `WITHDRAWAL_ENCRYPTION_KEY` and `SUPER_OWNER_UID` as Cloudflare secrets/bindings before enabling requests in production.
- [ ] Add payout-provider execution only after merchant onboarding, key management, reconciliation, and verified webhook processing; approval must not be confused with payment.


## Streamer capability approval batch

Branch: `feature/super-owner-streamer-approval` (stacked on the dashboard role consistency fixes).

- [x] Add a Super Owner-only Worker endpoint to approve or revoke streamer capability on an existing User account.
- [x] Require both the verified `Super Owner` custom claim and configured `SUPER_OWNER_UID`.
- [x] Preserve the three-role model: account remains `User`; only trusted `isStreamer` capability changes.
- [x] Reject Agency Owner/Super Owner target profiles.
- [x] Write immutable audit event with actor, target, old/new values, and timestamp in the same Firestore transaction.
- [x] Make repeated approval/revocation idempotent; client cannot write the capability.
- [x] Add a Super Owner screen to search/select a User by numeric User ID and call this endpoint.
- [ ] Run Worker tests, Cloudflare validation, and combined Android build.
- [ ] Configure `SUPER_OWNER_UID` and Firebase service-account secrets securely in Cloudflare.
- [ ] Test with separate Super Owner, Agency Owner, streamer, and ordinary User accounts.


## Latest build repair
- Repaired `lib/services/hum_live_streamer_admin_api.dart` after Flutter analysis exposed duplicated methods and malformed class structure.
- Numeric User ID validation uses a strict nine-digit pattern; rerun Flutter tests and Android APK build before considering this work validated.
