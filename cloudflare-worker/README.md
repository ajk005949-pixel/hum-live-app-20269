# HUM LIVE Agora Token Worker

This directory contains the Cloudflare Worker source for issuing Agora RTC tokens.

## Security

Never put the Agora App Certificate in Flutter, GitHub source code, or chat.
Store it only as a Cloudflare Worker Secret named `AGORA_APP_CERTIFICATE`.

## Deploy

1. In Cloudflare Workers & Pages, connect this GitHub repository.
2. Set the build root directory to `cloudflare-worker`.
3. Set the install/build command to `npm install`.
4. Set the deploy command to `npx wrangler deploy`.
5. In Worker Settings → Variables and Secrets, add the Secret `AGORA_APP_CERTIFICATE` directly in Cloudflare.
6. Deploy again after adding the secret.

The public configuration contains Firebase project ID `hum-live-41aa8` and Agora App ID `21c3696a43fd443bb804511b979944d5`. The App Certificate must remain a Cloudflare Secret.

## Endpoints

- `GET /health`
- `POST /api/rtc-token`

The token endpoint expects an Authorization Bearer Firebase ID token and JSON body:
`{ "channelName": "<live_rooms document ID>" }`.

The room must exist at `live_rooms/{channelName}` and have `status: "live"`.
The host (`hostUid`) and users assigned to a guest seat receive publisher tokens; other authenticated users receive subscriber tokens.

## Wallet and gift API

The Worker source now also contains these authenticated, server-side endpoints:

- `GET /api/super-owner/overview` — returns aggregate counts for users, agencies, agency memberships, wallet accounts, live-room records, withdrawal requests, and revenue-ledger entries, plus the Super Owner revenue-account and Application Fund balances in PKR paisa. It requires a verified Firebase ID token whose custom claim is `role: "Super Owner"`, plus a UID matching the server-side `SUPER_OWNER_UID` variable.
- `GET /api/wallet/balance` — reads the signed-in user's server-owned wallet balance.
- `POST /api/gifts/send` — atomically debits the sender's coins, writes the gift transaction, and credits separate revenue-ledger entries. For Premium rooms, the streamer's allocated share is also accumulated on the room as `sessionHostEarningsMinor` in the same transaction.
- `POST /api/live-room/end` — host-only, idempotently ends a live room and settles Premium session earnings using server timestamps and the server-maintained room earnings total. The client may send only `roomId`; duration, host earnings, and the intentional-end classification are never accepted from the client.

The Super Owner overview uses Firestore aggregation queries and does not download user profile documents. It reports record counts and the two server-maintained revenue-account balances; these are not user wallet balances and do not imply that withdrawal requests have been paid. The Flutter dashboard calls this endpoint using the configured `HUM_LIVE_API_BASE_URL`.

Gift request body:

```json
{
  "roomId": "LIVE_ROOM_DOCUMENT_ID",
  "giftId": "rose",
  "idempotencyKey": "a-unique-random-key-at-least-16-chars"
}
```

The sender UID is taken from the verified Firebase ID token. The receiver and room status are read from Firestore. Gift IDs/prices and revenue shares are server-owned; the app must not send a price, recipient UID, wallet balance, or percentage.

Live-room end request body:

```json
{
  "roomId": "LIVE_ROOM_DOCUMENT_ID"
}
```

For a Premium session, the minimum 15-minute clock begins at the first server-timestamped `premiumSessionStartedAt`. A host who intentionally ends before 15 minutes incurs the approved 30% deduction from that session's streamer earnings only. The settlement is committed with the room status change and a create-only `premium_session_settlements/{roomId}` record. If the host revenue balance cannot cover the full amount, the uncovered remainder is stored as `penaltyOutstandingMinor` and recovered from later streamer credits; balances are never made negative. Repeated end requests return the original settlement. Clients cannot directly set a room to `ended` in Firestore.

The Worker treats this endpoint as an intentional host action. Client-provided claims of a platform failure are not accepted as exemptions. A verified platform-failure/technical-review workflow must be supplied by trusted operational signals and administrator review before such classifications can be applied.

Before these endpoints can work, configure the following directly in Cloudflare Worker Settings → Variables and Secrets:

- Secret `FIREBASE_SERVICE_ACCOUNT_JSON`: the complete Firebase service-account JSON. The service account must belong to project `hum-live-41aa8` and have only the Firestore permissions needed to read/write the wallet, live-room, agency, transaction, and revenue documents. Never commit this JSON or share its private key.
- Variable `SUPER_OWNER_UID`: the Firebase Auth UID of the approved Super Owner account.
- Existing secrets `AGORA_APP_CERTIFICATE` remains required for RTC token issuance.

The service account is used only server-side. It is never included in Flutter or returned by an endpoint. The endpoints are source code only until configured and separately deployed.

### Required Firestore document contract

- `wallet_accounts/{uid}`: server-managed integer `coinBalance` and optional integer `totalCoinsSpent`. A wallet with no document is treated as having zero coins; the app cannot create or change balances.
- `agency_members/{streamerUid}`: an approved membership uses `status: "approved"` and `agencyId`.
- `agencies/{agencyId}`: the trusted agency record contains `ownerUid`.
- `revenue_accounts/{accountId}`: server-managed `balanceMinor` in PKR paisa.
- `wallet_transactions`, `gift_transactions`, `revenue_ledger`, and `wallet_idempotency`: written only by the Worker in the same Firestore transaction.

An approved membership whose agency record or owner UID is missing is rejected rather than silently assigning an incorrect share. Without an approved membership, the agency's 10% goes to the Application Fund (30% total). If the streamer is also the agency owner, two distinct ledger entries are recorded for that UID.

**Recharge is not implemented by these endpoints.** Do not credit coins based on an app callback or client request. Recharge remains disabled until a payment provider and verified server-side webhook are implemented.

## Flutter integration still required

The Flutter app must obtain the signed-in user's Firebase ID token, call `/api/rtc-token`, initialize Agora RTC Engine with the returned app ID, join the returned channel with the token and numeric UID, publish camera/microphone for hosts and guests, join as a viewer for other rooms, and leave/dispose the engine when the room ends.

Firestore security rules must allow authenticated users to read the required live room document. Review and test those rules before production use.

This source package is not a completed deployment. It must be installed, configured, deployed, and tested in your Cloudflare account before it is live.

## Account deletion request

- `POST /api/account/deletion-request` — accepts a verified Firebase ID token only when the user's last sign-in is within five minutes. It creates a create-only `deletion_requests/{uid}` record with status `pending`; repeat requests are rejected rather than overwriting the first request.
- The endpoint does **not** immediately delete the Firebase Auth account or user data. A trusted review/fulfillment process must first check wallet balances, withdrawals, disputes, agency obligations, and legally required financial records, then perform secure data cleanup and Auth deletion. Do not claim account deletion is complete when only a request has been submitted.
- The Flutter Settings action uses the existing `HUM_LIVE_API_BASE_URL` build define. The service-account secret must be configured in Cloudflare for the endpoint to accept requests. The endpoint remains source code until the Worker is deployed.


## Premium technical appeals (review workflow in progress)

The Worker source adds these authenticated endpoints:

- `POST /api/premium-session/appeal` — a host may submit one technical-issue report for their own completed Premium session. Supported categories are `connection_lost`, `app_crash`, `server_error`, `power_or_network`, and `other`. The report is stored as unverified host evidence; a client report never proves a platform failure or automatically cancels a penalty.
- `GET /api/super-owner/premium-session-appeals` — lists pending reports. Requires both the Firebase custom claim `role: "Super Owner"` and a UID matching `SUPER_OWNER_UID`.
- `POST /api/super-owner/premium-session-appeals/decision` — records an audited Super Owner decision. The reviewer must provide a reason. Decisions are `uphold_penalty` or `approve_financial_review`; the latter marks the settlement for a separately reconciled adjustment and does not itself move money.

Appeal records are create-only per host/session, and review decisions use a Firestore transaction plus a create-only audit record to prevent duplicate decisions. Host-supplied reports remain explicitly unverified. A trusted platform incident signal integration, complete financial reversal/reconciliation, Flutter host appeal UI, and Super Owner review UI are still required before this workflow is production-ready. Do not deploy or describe the appeal flow as complete until those safeguards and end-to-end tests are finished.
