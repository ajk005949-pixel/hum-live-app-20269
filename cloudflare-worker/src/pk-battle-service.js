import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  queryFirestoreCollection,
} from "./firestore-admin.js";

const docName = (projectId, collection, id) =>
  `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;

function decodeValue(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decodeValue(item)]),
  );
  if ("arrayValue" in value) return (value.arrayValue.values || []).map(decodeValue);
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
  if (typeof value === "number" && Number.isFinite(value)) return { doubleValue: value };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  if (value && typeof value === "object") return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)])) } };
  throw new TypeError("Unsupported PK Battle value.");
}
const fields = (data) => Object.fromEntries(Object.entries(data).map(([key, value]) => [key, encode(value)]));
function found(rows) {
  const result = new Map();
  for (const row of rows) {
    if (row?.found?.name) result.set(row.found.name, row.found);
    if (row?.missing) result.set(row.missing, null);
  }
  return result;
}
function create(name, data) {
  return { update: { name, fields: fields(data) }, currentDocument: { exists: false } };
}
function update(name, data, paths = Object.keys(data)) {
  return { update: { name, fields: fields(data) }, updateMask: { fieldPaths: paths }, currentDocument: { exists: true } };
}
function uid(value, field = "uid") {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) throw new TypeError(`${field} is invalid.`);
  return value;
}
function roomId(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(value)) throw new TypeError("roomId is invalid.");
  return value;
}
function numericId(value) {
  const id = String(value ?? "").trim();
  if (!/^[0-9]{7,9}$/.test(id)) throw new TypeError("A valid numeric User ID is required.");
  return id;
}
function assertConfigured(env) {
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("PK Battle service is not configured."), { status: 503 });
  }
}
async function readDocs(env, token, names, transaction) {
  const rows = await batchGetFirestoreDocuments(env, token, names, transaction);
  return found(rows);
}

/** Create a 30-second invitation from a live PK host to a numeric User ID. */
export async function invitePkOpponent({ uid: actorUid, roomId: rawRoomId, targetUserId, env, now = Date.now() }) {
  assertConfigured(env);
  const hostUid = uid(actorUid);
  const id = roomId(rawRoomId);
  const targetId = numericId(targetUserId);
  const projectId = env.FIREBASE_PROJECT_ID;
  const roomName = docName(projectId, "live_rooms", id);
  const registryName = docName(projectId, "user_id_registry", targetId);
  const inviteName = docName(projectId, "pk_invitations", id);
  const accessToken = await getFirestoreAccessToken(env);
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Could not start PK invitation transaction.");
  try {
    const docs = await readDocs(env, accessToken, [roomName, registryName, inviteName], tx.transaction);
    const room = decode(docs.get(roomName));
    const registry = decode(docs.get(registryName));
    if (!room || room.status !== "live" || room.liveMode !== "pk_battle" || room.hostUid !== hostUid || room.pkBattleId) {
      throw Object.assign(new Error("Only the owner of an active PK Battle room can invite an opponent."), { status: 403 });
    }
    if (!registry?.uid || registry.uid === hostUid) throw Object.assign(new Error("The selected User ID is invalid."), { status: 404 });
    const prior = decode(docs.get(inviteName));
    if (prior?.status === "pending" && Date.parse(prior.expiresAt || "") > now) {
      throw Object.assign(new Error("A PK invitation is already pending for this room."), { status: 409 });
    }
    const targetUid = uid(registry.uid, "targetUid");
    const targetRooms = await queryFirestoreCollection(env, accessToken, "live_rooms", [
      { field: "hostUid", value: targetUid }, { field: "status", value: "live" },
    ], 2);
    if (targetRooms.length !== 1) {
      throw Object.assign(new Error("The invited Host must have exactly one active Live Room."), { status: 409 });
    }
    const targetRoomDocument = targetRooms[0];
    const targetRoomId = targetRoomDocument.name?.split("/").pop();
    const targetRoom = decode(targetRoomDocument);
    if (!targetRoomId || targetRoom.liveMode === "pk_battle" || targetRoom.pkBattleId) {
      throw Object.assign(new Error("This Host is already in a PK Battle."), { status: 409 });
    }
    const notificationName = docName(projectId, `users/${targetUid}/notifications`, `pk_${id}`);
    const notificationDocs = await readDocs(env, accessToken, [notificationName], tx.transaction);
    const invitationId = `pk_invite_${id}`;
    const createdAt = new Date(now).toISOString();
    const expiresAt = new Date(now + 30_000).toISOString();
    const invitation = {
      invitationId, roomId: id, fromUid: hostUid, toUid: targetUid,
      targetUserId: Number(targetId), targetRoomId, status: "pending", createdAt, expiresAt,
    };
    const notification = {
      type: "Live", title: "PK Battle Invitation",
      message: "A Host invited you to join a PK Battle. Accept within 30 seconds.",
      read: false, isRead: false, createdAt,
      actionType: "pk_invitation", roomId: id, invitationId,
      fromUid: hostUid, expiresAt,
    };
    const writes = [
      docs.get(inviteName) ? update(inviteName, invitation) : create(inviteName, invitation),
      notificationDocs.get(notificationName) ? update(notificationName, notification) : create(notificationName, notification),
    ];
    await commitFirestoreTransaction(env, accessToken, tx.transaction, writes);
    return { ok: true, ...invitation };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
}

/** Accept or reject an invitation addressed to the authenticated Host. */
export async function respondPkInvitation({ uid: actorUid, roomId: rawRoomId, accept, env, now = Date.now() }) {
  assertConfigured(env);
  const hostUid = uid(actorUid);
  const id = roomId(rawRoomId);
  if (typeof accept !== "boolean") throw new TypeError("accept must be a boolean.");
  const projectId = env.FIREBASE_PROJECT_ID;
  const inviteName = docName(projectId, "pk_invitations", id);
  const roomName = docName(projectId, "live_rooms", id);
  const battleId = `pk_${id}`;
  const battleName = docName(projectId, "pk_battles", battleId);
  const accessToken = await getFirestoreAccessToken(env);
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Could not start PK response transaction.");
  try {
    const docs = await readDocs(env, accessToken, [inviteName, roomName, battleName], tx.transaction);
    const invitation = decode(docs.get(inviteName));
    const room = decode(docs.get(roomName));
    if (!invitation || invitation.status !== "pending" || invitation.toUid !== hostUid) {
      throw Object.assign(new Error("No pending PK invitation was found for this Host."), { status: 404 });
    }
    if (Date.parse(invitation.expiresAt || "") <= now) {
      throw Object.assign(new Error("This PK invitation has expired."), { status: 410 });
    }
    if (!room || room.status !== "live" || room.liveMode !== "pk_battle" || room.hostUid !== invitation.fromUid) {
      throw Object.assign(new Error("The inviting PK room is no longer active."), { status: 409 });
    }
    const targetRoomId = roomId(invitation.targetRoomId);
    const targetRoomName = docName(projectId, "live_rooms", targetRoomId);
    const targetDocs = await readDocs(env, accessToken, [targetRoomName], tx.transaction);
    const targetRoom = decode(targetDocs.get(targetRoomName));
    if (!targetRoom || targetRoom.status !== "live" || targetRoom.hostUid !== hostUid ||
        targetRoom.liveMode === "pk_battle" || targetRoom.pkBattleId) {
      throw Object.assign(new Error("Your Live Room is no longer available for PK Battle."), { status: 409 });
    }
    if (!accept) {
      await commitFirestoreTransaction(env, accessToken, tx.transaction, [
        update(inviteName, { status: "rejected", respondedAt: new Date(now).toISOString() }, ["status", "respondedAt"]),
      ]);
      return { ok: true, status: "rejected", roomId: id };
    }
    if (docs.get(battleName)) throw Object.assign(new Error("This PK Battle has already been paired."), { status: 409 });
    const acceptedAt = new Date(now).toISOString();
    const battle = {
      battleId, roomAId: id, roomBId: targetRoomId,
      hostAUid: invitation.fromUid, hostBUid: hostUid,
      status: "waiting_for_hosts", hostAReady: false, hostBReady: false,
      createdAt: acceptedAt, giftCoinsA: 0, giftCoinsB: 0,
    };
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [
      update(inviteName, { status: "accepted", respondedAt: acceptedAt }, ["status", "respondedAt"]),
      create(battleName, battle),
      update(roomName, { pkBattleId: battleId, pkOpponentUid: hostUid, pkOpponentRoomId: targetRoomId },
        ["pkBattleId", "pkOpponentUid", "pkOpponentRoomId"]),
      update(targetRoomName, { liveMode: "pk_battle", pkBattleId: battleId, pkOpponentUid: invitation.fromUid, pkOpponentRoomId: id },
        ["liveMode", "pkBattleId", "pkOpponentUid", "pkOpponentRoomId"]),
    ]);
    return { ok: true, status: "accepted", battleId, roomId: targetRoomId, opponentRoomId: id, role: "opponent_host" };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
}

/** Mark one of the two Hosts ready; the authoritative 20+5 minute clock starts once both are connected. */
export async function markPkHostReady({ uid: actorUid, battleId: rawBattleId, env, now = Date.now() }) {
  assertConfigured(env);
  const hostUid = uid(actorUid);
  if (typeof rawBattleId !== "string" || !/^pk_[A-Za-z0-9_-]{1,64}$/.test(rawBattleId)) throw new TypeError("battleId is invalid.");
  const projectId = env.FIREBASE_PROJECT_ID;
  const battleName = docName(projectId, "pk_battles", rawBattleId);
  const accessToken = await getFirestoreAccessToken(env);
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Could not start PK readiness transaction.");
  try {
    const docs = await readDocs(env, accessToken, [battleName], tx.transaction);
    const battle = decode(docs.get(battleName));
    if (!battle || ![battle.hostAUid, battle.hostBUid].includes(hostUid)) {
      throw Object.assign(new Error("PK Battle not found for this Host."), { status: 404 });
    }
    if (battle.status === "live") {
      await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
      return { ok: true, status: "live", startedAt: battle.startedAt };
    }
    if (battle.status !== "waiting_for_hosts") throw Object.assign(new Error("PK Battle is not waiting for Hosts."), { status: 409 });
    const hostAReady = battle.hostAReady || battle.hostAUid === hostUid;
    const hostBReady = battle.hostBReady || battle.hostBUid === hostUid;
    const bothReady = hostAReady && hostBReady;
    const startedAt = bothReady ? new Date(now).toISOString() : null;
    const patch = {
      hostAReady, hostBReady,
      ...(bothReady ? { status: "live", startedAt, endsAt: new Date(now + 25 * 60_000).toISOString() } : {}),
    };
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [update(battleName, patch)]);
    return { ok: true, status: bothReady ? "live" : "waiting_for_hosts", startedAt };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
}
