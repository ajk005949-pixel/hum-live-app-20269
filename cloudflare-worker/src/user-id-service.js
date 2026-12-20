import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  abortFirestoreTransaction,
} from "./firestore-admin.js";

function stringField(fields, name, fallback = "") {
  const value = fields?.[name];
  return typeof value?.stringValue === "string" ? value.stringValue : fallback;
}

function numberField(fields, name, fallback = 0) {
  const value = fields?.[name]?.integerValue;
  const parsed = value === undefined ? fallback : Number(value);
  if (!Number.isSafeInteger(parsed) || parsed < 0) {
    throw new Error("Invalid numeric User ID counter.");
  }
  return parsed;
}

function docPath(projectId, collection, id) {
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}

function documentFromBatch(rows, path) {
  return rows.find((row) => row.document?.name === path)?.document || null;
}

function updateWrite(name, fields, updateMask, precondition) {
  return {
    update: { name, fields },
    updateMask: { fieldPaths: updateMask },
    currentDocument: precondition,
  };
}

/**
 * Assigns one immutable, globally unique numeric ID using a Firestore transaction.
 * The sequence counter and UID registry prevent collisions; retries handle contention.
 */
export async function ensureNumericUserId({ uid, env, accessToken }) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new TypeError("Invalid authenticated user.");
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  const userPath = docPath(projectId, "users", uid);
  const publicPath = docPath(projectId, "public_profiles", uid);
  const counterPath = docPath(projectId, "system_counters", "user_ids");

  for (let attempt = 0; attempt < 5; attempt += 1) {
    let transaction;
    try {
      const begun = await beginFirestoreTransaction(env, accessToken);
      transaction = begun.transaction;
      const initialRows = await batchGetFirestoreDocuments(
        env, accessToken, [userPath, publicPath, counterPath], transaction,
      );
      const userDoc = documentFromBatch(initialRows, userPath);
      const publicDoc = documentFromBatch(initialRows, publicPath);
      const counterDoc = documentFromBatch(initialRows, counterPath);
      if (!userDoc) throw Object.assign(new Error("User profile not found."), { status: 404 });

      const userFields = userDoc.fields || {};
      let userId = stringField(userFields, "userId");
      const isExistingId = /^\\d{8}$/.test(userId);
      if (userId && !isExistingId) {
        throw Object.assign(new Error("Existing numeric User ID is invalid."), { status: 409 });
      }

      let nextCounter = numberField(counterDoc?.fields, "lastIssued", 10000000);
      if (!isExistingId) {
        if (nextCounter >= 99999999) {
          throw Object.assign(new Error("Numeric User ID range is exhausted."), { status: 503 });
        }
        nextCounter += 1;
        userId = String(nextCounter);
      }

      const registryPath = docPath(projectId, "user_id_registry", userId);
      const registryRows = await batchGetFirestoreDocuments(
        env, accessToken, [registryPath], transaction,
      );
      const registryDoc = documentFromBatch(registryRows, registryPath);
      if (registryDoc && stringField(registryDoc.fields, "uid") !== uid) {
        throw Object.assign(new Error("Numeric User ID is already assigned."), { status: 409 });
      }

      const writes = [];
      if (!registryDoc) {
        writes.push({
          update: {
            name: registryPath,
            fields: {
              uid: { stringValue: uid },
              userId: { stringValue: userId },
              assignedAt: { timestampValue: new Date().toISOString() },
            },
          },
          currentDocument: { exists: false },
        });
      }

      if (!isExistingId) {
        writes.push(updateWrite(
          userPath,
          {
            userId: { stringValue: userId },
            userIdAssignedAt: { timestampValue: new Date().toISOString() },
          },
          ["userId", "userIdAssignedAt"],
          { updateTime: userDoc.updateTime },
        ));
        writes.push(updateWrite(
          counterPath,
          { lastIssued: { integerValue: String(nextCounter) } },
          ["lastIssued"],
          counterDoc ? { updateTime: counterDoc.updateTime } : { exists: false },
        ));
      }

      const publicFields = {
        userId: { stringValue: userId },
      };
      if (!publicDoc) {
        writes.push({
          update: {
            name: publicPath,
            fields: {
              uid: { stringValue: uid },
              name: { stringValue: stringField(userFields, "name", "HUM LIVE User") },
              country: { stringValue: stringField(userFields, "country", "Not set") },
              photoUrl: { stringValue: stringField(userFields, "photoUrl") },
              aboutMe: { stringValue: stringField(userFields, "aboutMe") },
              isPrivate: { booleanValue: userFields.isPrivate?.booleanValue === true },
              userId: publicFields.userId,
              updatedAt: { timestampValue: new Date().toISOString() },
            },
          },
          currentDocument: { exists: false },
        });
      } else if (stringField(publicDoc.fields, "userId") !== userId) {
        writes.push(updateWrite(
          publicPath,
          publicFields,
          ["userId"],
          { updateTime: publicDoc.updateTime },
        ));
      }

      if (writes.length) {
        await commitFirestoreTransaction(env, accessToken, transaction, writes);
      } else {
        await abortFirestoreTransaction(env, accessToken, transaction);
      }
      return userId;
    } catch (error) {
      if (transaction) {
        try { await abortFirestoreTransaction(env, accessToken, transaction); } catch {}
      }
      if (error.status === 409 || error.status ===  ABORTED_STATUS) {
        if (attempt < 4) continue;
      }
      throw error;
    }
  }
  throw Object.assign(new Error("Could not allocate a numeric User ID."), { status: 503 });
}

const ABORTED_STATUS = 409;
