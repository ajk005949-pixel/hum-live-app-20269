import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";

const DEFAULT_MAX_GUEST_SEATS = 4;

function documentName(projectId, roomId) {
  if (typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(roomId)) {
    throw new TypeError("roomId is invalid.");
  }
  return `projects/${projectId}/databases/(default)/documents/live_rooms/${roomId}`;
}

function decode(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decode(item)]),
  );
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(decode);
  if ("nullValue" in value) return null;
  return null;
}

function decodeDocument(document) {
  return Object.fromEntries(
    Object.entries(document?.fields || {}).map(([key, value]) => [key, decode(value)]),
  );
}

function encode(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (typeof value === "number" && Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (typeof value === "object" && Array.isArray(value)) {
    return { arrayValue: { values: value.map(encode) } };
  }
  if (typeof value === "object") {
    return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)])) } };
  }
  throw new TypeError("Unsupported guest-seat value.");
}

function guestSeatLimit(env) {
  const configured = Number(env.MAX_GUEST_SEATS ?? DEFAULT_MAX_GUEST_SEATS);
  if (!Number.isInteger(configured) || configured < 1 || configured > 8) {
    throw new Error("MAX_GUEST_SEATS must be an integer from 1 to 8.");
  }
  return configured;
}

async function mutateRoom({ uid, roomId, env, mutate }) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new TypeError("Authenticated user is invalid.");
  }
  const accessToken = await getFirestoreAccessToken(env);
  const transaction = await beginFirestoreTransaction(env, accessToken);
  const transactionId = transaction?.transaction;
  if (!transactionId) throw new Error("Firestore transaction could not start.");
  try {
    const name = documentName(env.FIREBASE_PROJECT_ID, roomId);
    const response = await batchGetFirestoreDocuments(env, accessToken, [name], transactionId);
    const found = response.find((item) => item?.found?.name === name)?.found;
    if (!found) throw Object.assign(new Error("Live room not found."), { status: 404 });
    const room = decodeDocument(found);
    if (room.status !== "live" || room.roomId !== roomId) {
      throw Object.assign(new Error("Live room is not active."), { status: 404 });
    }
    const result = mutate({ room, name, uid, maxSeats: guestSeatLimit(env) });
    if (!result?.fields) {
      await abortFirestoreTransaction(env, accessToken, transactionId).catch(() => {});
      return result?.response ?? {};
    }
    const fields = Object.fromEntries(Object.entries(result.fields).map(([key, value]) => [key, encode(value)]));
    await commitFirestoreTransaction(env, accessToken, transactionId, [{
      update: { name, fields },
      updateMask: { fieldPaths: Object.keys(fields) },
      currentDocument: { exists: true },
    }]);
    return result.response ?? {};
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, transactionId).catch(() => {});
    throw error;
  }
}

/** A viewer can request a seat, but this never grants publisher access. */
export function requestGuestSeat({ uid, roomId, env }) {
  return mutateRoom({ uid, roomId, env, mutate: ({ room, uid }) => {
    if (room.hostUid === uid) throw Object.assign(new Error("Host already has publisher access."), { status: 400 });
    const seats = room.seats && typeof room.seats === "object" ? { ...room.seats } : {};
    const requests = room.seatRequests && typeof room.seatRequests === "object" ? { ...room.seatRequests } : {};
    if (Object.values(seats).some((seat) => seat?.uid === uid && seat?.status === "approved")) {
      return { response: { status: "approved", alreadyProcessed: true } };
    }
    const existing = requests[uid];
    if (existing?.status === "pending") return { response: { status: "pending", alreadyProcessed: true } };
    requests[uid] = { uid, status: "pending", requestedAt: new Date().toISOString() };
    return { fields: { seatRequests: requests }, response: { status: "pending" } };
  }});
}

/** Only the room host can approve or reject a pending guest request. */
export function decideGuestSeat({ uid, roomId, guestUid, decision, env }) {
  return mutateRoom({ uid, roomId, env, mutate: ({ room, uid, maxSeats }) => {
    if (room.hostUid !== uid) throw Object.assign(new Error("Only the host can manage guest seats."), { status: 403 });
    if (typeof guestUid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(guestUid) ||
        !["approve", "reject"].includes(decision)) throw new TypeError("Guest seat decision is invalid.");
    const requests = room.seatRequests && typeof room.seatRequests === "object" ? { ...room.seatRequests } : {};
    const request = requests[guestUid];
    if (request?.status !== "pending") throw Object.assign(new Error("No pending seat request exists."), { status: 409 });
    const seats = room.seats && typeof room.seats === "object" ? { ...room.seats } : {};
    if (decision === "approve") {
      const occupied = Object.values(seats).filter((seat) => seat?.status === "approved").length;
      if (occupied >= maxSeats) throw Object.assign(new Error("All guest seats are occupied."), { status: 409 });
      if (Object.values(seats).some((seat) => seat?.uid === guestUid)) {
        throw Object.assign(new Error("Guest already occupies a seat."), { status: 409 });
      }
      seats[guestUid] = { uid: guestUid, status: "approved", approvedAt: new Date().toISOString() };
      requests[guestUid] = { ...request, status: "approved", decidedAt: new Date().toISOString() };
      return { fields: { seats, seatRequests: requests }, response: { status: "approved", guestUid } };
    }
    requests[guestUid] = { ...request, status: "rejected", decidedAt: new Date().toISOString() };
    return { fields: { seatRequests: requests }, response: { status: "rejected", guestUid } };
  }});
}

/** A guest may leave their own seat; only the host can remove another guest. */
export function leaveGuestSeat({ uid, roomId, guestUid = uid, env }) {
  return mutateRoom({ uid, roomId, env, mutate: ({ room, uid }) => {
    if (guestUid !== uid && room.hostUid !== uid) {
      throw Object.assign(new Error("Only the host can remove another guest."), { status: 403 });
    }
    const seats = room.seats && typeof room.seats === "object" ? { ...room.seats } : {};
    const seat = seats[guestUid];
    if (!seat || seat.uid !== guestUid || seat.status !== "approved") {
      return { response: { status: "not_seated", guestUid } };
    }
    delete seats[guestUid];
    return { fields: { seats }, response: { status: "left", guestUid } };
  }});
}


/** Host-controlled mute state is consumed by the guest client and applied locally. */
export function setGuestMute({ uid, roomId, guestUid, muted, env }) {
  return mutateRoom({ uid, roomId, env, mutate: ({ room, uid }) => {
    if (room.hostUid !== uid) throw Object.assign(new Error("Only the host can mute a guest."), { status: 403 });
    if (typeof guestUid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(guestUid) ||
        typeof muted !== "boolean") throw new TypeError("Guest mute request is invalid.");
    const seats = room.seats && typeof room.seats === "object" ? { ...room.seats } : {};
    const seat = seats[guestUid];
    if (!seat || seat.uid !== guestUid || seat.status !== "approved") {
      throw Object.assign(new Error("Guest does not occupy an active seat."), { status: 409 });
    }
    seats[guestUid] = { ...seat, muted };
    return { fields: { seats }, response: { status: "updated", guestUid, muted } };
  }});
}
