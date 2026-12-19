import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { ensureUserProfile } from "../src/user-profile-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const env = {
  FIREBASE_PROJECT_ID: "hum-live-test",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: "hum-live-test",
    client_email: "worker-test@hum-live-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};

function firestoreDoc(name, fields) {
  return { name, fields };
}

test("new authenticated user receives a permanent numeric ID and server-created profile", async () => {
  const originalFetch = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url, options = {}) => {
    calls.push({ url: String(url), options });
    if (String(url) === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-access-token" });
    }
    if (String(url).endsWith(":beginTransaction")) {
      return Response.json({ transaction: "tx-user-profile" });
    }
    if (String(url).endsWith("/documents:batchGet")) {
      const body = JSON.parse(options.body);
      const docs = body.documents;
      if (docs.length === 1 && docs[0].endsWith("/users/firebase-uid-1")) {
        return new Response(JSON.stringify([{ missing: docs[0] }]));
      }
      assert.equal(docs.length, 1);
      assert.match(docs[0], /user_id_registry\//);
      return new Response(JSON.stringify([{ missing: docs[0] }]));
    }
    if (String(url).endsWith(":commit")) {
      const body = JSON.parse(options.body);
      assert.equal(body.transaction, "tx-user-profile");
      assert.equal(body.writes.length, 2);
      const profile = body.writes[0].update.fields;
      const registry = body.writes[1].update.fields;
      assert.equal(profile.role.stringValue, "User");
      assert.equal(profile.country.stringValue, "Not set");
      assert.equal(profile.email.stringValue, "viewer@example.com");
      assert.equal(registry.uid.stringValue, "firebase-uid-1");
      assert.equal(
        profile.userIdNumber.integerValue,
        registry.userIdNumber.integerValue,
      );
      return Response.json({ writeResults: [{}, {}] });
    }
    throw new Error("Unexpected request: " + url);
  };

  try {
    const result = await ensureUserProfile({
      uid: "firebase-uid-1",
      email: "viewer@example.com",
      displayName: "Viewer",
      photoUrl: "https://example.com/avatar.png",
      env,
    });
    assert.equal(result.created, true);
    assert.equal(result.name, "Viewer");
    assert.equal(result.country, "Not set");
    assert.ok(result.userIdNumber >= 100000000);
    assert.ok(result.userIdNumber <= 999999999);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("invalid Firebase UID is rejected before contacting Firestore", async () => {
  await assert.rejects(
    ensureUserProfile({ uid: "../other", env }),
    /valid authenticated user ID/,
  );
});

test("existing valid numeric ID is preserved and not reassigned", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url) => {
    if (String(url) === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-access-token" });
    }
    if (String(url).endsWith(":beginTransaction")) {
      return Response.json({ transaction: "tx-existing" });
    }
    if (String(url).endsWith("/documents:batchGet")) {
      const doc = firestoreDoc("users/firebase-uid-2", {
        userIdNumber: { integerValue: "234567890" },
        name: { stringValue: "Existing" },
        country: { stringValue: "Pakistan" },
      });
      return new Response(JSON.stringify([{ found: doc }]));
    }
    if (String(url).endsWith(":rollback")) return Response.json({});
    throw new Error("Unexpected request: " + url);
  };

  try {
    const result = await ensureUserProfile({
      uid: "firebase-uid-2",
      env,
    });
    assert.equal(result.userIdNumber, 234567890);
    assert.equal(result.name, "Existing");
    assert.equal(result.country, "Pakistan");
  } finally {
    globalThis.fetch = originalFetch;
  }
});
