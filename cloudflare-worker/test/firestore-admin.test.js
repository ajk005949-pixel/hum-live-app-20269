import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreDocument,
  getFirestoreAccessToken,
  createFirestoreDocument,
} from "../src/firestore-admin.js";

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

test("Firestore admin obtains scoped Google OAuth token using service account JWT", async () => {
  let request;
  const token = await getFirestoreAccessToken(env, async (url, options) => {
    request = { url, options };
    return Response.json({ access_token: "google-access-token", expires_in: 3600 });
  }, () => 1_800_000_000);
  assert.equal(token, "google-access-token");
  assert.equal(request.url, "https://oauth2.googleapis.com/token");
  assert.equal(request.options.method, "POST");
  const form = new URLSearchParams(request.options.body);
  assert.equal(form.get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
  const assertion = form.get("assertion");
  assert.equal(typeof assertion, "string");
  assert.ok(assertion.split(".").length === 3);
});

test("service-account configuration must match the Firebase project", async () => {
  await assert.rejects(
    getFirestoreAccessToken({
      ...env,
      FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
        project_id: "another-project",
        client_email: "worker@example.iam.gserviceaccount.com",
        private_key: privateKey,
      }),
    }, async () => Response.json({ access_token: "no" })),
    /mismatched/,
  );
});

test("begin transaction sends read-write request", async () => {
  let captured;
  const result = await beginFirestoreTransaction(env, "access-token", async (url, options) => {
    captured = { url, options, body: JSON.parse(options.body) };
    return Response.json({ transaction: "tx-1" });
  });
  assert.match(captured.url, /:beginTransaction$/);
  assert.deepEqual(captured.body, { options: { readWrite: {} } });
  assert.equal(result.transaction, "tx-1");
});

test("batchGet only accepts document names from the configured project", async () => {
  await assert.rejects(
    batchGetFirestoreDocuments(env, "token", ["projects/other/databases/(default)/documents/wallet_accounts/u"], "tx"),
    /project-local/,
  );
  const result = await batchGetFirestoreDocuments(
    env,
    "token",
    ["projects/hum-live-test/databases/(default)/documents/wallet_accounts/u"],
    "tx-1",
    async (_url, options) => {
      assert.deepEqual(JSON.parse(options.body).documents, [
        "projects/hum-live-test/databases/(default)/documents/wallet_accounts/u",
      ]);
      return new Response(JSON.stringify([{ found: { name: "wallet_accounts/u" } }]));
    },
  );
  assert.equal(result[0].found.name, "wallet_accounts/u");
});

test("commit requires writes and sends them in the transaction", async () => {
  await assert.rejects(commitFirestoreTransaction(env, "token", "tx-1", []), /at least one write/);
  const result = await commitFirestoreTransaction(env, "token", "tx-1", [{ delete: "doc" }], async (_url, options) => {
    assert.deepEqual(JSON.parse(options.body), { transaction: "tx-1", writes: [{ delete: "doc" }] });
    return Response.json({ writeResults: [{}] });
  });
  assert.equal(result.writeResults.length, 1);
});

test("document paths reject traversal and encode each safe segment", async () => {
  await assert.rejects(getFirestoreDocument(env, "token", "../wallet_accounts/u"), /Invalid Firestore document path/);
  await assert.rejects(getFirestoreDocument(env, "token", "wallet_accounts//u"), /Invalid Firestore document path/);
  const result = await getFirestoreDocument(env, "token", "wallet_accounts/user-1", async (url) => {
    assert.match(url, /documents\/wallet_accounts\/user-1$/);
    return Response.json({ name: "wallet_accounts/user-1" });
  });
  assert.equal(result.name, "wallet_accounts/user-1");
});


test("create-only Firestore document uses the requested ID and never overwrites", async () => {
  let captured;
  const result = await createFirestoreDocument(
    env,
    "access-token",
    "deletion_requests",
    "firebase-user-123",
    { status: { stringValue: "pending" } },
    async (url, options) => {
      captured = { url, options, body: JSON.parse(options.body) };
      return Response.json({ name: "deletion_requests/firebase-user-123" });
    },
  );
  assert.match(captured.url, /documents\/deletion_requests\?documentId=firebase-user-123$/);
  assert.equal(captured.options.method, "POST");
  assert.deepEqual(captured.body, { fields: { status: { stringValue: "pending" } } });
  assert.equal(result.name, "deletion_requests/firebase-user-123");
});

test("create-only Firestore document rejects unsafe IDs and collection names", async () => {
  await assert.rejects(
    createFirestoreDocument(env, "token", "bad/collection", "uid", {}),
    /Invalid Firestore document creation request/,
  );
  await assert.rejects(
    createFirestoreDocument(env, "token", "deletion_requests", "../uid", {}),
    /Invalid Firestore document creation request/,
  );
});

test("rollback is a no-op without a transaction and calls Firestore otherwise", async () => {
  let called = false;
  await abortFirestoreTransaction(env, "token", null, async () => { called = true; });
  assert.equal(called, false);
  await abortFirestoreTransaction(env, "token", "tx-1", async (url, options) => {
    called = true;
    assert.match(url, /:rollback$/);
    assert.deepEqual(JSON.parse(options.body), { transaction: "tx-1" });
    return Response.json({});
  });
  assert.equal(called, true);
});
