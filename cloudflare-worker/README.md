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
- `GET /api/wallet/balance` (Firebase-authenticated wallet balance)
- `POST /api/gifts/send` (Firebase-authenticated, idempotent gift debit and revenue ledger transaction)

The token endpoint expects an Authorization Bearer Firebase ID token and JSON body:
`{ "channelName": "<live_rooms document ID>" }`.

The room must exist at `live_rooms/{channelName}` and have `status: "live"`.
The host (`hostUid`) and users assigned to a guest seat receive publisher tokens; other authenticated users receive subscriber tokens.

## Wallet and gifting setup

Configure these Cloudflare Worker secrets (never commit their values):
- `FIREBASE_SERVICE_ACCOUNT_JSON`: Firebase service-account JSON with Firestore access. Grant only the minimum Firestore permissions needed by the Worker.
- `SUPER_OWNER_UID`: the HUM LIVE Super Owner's Firebase UID.

The existing public `FIREBASE_PROJECT_ID` variable must match the service account project. The wallet endpoint returns the signed-in user's coin balance. The gift endpoint accepts a JSON body with `roomId`, `giftId`, and a unique 16–128 character `idempotencyKey`; it derives the recipient from the active room host and the gift price from the server-owned catalog. It atomically debits sender coins and writes the gift transaction plus separate revenue ledger entries. Repeated requests with the same key do not debit twice.

Gift endpoints:
- `GET /api/wallet/balance`
- `POST /api/gifts/send` with `{ "roomId": "...", "giftId": "rose", "idempotencyKey": "unique-request-key-0001" }`

The Worker-side automated tests run with `npm test`. CI also performs a Wrangler dry-run; neither step deploys the Worker or connects the Flutter UI.

## Flutter integration still required

The Flutter app must obtain the signed-in user's Firebase ID token, call `/api/rtc-token`, initialize Agora RTC Engine with the returned app ID, join the returned channel with the token and numeric UID, publish camera/microphone for hosts and guests, join as a viewer for other rooms, and leave/dispose the engine when the room ends.

Firestore security rules must allow authenticated users to read the required live room document. Review and test those rules before production use.

This source package is not a completed deployment. It must be installed, configured, deployed, and tested in your Cloudflare account before it is live.


## Flutter release configuration

The Flutter client reads the deployed Worker origin from two compile-time
values. In GitHub repository Settings → Secrets and variables → Actions →
Variables, configure both of these repository variables:

- `AGORA_TOKEN_SERVER_URL`: deployed Worker origin used for Agora RTC tokens.
- `HUM_LIVE_API_BASE_URL`: deployed Worker origin used for wallet balance and gift transactions.

Use the origin only (for example, `https://your-worker.your-subdomain.workers.dev`);
do not append endpoint paths. The APK workflow passes both variables to Flutter
and the client appends the appropriate API routes.

Configure the Worker secrets separately in Cloudflare as described above.
Never put `AGORA_APP_CERTIFICATE` or `FIREBASE_SERVICE_ACCOUNT_JSON` in
GitHub variables, Flutter build arguments, or source control. The APK workflow
does not deploy the Worker and does not configure these secrets.

Direct GitHub Actions Variables page:
https://github.com/ajk005949-pixel/hum-live-app-20269/settings/variables/actions

Direct Cloudflare dashboard:
https://dash.cloudflare.com/

The Worker must be deployed and its required secrets configured before live
wallet and gift transactions can work.