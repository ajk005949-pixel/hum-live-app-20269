import test from "node:test";
import assert from "node:assert/strict";
import {
  sendPrivateTextMessage,
  markPrivateChatRead,
} from "../src/private-chat-service.js";

const env = { FIREBASE_PROJECT_ID: "hum-live-chat-test" };
const prefix = "projects/hum-live-chat-test/databases/(default)/documents/";
const name = (path) => prefix + path;

function encode(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "number") return { integerValue: String(value) };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  if (value && typeof value === "object") {
    return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)])) } };
  }
  return { nullValue: null };
}

function firestoreFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encode(value)]));
}

function harness(seed = {}) {
  const docs = new Map(Object.entries(seed));
  let writes = [];
  let rollbacks = 0;
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (url.endsWith(":beginTransaction")) return Response.json({ transaction: "tx-test" });
    if (url.endsWith("/documents:batchGet")) {
      const request = JSON.parse(options.body);
      return Response.json(request.documents.map((docName) => {
        const value = docs.get(docName);
        return value
          ? { found: { name: docName, fields: firestoreFields(value) } }
          : { missing: docName };
      }));
    }
    if (url.endsWith(":commit")) {
      writes = JSON.parse(options.body).writes;
      return Response.json({ writeResults: writes.map(() => ({})) });
    }
    if (url.endsWith(":rollback")) {
      rollbacks += 1;
      return Response.json({});
    }
    throw new Error("Unexpected Firestore test request: " + url);
  };
  return {
    restore() { globalThis.fetch = originalFetch; },
    get writes() { return writes; },
    get rollbacks() { return rollbacks; },
  };
}

const chatPath = "chats/alice_bob";
const chatName = name(chatPath);
const baseChat = { participants: ["alice", "bob"], participantNames: { alice: "Alice", bob: "Bob" } };

test("private text send writes immutable message, chat preview and recipient unread count in one commit", async () => {
  const h = harness({ [chatName]: baseChat });
  try {
    const result = await sendPrivateTextMessage({
      uid: "alice", chatId: "alice_bob", text: "Hello Bob", env, accessToken: "test",
    });
    assert.equal(result.receiverUid, "bob");
    assert.equal(result.unreadCount, 1);
    assert.equal(h.writes.length, 3);
    const state = h.writes.find((write) => write.update.name.endsWith("/user_state/bob"));
    assert.equal(state.update.fields.unreadCount.integerValue, "1");
    const message = h.writes.find((write) => write.update.name.includes("/messages/"));
    assert.equal(message.update.fields.text.stringValue, "Hello Bob");
    assert.equal(message.update.fields.senderId.stringValue, "alice");
    assert.equal(message.update.fields.receiverId.stringValue, "bob");
    assert.equal(message.currentDocument.exists, false);
  } finally { h.restore(); }
});

test("private text send rejects a blocked pair and rolls back", async () => {
  const blocked = name("users/bob/blocked_users/alice");
  const h = harness({ [chatName]: baseChat, [blocked]: { blockedUserId: "alice" } });
  try {
    await assert.rejects(
      sendPrivateTextMessage({ uid: "alice", chatId: "alice_bob", text: "Hello", env, accessToken: "test" }),
      (error) => error.status === 403,
    );
    assert.equal(h.writes.length, 0);
    assert.equal(h.rollbacks, 1);
  } finally { h.restore(); }
});

test("mark-read clears only the authenticated participant unread state", async () => {
  const stateName = name("chats/alice_bob/user_state/bob");
  const h = harness({
    [chatName]: baseChat,
    [stateName]: { unreadCount: 7, updatedAt: "2026-01-01T00:00:00.000Z" },
  });
  try {
    const result = await markPrivateChatRead({
      uid: "bob", chatId: "alice_bob", env, accessToken: "test",
    });
    assert.equal(result.unreadCount, 0);
    assert.equal(h.writes.length, 1);
    assert.equal(h.writes[0].update.fields.unreadCount.integerValue, "0");
    assert.equal(h.writes[0].update.name, stateName);
  } finally { h.restore(); }
});

test("private text send rejects malformed requests before Firestore access", async () => {
  await assert.rejects(
    sendPrivateTextMessage({ uid: "alice", chatId: "alice_bob", text: "  ", env, accessToken: "test" }),
    (error) => error.status === 400,
  );
});
