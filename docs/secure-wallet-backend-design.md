# HUM LIVE Secure Wallet Backend Design

Status: source implementation is in progress. The Cloudflare Worker now contains authenticated wallet-balance and atomic gift-transaction routes plus Firestore Admin REST transaction helpers and tests. These routes are not configured or deployed. This work does not enable recharge, change Firestore rules, or move real money.

## Approved business rules

- Coin display rate: 1 PKR = 5 coins.
- Approved base revenue allocation when a trusted agency owner exists: 50% streamer, 10% agency owner, 20% Super Owner, 20% Application Fund.
- If a streamer has no agency owner, the agency 10% is redirected to the Application Fund: 50% streamer, 20% Super Owner, 30% Application Fund.
- If the streamer is also the agency owner, that same UID receives both the 50% streamer share and the 10% agency-owner share. They must remain separate ledger entries for auditability, even though the account UID is identical.
- The Application Fund rolls unused balance forward. Super Owner expenses and owner-profit transfers are separate audited records.
- The approved gift catalogue and prices remain defined by `lib/models/hum_live_gift_catalog.dart`.
- Real recharge stays unavailable until a payment provider, server-side verification, and signed/verified webhook flow are configured.

## Source implementation added

- `cloudflare-worker/src/firestore-admin.js`: server-side service-account OAuth and Firestore REST transaction helpers.
- `cloudflare-worker/src/finance-policy.js`: server-owned gift catalogue, request validation, and exact revenue split/ledger calculations.
- `cloudflare-worker/src/gift-transaction-service.js`: transaction flow that reads the live room and wallet, checks idempotency and balance, resolves an approved agency membership, debits coins, credits revenue accounts, and writes gift/ledger/idempotency records in one Firestore transaction.
- `GET /api/wallet/balance`: authenticated read of the caller's wallet balance.
- `POST /api/gifts/send`: authenticated gift transaction. The sender UID comes from the verified Firebase token; receiver, room status, price, agency owner, and shares are resolved server-side.
- Automated Node tests cover gift policy, Firestore transaction helpers, insufficient funds, self-gift rejection, no-agency allocation, approved agency allocation, and idempotent retries.

The Worker requires a Cloudflare secret named `FIREBASE_SERVICE_ACCOUNT_JSON` and a `SUPER_OWNER_UID` variable before the finance endpoints can operate. These must be configured by the account owner. No secret has been added to source control and no Worker deployment has been performed.

## Verified current implementation gaps

- `lib/services/wallet_service.dart` stores balances and transactions in process memory; it is not persistent or authoritative.
- `lib/services/gift_service.dart` stores gift history in process memory. Its demo gift method is not a real wallet transaction.
- `lib/services/revenue_share_service.dart` performs calculations and builds ledger objects only; it does not write to Firestore or transfer money.
- `users/{uid}` profiles contain a client-readable `role` field and the user model contains a `coins` field. Neither field may authorize privileged actions or be treated as a trusted balance.
- `agencies`, agency membership, and a canonical agency-owner relationship are not yet established by the active Firestore write paths reviewed.
- The existing Cloudflare Worker issues Agora RTC tokens only. It has no wallet endpoint or trusted Firestore transaction service.
- Current `firestore.rules` only define `withdrawal_requests`; they are not a complete application ruleset. Do not deploy a partial replacement.

## Agency membership governance requirements

The approved agency policy requires one active agency membership per streamer at a time. Agency creation, owner assignment, member approval, suspension, and agency transfer must be authorized by the trusted Super Owner role on the backend. Agency owners may submit or review requests only within the permissions explicitly granted by the Super Owner; they cannot independently activate a revenue-bearing membership.

The existing `lib/models/agency_model.dart` is a data model, while `lib/services/agency_service.dart` is an in-memory demo service. Its current member approval path checks the agency owner, not the Super Owner, and it does not enforce cross-agency uniqueness. It must not be used as the source of truth for revenue attribution.

For each gift/revenue event, the backend must resolve the streamer’s single active membership and agency owner inside the same trusted transaction boundary, then persist an immutable attribution snapshot (streamer UID, agency ID if any, agency-owner UID if any, membership/version identifier, and effective timestamp) with the transaction. Later agency changes must not rewrite historical attribution. If there is no active approved membership, no agency-owner ledger entry is created and the 10% agency share is credited to the Application Fund, making its share 30% for that event.

## Proposed server-owned Firestore records

These are proposed names and fields for implementation review; they are not live collections yet.

- `wallet_accounts/{uid}`: `coinBalance` (integer), `totalCoinsPurchased`, `totalCoinsSpent`, `updatedAt`. Clients must never create or update balance fields.
- `wallet_transactions/{transactionId}`: immutable transaction header, type, status, actor, currency, integer coin amount, source reference, idempotency key, and server timestamp.
- `gift_transactions/{giftTransactionId}`: sender, recipient, live-room ID, approved gift ID, server-resolved coin price, and transaction ID.
- `revenue_ledger/{entryId}`: immutable recipient/account, transaction ID, amount in integer paisa, currency, share-config version, entry type, and server timestamp.
- `revenue_accounts/{accountId}`: server-maintained balance/account metadata. The Application Fund uses the fixed account ID `HUM-LIVE-APPLICATION-FUND`.
- `revenue_share_configs/{version}`: immutable, versioned 5000/1000/2000/2000 basis-point configuration with effective timestamp and actor UID.
- `agencies/{agencyId}` and `agency_members/{uid}`: canonical agency owner and membership mapping. A user may have only the membership relationship explicitly approved by trusted server logic.
- `wallet_idempotency/{uid_operation_key}`: operation result marker written atomically with the financial transaction.

All currency values must use integer minor units (paisa for PKR); all coin values must be non-negative integers. Never use client-supplied gift prices, recipient account IDs, revenue percentages, or balance values.

## Gift-send transaction contract

1. Require a valid Firebase ID token and derive sender UID from its verified subject.
2. Validate a bounded idempotency key and reject malformed or repeated requests safely.
3. Read the active live room and derive its host UID from the stored room document.
4. Resolve the gift ID and price from the approved server-side catalogue, not from the request body.
5. Resolve the agency owner through trusted agency membership data. If no valid agency owner exists, calculate the allocation with no agency recipient and redirect that 10% to the Application Fund (30% total fund share). If the streamer UID is also the agency-owner UID, credit two distinct ledger entries (50% streamer and 10% agency owner) to that same account.
6. In one Firestore transaction, re-read all required documents, verify sufficient sender balance and active room, debit the sender once, credit the streamer and agency-owner accounts, credit Super Owner and Application Fund accounts, write the immutable gift/transaction/ledger records, and write the idempotency result.
7. Use Firestore transaction conflict detection and deterministic document IDs so concurrent or retried requests cannot double-spend or double-credit.
8. Return the committed result only after the transaction succeeds.

## Trust and deployment requirements

- Verify Firebase ID tokens at the Worker boundary. Privileged role checks must use verified Firebase custom claims, never a profile field or client-provided role string.
- If a service-account credential is used for Firestore Admin REST access, keep the full credential only in a Cloudflare Worker Secret. Never commit it, put it in Flutter, or send it in chat. Prefer the narrowest possible IAM permissions and rotate credentials.
- Keep payment-provider secrets separate. Coin credit for recharge must occur only after server-side provider verification and an authenticated/verified webhook; browser/app success callbacks alone are not proof of payment.
- Add emulator/integration tests for authorization, insufficient balance, invalid room/gift, agency mapping, concurrent sends, idempotent retries, exact ledger balancing, and replayed payment webhooks.
- Review all application Firestore read/write paths before replacing or deploying Firestore rules. A rules change must preserve legitimate profile, chat, notification, follow, live-room, and withdrawal behavior while blocking client financial writes.
- Do not deploy the Worker, configure secrets, deploy Firestore rules, or enable real payments as part of source-only implementation without separate explicit approval.

## Remaining implementation prerequisite

The business policy for no-agency streamers and streamer-owned agencies is now approved and must be enforced as described above. The technical prerequisite remains: the project still needs a trusted, persisted agency membership/owner assignment. Until that mapping exists and is validated by the backend, real gift revenue must not be posted.
