import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";

const root = (projectId, collection, id) =>
  `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;

function decode(document) {
  if (!document) return null;
  const fields = document.fields || {};
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => {
    if ("integerValue" in value) return [key, Number(value.integerValue)];
    if ("stringValue" in value) return [key, value.stringValue];
    if ("booleanValue" in value) return [key, value.booleanValue];
    return [key, null];
  }));
}

function publicProfileFields(uid, user, numericUserId) {
  return {
    uid: { stringValue: uid },
    name: { stringValue: typeof user.name === "string" && user.name.trim() ? user.name : "HUM LIVE User" },
    country: { stringValue: typeof user.country === "string" && user.country.trim() ? user.country : "Pakistan" },
    photoUrl: { stringValue: typeof user.photoUrl === "string" ? user.photoUrl : "" },
    aboutMe: { stringValue: typeof user.aboutMe === "string" ? user.aboutMe : "" },
    isPrivate: { booleanValue: typeof user.isPrivate === "boolean" ? user.isPrivate : false },
    numericUserId: integer(numericUserId),
    updatedAt: { timestampValue: new Date().toISOString() },
  };
}

function integer(value) {
  return { integerValue: String(value) };
}

function updateWrite(name, fields, exists, mask) {
  return {
    update: { name, fields },
    updateMask: { fieldPaths: mask },
    currentDocument: { exists },
  };
}

function createWrite(name, fields) {
  return { update: { name, fields }, currentDocument: { exists: false } };
}

function foundDocuments(rows) {
  const result = new Map();
  for (const row of rows) {
    if (row?.found?.name) result.set(row.found.name, row.found);
    if (row?.missing) result.set(row.missing, null);
  }
  return result;
}

/** Allocate one immutable, globally unique numeric public ID per Firebase user. */
export async function assignNumericUserId({ uid, env }) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new TypeError("Invalid authenticated user.");
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Profile ID service is not configured."), { status: 503 });
  }
  const projectId = env.FIREBASE_PROJECT_ID;
  const userName = root(projectId, "users", uid);
  const counterName = root(projectId, "system_counters", "numeric_user_ids");
  const accessToken = await getFirestoreAccessToken(env);

  for (let attempt = 0; attempt < 4; attempt += 1) {
    const tx = await beginFirestoreTransaction(env, accessToken);
    const token = tx?.transaction;
    if (!token) throw new Error("Could not start profile ID transaction.");
    try {
      const publicProfileName = root(projectId, "public_profiles", uid);
      const rows = await batchGetFirestoreDocuments(
        env, accessToken, [userName, counterName, publicProfileName], token,
      );
      const docs = foundDocuments(rows);
      const userDocument = docs.get(userName);
      const publicProfileDocument = docs.get(publicProfileName);
      if (!userDocument) {
        throw Object.assign(new Error("User profile does not exist."), { status: 404 });
      }
      const user = decode(userDocument);
      if (Number.isSafeInteger(user.numericUserId) && user.numericUserId >= 1000000) {
        const id = user.numericUserId;
        if (publicProfileDocument) {
          const publicProfile = decode(publicProfileDocument);
          if (publicProfile.numericUserId === id) {
            await abortFirestoreTransaction(env, accessToken, token).catch(() => {});
            return { numericUserId: id, alreadyAssigned: true };
          }
          await commitFirestoreTransaction(env, accessToken, token, [
            updateWrite(publicProfileName, {
              numericUserId: integer(id),
              updatedAt: { timestampValue: new Date().toISOString() },
            }, true, ["numericUserId", "updatedAt"]),
          ]);
        } else {
          await commitFirestoreTransaction(env, accessToken, token, [
            createWrite(publicProfileName, publicProfileFields(uid, user, id)),
          ]);
        }
        return { numericUserId: id, alreadyAssigned: true };
      }

      const counterDocument = docs.get(counterName);
      const counter = decode(counterDocument);
      const previous = counter?.nextValue ?? 999999;
      if (!Number.isSafeInteger(previous) || previous < 999999 || previous >= 999999999) {
        throw new Error("Numeric user ID counter is invalid.");
      }
      const numericUserId = previous + 1;
      const registryName = root(projectId, "user_id_registry", String(numericUserId));
      const registryRows = await batchGetFirestoreDocuments(env, accessToken, [registryName], token);
      const registry = foundDocuments(registryRows).get(registryName);
      if (registry) {
        throw new Error("Numeric user ID registry is inconsistent; retry after review.");
      }

      const writes = [
        updateWrite(userName, { numericUserId: integer(numericUserId) }, true, ["numericUserId"]),
        counterDocument
          ? updateWrite(counterName, { nextValue: integer(numericUserId) }, true, ["nextValue"])
          : createWrite(counterName, { nextValue: integer(numericUserId) }),
        createWrite(registryName, { uid: { stringValue: uid }, createdAt: { timestampValue: new Date().toISOString() } }),
        publicProfileDocument
          ? updateWrite(publicProfileName, {
              numericUserId: integer(numericUserId),
              updatedAt: { timestampValue: new Date().toISOString() },
            }, true, ["numericUserId", "updatedAt"])
          : createWrite(publicProfileName, publicProfileFields(uid, user, numericUserId)),
      ];
      await commitFirestoreTransaction(env, accessToken, token, writes);
      return { numericUserId, alreadyAssigned: false };
    } catch (error) {
      await abortFirestoreTransaction(env, accessToken, token).catch(() => {});
      if (attempt < 3 && (error.status === 409 || error.status === 412 || /ABORTED|transaction.*conflict/i.test(error.detail || error.message || ""))) continue;
      throw error;
    }
  }
  throw new Error("Could not allocate a numeric user ID.");
}
