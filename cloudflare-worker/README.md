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
- `POST /api/gifts/send` — atomically debits the sender's coins, writes the gift transaction, and credits separate revenue-ledger entries.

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


## Premium session settlement

- `POST /api/live-room/end` — authenticated host-only endpoint. It derives the session duration and host earnings from Firestore, ends the room and creates one settlement record in a single transaction. Repeated requests return the existing settlement.
- Premium gift transactions accumulate only the streamer's allocated share on the room. If a 30% early-end penalty exceeds the available revenue balance, the uncovered amount is tracked and recovered from later streamer credits without making the balance negative.
- The Flutter host end action calls the Worker; Firestore rules deny clients direct room-ending writes so the financial settlement cannot be bypassed.
- The Premium start timestamp is written only on first activation and is not reset when room settings are edited.
- This is source-code integration only until CI passes, the Worker is deployed with the required service-account secret, and end-to-end tests are completed. Verified technical incident exemptions and appeal review remain separate safeguards; a host report alone never cancels a penalty.


## Premium technical appeal and review

- `POST /api/premium-session/appeal` — the authenticated host of an ended Premium session may submit one report with a category and description. The report is unverified evidence only.
- `GET /api/super-owner/premium-session-appeals` and `POST /api/super-owner/premium-session-appeals/decision` — Super Owner-only pending queue and audited decisions.
- The host is offered the report form after an early-end deduction. A report does not automatically cancel a penalty or move money.
- Super Owner may uphold the penalty or flag the case for separate financial review. A verified platform incident signal and reconciled refund/adjustment workflow are still required before any technical exemption changes money.


## Discover moderation API (source only)

- `GET /api/super-owner/discover-uploads?limit=50` lists pending creator uploads for the verified Super Owner.
- `POST /api/super-owner/discover-uploads/decision` accepts a request ID, approve/reject decision, and optional review note. Decisions are authenticated against both the Firebase custom role claim and the configured Super Owner UID.
- Approval checks the actual Cloud Storage object path, content type, and size, then writes the approved feed post and moderation audit in a Firestore transaction. Rejections are audited and remain unpublished.
- Configure the exact Firebase Storage bucket name as Worker variable `FIREBASE_STORAGE_BUCKET`. The service-account identity also needs narrowly scoped object get/update permissions on that bucket in addition to the Firestore permissions described above.
- The Flutter Super Owner Review Center now requests the preview through the authenticated Worker endpoint and supports private image/video preview plus approve/reject actions. These UI and API paths are source-code integrations only: verify them end-to-end with a real Super Owner account after configuring the bucket and narrowly scoped Storage permissions. The Worker and Firebase rules/indexes have not been deployed.
