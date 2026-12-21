import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import {
  invitePkOpponent,
  respondPkInvitation,
  markPkHostReady,
  settlePkBattle,
  updatePkViewerPresence,
} from "../src/pk-battle-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const env = {
  FIREBASE_PROJECT_ID: "hum-live-pk-test",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: "hum-live-pk-test",
    client_email: "worker-test@hum-live-pk-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};
const prefix = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/`;

function encode(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number") return { integerValue: String(value) };
  return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)])) } };
}
function decode(value) {
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("nullValue" in value) return null;
  if ("mapValue" in value) return Object.fromEntries(Object.entries(value.mapValue.fields || {}).map(([k, v]) => [k, decode(v)]));
  return null;
}
function fields(value) {
  return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)]));
}
function document(collection, id, data) {
  return { name: prefix + collection + "/" + id, fields: fields(data) };
}
function harness(seed = {}) {
  const docs = new Map(Object.entries(seed));
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (url === "https://oauth2.googleapis.com/token") return Response.json({ access_token: "test-token" });
    if (url.endsWith(":beginTransaction")) return Response.json({ transaction: "tx" });
    if (url.endsWith("/documents:batchGet")) {
      const request = JSON.parse(options.body);
      return Response.json(request.documents.map((name) => {
        const found = docs.get(name);
        return found ? { found: documentFromStored(name, found) } : { missing: name };
      }));
    }
    if (url.endsWith("/documents:runQuery")) {
      const request = JSON.parse(options.body);
      const collectionId = request.structuredQuery.from[0].collectionId;
      const filters = request.structuredQuery.where?.compositeFilter?.filters || [];
      const matches = [...docs.entries()].filter(([name, data]) => {
        if (!name.includes("/" + collectionId + "/")) return false;
        return filters.every((filter) => {
          const item = filter.fieldFilter;
          const value = item.value.stringValue;
          return data[item.field.fieldPath] === value;
        });
      });
      return Response.json(matches.map(([name, data]) => ({
        document: documentFromStored(name, data),
      })));
    }
    if (url.endsWith(":commit")) {
      const writes = JSON.parse(options.body).writes;
      for (const write of writes) {
        const name = write.update.name;
        const existing = docs.get(name) || {};
        const patch = Object.fromEntries(Object.entries(write.update.fields).map(([k, v]) => [k, decode(v)]));
        docs.set(name, { ...existing, ...patch });
      }
      return Response.json({ writeResults: writes.map(() => ({})) });
    }
    if (url.includes("/documents/pk_battle_client_presence/") && options.method === "PATCH") {
      const parsed = new URL(url);
      const id = decodeURIComponent(parsed.pathname.split("/").pop());
      const data = JSON.parse(options.body);
      const patch = Object.fromEntries(Object.entries(data.fields).map(([k, v]) => [k, decode(v)]));
      docs.set(key("pk_battle_client_presence", id), { ...(docs.get(key("pk_battle_client_presence", id)) || {}), ...patch });
      return Response.json({ name: key("pk_battle_client_presence", id), fields: data.fields });
    }
    if (url.endsWith(":rollback")) return Response.json({});
    throw new Error("Unexpected fetch URL: " + url);
  };
  return {
    docs,
    restore() { globalThis.fetch = originalFetch; },
    get(collection, id) { return docs.get(prefix + collection + "/" + id); },
  };
}
function documentFromStored(name, data) {
  return { name, fields: fields(data) };
}
const key = (collection, id) => prefix + collection + "/" + id;

test("PK invite resolves the immutable numeric User ID registry and creates a short-lived invite", async () => {
  const h = harness({
    [key("live_rooms", "room-1")]: { roomId: "room-1", hostUid: "host-a", liveMode: "pk_battle", status: "live" },
    [key("user_id_registry", "1234567")]: { uid: "host-b" },
    [key("live_rooms", "room-b")]: { roomId: "room-b", hostUid: "host-b", liveMode: "standard", status: "live" },
  });
  try {
    const result = await invitePkOpponent({
      uid: "host-a", roomId: "room-1", targetUserId: "1234567", env, now: 1_800_000_000_000,
    });
    assert.equal(result.status, "pending");
    assert.equal(result.toUid, "host-b");
    assert.equal(Date.parse(result.expiresAt) - Date.parse(result.createdAt), 30_000);
    assert.equal(h.get("pk_invitations", "room-1").status, "pending");
  } finally { h.restore(); }
});

test("only the invited Host can accept; accepted battle waits for both Hosts to connect", async () => {
  const invitation = {
    invitationId: "pk_invite_room-1", roomId: "room-1",
    fromUid: "host-a", toUid: "host-b", targetRoomId: "room-b", status: "pending",
    createdAt: new Date(1_800_000_000_000).toISOString(),
    expiresAt: new Date(1_800_000_030_000).toISOString(),
  };
  const h = harness({
    [key("live_rooms", "room-1")]: { roomId: "room-1", hostUid: "host-a", liveMode: "pk_battle", status: "live" },
    [key("pk_invitations", "room-1")]: invitation,
    [key("live_rooms", "room-b")]: { roomId: "room-b", hostUid: "host-b", liveMode: "standard", status: "live" },
  });
  try {
    await assert.rejects(
      respondPkInvitation({ uid: "intruder", roomId: "room-1", accept: true, env, now: 1_800_000_001_000 }),
      (error) => error.status === 404,
    );
    const accepted = await respondPkInvitation({
      uid: "host-b", roomId: "room-1", accept: true, env, now: 1_800_000_001_000,
    });
    assert.equal(accepted.status, "accepted");
    assert.equal(h.get("pk_battles", "pk_room-1").status, "waiting_for_hosts");
    assert.equal(h.get("live_rooms", "room-1").pkOpponentUid, "host-b");
    assert.equal(h.get("live_rooms", "room-b").pkOpponentUid, "host-a");
    assert.equal(h.get("pk_battles", "pk_room-1").roomBId, "room-b");
  } finally { h.restore(); }
});

test("20+5 minute Battle clock starts only after both Hosts mark themselves ready", async () => {
  const h = harness({
    [key("pk_battles", "pk_room-1")]: {
      battleId: "pk_room-1", roomId: "room-1",
      hostAUid: "host-a", hostBUid: "host-b",
      status: "waiting_for_hosts", hostAReady: false, hostBReady: false,
    },
  });
  try {
    const first = await markPkHostReady({
      uid: "host-a", battleId: "pk_room-1", env, now: 1_800_000_000_000,
    });
    assert.equal(first.status, "waiting_for_hosts");
    const second = await markPkHostReady({
      uid: "host-b", battleId: "pk_room-1", env, now: 1_800_000_001_000,
    });
    assert.equal(second.status, "live");
    assert.equal(Date.parse(h.get("pk_battles", "pk_room-1").endsAt) -
      Date.parse(h.get("pk_battles", "pk_room-1").startedAt), 25 * 60_000);
  } finally { h.restore(); }
});


test("PK settlement uses verified gift ledger, excludes self-sent gifts, and persists Winner/Loser", async () => {
  const h = harness({
    [key("pk_battles", "pk_room-1")]: {
      battleId: "pk_room-1", roomAId: "room-a", roomBId: "room-b",
      hostAUid: "host-a", hostBUid: "host-b", status: "live",
      endsAt: new Date(1_800_000_000_000).toISOString(),
    },
    [key("gift_transactions", "gift-a1")]: {
      roomId: "room-a", receiverUid: "host-a", senderUid: "viewer-1", coinPrice: 80, createdAt: new Date(1_800_000_000_000 - 1_000).toISOString()
    },
    [key("gift_transactions", "gift-a2")]: {
      roomId: "room-a", receiverUid: "host-a", senderUid: "host-a", coinPrice: 900, createdAt: new Date(1_800_000_000_000 - 1_000).toISOString()
    },
    [key("gift_transactions", "gift-b1")]: {
      roomId: "room-b", receiverUid: "host-b", senderUid: "viewer-2", coinPrice: 30, createdAt: new Date(1_800_000_000_000 - 1_000).toISOString()
    },
  });
  try {
    const result = await settlePkBattle({
      battleId: "pk_room-1", env, now: 1_800_000_001_000,
    });
    assert.equal(result.status, "settled");
    assert.equal(result.outcome, "winner");
    assert.equal(result.winnerUid, "host-a");
    assert.equal(result.loserUid, "host-b");
    assert.equal(result.giftCoinsA, 80);
    assert.equal(result.giftCoinsB, 30);
    assert.equal(h.get("pk_battles", "pk_room-1").status, "settled");
    const retry = await settlePkBattle({
      battleId: "pk_room-1", env, now: 1_800_000_002_000,
    });
    assert.equal(retry.alreadySettled, true);
    assert.equal(retry.winnerUid, "host-a");
  } finally { h.restore(); }
});

test("PK settlement records Draw when tied gift scores have equal active audience", async () => {
  const endAt = 1_800_000_000_000;
  const h = harness({
    [key("pk_battles", "pk_room-2")]: {
      battleId: "pk_room-2", roomAId: "room-a", roomBId: "room-b",
      hostAUid: "host-a", hostBUid: "host-b", status: "live",
      endsAt: new Date(endAt).toISOString(),
    },
    [key("gift_transactions", "gift-a")]: { roomId: "room-a", receiverUid: "host-a", senderUid: "viewer-a", coinPrice: 50, createdAt: new Date(endAt - 1000).toISOString() },
    [key("gift_transactions", "gift-b")]: { roomId: "room-b", receiverUid: "host-b", senderUid: "viewer-b", coinPrice: 50, createdAt: new Date(endAt - 1000).toISOString() },
  });
  try {
    const result = await settlePkBattle({ battleId: "pk_room-2", env, now: endAt + 1000 });
    assert.equal(result.status, "settled");
    assert.equal(result.outcome, "draw");
    assert.equal(result.winnerUid, null);
    assert.equal(result.loserUid, null);
    assert.equal(result.viewerCountA, 0);
    assert.equal(result.viewerCountB, 0);
  } finally { h.restore(); }
});

test("PK settlement uses active audience presence to break tied gift scores", async () => {
  const endAt = 1_800_000_000_000;
  const h = harness({
    [key("pk_battles", "pk_room-presence")]: {
      battleId: "pk_room-presence", roomAId: "room-a", roomBId: "room-b",
      hostAUid: "host-a", hostBUid: "host-b", status: "live", endsAt: new Date(endAt).toISOString(),
    },
    [key("gift_transactions", "gift-a")]: { roomId: "room-a", receiverUid: "host-a", senderUid: "v1", coinPrice: 50, createdAt: new Date(endAt - 1000).toISOString() },
    [key("gift_transactions", "gift-b")]: { roomId: "room-b", receiverUid: "host-b", senderUid: "v2", coinPrice: 50, createdAt: new Date(endAt - 1000).toISOString() },
    [key("pk_battle_presence", "a1")]: { battleId: "pk_room-presence", roomId: "room-a", viewerUid: "v1", active: true, source: "agora_rtc_webhook", lastSeenAt: new Date(endAt - 5000).toISOString() },
    [key("pk_battle_presence", "a2")]: { battleId: "pk_room-presence", roomId: "room-a", viewerUid: "v2", active: true, source: "agora_rtc_webhook", lastSeenAt: new Date(endAt - 5000).toISOString() },
    [key("pk_battle_presence", "b1")]: { battleId: "pk_room-presence", roomId: "room-b", viewerUid: "v3", active: true, source: "agora_rtc_webhook", lastSeenAt: new Date(endAt - 5000).toISOString() },
  });
  try {
    const result = await settlePkBattle({ battleId: "pk_room-presence", env, now: endAt + 1000 });
    assert.equal(result.outcome, "winner");
    assert.equal(result.winnerUid, "host-a");
    assert.equal(result.loserUid, "host-b");
    assert.equal(result.viewerCountA, 2);
    assert.equal(result.viewerCountB, 1);
    assert.equal(result.tieBreakMethod, "active_viewers_at_battle_end");
  } finally { h.restore(); }
});

test("PK client heartbeat telemetry is stored separately and rejects a Host", async () => {
  const h = harness({
    [key("pk_battles", "pk_room-presence")]: { battleId: "pk_room-presence", roomAId: "room-a", roomBId: "room-b", hostAUid: "host-a", hostBUid: "host-b", status: "live", endsAt: new Date(1_800_000_100_000).toISOString() },
    [key("live_rooms", "room-a")]: { roomId: "room-a", pkBattleId: "pk_room-presence", status: "live", hostUid: "host-a" },
  });
  try {
    const result = await updatePkViewerPresence({ viewerUid: "viewer-1", battleId: "pk_room-presence", roomId: "room-a", env, now: 1_800_000_000_000 });
    assert.equal(result.ok, true);
    const saved = [...h.docs.entries()].find(([name]) => name.includes("/pk_battle_client_presence/"))?.[1];
    assert.equal(saved.viewerUid, "viewer-1");
    await assert.rejects(updatePkViewerPresence({ viewerUid: "host-a", battleId: "pk_room-presence", roomId: "room-a", env, now: 1_800_000_000_000 }), (error) => error.status === 403);
  } finally { h.restore(); }
});

test("PK settlement rejects calls before the server-owned battle end time", async () => {
  const h = harness({
    [key("pk_battles", "pk_room-3")]: {
      battleId: "pk_room-3", roomAId: "room-a", roomBId: "room-b",
      hostAUid: "host-a", hostBUid: "host-b", status: "live",
      endsAt: new Date(1_800_000_000_000).toISOString(),
    },
  });
  try {
    await assert.rejects(
      settlePkBattle({ battleId: "pk_room-3", env, now: 1_799_999_999_000 }),
      (error) => error.status === 409,
    );
  } finally { h.restore(); }
});
