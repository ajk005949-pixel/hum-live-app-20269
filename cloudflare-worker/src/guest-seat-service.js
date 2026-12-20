import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  createFirestoreDocument,
  getFirestoreDocument,
} from "./firestore-admin.js";

const projectRoot = (env) =>
  `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;

function value(field) {
  if (!field) return null;
  if ("stringValue" in field) return field.stringValue;
  if ("booleanValue" in field) return field.booleanValue;
  if ("integerValue" in field) return Number(field.integerValue);
  if ("mapValue" in field) return Object.fromEntries(
    Object.entries(field.mapValue.fields || {}).map(([key, item]) => [key, value(item)]),
  );
  if ("nullValue" in field) return null;
  return null;
}
function decode(document) {
  return Object.fromEntries(Object.entries(document?.fields || {}).map(([key, item]) => [key, value(item)]));
}
function encode(item) {
  if (item === null || item === undefined) return { nullValue: null };
  if (typeof item === "string") return { stringValue: item };
  if (typeof item === "boolean") return { booleanValue: item };
  if (typeof item === "number" && Number.isSafeInteger(item)) return { integerValue: String(item) };
  if (typeof item === "object" && !Array.isArray(item)) {
    return { mapValue: { fields: Object.fromEntries(Object.entries(item).map(([key, child]) => [key, encode(child)])) } };
  }
  throw new TypeError("Unsupported guest seat data.");
}
async function guestRequestId(roomId, uid) {
  const bytes = new TextEncoder().encode(roomId + "|" + uid);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return "guest_" + Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join("");
}
const docName = (env, path) => `${projectRoot(env)}/${path}`;

async function getRoom(env, token, roomId) {
  try {
    return decode(await getFirestoreDocument(env, token, `live_rooms/${roomId}`));
  } catch (error) {
    if (error.status === 404) return null;
    throw error;
  }
}

export async function requestGuestSeat({ uid, roomId, env, accessToken }) {
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) throw new TypeError("Invalid room ID.");
  const room = await getRoom(env, accessToken, roomId);
  if (!room || room.status !== "live") { const error = new Error("Room not found."); error.status = 404; throw error; }
  if (room.isMultiGuest !== true || room.maxGuests !== 6 || room.hostUid === uid) {
    const error = new Error("This room does not accept guest requests."); error.status = 409; throw error;
  }
  const seats = room.seats || {};
  if (Object.values(seats).some((seat) => seat?.uid === uid)) {
    const error = new Error("You already have a seat in this room."); error.status = 409; throw error;
  }
  const requestId = await guestRequestId(roomId, uid);
  try {
    await createFirestoreDocument(env, accessToken, "guest_requests", requestId, {
      roomId: { stringValue: roomId },
      guestUid: { stringValue: uid },
      status: { stringValue: "pending" },
      createdAt: { timestampValue: new Date().toISOString() },
    });
  } catch (error) {
    if (error.status === 409) {
      const existing = decode(await getFirestoreDocument(env, accessToken, `guest_requests/${requestId}`));
      if (existing.status === "pending") return { status: "pending", alreadyRequested: true };
      const transaction = await beginFirestoreTransaction(env, accessToken);
      const path = docName(env, `guest_requests/${requestId}`);
      const rows = await batchGetFirestoreDocuments(env, accessToken, [path], transaction.transaction);
      const doc = rows.find((item) => item.found?.name === path)?.found;
      if (!doc) { const conflict = new Error("Guest request could not be safely retried."); conflict.status = 409; throw conflict; }
      const latest = decode(doc);
      if (latest.status === "pending") return { status: "pending", alreadyRequested: true };
      await commitFirestoreTransaction(env, accessToken, transaction.transaction, [{
        update: { name: path, fields: { status: { stringValue: "pending" }, createdAt: { timestampValue: new Date().toISOString() } } },
        updateMask: { fieldPaths: ["status", "createdAt"] },
      }]);
      return { status: "pending", alreadyRequested: false };
    }
    throw error;
  }
  return { status: "pending", alreadyRequested: false };
}

export async function decideGuestSeat({ uid, roomId, guestUid, decision, env, accessToken }) {
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId) ||
      typeof guestUid !== "string" || guestUid.length < 1 || guestUid.length > 128 ||
      !["accept", "reject"].includes(decision)) throw new TypeError("Invalid guest decision.");
  const transaction = await beginFirestoreTransaction(env, accessToken);
  try {
    const roomPath = docName(env, `live_rooms/${roomId}`);
    const requestPath = docName(env, `guest_requests/${await guestRequestId(roomId, guestUid)}`);
    const docs = await batchGetFirestoreDocuments(env, accessToken, [roomPath, requestPath], transaction.transaction);
    const roomDoc = docs.find((item) => item.found?.name === roomPath)?.found;
    const requestDoc = docs.find((item) => item.found?.name === requestPath)?.found;
    if (!roomDoc || !requestDoc) { const error = new Error("Guest request or room not found."); error.status = 404; throw error; }
    const room = decode(roomDoc);
    const request = decode(requestDoc);
    if (room.hostUid !== uid || room.status !== "live" || room.isMultiGuest !== true) {
      const error = new Error("Only the active room host can decide guest requests."); error.status = 403; throw error;
    }
    if (request.status !== "pending") { const error = new Error("This guest request is no longer pending."); error.status = 409; throw error; }
    const seats = room.seats || {};
    let nextSeats = seats;
    let seatName = null;
    if (decision === "accept") {
      if (Object.values(seats).some((seat) => seat?.uid === guestUid)) {
        const error = new Error("Guest already occupies a seat."); error.status = 409; throw error;
      }
      seatName = ["seat1", "seat2", "seat3", "seat4", "seat5"].find((name) => !seats[name]?.uid);
      if (!seatName) { const error = new Error("All five guest seats are occupied."); error.status = 409; throw error; }
      nextSeats = { ...seats, [seatName]: { uid: guestUid, name: null } };
    }
    const now = new Date().toISOString();
    await commitFirestoreTransaction(env, accessToken, transaction.transaction, [
      ...(decision === "accept" ? [{
        update: { name: roomPath, fields: { seats: encode(nextSeats) } },
        updateMask: { fieldPaths: ["seats"] },
      }] : []),
      {
        update: { name: requestPath, fields: {
          roomId: encode(roomId), guestUid: encode(guestUid),
          status: encode(decision === "accept" ? "accepted" : "rejected"),
          decidedAt: { timestampValue: now }, decidedBy: encode(uid),
          ...(seatName ? { seatName: encode(seatName) } : {}),
        } },
        updateMask: { fieldPaths: ["status", "decidedAt", "decidedBy", ...(seatName ? ["seatName"] : [])] },
      },
    ]);
    return { status: decision === "accept" ? "accepted" : "rejected", seatName };
  } catch (error) {
    // Transaction is discarded automatically on commit; this also covers pre-commit failures.
    throw error;
  }
}

export async function leaveGuestSeat({ uid, roomId, env, accessToken }) {
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) throw new TypeError("Invalid room ID.");
  const transaction = await beginFirestoreTransaction(env, accessToken);
  const roomPath = docName(env, `live_rooms/${roomId}`);
  const docs = await batchGetFirestoreDocuments(env, accessToken, [roomPath], transaction.transaction);
  const roomDoc = docs.find((item) => item.found?.name === roomPath)?.found;
  if (!roomDoc) { const error = new Error("Room not found."); error.status = 404; throw error; }
  const room = decode(roomDoc);
  if (room.hostUid === uid) { const error = new Error("Host cannot leave a guest seat."); error.status = 403; throw error; }
  const seats = room.seats || {};
  const seatName = Object.keys(seats).find((name) => seats[name]?.uid === uid);
  if (!seatName) { const error = new Error("You do not occupy a guest seat."); error.status = 404; throw error; }
  const nextSeats = { ...seats, [seatName]: { uid: null, name: null } };
  await commitFirestoreTransaction(env, accessToken, transaction.transaction, [{
    update: { name: roomPath, fields: { seats: encode(nextSeats) } },
    updateMask: { fieldPaths: ["seats"] },
  }]);
  return { left: true, seatName };
}
