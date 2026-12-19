import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  createFirestoreDocument,
  getFirestoreAccessToken,
  queryFirestoreCollection,
} from "./firestore-admin.js";

const CATEGORIES = new Set([
  "connection_lost",
  "app_crash",
  "server_error",
  "power_or_network",
  "other",
]);
const DECISIONS = new Set(["uphold_penalty", "approve_financial_review"]);

function validId(value, field) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new TypeError(`Invalid ${field}.`);
  }
  return value;
}

function encode(value) {
  if (typeof value === "string") return { stringValue: value };
  if (typeof value === "boolean") return { booleanValue: value };
  if (Number.isSafeInteger(value)) return { integerValue: String(value) };
  if (value instanceof Date) return { timestampValue: value.toISOString() };
  throw new TypeError("Unsupported review value.");
}

function fields(values) {
  return Object.fromEntries(Object.entries(values).map(([key, value]) => [key, encode(value)]));
}

function decode(value) {
  if (!value || typeof value !== "object") return null;
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("timestampValue" in value) return value.timestampValue;
  if ("mapValue" in value) return Object.fromEntries(
    Object.entries(value.mapValue.fields || {}).map(([key, item]) => [key, decode(item)]),
  );
  return null;
}

function decodeDocument(document) {
  if (!document) return null;
  return Object.fromEntries(Object.entries(document.fields || {}).map(
    ([key, value]) => [key, decode(value)],
  ));
}

async function stableAppealId(roomId, hostUid) {
  const bytes = new TextEncoder().encode(`${roomId}:${hostUid}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return "pa_" + Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0"),
  ).join("");
}

function documentName(projectId, collection, id) {
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}

function updateWrite(name, values) {
  return {
    update: { name, fields: fields(values) },
    updateMask: { fieldPaths: Object.keys(values) },
    currentDocument: { exists: true },
  };
}

function createWrite(name, values) {
  return {
    update: { name, fields: fields(values) },
    currentDocument: { exists: false },
  };
}

/** Host-submitted reports are evidence for review, never proof of a platform failure. */
export async function submitPremiumSessionAppeal({
  uid, roomId, category, description, env, now = () => new Date(),
}) {
  const hostUid = validId(uid, "uid");
  const roomKey = validId(roomId, "roomId");
  if (!CATEGORIES.has(category)) throw new TypeError("Unsupported technical issue category.");
  if (typeof description !== "string" || description.trim().length < 10 ||
      description.trim().length > 1000) {
    throw new TypeError("Description must contain 10 to 1000 characters.");
  }
  if (!env.FIREBASE_PROJECT_ID || !env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw Object.assign(new Error("Appeal service is not configured."), { status: 503 });
  }

  const token = await getFirestoreAccessToken(env);
  const roomName = documentName(env.FIREBASE_PROJECT_ID, "live_rooms", roomKey);
  const settlementName = documentName(env.FIREBASE_PROJECT_ID, "premium_session_settlements", roomKey);
  const documents = await batchGetFirestoreDocuments(env, token, [roomName, settlementName]);
  const found = new Map(documents.filter((item) => item?.found?.name)
    .map((item) => [item.found.name, item.found]));
  const room = decodeDocument(found.get(roomName));
  const settlement = decodeDocument(found.get(settlementName));
  if (!room || !settlement || room.status !== "ended") {
    throw Object.assign(new Error("Completed Premium session not found."), { status: 404 });
  }
  if (room.hostUid !== hostUid || settlement.hostUid !== hostUid) {
    throw Object.assign(new Error("Only the session host may submit this appeal."), { status: 403 });
  }
  if (settlement.premium !== true) {
    throw Object.assign(new Error("This session is not a Premium session."), { status: 409 });
  }

  const appealId = await stableAppealId(roomKey, hostUid);
  try {
    await createFirestoreDocument(env, token, "premium_session_appeals", appealId, fields({
      appealId,
      roomId: roomKey,
      hostUid,
      category,
      description: description.trim(),
      status: "pending",
      createdAt: now(),
      evidenceSource: "host_report_unverified",
    }));
  } catch (error) {
    if (error.status === 409) {
      throw Object.assign(new Error("An appeal already exists for this session."), { status: 409 });
    }
    throw error;
  }
  return { appealId, status: "pending", message: "Appeal submitted for Super Owner review." };
}

/** Only pending appeals are returned; callers must enforce Super Owner identity and role. */
export async function listPremiumSessionAppeals({ env, limit = 50 }) {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) {
    throw new TypeError("Invalid appeal page size.");
  }
  const token = await getFirestoreAccessToken(env);
  const documents = await queryFirestoreCollection(
    env, token, "premium_session_appeals", [{ field: "status", value: "pending" }], limit,
  );
  return documents.map((document) => {
    const value = decodeDocument(document);
    return {
      appealId: value.appealId,
      roomId: value.roomId,
      hostUid: value.hostUid,
      category: value.category,
      description: value.description,
      status: value.status,
      createdAt: value.createdAt,
      evidenceSource: value.evidenceSource,
    };
  });
}

/**
 * Super Owner decisions are audited. Approving an appeal only flags the case
 * for a separately reconciled financial adjustment; it never silently changes
 * balances or labels an unverified host report as a proven platform incident.
 */
export async function decidePremiumSessionAppeal({
  adminUid, appealId, decision, note, env, now = () => new Date(),
}) {
  const reviewerUid = validId(adminUid, "adminUid");
  const caseId = validId(appealId, "appealId");
  if (!env.SUPER_OWNER_UID || reviewerUid !== env.SUPER_OWNER_UID) {
    throw Object.assign(new Error("Super Owner access is required."), { status: 403 });
  }
  if (!DECISIONS.has(decision)) throw new TypeError("Invalid review decision.");
  if (typeof note !== "string" || note.trim().length < 5 || note.trim().length > 1000) {
    throw new TypeError("Review note must contain 5 to 1000 characters.");
  }
  const projectId = env.FIREBASE_PROJECT_ID;
  const appealName = documentName(projectId, "premium_session_appeals", caseId);
  const auditName = documentName(projectId, "premium_session_review_audit", caseId);
  const token = await getFirestoreAccessToken(env);
  const transaction = await beginFirestoreTransaction(env, token);
  if (!transaction?.transaction) throw new Error("Firestore did not start a review transaction.");

  try {
    const docs = await batchGetFirestoreDocuments(
      env, token, [appealName, auditName], transaction.transaction,
    );
    const found = new Map(docs.filter((item) => item?.found?.name)
      .map((item) => [item.found.name, item.found]));
    const appeal = decodeDocument(found.get(appealName));
    if (!appeal) {
      throw Object.assign(new Error("Appeal not found."), { status: 404 });
    }
    const settlementName = documentName(projectId, "premium_session_settlements", validId(appeal.roomId, "roomId"));
    const settlementDocuments = await batchGetFirestoreDocuments(
      env, token, [settlementName], transaction.transaction,
    );
    const settlement = decodeDocument(settlementDocuments.find((item) => item?.found?.name === settlementName)?.found);
    if (!settlement) {
      throw Object.assign(new Error("Premium settlement not found."), { status: 404 });
    }
    if (appeal.status !== "pending" || found.has(auditName)) {
      throw Object.assign(new Error("Appeal has already been reviewed."), { status: 409 });
    }
    if (settlement.hostUid !== appeal.hostUid || settlement.roomId !== appeal.roomId) {
      throw Object.assign(new Error("Appeal and settlement do not match."), { status: 409 });
    }
    const reviewedAt = now();
    const approved = decision === "approve_financial_review";
    const writes = [
      updateWrite(appealName, {
        status: approved ? "approved_financial_review" : "upheld",
        decision,
        reviewNote: note.trim(),
        reviewedBy: reviewerUid,
        reviewedAt,
      }),
      updateWrite(settlementName, {
        premiumReviewStatus: approved ? "financial_adjustment_required" : "penalty_upheld",
        premiumReviewDecision: decision,
        premiumReviewedAt: reviewedAt.toISOString(),
      }),
      createWrite(auditName, {
        appealId: caseId,
        roomId: appeal.roomId,
        hostUid: appeal.hostUid,
        reviewerUid,
        decision,
        note: note.trim(),
        reviewedAt,
      }),
    ];
    await commitFirestoreTransaction(env, token, transaction.transaction, writes);
    return {
      appealId: caseId,
      status: approved ? "approved_financial_review" : "upheld",
      financialAdjustment: approved ? "required_separate_reconciliation" : "none",
    };
  } catch (error) {
    await abortFirestoreTransaction(env, token, transaction.transaction).catch(() => {});
    throw error;
  }
}
