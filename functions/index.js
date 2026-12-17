const admin = require("firebase-admin");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");

admin.initializeApp();

const db = admin.firestore();
const auth = admin.auth();
const DAY_MS = 7 * 24 * 60 * 60 * 1000;
const REGION = "us-central1";

function requireUid(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Please sign in again.");
  }
  return request.auth.uid;
}

function requireRecentAuthentication(request) {
  const uid = requireUid(request);
  const authTimeSeconds = Number(request.auth.token.auth_time || 0);
  const ageSeconds = Math.floor(Date.now() / 1000) - authTimeSeconds;
  if (!authTimeSeconds || ageSeconds < 0 || ageSeconds > 5 * 60) {
    throw new HttpsError(
      "failed-precondition",
      "Please verify your identity again before changing account deletion settings.",
    );
  }
  return uid;
}

exports.requestAccountDeletion = onCall({ region: REGION }, async (request) => {
  const uid = requireRecentAuthentication(request);
  const userRef = db.collection("users").doc(uid);
  const jobRef = db.collection("account_deletion_jobs").doc(uid);

  return db.runTransaction(async (transaction) => {
    const [userSnapshot, jobSnapshot] = await Promise.all([
      transaction.get(userRef),
      transaction.get(jobRef),
    ]);

    if (!userSnapshot.exists) {
      throw new HttpsError("not-found", "Your HUM LIVE profile was not found.");
    }

    if (jobSnapshot.exists) {
      const existing = jobSnapshot.data();
      if (existing.scheduledFor &&
          existing.scheduledFor.toMillis() <= Date.now()) {
        throw new HttpsError(
          "failed-precondition",
          "The seven-day cancellation period has ended.",
        );
      }
      if (existing.status === "processing") {
        throw new HttpsError(
          "failed-precondition",
          "Account deletion is already being processed.",
        );
      }
      if (existing.status === "pending" && existing.scheduledFor) {
        return { scheduledForMillis: existing.scheduledFor.toMillis() };
      }
    }

    const scheduledFor = admin.firestore.Timestamp.fromMillis(Date.now() + DAY_MS);
    const now = admin.firestore.FieldValue.serverTimestamp();

    transaction.set(jobRef, {
      uid,
      status: "pending",
      requestedAt: now,
      scheduledFor,
      updatedAt: now,
    });

    transaction.set(userRef, {
      deletionStatus: "pending",
      deletionRequestedAt: now,
      deletionScheduledFor: scheduledFor,
      updatedAt: now,
    }, { merge: true });

    return { scheduledForMillis: scheduledFor.toMillis() };
  });
});

exports.cancelAccountDeletion = onCall({ region: REGION }, async (request) => {
  const uid = requireRecentAuthentication(request);
  const userRef = db.collection("users").doc(uid);
  const jobRef = db.collection("account_deletion_jobs").doc(uid);

  await db.runTransaction(async (transaction) => {
    const [userSnapshot, jobSnapshot] = await Promise.all([
      transaction.get(userRef),
      transaction.get(jobRef),
    ]);

    if (!jobSnapshot.exists || !userSnapshot.exists) {
      throw new HttpsError("failed-precondition", "There is no pending deletion to cancel.");
    }

    const job = jobSnapshot.data();
    if (job.status !== "pending" || !job.scheduledFor ||
        job.scheduledFor.toMillis() <= Date.now()) {
      throw new HttpsError("failed-precondition", "The seven-day cancellation period has ended.");
    }

    const now = admin.firestore.FieldValue.serverTimestamp();
    transaction.delete(jobRef);
    transaction.set(userRef, {
      deletionStatus: "active",
      deletionCancelledAt: now,
      deletionRequestedAt: admin.firestore.FieldValue.delete(),
      deletionScheduledFor: admin.firestore.FieldValue.delete(),
      updatedAt: now,
    }, { merge: true });
  });

  return { cancelled: true };
});

async function deleteQueryDocuments(query) {
  const snapshot = await query.get();
  if (snapshot.empty) return 0;

  const writer = db.bulkWriter();
  for (const document of snapshot.docs) {
    writer.delete(document.ref);
  }
  await writer.close();
  return snapshot.size;
}

async function removeRelationshipReferences(uid, collectionName, counterField) {
  const snapshot = await db.collectionGroup(collectionName)
    .where("uid", "==", uid)
    .get();

  const writer = db.bulkWriter();
  for (const relationship of snapshot.docs) {
    const ownerRef = relationship.ref.parent.parent;
    writer.delete(relationship.ref);
    if (ownerRef) {
      writer.update(ownerRef, {
        [counterField]: admin.firestore.FieldValue.increment(-1),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }).catch(() => {});
    }
  }
  await writer.close();
}

async function anonymizeChatsAndRemoveAuthoredMessages(uid) {
  const chats = await db.collection("chats")
    .where("participants", "array-contains", uid)
    .get();

  for (const chat of chats.docs) {
    await deleteQueryDocuments(
      chat.ref.collection("messages").where("senderId", "==", uid),
    );

    const data = chat.data();
    const update = {
      participantNames: {
        ...(data.participantNames || {}),
        [uid]: "Deleted account",
      },
      deletedParticipants: admin.firestore.FieldValue.arrayUnion(uid),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    if (data.lastSenderId === uid) {
      update.lastMessage = "Message removed";
      update.lastSenderId = admin.firestore.FieldValue.delete();
    }

    await chat.ref.set(update, { merge: true });
  }
}

async function permanentlyDeleteAccount(uid) {
  // Remove the user's social graph references from other profiles.
  await removeRelationshipReferences(uid, "followers", "followersCount");
  await removeRelationshipReferences(uid, "following", "followingCount");

  // Preserve other participants' chat history, but remove messages authored
  // by this account and replace the visible participant name with a tombstone.
  await anonymizeChatsAndRemoveAuthoredMessages(uid);

  // Remove rooms owned by the account, including any nested room documents.
  const rooms = await db.collection("live_rooms")
    .where("hostUid", "==", uid)
    .get();
  for (const room of rooms.docs) {
    await db.recursiveDelete(room.ref);
  }

  // Delete only the currently implemented social and notification subcollections.
  // Do not recursively erase unknown user subcollections: future wallet or
  // accounting ledgers must survive account deletion for audit/compliance.
  const userRef = db.collection("users").doc(uid);
  for (const subcollection of ["followers", "following", "notifications"]) {
    await db.recursiveDelete(userRef.collection(subcollection));
  }
  await userRef.delete().catch(() => {});

  // Financial and platform audit ledgers are intentionally not deleted here.
  // They must remain available for accounting, dispute handling and compliance.
  try {
    await auth.deleteUser(uid);
  } catch (error) {
    if (error.code !== "auth/user-not-found") throw error;
  }

  await db.collection("account_deletion_jobs").doc(uid).delete().catch(() => {});
}

async function claimDeletionJob(jobRef) {
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(jobRef);
    if (!snapshot.exists) return false;

    const job = snapshot.data();
    const nowMillis = Date.now();
    if (!job.scheduledFor || job.scheduledFor.toMillis() > nowMillis) {
      return false;
    }

    const leaseIsActive = job.status === "processing" &&
      job.leaseUntil && job.leaseUntil.toMillis() > nowMillis;
    if (leaseIsActive) return false;
    if (job.status !== "pending" && job.status !== "processing") {
      return false;
    }

    transaction.update(jobRef, {
      status: "processing",
      leaseUntil: admin.firestore.Timestamp.fromMillis(
        nowMillis + 30 * 60 * 1000,
      ),
      processingStartedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  });
}

exports.processExpiredAccountDeletions = onSchedule({
  schedule: "every 15 minutes",
  timeZone: "Etc/UTC",
  region: REGION,
  retryCount: 3,
}, async () => {
  const now = admin.firestore.Timestamp.now();
  const dueJobs = await db.collection("account_deletion_jobs")
    .where("scheduledFor", "<=", now)
    .orderBy("scheduledFor")
    .limit(50)
    .get();

  for (const job of dueJobs.docs) {
    const uid = job.id;
    const claimed = await claimDeletionJob(job.ref);
    if (!claimed) continue;

    try {
      await permanentlyDeleteAccount(uid);
      console.log("Completed seven-day account deletion.", { uid });
    } catch (error) {
      await job.ref.set({
        status: "pending",
        leaseUntil: admin.firestore.FieldValue.delete(),
        lastError: String(error.message || "Unknown deletion error").slice(0, 500),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
      console.error("Account deletion will be retried.", {
        uid,
        message: error.message,
      });
      throw error;
    }
  }
});
