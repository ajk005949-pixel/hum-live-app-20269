import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  abortFirestoreTransaction,
} from "./firestore-admin.js";

const ROOT = (projectId) =>
  `projects/${projectId}/databases/(default)/documents`;

function integerField(value) {
  const raw = value?.integerValue;
  if (raw === undefined) return null;
  const number = Number(raw);
  return Number.isSafeInteger(number) ? number : null;
}

function randomNineDigitId() {
  // Rejection sampling avoids modulo bias while keeping IDs unpredictable.
  const range = 899999999;
  const limit = Math.floor(0x100000000 / range) * range;
  const sample = new Uint32Array(1);
  do {
    crypto.getRandomValues(sample);
  } while (sample[0] >= limit);
  return 100000001 + (sample[0] % range);
}

/**
 * Assign a permanent numeric public ID exactly once. Counter, reverse index,
 * private profile and public profile are committed in one Firestore transaction.
 */
export async function ensureNumericUserId({
  uid, env, accessToken, candidateFactory = randomNineDigitId,
}) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new TypeError("Invalid authenticated user.");
  }

  const root = ROOT(env.FIREBASE_PROJECT_ID);
  const userName = `${root}/users/${uid}`;
  const publicName = `${root}/public_profiles/${uid}`;
  const counterName = `${root}/user_id_counters/global`;

  for (let attempt = 0; attempt < 4; attempt += 1) {
    let transaction;
    try {
      transaction = await beginFirestoreTransaction(env, accessToken);
      const firstRead = await batchGetFirestoreDocuments(
        env, accessToken, [userName, counterName], transaction.transaction,
      );
      const user = firstRead.find((item) => item.found?.name === userName)?.found;
      const counter = firstRead.find((item) => item.found?.name === counterName)?.found;
      if (!user) {
        const error = new Error("User profile is not ready.");
        error.status = 404;
        throw error;
      }

      const existingId = integerField(user.fields?.userId);
      // Preserve already-issued nine-digit IDs. Older short test/legacy IDs are
      // upgraded once to the approved nine-digit format before being shown.
      if (existingId !== null && existingId >= 100000001 && existingId <= 999999999) {
        await abortFirestoreTransaction(env, accessToken, transaction.transaction);
        return { userId: existingId, alreadyAssigned: true };
      }

      const nextId = candidateFactory();
      if (!Number.isInteger(nextId) || nextId < 100000001 || nextId > 999999999) {
        throw new TypeError("The numeric User ID generator returned an invalid candidate.");
      }
      const reverseName = `${root}/user_ids/${nextId}`;
      const oldReverseName = existingId !== null && existingId > 0
        ? `${root}/user_ids/${existingId}`
        : null;
      const reverseRead = await batchGetFirestoreDocuments(
        env, accessToken,
        oldReverseName ? [reverseName, oldReverseName] : [reverseName],
        transaction.transaction,
      );
      if (reverseRead.some((item) => item.found?.name === reverseName)) {
        const error = new Error("Numeric ID collision; generate another candidate.");
        error.status = 409;
        throw error;
      }

      const timestamp = new Date().toISOString();
      const update = (name, fields) => ({
        update: { name, fields },
        updateMask: { fieldPaths: Object.keys(fields) },
      });
      const writes = [
        update(userName, { userId: { integerValue: String(nextId) } }),
        update(publicName, { userId: { integerValue: String(nextId) } }),
        update(counterName, {
          lastIssued: { integerValue: String(nextId) },
          updatedAt: { timestampValue: timestamp },
        }),
        ...(oldReverseName && reverseRead.some((item) =>
          item.found?.name === oldReverseName &&
          item.found.fields?.uid?.stringValue === uid
        ) ? [{ delete: { name: oldReverseName } }] : []),
        {
          update: {
            name: reverseName,
            fields: {
              uid: { stringValue: uid },
              userId: { integerValue: String(nextId) },
              createdAt: { timestampValue: timestamp },
            },
          },
          currentDocument: { exists: false },
        },
      ];
      await commitFirestoreTransaction(env, accessToken, transaction.transaction, writes);
      return { userId: nextId, alreadyAssigned: false };
    } catch (error) {
      if (transaction?.transaction) {
        try { await abortFirestoreTransaction(env, accessToken, transaction.transaction); } catch {}
      }
      if (error.status === 409 && attempt < 3) continue;
      throw error;
    }
  }
  const error = new Error("Could not allocate a numeric User ID.");
  error.status = 409;
  throw error;
}
