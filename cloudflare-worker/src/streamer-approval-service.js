import {
  beginFirestoreTransaction, batchGetFirestoreDocuments,
  commitFirestoreTransaction, abortFirestoreTransaction,
} from "./firestore-admin.js";

function documentName(projectId, collection, id) {
  if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(id)) throw new TypeError("Invalid Firestore document identifier.");
  return "projects/" + projectId + "/databases/(default)/documents/" + collection + "/" + id;
}

function decodeDocument(document) {
  if (!document) return null;
  const result = {};
  for (const [key, value] of Object.entries(document.fields || {})) {
    if ("stringValue" in value) result[key] = value.stringValue;
    else if ("booleanValue" in value) result[key] = value.booleanValue;
    else if ("integerValue" in value) result[key] = Number(value.integerValue);
    else if ("timestampValue" in value) result[key] = value.timestampValue;
    else result[key] = null;
  }
  return result;
}

// Streamer is a trusted capability on a User account, never a fourth app role.
export async function setStreamerCapability({
  actorUid, role, targetUid, approved, env, getAccessToken,
  beginTransaction = beginFirestoreTransaction,
  batchGet = batchGetFirestoreDocuments,
  commitTransaction = commitFirestoreTransaction,
  abortTransaction = abortFirestoreTransaction,
  now = () => new Date().toISOString(),
  createAuditId = () => crypto.randomUUID(),
}) {
  if (role !== "Super Owner" || !env.SUPER_OWNER_UID || actorUid !== env.SUPER_OWNER_UID) {
    throw Object.assign(new Error("Super Owner access is required."), { status: 403 });
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON || typeof getAccessToken !== "function") {
    throw Object.assign(new Error("Streamer approval service is not configured."), { status: 503 });
  }
  if (typeof targetUid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(targetUid) || targetUid === actorUid) {
    throw new TypeError("A valid target User account is required.");
  }
  if (typeof approved !== "boolean") throw new TypeError("Streamer approval must be true or false.");

  const userName = documentName(env.FIREBASE_PROJECT_ID, "users", targetUid);
  const auditId = createAuditId();
  const auditName = documentName(env.FIREBASE_PROJECT_ID, "streamer_capability_audit", auditId);
  const accessToken = await getAccessToken(env);
  const transaction = await beginTransaction(env, accessToken);
  const transactionToken = transaction && transaction.transaction;
  if (!transactionToken) throw new Error("Firestore did not start the approval transaction.");

  try {
    const docs = await batchGet(env, accessToken, [userName, auditName], transactionToken);
    const found = new Map();
    for (const item of docs) {
      if (item.found && item.found.name) found.set(item.found.name, item.found);
      else if (item.missing) found.set(item.missing, null);
    }
    const userDocument = found.get(userName);
    if (!userDocument) throw Object.assign(new Error("Target User account was not found."), { status: 404 });
    if (found.get(auditName)) throw Object.assign(new Error("Audit identifier collision; retry the request."), { status: 409 });
    const user = decodeDocument(userDocument);
    if (user.role !== undefined && user.role !== "User") {
      throw Object.assign(new Error("Only ordinary User accounts can receive streamer capability."), { status: 409 });
    }
    const wasStreamer = user.isStreamer === true;
    if (wasStreamer === approved) {
      await abortTransaction(env, accessToken, transactionToken).catch(() => {});
      return { targetUid, isStreamer: approved, alreadyApplied: true };
    }
    const timestamp = now();
    await commitTransaction(env, accessToken, transactionToken, [
      { update: { name: userName, fields: { isStreamer: { booleanValue: approved } } },
        updateMask: { fieldPaths: ["isStreamer"] },
        currentDocument: { updateTime: userDocument.updateTime } },
      { update: { name: auditName, fields: {
          actorUid: { stringValue: actorUid }, targetUid: { stringValue: targetUid },
          action: { stringValue: approved ? "streamer_approved" : "streamer_revoked" },
          previousValue: { booleanValue: wasStreamer },
          newValue: { booleanValue: approved }, createdAt: { timestampValue: timestamp },
        } }, currentDocument: { exists: false } },
    ]);
    return { targetUid, isStreamer: approved, alreadyApplied: false };
  } catch (error) {
    await abortTransaction(env, accessToken, transactionToken).catch(() => {});
    throw error;
  }
}