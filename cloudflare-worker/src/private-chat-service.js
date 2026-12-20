import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  abortFirestoreTransaction,
} from "./firestore-admin.js";

const root = (projectId) => `projects/${projectId}/databases/(default)/documents`;
const uidPattern = /^[A-Za-z0-9_-]{1,128}$/;

function decodeInteger(value, fallback = 0) {
  const raw = value?.integerValue;
  if (raw === undefined) return fallback;
  const parsed = Number(raw);
  return Number.isSafeInteger(parsed) && parsed >= 0 ? parsed : fallback;
}

function document(result, name) {
  return result.find((item) => item.found?.name === name)?.found || null;
}

function updateWrite(name, fields, createOnly = false) {
  return {
    update: { name, fields },
    updateMask: { fieldPaths: Object.keys(fields) },
    ...(createOnly ? { currentDocument: { exists: false } } : {}),
  };
}

/** Trusted, transactional private text-message delivery and recipient unread count. */
export async function sendPrivateTextMessage({ uid, chatId, text, env, accessToken }) {
  if (!uidPattern.test(uid || "") || !/^[A-Za-z0-9_-]{1,256}$/.test(chatId || "") ||
      typeof text !== "string" || !text.trim() || text.trim().length > 500) {
    const error = new Error("Invalid private message request.");
    error.status = 400;
    throw error;
  }
  const base = root(env.FIREBASE_PROJECT_ID);
  const chatName = `${base}/chats/${chatId}`;

  for (let attempt = 0; attempt < 3; attempt += 1) {
    let tx;
    try {
      tx = await beginFirestoreTransaction(env, accessToken);
      const chatRead = await batchGetFirestoreDocuments(env, accessToken, [chatName], tx.transaction);
      const chat = document(chatRead, chatName);
      if (!chat) {
        const error = new Error("Conversation not found.");
        error.status = 404;
        throw error;
      }
      const participants = chat.fields?.participants?.arrayValue?.values?.map((v) => v.stringValue) || [];
      if (participants.length !== 2 || !participants.includes(uid)) {
        const error = new Error("Conversation access denied.");
        error.status = 403;
        throw error;
      }
      const receiverUid = participants.find((id) => id !== uid);
      if (!uidPattern.test(receiverUid || "")) {
        const error = new Error("Conversation participants are invalid.");
        error.status = 409;
        throw error;
      }
      const senderBlock = `${base}/users/${uid}/blocked_users/${receiverUid}`;
      const receiverBlock = `${base}/users/${receiverUid}/blocked_users/${uid}`;
      const stateName = `${base}/chats/${chatId}/user_state/${receiverUid}`;
      const reads = await batchGetFirestoreDocuments(
        env, accessToken, [senderBlock, receiverBlock, stateName], tx.transaction,
      );
      if (document(reads, senderBlock) || document(reads, receiverBlock)) {
        const error = new Error("Private messaging is blocked between these users.");
        error.status = 403;
        throw error;
      }
      const state = document(reads, stateName);
      const unread = decodeInteger(state?.fields?.unreadCount);
      if (unread >= 1000000) {
        const error = new Error("Unread message counter requires review.");
        error.status = 409;
        throw error;
      }

      const now = new Date().toISOString();
      const messageId = crypto.randomUUID().replace(/-/g, "");
      const messageName = `${base}/chats/${chatId}/messages/${messageId}`;
      const writes = [
        updateWrite(messageName, {
          messageId: { stringValue: messageId },
          senderId: { stringValue: uid },
          receiverId: { stringValue: receiverUid },
          text: { stringValue: text.trim() },
          type: { stringValue: "text" },
          createdAt: { timestampValue: now },
        }, true),
        updateWrite(chatName, {
          lastMessage: { stringValue: text.trim() },
          lastSenderId: { stringValue: uid },
          updatedAt: { timestampValue: now },
        }),
        updateWrite(stateName, {
          unreadCount: { integerValue: String(unread + 1) },
          updatedAt: { timestampValue: now },
        }, !state),
      ];
      await commitFirestoreTransaction(env, accessToken, tx.transaction, writes);
      return { messageId, receiverUid, unreadCount: unread + 1 };
    } catch (error) {
      if (tx?.transaction) {
        try { await abortFirestoreTransaction(env, accessToken, tx.transaction); } catch {}
      }
      if (error.status === 409 && attempt < 2) continue;
      throw error;
    }
  }
  const error = new Error("Could not send private message.");
  error.status = 409;
  throw error;
}

/** Clears only the authenticated participant's unread counter. */
export async function markPrivateChatRead({ uid, chatId, env, accessToken }) {
  if (!uidPattern.test(uid || "") || !/^[A-Za-z0-9_-]{1,256}$/.test(chatId || "")) {
    const error = new Error("Invalid conversation.");
    error.status = 400;
    throw error;
  }
  const base = root(env.FIREBASE_PROJECT_ID);
  const chatName = `${base}/chats/${chatId}`;
  const stateName = `${base}/chats/${chatId}/user_state/${uid}`;
  const tx = await beginFirestoreTransaction(env, accessToken);
  try {
    const reads = await batchGetFirestoreDocuments(env, accessToken, [chatName, stateName], tx.transaction);
    const chat = document(reads, chatName);
    const participants = chat?.fields?.participants?.arrayValue?.values?.map((v) => v.stringValue) || [];
    if (!chat || !participants.includes(uid)) {
      const error = new Error("Conversation not found.");
      error.status = 404;
      throw error;
    }
    const state = document(reads, stateName);
    const now = new Date().toISOString();
    const write = updateWrite(stateName, {
      unreadCount: { integerValue: "0" },
      lastReadAt: { timestampValue: now },
      updatedAt: { timestampValue: now },
    }, !state);
    await commitFirestoreTransaction(env, accessToken, tx.transaction, [write]);
    return { unreadCount: 0 };
  } catch (error) {
    try { await abortFirestoreTransaction(env, accessToken, tx.transaction); } catch {}
    throw error;
  }
}
