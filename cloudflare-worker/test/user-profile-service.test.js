import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import {
  ensureUserProfile,
  searchUserByNumericId,
} from "../src/user-profile-service.js";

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


test("numeric User ID search returns only public profile fields", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (String(url) === "https://oauth2.googleapis.com/token") {
      return Response.json({ access_token: "test-access-token" });
    }
    assert.match(String(url), /documents:runQuery$/);
    const query = JSON.parse(options.body).structuredQuery;
    assert.equal(query.where.fieldFilter.value.integerValue, "345678901");
    return Response.json([{
      document: {
        name: "projects/hum-live-test/databases/(default)/documents/users/firebase-uid-3",
        fields: {
          userIdNumber: { integerValue: "345678901" },
          name: { stringValue: "Public Viewer" },
          email: { stringValue: "private@example.com" },
          country: { stringValue: "Pakistan" },
          photoUrl: { stringValue: "https://example.com/p.png" },
          aboutMe: { stringValue: "Hello" },
          followersCount: { integerValue: "12" },
          followingCount: { integerValue: "4" },
          vipLevel: { integerValue: "1" },
        },
      },
    }]);
  };

  try {
    const profile = await searchUserByNumericId({
      userIdNumber: 345678901,
      env,
    });
    assert.equal(profile.uid, "firebase-uid-3");
    assert.equal(profile.name, "Public Viewer");
    assert.equal(profile.country, "Pakistan");
    assert.equal("email" in profile, false);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("numeric User ID search rejects malformed IDs", async () => {
  await assert.rejects(
    searchUserByNumericId({ userIdNumber: 123, env }),
    /valid 9-digit/,
  );
});
