import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  queryFirestoreCollection,
} from "./firestore-admin.js";

const docName = (projectId, collection, id) =>
  `projects/${projectId}/databases/(default)/documents/${collection}/`;

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decodeValue(item)]),
  );
  return null;
}
function decode(document) {
  if (!document) return null;
  return Object.fromEntries(Object.entries(document.fields || {}).map(([key, value]) => [key, decodeValue(value)]));
}
function encode(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (value && typeof value === "object") return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k,v]) => [k,encode(v)])) } };
  throw new TypeError("Invalid Multi-Guest value.");
}
const fields = (data) => Object.fromEntries(Object.entries(data).map(([k,v]) => [k,encode(v)]));
function update(name, data) {
  return { update: { name, fields: fields(data) }, updateMask: { fieldPaths: Object.keys(data) }, currentDocument: { exists: true } };
}
function create(name, data) {
  return { update: { name, fields: fields(data) }, currentDocument: { exists: false } };
}
function validUid(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) throw new TypeError("Invalid user.");
  return value;
}
function assertConfigured(env) {
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Multi-Guest service is not configured."), { status: 503 });
  }
}
async function readDocs(env, token, names, transaction) {
  const rows = await batchGetFirestoreDocuments(env, token, names, transaction);
  const result = new Map();
  for (const row of rows) {
    if (row?.found?.name) result.set(row.found.name, row.found);
    if (row?.missing) result.set(row.missing, null);
  }
  return result;
}

/** Host sends a private invitation to a numeric User ID; no seat is reserved until acceptance. */
export async function inviteMultiGuest({ uid: actor, roomId, targetUserId, env, now = Date.now() }) {
  assertConfigured(env);
  const hostUid = validUid(actor);
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) throw new TypeError("Invalid room.");
  const targetId = String(targetUserId ?? "").trim();
  if (!/^[0-9]{7,9}$/.test(targetId)) throw new TypeError("Enter a valid numeric User ID.");
  const token = await getFirestoreAccessToken(env);
  const project = env.FIREBASE_PROJECT_ID;
  const roomPath = docName(project, "live_rooms", roomId);
  const registryPath = docName(project, "user_id_registry", targetId);
  const tx = await beginFirestoreTransaction(env, token);
  try {
    const docs = await readDocs(env, token, [roomPath, registryPath], tx.transaction);
    const room = decode(docs.get(roomPath));
    const registry = decode(docs.get(registryPath));
    if (!room || room.status !== "live" || room.liveMode !== "multi_guest" ||
        room.multiGuestEnabled !== true || room.hostUid !== hostUid) {
      throw Object.assign(new Error("Only the Host of an active Multiple Guest room can invite guests."), { status: 403 });
    }
    const targetUid = validUid(registry?.uid);
    if (targetUid === hostUid) throw Object.assign(new Error("The Host cannot occupy a guest seat."), { status: 409 });
    const seats = room.seats || {};
    if (Object.values(seats).some((seat) => seat?.uid === targetUid)) {
      throw Object.assign(new Error("This user already has a guest seat."), { status: 409 });
    }
    if (!Object.keys(seats).length || Object.keys(seats).length > 5 ||
        Object.keys(seats).some((key) => !/^seat[1-5]$/.test(key))) {
      throw Object.assign(new Error("The room guest-seat configuration is invalid."), { status: 409 });
    }
    const notificationId = `mg_${roomId}`;
    const notificationPath = docName(project, `users/${targetUid}/notifications`, notificationId);
    const prior = await readDocs(env, token, [notificationPath], tx.transaction);
    const existing = decode(prior.get(notificationPath));
    if (existing?.actionType === "multi_guest_invitation" && existing.read !== true &&
        Date.parse(existing.expiresAt || "") > now) {
      throw Object.assign(new Error("An invitation is already pending for this room."), { status: 409 });
    }
    const expiresAt = new Date(now + 60_000).toISOString();
    const notification = {
      type: "Live", title: "Multiple Guest Invitation",
      message: "A Host invited you to join their live stream as a guest. Accept within 60 seconds.",
      read: false, isRead: false, actionType: "multi_guest_invitation",
      roomId, hostUid, expiresAt, createdAt: new Date(now).toISOString(),
    };
    await commitFirestoreTransaction(env, token, tx.transaction, [
      prior.get(notificationPath) ? update(notificationPath, notification) : create(notificationPath, notification),
    ]);
    return { ok: true, status: "pending", roomId, targetUid, expiresAt };
  } catch (error) {
    await abortFirestoreTransaction(env, token, tx.transaction).catch(() => {});
    throw error;
  }
}

/** Invitee alone may accept/reject; accepting atomically claims the first free one of five seats. */
export async function respondMultiGuest({ uid: actor, roomId, accept, env, now = Date.now() }) {
  assertConfigured(env);
  const guestUid = validUid(actor);
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId) ||
      typeof accept !== "boolean") throw new TypeError("Invalid invitation response.");
  const token = await getFirestoreAccessToken(env);
  const project = env.FIREBASE_PROJECT_ID;
  const roomPath = docName(project, "live_rooms", roomId);
  const notificationPath = docName(project, `users/${guestUid}/notifications`, `mg_${roomId}`);
  const tx = await beginFirestoreTransaction(env, token);
  try {
    const docs = await readDocs(env, token, [roomPath, notificationPath], tx.transaction);
    const room = decode(docs.get(roomPath));
    const invite = decode(docs.get(notificationPath));
    if (!invite || invite.actionType !== "multi_guest_invitation" || invite.hostUid === guestUid ||
        invite.roomId !== roomId || invite.read === true) {
      throw Object.assign(new Error("No pending invitation was found for this account."), { status: 404 });
    }
    if (Date.parse(invite.expiresAt || "") <= now) {
      throw Object.assign(new Error("This invitation has expired."), { status: 410 });
    }
    if (!accept) {
      await commitFirestoreTransaction(env, token, tx.transaction, [
        update(notificationPath, { read: true, isRead: true, response: "rejected", respondedAt: new Date(now).toISOString() }),
      ]);
      return { ok: true, status: "rejected", roomId };
    }
    if (!room || room.status !== "live" || room.liveMode !== "multi_guest" ||
        room.multiGuestEnabled !== true) {
      throw Object.assign(new Error("This Multiple Guest room is no longer available."), { status: 409 });
    }
    const seats = room.seats || {};
    if (Object.values(seats).some((seat) => seat?.uid === guestUid)) {
      throw Object.assign(new Error("You already occupy a seat in this room."), { status: 409 });
    }
    const seatKey = ["seat1","seat2","seat3","seat4","seat5"].find((key) => !seats[key]?.uid);
    if (!seatKey) throw Object.assign(new Error("All five guest seats are full."), { status: 409 });
    const profilePath = docName(project, "public_profiles", guestUid);
    const profileDocs = await readDocs(env, token, [profilePath], tx.transaction);
    const profile = decode(profileDocs.get(profilePath));
    const guestName = String(profile?.name || "Guest").slice(0, 50);
    const updatedSeats = { ...seats, [seatKey]: { uid: guestUid, name: guestName, joinedAt: new Date(now).toISOString() } };
    await commitFirestoreTransaction(env, token, tx.transaction, [
      update(roomPath, { seats: updatedSeats }),
      update(notificationPath, { read: true, isRead: true, response: "accepted", seat: seatKey, respondedAt: new Date(now).toISOString() }),
    ]);
    return { ok: true, status: "accepted", roomId, seat: seatKey };
  } catch (error) {
    await abortFirestoreTransaction(env, token, tx.transaction).catch(() => {});
    throw error;
  }
}


/** Release only the authenticated guest's own seat when they leave the room. */
export async function leaveMultiGuest({ uid: actor, roomId, env }) {
  assertConfigured(env);
  const guestUid = validUid(actor);
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) throw new TypeError("Invalid room.");
  const token = await getFirestoreAccessToken(env);
  const path = docName(env.FIREBASE_PROJECT_ID, "live_rooms", roomId);
  const tx = await beginFirestoreTransaction(env, token);
  try {
    const docs = await readDocs(env, token, [path], tx.transaction);
    const room = decode(docs.get(path));
    if (!room) throw Object.assign(new Error("Live room not found."), { status: 404 });
    const seats = room.seats || {};
    const seatKey = Object.keys(seats).find((key) => seats[key]?.uid === guestUid);
    if (!seatKey) {
      await abortFirestoreTransaction(env, token, tx.transaction).catch(() => {});
      return { ok: true, status: "already_left" };
    }
    const updatedSeats = { ...seats, [seatKey]: { uid: null, name: null } };
    await commitFirestoreTransaction(env, token, tx.transaction, [update(path, { seats: updatedSeats })]);
    return { ok: true, status: "left", seat: seatKey };
  } catch (error) {
    await abortFirestoreTransaction(env, token, tx.transaction).catch(() => {});
    throw error;
  }
}
