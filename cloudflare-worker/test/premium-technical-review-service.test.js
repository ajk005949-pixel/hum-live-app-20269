import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import {
  submitPremiumSessionAppeal,
  listPremiumSessionAppeals,
  decidePremiumSessionAppeal,
} from "../src/premium-technical-review-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const projectId = "hum-live-appeal-test";
const hostUid = "host-user";
const roomId = "premium-room-1";
const env = {
  FIREBASE_PROJECT_ID: projectId,
  SUPER_OWNER_UID: "super-owner",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: projectId,
    client_email: "worker-test@hum-live-appeal-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};

function value(input) {
  if (typeof input === "string") return { stringValue: input };
  if (typeof input === "boolean") return { booleanValue: input };
  if (input instanceof Date) return { timestampValue: input.toISOString() };
  if (Number.isSafeInteger(input)) return { integerValue: String(input) };
  return { nullValue: null };
}

function document(collection, id, data) {
  return {
    name: `projects/${projectId}/databases/(default)/documents/${collection}/${id}`,
    fields: Object.fromEntries(Object.entries(data).map(([key, item]) => [key, value(item)])),
  };
}

function installFetch(t, { roomHost = hostUid, existingAppeal = false } = {}) {
  const originalFetch = globalThis.fetch;
  const writes = [];
  const roomName = `projects/${projectId}/databases/(default)/documents/live_rooms/${roomId}`;
  const settlementName = `projects/${projectId}/databases/(default)/documents/premium_session_settlements/${roomId}`;
  globalThis.fetch = async (url, options = {}) => {
    const target = String(url);
    if (target === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "appeal-test-token", expires_in: 3600 });
    }
    if (target.endsWith("/documents:batchGet")) {
      const requested = JSON.parse(options.body).documents;
      return Response.json(requested.map((name) => {
        if (name === roomName) return {
          found: document("live_rooms", roomId, { hostUid: roomHost, status: "ended" }),
        };
        if (name === settlementName) return {
          found: document("premium_session_settlements", roomId, {
            roomId, hostUid: roomHost, premium: true, penaltyAmountMinor: 300,
          }),
        };
        return { missing: name };
      }));
    }
    if (target.includes("/documents/premium_session_appeals?documentId=")) {
      if (existingAppeal) {
        return new Response("already exists", { status: 409 });
      }
      const body = JSON.parse(options.body);
      writes.push(body);
      return Response.json({ name: "premium_session_appeals/pa_test" }, { status: 201 });
    }
    throw new Error(`Unexpected test fetch: ${target}`);
  };
  t.after(() => { globalThis.fetch = originalFetch; });
  return { writes };
}

test("host can submit one technical appeal for their completed Premium session", async (t) => {
  const harness = installFetch(t);
  const result = await submitPremiumSessionAppeal({
    uid: hostUid,
    roomId,
    category: "connection_lost",
    description: "My connection dropped and the app closed unexpectedly.",
    env,
    now: () => new Date("2026-01-01T00:00:00.000Z"),
  });
  assert.equal(result.status, "pending");
  assert.match(result.appealId, /^pa_[a-f0-9]{64}$/);
  assert.equal(harness.writes.length, 1);
  const saved = harness.writes[0].fields;
  assert.equal(saved.evidenceSource.stringValue, "host_report_unverified");
  assert.equal(saved.status.stringValue, "pending");
});

test("a different user cannot submit an appeal for the room host", async (t) => {
  installFetch(t, { roomHost: "another-host" });
  await assert.rejects(
    submitPremiumSessionAppeal({
      uid: hostUid, roomId, category: "app_crash",
      description: "The application closed during my session.", env,
    }),
    (error) => error.status === 403,
  );
});

test("duplicate appeal is rejected instead of overwriting the first report", async (t) => {
  installFetch(t, { existingAppeal: true });
  await assert.rejects(
    submitPremiumSessionAppeal({
      uid: hostUid, roomId, category: "server_error",
      description: "The server stopped responding during my stream.", env,
    }),
    (error) => error.status === 409,
  );
});

test("unsupported categories and short descriptions are rejected", async () => {
  await assert.rejects(
    submitPremiumSessionAppeal({
      uid: hostUid, roomId, category: "platform_confirmed",
      description: "The server failed during my stream.", env,
    }),
    TypeError,
  );
  await assert.rejects(
    submitPremiumSessionAppeal({
      uid: hostUid, roomId, category: "other",
      description: "It broke.", env,
    }),
    TypeError,
  );
});

test("only the configured Super Owner may decide an appeal", async () => {
  await assert.rejects(
    decidePremiumSessionAppeal({
      adminUid: "agency-owner", appealId: "pa_123",
      decision: "approve_financial_review", note: "Reviewed evidence.",
      env,
    }),
    (error) => error.status === 403,
  );
});

test("appeal review decisions require a supported decision and a reason", async () => {
  await assert.rejects(
    decidePremiumSessionAppeal({
      adminUid: "super-owner", appealId: "pa_123",
      decision: "waive_penalty", note: "Reviewed evidence.",
      env,
    }),
    TypeError,
  );
  await assert.rejects(
    decidePremiumSessionAppeal({
      adminUid: "super-owner", appealId: "pa_123",
      decision: "uphold_penalty", note: "No.",
      env,
    }),
    TypeError,
  );
});
