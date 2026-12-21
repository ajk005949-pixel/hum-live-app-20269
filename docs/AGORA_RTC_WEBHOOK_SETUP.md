# Agora RTC webhook setup for HUM LIVE

The PK Battle viewer tie-breaker now uses Agora-signed RTC channel events, not client-reported viewer counts.

## Cloudflare Worker secret

Add the Agora RTC Webhook Signing Secret in the Cloudflare Worker environment as the secret named `AGORA_WEBHOOK_SIGNING_SECRET`. Do not put the signing secret in source control, `wrangler.jsonc`, an APK, or a chat message. Keep the existing Agora App Certificate unchanged.

## Agora Console

1. Open the existing Agora project and select **Webhooks**.
2. Create an **RTC** webhook and copy its Signing Secret into the Cloudflare secret above.
3. Set the HTTPS receiving URL to the deployed `hum-live-agora-token` Worker URL followed by `/webhooks/agora/rtc`.
4. For the Live Broadcasting profile used by HUM LIVE, subscribe to audience join (`105`), audience leave (`106`), role changed to broadcaster (`111`), and role changed to audience (`112`).
5. Run Agora Console health check and save the webhook after it succeeds.

## How the server uses these events

- The RTC token endpoint stores a room-scoped mapping from the generated numeric Agora UID to the authenticated Firebase UID before returning a PK Battle token.
- The webhook verifies `Agora-Signature-V2` using HMAC-SHA256 over the untouched raw request body.
- Only signed RTC audience events for one of the two active PK Battle rooms update the authoritative `pk_battle_presence` records. Host identities are excluded.
- Event `clientSeq` prevents older or duplicate callbacks from overwriting newer state. Events that occurred after the battle end do not change the end-of-battle snapshot.
- PK settlement counts only records marked `source=agora_rtc_webhook`; client heartbeat telemetry is stored separately and cannot influence the result.

## Important rollout checks

- Deploy the Worker after the PR is merged, then configure the signing secret and Agora Console webhook.
- Deploy the updated Firestore composite indexes before production PK Battles.
- Confirm the Agora Console health check succeeds and test audience join/leave events in a staging PK Battle before enabling this tie-breaker for production users.
