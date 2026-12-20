import { SignJWT, importPKCS8 } from "jose";
import {
  beginFirestoreTransaction,
  batchGetFirestoreDocuments,
  commitFirestoreTransaction,
  getFirestoreDocument,
  queryFirestoreCollection,
} from "./firestore-admin.js";

const STORAGE_SCOPE = "https://www.googleapis.com/auth/devstorage.read_write";
const TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token";
const MAX_BYTES = 100 * 1024 * 1024;

function decode(value) {
  if (!value) return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return Number(value.doubleValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decode(item)]),
  );
  return null;
}

function decodedFields(document) {
  return Object.fromEntries(Object.entries(document?.fields || {}).map(([key, value]) => [key, decode(value)]));
}

function str(value) { return { stringValue: String(value) }; }
function bool(value) { return { booleanValue: value }; }
function integer(value) { return { integerValue: String(value) }; }
function timestamp(value) { return { timestampValue: value }; }

async function storageAccessToken(env) {
  let account;
  try { account = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON || ""); }
  catch { throw new Error("Discover moderation service account is not configured."); }
  if (!account?.client_email || !account?.private_key || account.project_id !== env.FIREBASE_PROJECT_ID) {
    throw new Error("Discover moderation service account is incomplete.");
  }
  const key = await importPKCS8(account.private_key, "RS256");
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({ scope: STORAGE_SCOPE })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience(TOKEN_ENDPOINT)
    .setIssuedAt(now)
    .setExpirationTime(now + 300)
    .sign(key);
  const response = await fetch(TOKEN_ENDPOINT, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) throw new Error("Google Storage authorization failed.");
  const result = await response.json();
  if (typeof result.access_token !== "string") throw new Error("Google Storage did not return an access token.");
  return result.access_token;
}

function storageObjectUrl(bucket, objectPath) {
  return `https://storage.googleapis.com/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(objectPath)}`;
}

async function publishMediaToken(env, objectPath, mediaType) {
  const bucket = env.FIREBASE_STORAGE_BUCKET;
  if (!bucket) {
    const error = new Error("Discover media storage bucket is not configured.");
    error.status = 503;
    throw error;
  }
  const token = await storageAccessToken(env);
  const url = storageObjectUrl(bucket, objectPath);
  const response = await fetch(url, { headers: { authorization: `Bearer ${token}` } });
  if (!response.ok) {
    const error = new Error(response.status === 404 ? "Uploaded media object was not found." : "Uploaded media could not be verified.");
    error.status = response.status === 404 ? 404 : 502;
    throw error;
  }
  const object = await response.json();
  await verifyMediaSignature(bucket, objectPath, mediaType, token);
  const expectedPrefix = mediaType === "image" ? "image/" : "video/";
  const allowed = mediaType === "image"
    ? ["image/jpeg", "image/png", "image/webp", "image/gif"]
    : ["video/mp4", "video/quicktime", "video/webm"];
  const size = Number(object.size);
  if (object.name !== objectPath || !Number.isSafeInteger(size) || size <= 0 || size > MAX_BYTES ||
      !allowed.includes(object.contentType) || !object.contentType.startsWith(expectedPrefix)) {
    const error = new Error("Uploaded media failed server-side type or size verification.");
    error.status = 422;
    throw error;
  }
  const downloadToken = crypto.randomUUID();
  const patch = await fetch(url, {
    method: "PATCH",
    headers: {
      authorization: `Bearer ${token}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      metadata: {
        ...(object.metadata || {}),
        firebaseStorageDownloadTokens: downloadToken,
      },
    }),
  });
  if (!patch.ok) {
    const error = new Error("Could not prepare approved media for delivery.");
    error.status = 502;
    throw error;
  }
  const encodedObject = encodeURIComponent(objectPath);
  return `https://firebasestorage.googleapis.com/v0/b/${encodeURIComponent(bucket)}/o/${encodedObject}?alt=media&token=${downloadToken}`;
}

async function verifyMediaSignature(bucket, objectPath, mediaType, accessToken) {
  const url = `https://storage.googleapis.com/download/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(objectPath)}?alt=media`;
  const response = await fetch(url, {
    headers: {
      authorization: `Bearer ${accessToken}`,
      range: "bytes=0-15",
    },
  });
  if (response.status !== 206) {
    const error = new Error("Uploaded media signature could not be verified.");
    error.status = 422;
    throw error;
  }
  const bytes = new Uint8Array(await response.arrayBuffer());
  const starts = (...values) => values.every((value, index) => bytes[index] === value);
  let valid = false;
  if (mediaType === "image") {
    const jpeg = starts(0xff, 0xd8, 0xff);
    const png = starts(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a);
    const gif = starts(0x47, 0x49, 0x46, 0x38, 0x37, 0x61) ||
      starts(0x47, 0x49, 0x46, 0x38, 0x39, 0x61);
    const webp = starts(0x52, 0x49, 0x46, 0x46) &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50;
    valid = jpeg || png || gif || webp;
  } else {
    const mp4 = bytes.length >= 12 && bytes[4] === 0x66 &&
      bytes[5] === 0x74 && bytes[6] === 0x79 && bytes[7] === 0x70;
    const webm = starts(0x1a, 0x45, 0xdf, 0xa3);
    valid = mp4 || webm;
  }
  if (!valid) {
    const error = new Error("Uploaded file contents do not match an allowed image or video format.");
    error.status = 422;
    throw error;
  }
}

function documentName(env, collection, id) {
  return `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${collection}/${id}`;
}

export async function listPendingDiscoverUploads({ env, limit = 50 }) {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new TypeError("Invalid review queue limit.");
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    const error = new Error("Discover moderation service is not configured.");
    error.status = 503;
    throw error;
  }
  const { getFirestoreAccessToken } = await import("./firestore-admin.js");
  const accessToken = await getFirestoreAccessToken(env);
  const documents = await queryFirestoreCollection(
    env, accessToken, "discover_upload_requests",
    [{ field: "moderationStatus", value: "pending" }], limit,
  );
  return documents.map((document) => {
    const data = decodedFields(document);
    const id = document.name?.split("/").pop();
    return {
      requestId: id,
      previewPath: `/api/super-owner/discover-uploads/${id}/preview`,
      creatorUid: data.creatorUid,
      mediaType: data.mediaType,
      category: data.category,
      caption: data.caption || "",
      country: data.country || "",
      createdAt: data.createdAt || null,
    };
  }).filter((item) => item.requestId);
}

export async function decideDiscoverUpload({ env, adminUid, requestId, decision, note = "" }) {
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(requestId || "") ||
      !["approve", "reject"].includes(decision) ||
      typeof note !== "string" || note.length > 500) {
    throw new TypeError("Invalid Discover moderation decision.");
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON || !env.SUPER_OWNER_UID) {
    const error = new Error("Discover moderation service is not configured.");
    error.status = 503;
    throw error;
  }
  const { getFirestoreAccessToken } = await import("./firestore-admin.js");
  const accessToken = await getFirestoreAccessToken(env);
  const requestPath = `discover_upload_requests/${requestId}`;
  const requestDocument = await getFirestoreDocument(env, accessToken, requestPath);
  const data = decodedFields(requestDocument);
  if (data.moderationStatus !== "pending") {
    const error = new Error("Upload request has already been reviewed.");
    error.status = 409;
    throw error;
  }
  if (typeof data.creatorUid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(data.creatorUid) ||
      data.storagePath !== `discover_uploads/${data.creatorUid}/${requestId}` ||
      !["image", "video"].includes(data.mediaType) ||
      !["hot", "popular", "gaming"].includes(data.category)) {
    const error = new Error("Upload request data requires administrator review.");
    error.status = 409;
    throw error;
  }

  let mediaUrl = null;
  let creatorName = "HUM LIVE Creator";
  if (decision === "approve") {
    const [media, profile] = await Promise.all([
      publishMediaToken(env, data.storagePath, data.mediaType),
      getFirestoreDocument(env, accessToken, `users/${data.creatorUid}`).catch((error) =>
        error.status === 404 ? null : Promise.reject(error)),
    ]);
    mediaUrl = media;
    const profileFields = decodedFields(profile);
    if (typeof profileFields.name === "string" && profileFields.name.trim()) {
      creatorName = profileFields.name.trim().slice(0, 80);
    }
  }

  const transaction = await beginFirestoreTransaction(env, accessToken);
  try {
    const fullName = documentName(env, "discover_upload_requests", requestId);
    const [fresh] = await batchGetFirestoreDocuments(env, accessToken, [fullName], transaction.transaction);
    if (!fresh?.found || decodedFields(fresh.found).moderationStatus !== "pending") {
      const error = new Error("Upload request changed during review.");
      error.status = 409;
      throw error;
    }
    const now = new Date().toISOString();
    const status = decision === "approve" ? "approved" : "rejected";
    const fields = {
      moderationStatus: str(status),
      reviewedByUid: str(adminUid),
      reviewedAt: timestamp(now),
      reviewNote: str(note.trim()),
    };
    const writes = [{
      update: { name: fullName, fields },
      updateMask: { fieldPaths: Object.keys(fields) },
      currentDocument: { updateTime: fresh.found.updateTime },
    }, {
      update: {
        name: documentName(env, "discover_moderation_audit", requestId),
        fields: {
          requestId: str(requestId),
          creatorUid: str(data.creatorUid),
          actorUid: str(adminUid),
          decision: str(status),
          note: str(note.trim()),
          createdAt: timestamp(now),
        },
      },
      currentDocument: { exists: false },
    }];
    if (decision === "approve") {
      const postFields = {
        creatorUid: str(data.creatorUid),
        creatorName: str(creatorName),
        mediaType: str(data.mediaType),
        category: str(data.category),
        caption: str((data.caption || "").slice(0, 500)),
        country: str((data.country || "").slice(0, 80)),
        mediaUrl: str(mediaUrl),
        thumbnailUrl: str(mediaUrl),
        isPublished: bool(true),
        moderationStatus: str("approved"),
        hotScore: integer(0),
        popularityScore: integer(0),
        likeCount: integer(0),
        viewCount: integer(0),
        createdAt: timestamp(data.createdAt || now),
        publishedAt: timestamp(now),
      };
      writes.push({
        update: { name: documentName(env, "discover_posts", requestId), fields: postFields },
        currentDocument: { exists: false },
      });
    }
    await commitFirestoreTransaction(env, accessToken, transaction.transaction, writes);
    return { requestId, status };
  } catch (error) {
    try {
      const { abortFirestoreTransaction } = await import("./firestore-admin.js");
      await abortFirestoreTransaction(env, accessToken, transaction.transaction);
    } catch (_) {}
    throw error;
  }
}


/** Streams a pending upload to an authenticated Super Owner without making it public. */
export async function streamPendingDiscoverPreview({ env, requestId }) {
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(requestId || "")) throw new TypeError("Invalid Discover upload ID.");
  if (!env.FIREBASE_STORAGE_BUCKET) {
    const error = new Error("Discover media storage bucket is not configured.");
    error.status = 503;
    throw error;
  }
  const { getFirestoreAccessToken } = await import("./firestore-admin.js");
  const accessToken = await getFirestoreAccessToken(env);
  const document = await getFirestoreDocument(env, accessToken, `discover_upload_requests/${requestId}`);
  const data = decodedFields(document);
  if (data.moderationStatus !== "pending" ||
      !/^[A-Za-z0-9_-]{1,128}$/.test(data.creatorUid || "") ||
      data.storagePath !== `discover_uploads/${data.creatorUid}/${requestId}` ||
      !["image", "video"].includes(data.mediaType)) {
    const error = new Error("Pending Discover media was not found.");
    error.status = 404;
    throw error;
  }
  const token = await storageAccessToken(env);
  const url = `https://storage.googleapis.com/download/storage/v1/b/${encodeURIComponent(env.FIREBASE_STORAGE_BUCKET)}/o/${encodeURIComponent(data.storagePath)}?alt=media`;
  const response = await fetch(url, { headers: { authorization: `Bearer ${token}` } });
  if (!response.ok) {
    const error = new Error("Private Discover preview could not be loaded.");
    error.status = response.status === 404 ? 404 : 502;
    throw error;
  }
  const contentType = response.headers.get("content-type") || "";
  const allowed = data.mediaType === "image"
    ? ["image/jpeg", "image/png", "image/webp", "image/gif"]
    : ["video/mp4", "video/quicktime", "video/webm"];
  if (!allowed.includes(contentType)) {
    const error = new Error("Private Discover preview has an unsupported media type.");
    error.status = 422;
    throw error;
  }
  return { body: response.body, contentType };
}
