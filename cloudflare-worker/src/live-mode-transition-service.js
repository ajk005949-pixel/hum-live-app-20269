import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";

function decode(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(Object.entries(value.mapValue.fields || {}).map(([k,v]) => [k, decode(v)]));
  return null;
}
function decodeDoc(doc) {
  return doc ? Object.fromEntries(Object.entries(doc.fields || {}).map(([k,v]) => [k, decode(v)])) : null;
}
function enc(value) {
  if (value === null) return { nullValue: null };
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Number.isSafeInteger(value)) return { integerValue: String(value) };
  throw new TypeError("Unsupported mode transition value.");
}
export async function transitionLiveRoomMode({ uid, roomId, mode, premiumEntryPrice, env }) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid) ||
      typeof roomId !== "string" || !/^[A-Za-z0-9_-]{1,150}$/.test(roomId) ||
      !["standard", "premium", "pk_battle", "multi_guest"].includes(mode)) {
    throw new TypeError("Invalid live mode transition request.");
  }
  if (mode === "premium" && (!Number.isSafeInteger(premiumEntryPrice) ||
      premiumEntryPrice < 1 || premiumEntryPrice > 1000000)) {
    throw new TypeError("Premium price must be between 1 and 1,000,000 Coins.");
  }
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.FIREBASE_PROJECT_ID) {
    throw Object.assign(new Error("Live mode transition service is not configured."), { status: 503 });
  }
  const accessToken = await getFirestoreAccessToken(env);
  const name = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/live_rooms/${roomId}`;
  const tx = await beginFirestoreTransaction(env, accessToken);
  if (!tx?.transaction) throw new Error("Firestore transaction could not start.");
  try {
    const names = [name];
    const rows = await batchGetFirestoreDocuments(env, accessToken, names, tx.transaction);
    const doc = rows.find((row) => row?.found?.name === name)?.found;
    const room = decodeDoc(doc);
    if (!room || room.status !== "live") throw Object.assign(new Error("Live room is not active."), { status: 404 });
    if (room.hostUid !== uid) throw Object.assign(new Error("Only the Host can change the live mode."), { status: 403 });
    if ((room.liveMode || "standard") === mode) {
      await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
      return { ok: true, mode, unchanged: true };
    }
    if (room.liveMode === "premium" || room.premiumEntryEnabled === true) {
      const start = Date.parse(room.premiumStartedAt || "");
      if (Number.isFinite(start) && Date.now() - start < 15 * 60 * 1000) {
        throw Object.assign(new Error("Premium mode must run for at least 15 minutes before switching modes."), { status: 409 });
      }
    }
    if (room.multiGuestEnabled === true && mode !== "multi_guest") {
      const occupied = Object.values(room.seats || {}).some((seat) => seat && seat.uid);
      if (occupied) {
        throw Object.assign(new Error("All guest seats must be empty before leaving Multiple Guest mode."), { status: 409 });
      }
    }
    if (room.pkBattleId) {
      const battlePath = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/pk_battles/${room.pkBattleId}`;
      const battleRows = await batchGetFirestoreDocuments(env, accessToken, [battlePath], tx.transaction);
      const battleDoc = battleRows.find((row) => row?.found?.name === battlePath)?.found;
      const battle = decodeDoc(battleDoc);
      if (battle?.status === "live" && mode !== "pk_battle") {
        throw Object.assign(new Error("Finish the current PK Battle before changing modes."), { status: 409 });
      }
      if (mode === "pk_battle" && battle?.status === "live") {
        throw Object.assign(new Error("This room already has a PK Battle in progress."), { status: 409 });
      }
    }
    const fields = {
      liveMode: enc(mode),
      multiGuestEnabled: enc(mode === "multi_guest"),
      modeUpdatedAt: { timestampValue: new Date().toISOString() },
    };
    if (mode !== "pk_battle" && room.pkBattleId) fields.pkBattleId = { nullValue: null };
    if (mode === "premium") {
      fields.premiumEntryEnabled = enc(true);
      fields.premiumEntryPrice = enc(premiumEntryPrice);
      fields.premiumStartedAt = { timestampValue: new Date().toISOString() };
      fields.premiumEntryUpdatedAt = { timestampValue: new Date().toISOString() };
    } else if (room.premiumEntryEnabled === true) {
      fields.premiumEntryEnabled = enc(false);
    }
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [{
      update: { name, fields },
      updateMask: { fieldPaths: Object.keys(fields) },
      currentDocument: { exists: true },
    }]);
    return { ok: true, mode, premiumEntryPrice: mode === "premium" ? premiumEntryPrice : null };
  } catch (error) {
    await abortFirestoreTransaction(env, accessToken, tx.transaction).catch(() => {});
    throw error;
  }
}
