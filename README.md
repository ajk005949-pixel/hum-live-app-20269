# HUM LIVE Agora Token Worker

This package contains the Cloudflare Worker source for issuing Agora RTC tokens.

## Important security note

Never put the Agora App Certificate in Flutter, GitHub source code, or chat.
Store it only as a Cloudflare Worker Secret named `AGORA_APP_CERTIFICATE`.

## Deploy using Wrangler

1. Extract this ZIP on a computer or use a GitHub repository connected to Cloudflare.
2. Put the contents of this folder in a repository folder named `cloudflare-worker`.
3. In Cloudflare Workers & Pages, connect the repository and set the build root directory to `cloudflare-worker`.
4. Build/install command: `npm install`
5. Deploy command: `npx wrangler deploy`
6. In Worker Settings → Variables and Secrets, add a Secret:
   - Name: `AGORA_APP_CERTIFICATE`
   - Value: your Agora App Certificate (enter directly in Cloudflare; never share it in chat).
7. Deploy again after adding the secret.

The Worker uses:
- Firebase project ID: `hum-live-41aa8`
- Agora App ID: `21c3696a43fd443bb804511b979944d5`

## Endpoints

- `GET /health`
- `POST /api/rtc-token`

The token endpoint expects:
- Header: `Authorization: Bearer <Firebase ID token>`
- JSON body: `{ "channelName": "<live_rooms document ID>" }`

The room must exist at `live_rooms/{channelName}` and have `status: "live"`.
The host (`hostUid`) and users assigned to a guest seat receive publisher tokens; other authenticated users receive subscriber tokens.

## Important integration note

This Worker alone does not complete live streaming. The Flutter app still needs to:
- obtain the signed-in user's Firebase ID token,
- call `/api/rtc-token`,
- initialize Agora RTC Engine with the returned appId,
- join the returned channel with the token and numeric uid,
- enable camera/microphone and publish the host/guest stream,
- join as a viewer for other rooms,
- properly leave/dispose the engine when the room ends.

Firestore security rules must allow authenticated users to read the required `live_rooms/{roomId}` document. Review and test rules before production use.

## Validation status

This package is source code, not a completed deployment. It must be installed, configured, deployed, and tested in your Cloudflare account before it is live.
