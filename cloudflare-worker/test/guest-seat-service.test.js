import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import {
  requestGuestSeat,
  decideGuestSeat,
  leaveGuestSeat,
  setGuestMute,
} from "../src/guest-seat-service.js";

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});
const env = {
  FIREBASE_PROJECT_ID: "hum-live-test",
  MAX_GUEST_SEATS: "1",
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: "hum-live-test",
    client_email: "worker-test@hum-live-test.iam.gserviceaccount.com",
    private_key: privateKey,
    token_uri: "https://oauth2.googleapis.com/token",
  }),
};

function firestoreValue(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number") return { integerValue: String(value) };
  if (value && typeof value === "object") return {
    mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, firestoreValue(v)])) },
  };
  return { nullValue: null };
}
function firestoreFields(fields) {
  return Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, firestoreValue(v)]));
}
function makeHarness(room = {}) {
  const prefix = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/`;
  let writes = [];
  let stored = {
    roomId: "room-1", hostUid: "host-user", status: "live",
    seats: {}, seatRequests: {}, ...room,
  };
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    if (url === "https://oauth2.googleapis.com/token") return Response.json({ access_token: "worker-token" });
    if (url.endsWith(":beginTransaction")) return Response.json({ transaction: "test-tx" });
    if (url.endsWith("/documents:batchGet")) {
      const request = JSON.parse(options.body);
      return Response.json(request.documents.map((name) => ({
        found: { name, fields: firestoreFields(stored) },
      })));
    }
    if (url.endsWith(":commit")) {
      writes = JSON.parse(options.body).writes;
      const update = writes[0]?.update?.fields || {};
      const decode = (v) => {
        if ("mapValue" in v) return Object.fromEntries(Object.entries(v.mapValue.fields || {}).map(([k, x]) => [k, decode(x)]));
        if ("stringValue" in v) return v.stringValue;
        if ("integerValue" in v) return Number(v.integerValue);
        if ("booleanValue" in v) return v.booleanValue;
        return null;
      };
      for (const [key, value] of Object.entries(update)) stored[key] = decode(value);
      return Response.json({ writeResults: writes.map(() => ({})) });
    }
    if (url.endsWith(":rollback")) return Response.json({});
    throw new Error(`Unexpected fetch URL: ${url}`);
  };
  return {
    restore() { globalThis.fetch = originalFetch; },
    get writes() { return writes; },
    get room() { return stored; },
  };
}

test("viewer requests a seat without receiving publisher status", async () => {
  const h = makeHarness();
  try {
    const result = await requestGuestSeat({ uid: "viewer-1", roomId: "room-1", env });
    assert.equal(result.status, "pending");
    assert.equal(h.room.seatRequests["viewer-1"].status, "pending");
    assert.deepEqual(h.room.seats, {});
  } finally { h.restore(); }
});

test("only host can approve a pending guest and approval creates publisher seat", async () => {
  const h = makeHarness({ seatRequests: { "viewer-1": { uid: "viewer-1", status: "pending" } } });
  try {
    await assert.rejects(
      decideGuestSeat({ uid: "viewer-1", roomId: "room-1", guestUid: "viewer-1", decision: "approve", env }),
      (error) => error.status === 403,
    );
    const result = await decideGuestSeat({
      uid: "host-user", roomId: "room-1", guestUid: "viewer-1", decision: "approve", env,
    });
    assert.equal(result.status, "approved");
    assert.equal(h.room.seats["viewer-1"].status, "approved");
  } finally { h.restore(); }
});

test("guest capacity is enforced and a guest cannot self-promote", async () => {
  const h = makeHarness({
    seatRequests: {
      "viewer-1": { uid: "viewer-1", status: "pending" },
      "viewer-2": { uid: "viewer-2", status: "pending" },
    },
    seats: { "viewer-1": { uid: "viewer-1", status: "approved" } },
  });
  try {
    await assert.rejects(
      decideGuestSeat({ uid: "host-user", roomId: "room-1", guestUid: "viewer-2", decision: "approve", env }),
      (error) => error.status === 409,
    );
    assert.equal(h.writes.length, 0);
    assert.equal(h.room.seats["viewer-2"], undefined);
  } finally { h.restore(); }
});

test("guest can leave own seat and another viewer cannot remove it", async () => {
  const h = makeHarness({ seats: { "viewer-1": { uid: "viewer-1", status: "approved" } } });
  try {
    await assert.rejects(
      leaveGuestSeat({ uid: "viewer-2", roomId: "room-1", guestUid: "viewer-1", env }),
      (error) => error.status === 403,
    );
    const result = await leaveGuestSeat({ uid: "viewer-1", roomId: "room-1", env });
    assert.equal(result.status, "left");
    assert.equal(h.room.seats["viewer-1"], undefined);
  } finally { h.restore(); }
});


test("only the host can change the active guest microphone mute state", async () => {
  const h = makeHarness({ seats: { "viewer-1": { uid: "viewer-1", status: "approved", muted: false } } });
  try {
    await assert.rejects(
      setGuestMute({ uid: "viewer-1", roomId: "room-1", guestUid: "viewer-1", muted: true, env }),
      (error) => error.status === 403,
    );
    const result = await setGuestMute({
      uid: "host-user", roomId: "room-1", guestUid: "viewer-1", muted: true, env,
    });
    assert.equal(result.muted, true);
    assert.equal(h.room.seats["viewer-1"].muted, true);
  } finally { h.restore(); }
});
