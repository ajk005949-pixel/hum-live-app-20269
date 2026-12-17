# HUM LIVE Secure Wallet Backend Design

Status: design contract only. This document does not enable payments, credit coins, change Firestore rules, or deploy any service.

## Approved business rules

- Coin display rate: 1 PKR = 5 coins.
- Approved revenue allocation: 50% streamer, 10% agency owner, 20% Super Owner, 20% Application Fund.
- The Application Fund rolls unused balance forward. Super Owner expenses and owner-profit transfers are separate audited records.
- The approved gift catalogue and prices remain defined by `lib/models/hum_live_gift_catalog.dart`.
- Real recharge stays unavailable until a payment provider, server-side verification, and signed/verified webhook flow are configured.

## Verified current implementation gaps

- `lib/services/wallet_service.dart` stores balances and transactions in process memory; it is not persistent or authoritative.
- `lib/services/gift_service.dart` stores gift history in process memory. Its demo gift method is not a real wallet transaction.
- `lib/services/revenue_share_service.dart` performs calculations and builds ledger objects only; it does not write to Firestore or transfer money.
- `users/{uid}` profiles contain a client-readable `role` field and the user model contains a `coins` field. Neither field may authorize privileged actions or be treated as a trusted balance.
- `agencies`, agency membership, and a canonical agency-owner relationship are not yet established by the active Firestore write paths reviewed.
- The existing Cloudflare Worker issues Agora RTC tokens only. It has no wallet endpoint or trusted Firestore transaction service.
- Current `firestore.rules` only define `withdrawal_requests`; they are not a complete application ruleset. Do not deploy a partial replacement.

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
5. Resolve the agency owner through trusted agency membership data. If the streamer has no valid agency owner, do not silently allocate that share to an arbitrary account; return a controlled business-rule error until the approved no-agency policy is defined.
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

## Open prerequisite

The approved revenue split assigns 10% to an Agency Owner, but the project has not yet established a trusted, persisted agency membership/owner assignment or the business rule for streamers who are not in an agency. This must be resolved in the data model and server validation before real gift revenue can be posted.
