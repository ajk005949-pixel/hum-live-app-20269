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

## Flutter integration still required

The Flutter app must obtain the signed-in user's Firebase ID token, call `/api/rtc-token`, initialize Agora RTC Engine with the returned app ID, join the returned channel with the token and numeric UID, publish camera/microphone for hosts and guests, join as a viewer for other rooms, and leave/dispose the engine when the room ends.

Firestore security rules must allow authenticated users to read the required live room document. Review and test those rules before production use.

This source package is not a completed deployment. It must be installed, configured, deployed, and tested in your Cloudflare account before it is live.


## Flutter release configuration

The Flutter client reads the public Worker base URL from the compile-time
value `AGORA_TOKEN_SERVER_URL`. In the GitHub repository, add an Actions
configuration variable named `AGORA_TOKEN_SERVER_URL` with the deployed
Worker origin (for example, the origin only; do not append
`/api/rtc-token`). The APK workflow appends that endpoint automatically.

The Worker must already be deployed and its `AGORA_APP_CERTIFICATE` secret
must be configured in Cloudflare. Never add the certificate to GitHub
variables, Flutter build arguments, or source control.
