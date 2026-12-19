import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
} from "./firestore-admin.js";

function encodeString(value) {
  return { stringValue: String(value ?? "") };
}

function encodeInteger(value) {
  return { integerValue: String(value) };
}

function encodeTimestamp(value = new Date()) {
  return { timestampValue: value.toISOString() };
}

function decodeValue(value) {
  if (!value) return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return Number(value.doubleValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("nullValue" in value) return null;
  return null;
}

function decodeDocument(document) {
  const fields = document?.fields || {};
  return Object.fromEntries(
    Object.entries(fields).map(([key, value]) => [key, decodeValue(value)]),
  );
}

function randomUserId() {
  const bytes = new Uint32Array(1);
  crypto.getRandomValues(bytes);
  return 100000000 + (bytes[0] % 900000000);
}

function documentName(projectId, path) {
  return `projects/${projectId}/databases/(default)/documents/${path}`;
}

function validateUid(uid) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new TypeError("A valid authenticated user ID is required.");
  }
}

export async function ensureUserProfile({ uid, email, displayName, photoUrl, env }) {
  validateUid(uid);
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    const error = new Error("User profile backend is not configured.");
    error.status = 503;
    throw error;
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  const userPath = `users/${uid}`;
  const userName = documentName(projectId, userPath);
  const now = new Date();
  const safeName = (typeof displayName === "string" && displayName.trim())
    ? displayName.trim().slice(0, 50)
    : (typeof email === "string" && email.includes("@")
      ? email.split("@")[0].slice(0, 50)
      : "HUM LIVE User");
  const safeEmail = typeof email === "string" ? email.slice(0, 254) : "";
  const safePhoto = typeof photoUrl === "string" && photoUrl.startsWith("https://")
    ? photoUrl.slice(0, 2048)
    : "";

  const { getFirestoreAccessToken } = await import("./firestore-admin.js");
  const accessToken = await getFirestoreAccessToken(env);

  for (let attempt = 0; attempt < 12; attempt += 1) {
    let transaction;
    try {
      transaction = (await beginFirestoreTransaction(env, accessToken)).transaction;
      const initial = await batchGetFirestoreDocuments(
        env, accessToken, [userName], transaction,
      );
      const existingDoc = initial.find((item) => item.found)?.found || null;
      const existing = decodeDocument(existingDoc);

      if (existingDoc && Number.isSafeInteger(existing.userIdNumber) &&
          existing.userIdNumber >= 100000000 && existing.userIdNumber <= 999999999) {
        await abortFirestoreTransaction(env, accessToken, transaction);
        return {
          created: false,
          userIdNumber: existing.userIdNumber,
          name: existing.name || safeName,
          country: existing.country || "Not set",
          callingCode: existing.callingCode || "",
          role: existing.role || "User",
        };
      }

      const userIdNumber = randomUserId();
      const registryPath = `user_id_registry/${userIdNumber}`;
      const registryName = documentName(projectId, registryPath);
      const registryRead = await batchGetFirestoreDocuments(
        env, accessToken, [registryName], transaction,
      );
      if (registryRead.some((item) => item.found)) {
        await abortFirestoreTransaction(env, accessToken, transaction);
        transaction = null;
        continue;
      }

      const profileFields = existingDoc
        ? {
            userIdNumber: encodeInteger(userIdNumber),
            updatedAt: encodeTimestamp(now),
          }
        : {
            uid: encodeString(uid),
            userIdNumber: encodeInteger(userIdNumber),
            name: encodeString(safeName),
            email: encodeString(safeEmail),
            role: encodeString("User"),
            country: encodeString("Not set"),
            callingCode: encodeString(""),
            photoUrl: encodeString(safePhoto),
            followersCount: encodeInteger(0),
            followingCount: encodeInteger(0),
            friendsCount: encodeInteger(0),
            vipLevel: encodeInteger(0),
            aboutMe: encodeString(""),
            createdAt: encodeTimestamp(now),
            updatedAt: encodeTimestamp(now),
          };

      const registryFields = {
        uid: encodeString(uid),
        userIdNumber: encodeInteger(userIdNumber),
        createdAt: encodeTimestamp(now),
      };

      await commitFirestoreTransaction(env, accessToken, transaction, [
        {
          update: { name: userName, fields: profileFields },
          updateMask: { fieldPaths: Object.keys(profileFields) },
          currentDocument: { exists: Boolean(existingDoc) },
        },
        {
          update: { name: registryName, fields: registryFields },
          currentDocument: { exists: false },
        },
      ]);

      return {
        created: !existingDoc,
        userIdNumber,
        name: existing.name || safeName,
        country: existing.country || "Not set",
        callingCode: existing.callingCode || "",
        role: existing.role || "User",
      };
    } catch (error) {
      if (transaction) {
        try { await abortFirestoreTransaction(env, accessToken, transaction); } catch {}
      }
      if (error.status === 409 || error.status === 412) continue;
      throw error;
    }
  }

  const error = new Error("Could not allocate a unique HUM LIVE User ID. Please retry.");
  error.status = 503;
  throw error;
}
