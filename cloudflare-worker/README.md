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
- `POST /api/profile/ensure` — creates a new signed-in user's profile through the server, or assigns a permanent numeric User ID to an existing profile.
- `GET /api/profile/search?userIdNumber=123456789` — returns a safe public profile by exact 9-digit numeric ID for authenticated users; private email is never returned. The numeric ID is reserved atomically in `user_id_registry/{userIdNumber}` and cannot be selected or changed by the client. Public profile responses never include the private email field. This endpoint requires `FIREBASE_SERVICE_ACCOUNT_JSON`.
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

- Secret `FIREBASE_SERVICE_ACCOUNT_JSON`: the complete Firebase service-account JSON. The service account must belong to project `hum-live-41aa8` and have only the Firestore permissions needed to read/write the wallet, live-room, agency, transaction, revenue, user-profile and `user_id_registry` documents. Never commit this JSON or share its private key.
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
