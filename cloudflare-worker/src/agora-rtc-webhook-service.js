import {
  createFirestoreDocument,
  getFirestoreAccessToken,
  getFirestoreDocument,
  patchFirestoreDocument,
} from "./firestore-admin.js";

const root = (env, collection, id) =>
  `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${collection}/${id}`;

function decode(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return Number(value.doubleValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decode(item)]),
  );
  return null;
}
function unpack(document) {
  return Object.fromEntries(Object.entries(document?.fields || {}).map(([key, value]) => [key, decode(value)]));
}
async function digestId(value) {
  const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}
async function putDocument(env, token, collection, id, values) {
  let exists = false;
  try {
    await getFirestoreDocument(env, token, `${collection}/${id}`);
    exists = true;
  } catch (error) {
    if (error.status !== 404) throw error;
  }
  if (exists) return patchFirestoreDocument(env, token, collection, id, values);
  try {
    return await createFirestoreDocument(env, token, collection, id, values);
  } catch (error) {
    if (error.status !== 409) throw error;
    return patchFirestoreDocument(env, token, collection, id, values);
  }
}

/** Bind an issued Agora numeric UID to the Firebase identity for this room. */
export async function registerAgoraUid({ env, channelName, agoraUid, firebaseUid }) {
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) return;
  const token = await getFirestoreAccessToken(env);
  const id = await digestId(`${channelName}:${agoraUid}`);
  let existing = null;
  try {
    existing = unpack(await getFirestoreDocument(env, token, "agora_uid_registry/" + id));
  } catch (error) {
    if (error.status !== 404) throw error;
  }
  if (existing?.firebaseUid && existing.firebaseUid !== firebaseUid) {
    throw Object.assign(new Error("Agora numeric UID collision detected for this channel."), { status: 409 });
  }
  await putDocument(env, token, "agora_uid_registry", id, {
    channelName, agoraUid: Number(agoraUid), firebaseUid, updatedAt: new Date().toISOString(),
  });
}

/** Validate Agora's HMAC-SHA256 callback and apply authoritative RTC audience events. */
export async function handleAgoraRtcWebhook({ request, env }) {
  const secret = env.AGORA_WEBHOOK_SIGNING_SECRET;
  if (!secret || !env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.FIREBASE_PROJECT_ID) {
    throw Object.assign(new Error("Agora webhook is not configured."), { status: 503 });
  }
  const raw = await request.text();
  if (raw.length > 256_000) throw Object.assign(new Error("Webhook payload is too large."), { status: 413 });
  const signature = request.headers.get("Agora-Signature-V2") || "";
  if (!/^[a-fA-F0-9]{64}$/.test(signature)) {
    throw Object.assign(new Error("Invalid Agora signature."), { status: 401 });
  }
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const signed = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(raw)));
  const expected = [...signed].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  const actual = signature.toLowerCase();
  let mismatch = 0;
  for (let i = 0; i < expected.length; i++) mismatch |= expected.charCodeAt(i) ^ actual.charCodeAt(i);
  if (mismatch !== 0) throw Object.assign(new Error("Invalid Agora signature."), { status: 401 });

  let notice;
  try { notice = JSON.parse(raw); } catch {
    throw Object.assign(new Error("Invalid Agora webhook JSON."), { status: 400 });
  }
  if (!notice?.noticeId || notice.productId !== 1 || !Number.isInteger(notice.eventType) ||
      !notice.payload || typeof notice.payload.channelName !== "string" ||
      !Number.isSafeInteger(notice.payload.uid)) {
    throw Object.assign(new Error("Invalid Agora RTC notification payload."), { status: 400 });
  }
  // Agora Console health checks use this fixed test channel and UID.
  if (notice.payload.channelName === "test_webhook") return { ok: true, accepted: true, healthCheck: true };

  const accessToken = await getFirestoreAccessToken(env);
  const noticeDocumentId = await digestId(String(notice.noticeId));
  try {
    await getFirestoreDocument(env, accessToken, "agora_webhook_notices/" + noticeDocumentId);
    return { ok: true, accepted: true, duplicate: true };
  } catch (error) {
    if (error.status !== 404) throw error;
  }
  const eventType = notice.eventType;
  const eventState = new Map([
    [105, true], [106, false], [107, true], [108, false], [111, false], [112, true],
  ]);
  if (!eventState.has(eventType)) return { ok: true, accepted: true, ignored: true };
  const channelName = notice.payload.channelName;
  if (!/^[A-Za-z0-9_-]{1,64}$/.test(channelName)) return { ok: true, accepted: true, ignored: true };
  const occurredAt = Number(notice.payload.ts) * 1000;
  if (!Number.isFinite(occurredAt) || occurredAt <= 0) {
    throw Object.assign(new Error("Agora event timestamp is invalid."), { status: 400 });
  }

  const token = accessToken;
  const room = unpack(await getFirestoreDocument(env, token, `live_rooms/${channelName}`));
  const battleId = room.pkBattleId;
  if (room.status !== "live" || typeof battleId !== "string" || !battleId) {
    return { ok: true, accepted: true, ignored: true };
  }
  const battle = unpack(await getFirestoreDocument(env, token, `pk_battles/${battleId}`));
  if (!battle || battle.status !== "live" || ![battle.roomAId, battle.roomBId].includes(channelName)) {
    return { ok: true, accepted: true, ignored: true };
  }
  // Events after the authoritative battle end must not rewrite the audience snapshot.
  const endAt = Date.parse(battle.endsAt || "");
  if (!Number.isFinite(endAt) || occurredAt > endAt) return { ok: true, accepted: true, ignored: true };

  const registryId = await digestId(`${channelName}:${notice.payload.uid}`);
  const registry = unpack(await getFirestoreDocument(env, token, `agora_uid_registry/${registryId}`));
  if (!registry.firebaseUid || registry.channelName !== channelName) {
    return { ok: true, accepted: true, ignored: true, reason: "unmapped_uid" };
  }
  const viewerUid = registry.firebaseUid;
  if ([battle.hostAUid, battle.hostBUid].includes(viewerUid)) {
    return { ok: true, accepted: true, ignored: true, reason: "host_excluded" };
  }
  const presenceId = await digestId(`${battleId}:${channelName}:${viewerUid}`);
  const existing = unpack(await getFirestoreDocument(env, token, `pk_battle_presence/${presenceId}`).catch((error) => {
    if (error.status === 404) return null;
    throw error;
  }));
  const clientSeq = Number(notice.payload.clientSeq || 0);
  if (clientSeq && clientSeq <= Number(existing.clientSeq || 0)) {
    return { ok: true, accepted: true, duplicateOrOutOfOrder: true };
  }
  await putDocument(env, token, "pk_battle_presence", presenceId, {
    battleId, roomId: channelName, viewerUid,
    active: eventState.get(eventType),
    lastSeenAt: new Date(occurredAt).toISOString(),
    clientSeq,
    source: "agora_rtc_webhook",
    noticeId: String(notice.noticeId).slice(0, 128),
  });
  await putDocument(env, token, "agora_webhook_notices", noticeDocumentId, {
    noticeId: String(notice.noticeId).slice(0, 128),
    eventType,
    processedAt: new Date().toISOString(),
  });
  return { ok: true, accepted: true, presenceUpdated: true };
}
