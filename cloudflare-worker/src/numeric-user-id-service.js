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
        env, accessToken, [userName, publicName, counterName], transaction.transaction,
      );
      const user = firstRead.find((item) => item.found?.name === userName)?.found;
      const publicProfile = firstRead.find((item) => item.found?.name === publicName)?.found;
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
        const reverseName = `${root}/user_ids/${existingId}`;
        const reverseRead = await batchGetFirestoreDocuments(
          env, accessToken, [reverseName], transaction.transaction,
        );
        const reverse = reverseRead.find((item) => item.found?.name === reverseName)?.found;
        if (reverse && reverse.fields?.uid?.stringValue !== uid) {
          const error = new Error("Numeric User ID is already assigned to another account.");
          error.status = 409;
          throw error;
        }
        const timestamp = new Date().toISOString();
        const writes = [];
        if (!reverse) {
          writes.push({
            update: {
              name: reverseName,
              fields: {
                uid: { stringValue: uid },
                userId: { integerValue: String(existingId) },
                createdAt: { timestampValue: timestamp },
              },
            },
            currentDocument: { exists: false },
          });
        }
        if (!publicProfile) {
          const fields = user.fields || {};
          writes.push({
            update: {
              name: publicName,
              fields: {
                uid: { stringValue: uid },
                name: { stringValue: fields.name?.stringValue || "HUM LIVE User" },
                country: { stringValue: fields.country?.stringValue || "Not set" },
                photoUrl: { stringValue: fields.photoUrl?.stringValue || "" },
                aboutMe: { stringValue: fields.aboutMe?.stringValue || "" },
                isPrivate: { booleanValue: fields.isPrivate?.booleanValue === true },
                userId: { integerValue: String(existingId) },
                updatedAt: { timestampValue: timestamp },
              },
            },
            currentDocument: { exists: false },
          });
        } else if (integerField(publicProfile.fields?.userId) !== existingId) {
          writes.push({
            update: {
              name: publicName,
              fields: { userId: { integerValue: String(existingId) } },
            },
            updateMask: { fieldPaths: ["userId"] },
            currentDocument: { updateTime: publicProfile.updateTime },
          });
        }
        if (writes.length) {
          await commitFirestoreTransaction(env, accessToken, transaction.transaction, writes);
        } else {
          await abortFirestoreTransaction(env, accessToken, transaction.transaction);
        }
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
        ...(publicProfile
          ? [update(publicName, { userId: { integerValue: String(nextId) } })]
          : [{
              update: {
                name: publicName,
                fields: {
                  uid: { stringValue: uid },
                  name: { stringValue: user.fields?.name?.stringValue || "HUM LIVE User" },
                  country: { stringValue: user.fields?.country?.stringValue || "Not set" },
                  photoUrl: { stringValue: user.fields?.photoUrl?.stringValue || "" },
                  aboutMe: { stringValue: user.fields?.aboutMe?.stringValue || "" },
                  isPrivate: { booleanValue: user.fields?.isPrivate?.booleanValue === true },
                  userId: { integerValue: String(nextId) },
                  updatedAt: { timestampValue: timestamp },
                },
              },
              currentDocument: { exists: false },
            }]),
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
