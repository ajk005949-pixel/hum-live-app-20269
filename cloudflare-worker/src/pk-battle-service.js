import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
  queryFirestoreCollection,
  patchFirestoreDocument,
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



/**
 * Record an authenticated viewer heartbeat in a server-owned presence document.
 * Host UIDs are never counted as viewers. Clients cannot submit timestamps or counts.
 */
export async function updatePkViewerPresence({ viewerUid, battleId: rawBattleId, roomId: rawRoomId, active = true, env, now = Date.now() }) {
  assertConfigured(env);
  const viewer = uid(viewerUid, "viewerUid");
  const battleId = typeof rawBattleId === "string" && /^pk_[A-Za-z0-9_-]{1,64}$/.test(rawBattleId)
    ? rawBattleId : (() => { throw new TypeError("battleId is invalid."); })();
  const id = roomId(rawRoomId);
  if (typeof active !== "boolean") throw new TypeError("active must be boolean.");
  const accessToken = await getFirestoreAccessToken(env);
  const battleName = docName(env.FIREBASE_PROJECT_ID, "pk_battles", battleId);
  const roomName = docName(env.FIREBASE_PROJECT_ID, "live_rooms", id);
  const docs = await readDocs(env, accessToken, [battleName, roomName]);
  const battle = decode(docs.get(battleName));
  const room = decode(docs.get(roomName));
  if (!battle || !room || !["roomAId", "roomBId"].some((field) => battle[field] === id) ||
      room.pkBattleId !== battleId || room.status !== "live" || battle.status !== "live" ||
      [battle.hostAUid, battle.hostBUid].includes(viewer)) {
    throw Object.assign(new Error("Viewer is not an eligible audience member for this active PK Battle."), { status: 403 });
  }
  if (Date.parse(battle.endsAt || "") <= now) {
    throw Object.assign(new Error("PK Battle audience presence is closed."), { status: 409 });
  }
  const presenceId = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(battleId + ":" + id + ":" + viewer))
    .then((buffer) => [...new Uint8Array(buffer)].map((byte) => byte.toString(16).padStart(2, "0")).join(""));
  const fields = {
    battleId, roomId: id, viewerUid: viewer,
    active, lastSeenAt: new Date(now).toISOString(),
  };
  await patchFirestoreDocument(env, accessToken, "pk_battle_presence", presenceId, fields);
  return { ok: true, active, heartbeatAt: fields.lastSeenAt };
}

/**
 * Settle a PK Battle from server-created gift_transactions only.
 * A tied gift score is deliberately left pending until an authoritative
 * server-side audience-presence source is available; client viewerCount is
 * never accepted as a tie-breaker.
 */
export async function settlePkBattle({ battleId: rawBattleId, env, now = Date.now() }) {
  assertConfigured(env);
  if (typeof rawBattleId !== "string" || !/^pk_[A-Za-z0-9_-]{1,64}$/.test(rawBattleId)) {
    throw new TypeError("battleId is invalid.");
  }
  const projectId = env.FIREBASE_PROJECT_ID;
  const battleName = docName(projectId, "pk_battles", rawBattleId);
  const accessToken = await getFirestoreAccessToken(env);
  const battleRows = await readDocs(env, accessToken, [battleName]);
  const battle = decode(battleRows.get(battleName));
  if (!battle) throw Object.assign(new Error("PK Battle not found."), { status: 404 });
  if (battle.status === "settled" && battle.result) {
    return { ok: true, status: "settled", alreadySettled: true, ...battle.result };
  }
  if (!battle.endsAt || !Number.isFinite(Date.parse(battle.endsAt)) || now < Date.parse(battle.endsAt)) {
    throw Object.assign(new Error("PK Battle cannot settle before its server-owned end time."), { status: 409 });
  }
  if (![battle.roomAId, battle.roomBId, battle.hostAUid, battle.hostBUid].every(
    (value) => typeof value === "string" && value.length > 0,
  ) || battle.roomAId === battle.roomBId || battle.hostAUid === battle.hostBUid) {
    throw Object.assign(new Error("PK Battle room/Host relationship is invalid."), { status: 409 });
  }

  async function verifiedCoins(roomId, hostUid) {
    const rows = await queryFirestoreCollection(env, accessToken, "gift_transactions", [
      { field: "roomId", value: roomId },
      { field: "receiverUid", value: hostUid },
    ], 200);
    // A capped result is ambiguous: never settle using a truncated ledger.
    if (rows.length >= 200) {
      throw Object.assign(new Error("PK Battle gift ledger requires paginated reconciliation."), { status: 503 });
    }
    let total = 0;
    for (const row of rows) {
      const gift = decode(row);
      const createdAt = Date.parse(gift?.createdAt || "");
      if (!gift || gift.roomId !== roomId || gift.receiverUid !== hostUid ||
          gift.senderUid === hostUid || !Number.isFinite(createdAt) ||
          createdAt > Date.parse(battle.endsAt)) continue;
      if (!Number.isSafeInteger(gift.coinPrice) || gift.coinPrice < 1 ||
          !Number.isSafeInteger(total + gift.coinPrice)) {
        throw Object.assign(new Error("PK Battle gift ledger contains invalid coin data."), { status: 503 });
      }
      total += gift.coinPrice;
    }
    return total;
  }

  const [giftCoinsA, giftCoinsB] = await Promise.all([
    verifiedCoins(battle.roomAId, battle.hostAUid),
    verifiedCoins(battle.roomBId, battle.hostBUid),
  ]);
  let viewerCountA = null;
  let viewerCountB = null;
  let outcome = "winner";
  let tieBreakMethod = "verified_gift_coins";
  if (giftCoinsA === giftCoinsB) {
    const [presenceA, presenceB] = await Promise.all([
      queryFirestoreCollection(env, accessToken, "pk_battle_presence", [
        { field: "battleId", value: rawBattleId }, { field: "roomId", value: battle.roomAId },
      ], 200),
      queryFirestoreCollection(env, accessToken, "pk_battle_presence", [
        { field: "battleId", value: rawBattleId }, { field: "roomId", value: battle.roomBId },
      ], 200),
    ]);
    if (presenceA.length >= 200 || presenceB.length >= 200) {
      throw Object.assign(new Error("PK Battle audience presence requires paginated reconciliation."), { status: 503 });
    }
    const countAtBattleEnd = (rows, roomId, hostUid) => {
      const unique = new Set();
      const endMs = Date.parse(battle.endsAt);
      for (const row of rows) {
        const p = decode(row);
        const seenAt = Date.parse(p?.lastSeenAt || "");
        if (p?.battleId === rawBattleId && p?.roomId === roomId && p.active === true &&
            typeof p.viewerUid === "string" && p.viewerUid !== hostUid &&
            Number.isFinite(seenAt) && seenAt <= endMs && seenAt >= endMs - 30_000) {
          unique.add(p.viewerUid);
        }
      }
      return unique.size;
    };
    viewerCountA = countAtBattleEnd(presenceA, battle.roomAId, battle.hostAUid);
    viewerCountB = countAtBattleEnd(presenceB, battle.roomBId, battle.hostBUid);
    tieBreakMethod = "active_viewers_at_battle_end";
    if (viewerCountA === viewerCountB) outcome = "draw";
  }

  const winnerIsA = outcome === "winner" && (giftCoinsA > giftCoinsB || viewerCountA > viewerCountB);
  const result = {
    outcome,
    winnerUid: outcome === "draw" ? null : winnerIsA ? battle.hostAUid : battle.hostBUid,
    winnerRoomId: outcome === "draw" ? null : winnerIsA ? battle.roomAId : battle.roomBId,
    loserUid: outcome === "draw" ? null : winnerIsA ? battle.hostBUid : battle.hostAUid,
    loserRoomId: outcome === "draw" ? null : winnerIsA ? battle.roomBId : battle.roomAId,
    giftCoinsA, giftCoinsB, viewerCountA, viewerCountB, tieBreakMethod,
    settledAt: new Date(now).toISOString(),
  };
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Could not start PK settlement transaction.");
  try {
    const latestDocs = await readDocs(env, accessToken, [battleName], tx.transaction);
    const latest = decode(latestDocs.get(battleName));
    if (!latest) throw Object.assign(new Error("PK Battle not found."), { status: 404 });
    if (latest.status === "settled" && latest.result) {
      await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
      return { ok: true, status: "settled", alreadySettled: true, ...latest.result };
    }
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [
      update(battleName, { status: "settled", settlementStatus: "complete", result, ...result }),
    ]);
    return { ok: true, status: "settled", alreadySettled: false, ...result };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
  const winnerIsA = giftCoinsA > giftCoinsB;
  const result = {
    outcome: "winner",
    winnerUid: winnerIsA ? battle.hostAUid : battle.hostBUid,
    winnerRoomId: winnerIsA ? battle.roomAId : battle.roomBId,
    loserUid: winnerIsA ? battle.hostBUid : battle.hostAUid,
    loserRoomId: winnerIsA ? battle.roomBId : battle.roomAId,
    giftCoinsA, giftCoinsB,
    tieBreakMethod: "verified_gift_coins",
    settledAt: new Date(now).toISOString(),
  };
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Could not start PK settlement transaction.");
  try {
    const latestDocs = await readDocs(env, accessToken, [battleName], tx.transaction);
    const latest = decode(latestDocs.get(battleName));
    if (!latest) throw Object.assign(new Error("PK Battle not found."), { status: 404 });
    if (latest.status === "settled" && latest.result) {
      await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
      return { ok: true, status: "settled", alreadySettled: true, ...latest.result };
    }
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [
      update(battleName, { status: "settled", settlementStatus: "complete", result, ...result }),
    ]);
    return { ok: true, status: "settled", alreadySettled: false, ...result };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
}
