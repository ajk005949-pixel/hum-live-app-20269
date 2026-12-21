import test from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import { handleAgoraRtcWebhook } from "../src/agora-rtc-webhook-service.js";

const env = {
  FIREBASE_PROJECT_ID: "hum-live-agora-test",
  FIREBASE_SERVICE_ACCOUNT_JSON: "configured-for-health-check-only",
  AGORA_WEBHOOK_SIGNING_SECRET: "test-signing-secret",
};

function signedRequest(payload, secret = env.AGORA_WEBHOOK_SIGNING_SECRET) {
  const raw = JSON.stringify(payload);
  const signature = createHmac("sha256", secret).update(raw).digest("hex");
  return new Request("https://worker.example.com/webhooks/agora/rtc", {
    method: "POST",
    headers: { "content-type": "application/json", "Agora-Signature-V2": signature },
    body: raw,
  });
}

test("Agora RTC webhook verifies HMAC-SHA256 and acknowledges Console health checks", async () => {
  const request = signedRequest({
    noticeId: "health-check-1", productId: 1, eventType: 105, notifyMs: Date.now(),
    payload: { channelName: "test_webhook", uid: 12121212, ts: Math.floor(Date.now() / 1000), clientSeq: 1 },
  });
  const result = await handleAgoraRtcWebhook({ request, env });
  assert.deepEqual(result, { ok: true, accepted: true, healthCheck: true });
});

test("Agora RTC webhook rejects an invalid signature before processing payload", async () => {
  const request = new Request("https://worker.example.com/webhooks/agora/rtc", {
    method: "POST",
    headers: { "content-type": "application/json", "Agora-Signature-V2": "0".repeat(64) },
    body: JSON.stringify({ noticeId: "bad", productId: 1, eventType: 105, payload: {} }),
  });
  await assert.rejects(
    handleAgoraRtcWebhook({ request, env }),
    (error) => error.status === 401,
  );
});

test("Agora RTC webhook rejects missing signing-secret configuration", async () => {
  await assert.rejects(
    handleAgoraRtcWebhook({ request: new Request("https://worker.example.com/webhooks/agora/rtc", { method: "POST", body: "{}" }), env: {} }),
    (error) => error.status === 503,
  );
});
