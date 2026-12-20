import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  abortFirestoreTransaction,
  queryFirestoreCollection,
  getFirebaseMessagingAccessToken,
} from "./firestore-admin.js";

const root = (projectId) => `projects/${projectId}/databases/(default)/documents`;

async function tokenDocumentId(token) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(token));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function validateToken(token) {
  if (typeof token !== "string" || token.length < 100 || token.length > 4096 ||
      !/^[\x21-\x7E]+$/.test(token)) {
    const error = new Error("Invalid push token.");
    error.status = 400;
    throw error;
  }
}

function updateWrite(name, fields) {
  return {
    update: { name, fields },
    updateMask: { fieldPaths: Object.keys(fields) },
  };
}

async function writeTokenState({ uid, token, platform, enabled, env, accessToken }) {
  if (typeof uid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    const error = new Error("Invalid user.");
    error.status = 400;
    throw error;
  }
  validateToken(token);
  const id = await tokenDocumentId(token);
  const name = `${root(env.FIREBASE_PROJECT_ID)}/user_push_tokens/${id}`;
  const tx = await beginFirestoreTransaction(env, accessToken);
  try {
    await batchGetFirestoreDocuments(env, accessToken, [name], tx.transaction);
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [
      updateWrite(name, {
        uid: { stringValue: uid },
        token: { stringValue: token },
        platform: { stringValue: platform === "ios" ? "ios" : "android" },
        enabled: { booleanValue: enabled },
        updatedAt: { timestampValue: new Date().toISOString() },
      }),
    ]);
    return { registered: enabled };
  } catch (error) {
    try { await abortFirestoreTransaction(env, accessToken, tx.transaction); } catch {}
    throw error;
  }
}

export async function registerPushToken(args) {
  return writeTokenState({ ...args, enabled: true });
}

export async function disablePushToken(args) {
  return writeTokenState({ ...args, enabled: false });
}

/** Sends a privacy-preserving notification only after the message transaction commits. */
export async function sendPrivateChatPush({
  receiverUid, chatId, senderUid, senderName, env, accessToken, fetchImpl = fetch,
}) {
  if (env.HUM_LIVE_PUSH_ENABLED !== "true") return { sent: 0, skipped: true };
  const docs = await queryFirestoreCollection(
    env, accessToken, "user_push_tokens", [{ field: "uid", value: receiverUid }], 50,
  );
  const tokens = docs
    .filter((doc) => doc.fields?.enabled?.booleanValue === true)
    .map((doc) => ({
      id: doc.name?.split("/").pop(),
      token: doc.fields?.token?.stringValue,
    }))
    .filter((item) => typeof item.token === "string" && item.token.length >= 100);

  if (tokens.length === 0) return { sent: 0, skipped: false };
  const messagingToken = await getFirebaseMessagingAccessToken(env, fetchImpl);
  let sent = 0;
  for (const item of tokens) {
    const response = await fetchImpl(
      `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/messages:send`,
      {
        method: "POST",
        headers: {
          authorization: `Bearer ${messagingToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: item.token,
            notification: {
              title: senderName || "HUM LIVE message",
              body: "You have a new private message.",
            },
            data: {
              type: "private_chat",
              chatId,
              senderUid,
              senderName: senderName || "HUM LIVE User",
            },
            android: {
              priority: "HIGH",
              notification: { channel_id: "hum_live_messages" },
            },
          },
        }),
      },
    );
    if (response.ok) sent += 1;
  }
  return { sent, skipped: false };
}
