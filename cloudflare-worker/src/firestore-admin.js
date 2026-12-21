import { SignJWT, importPKCS8 } from "jose";

const FIRESTORE_SCOPE = "https://www.googleapis.com/auth/datastore";
const TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token";

function serviceAccountFromEnv(env) {
  let account;
  try {
    account = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON || "");
  } catch {
    throw new Error("Firebase service-account secret is missing or invalid JSON.");
  }
  if (!account || typeof account.client_email !== "string" ||
      typeof account.private_key !== "string" ||
      typeof account.project_id !== "string" ||
      account.project_id !== env.FIREBASE_PROJECT_ID) {
    throw new Error("Firebase service-account configuration is incomplete or mismatched.");
  }
  if (account.token_uri && account.token_uri !== TOKEN_ENDPOINT) {
    throw new Error("Unexpected Google OAuth token endpoint.");
  }
  return account;
}

export async function getFirestoreAccessToken(env, fetchImpl = fetch, nowSeconds = () => Math.floor(Date.now() / 1000)) {
  const account = serviceAccountFromEnv(env);
  const privateKey = await importPKCS8(account.private_key, "RS256");
  const now = nowSeconds();
  const assertion = await new SignJWT({
    scope: FIRESTORE_SCOPE,
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience(TOKEN_ENDPOINT)
    .setIssuedAt(now)
    .setExpirationTime(now + 300)
    .sign(privateKey);

  const body = new URLSearchParams({
    grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
    assertion,
  });
  const response = await fetchImpl(TOKEN_ENDPOINT, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!response.ok) {
    throw new Error(`Google OAuth token request failed (${response.status}).`);
  }
  const token = await response.json();
  if (typeof token.access_token !== "string" || !token.access_token) {
    throw new Error("Google OAuth did not return an access token.");
  }
  return token.access_token;
}

function databaseRoot(env) {
  const projectId = encodeURIComponent(env.FIREBASE_PROJECT_ID || "");
  if (!projectId) throw new Error("FIREBASE_PROJECT_ID is required.");
  return `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)`;
}

async function firestoreRequest(url, accessToken, options = {}, fetchImpl = fetch) {
  const response = await fetchImpl(url, {
    ...options,
    headers: {
      authorization: `Bearer ${accessToken}`,
      ...(options.body ? { "content-type": "application/json" } : {}),
      ...(options.headers || {}),
    },
  });
  if (!response.ok) {
    const detail = (await response.text()).slice(0, 500);
    const error = new Error(`Firestore request failed (${response.status}).`);
    error.status = response.status;
    error.detail = detail;
    throw error;
  }
  if (response.status === 204) return null;
  return response.json();
}

export async function beginFirestoreTransaction(env, accessToken, fetchImpl = fetch) {
  return firestoreRequest(
    `${databaseRoot(env)}:beginTransaction`,
    accessToken,
    {
      method: "POST",
      body: JSON.stringify({ options: { readWrite: {} } }),
    },
    fetchImpl,
  );
}

export async function batchGetFirestoreDocuments(env, accessToken, documentNames, transaction, fetchImpl = fetch) {
  if (!Array.isArray(documentNames) || documentNames.length === 0 ||
      documentNames.some((name) => typeof name !== "string" || !name.startsWith(
        `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/`,
      ))) {
    throw new TypeError("A non-empty list of project-local Firestore document names is required.");
  }
  const response = await fetchImpl(`${databaseRoot(env)}/documents:batchGet`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${accessToken}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ documents: documentNames, transaction }),
  });
  if (!response.ok) {
    const detail = (await response.text()).slice(0, 500);
    const error = new Error(`Firestore batchGet failed (${response.status}).`);
    error.status = response.status;
    error.detail = detail;
    throw error;
  }
  const raw = await response.text();
  if (!raw.trim()) return [];
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [parsed];
  } catch {
    return raw.split("\n").filter(Boolean).map((line) => JSON.parse(line));
  }
}

export async function commitFirestoreTransaction(env, accessToken, transaction, writes, fetchImpl = fetch) {
  if (!Array.isArray(writes) || writes.length === 0) {
    throw new TypeError("A Firestore transaction must contain at least one write.");
  }
  return firestoreRequest(
    `${databaseRoot(env)}:commit`,
    accessToken,
    {
      method: "POST",
      body: JSON.stringify({ transaction, writes }),
    },
    fetchImpl,
  );
}

export async function abortFirestoreTransaction(env, accessToken, transaction, fetchImpl = fetch) {
  if (!transaction) return;
  return firestoreRequest(
    `${databaseRoot(env)}:rollback`,
    accessToken,
    {
      method: "POST",
      body: JSON.stringify({ transaction }),
    },
    fetchImpl,
  );
}

export async function getFirestoreDocument(env, accessToken, documentPath, fetchImpl = fetch) {
  if (typeof documentPath !== "string" || !/^[A-Za-z0-9_/-]+$/.test(documentPath) ||
      documentPath.startsWith("/") || documentPath.endsWith("/") ||
      documentPath.split("/").some((part) => !part || part === "." || part === "..")) {
    throw new TypeError("Invalid Firestore document path.");
  }
  const encodedPath = documentPath.split("/").map(encodeURIComponent).join("/");
  return firestoreRequest(
    `${databaseRoot(env)}/documents/${encodedPath}`,
    accessToken,
    { method: "GET" },
    fetchImpl,
  );
}



/** Create a document with a caller-selected ID; existing documents are never overwritten. */
export async function createFirestoreDocument(env, accessToken, collectionId, documentId, fields, fetchImpl = fetch) {
  if (typeof collectionId !== "string" || !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(collectionId) ||
      typeof documentId !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(documentId) ||
      !fields || typeof fields !== "object" || Array.isArray(fields)) {
    throw new TypeError("Invalid Firestore document creation request.");
  }
  return firestoreRequest(
    `${databaseRoot(env)}/documents/${encodeURIComponent(collectionId)}?documentId=${encodeURIComponent(documentId)}`,
    accessToken,
    { method: "POST", body: JSON.stringify({ fields }) },
    fetchImpl,
  );
}

function equalityFilter(filters) {
  if (!Array.isArray(filters) || filters.length === 0) return undefined;
  if (filters.some((item) =>
    !item || typeof item.field !== "string" ||
    !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(item.field) ||
    typeof item.value !== "string" || item.value.length > 256
  )) {
    throw new TypeError("Invalid Firestore equality filters.");
  }
  const clauses = filters.map(({ field, value }) => ({
    fieldFilter: {
      field: { fieldPath: field },
      op: "EQUAL",
      value: { stringValue: value },
    },
  }));
  return clauses.length === 1 ? clauses[0] : {
    compositeFilter: { op: "AND", filters: clauses },
  };
}

/** Query a top-level collection with bounded, server-defined equality filters. */
export async function queryFirestoreCollection(
  env, accessToken, collectionId, filters = [], limit = 100, fetchImpl = fetch, offset = 0,
) {
  if (typeof collectionId !== "string" || !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(collectionId) ||
      !Number.isInteger(limit) || limit < 1 || limit > 200 ||
      !Number.isInteger(offset) || offset < 0 || offset > 10000) {
    throw new TypeError("Invalid Firestore collection query.");
  }
  const structuredQuery = {
    from: [{ collectionId }],
    limit,
    ...(offset > 0 ? { offset } : {}),
  };
  const where = equalityFilter(filters);
  if (where) structuredQuery.where = where;
  const response = await firestoreRequest(
    `${databaseRoot(env)}/documents:runQuery`,
    accessToken,
    { method: "POST", body: JSON.stringify({ structuredQuery }) },
    fetchImpl,
  );
  const rows = Array.isArray(response) ? response : [response];
  return rows.map((row) => row.document).filter(Boolean);
}

/** Count documents in one top-level collection using Firestore aggregation. */
export async function countFirestoreCollection(
  env, accessToken, collectionId, fetchImpl = fetch, filters = [],
) {
  if (typeof collectionId !== "string" || !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(collectionId)) {
    throw new TypeError("Invalid Firestore collection ID.");
  }
  const structuredQuery = { from: [{ collectionId }] };
  const where = equalityFilter(filters);
  if (where) structuredQuery.where = where;
  const response = await firestoreRequest(
    `${databaseRoot(env)}/documents:runAggregationQuery`,
    accessToken,
    {
      method: "POST",
      body: JSON.stringify({
        structuredAggregationQuery: {
          structuredQuery,
          aggregations: [{ count: {}, alias: "documentCount" }],
        },
      }),
    },
    fetchImpl,
  );
  const rows = Array.isArray(response) ? response : [response];
  const rawCount = rows[0]?.result?.aggregateFields?.documentCount?.integerValue;
  const count = rawCount === undefined ? 0 : Number(rawCount);
  if (!Number.isSafeInteger(count) || count < 0) {
    throw new Error("Firestore returned an invalid collection count.");
  }
  return count;
}


/** Server-authorized merge write for one project-local Firestore document. */
export async function patchFirestoreDocument(env, accessToken, collectionId, documentId, fields, fetchImpl = fetch) {
  if (typeof collectionId !== "string" || !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(collectionId) ||
      typeof documentId !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(documentId) ||
      !fields || typeof fields !== "object" || Array.isArray(fields)) {
    throw new TypeError("Invalid Firestore document patch.");
  }
  const fieldNames = Object.keys(fields);
  if (!fieldNames.length || fieldNames.some((name) => !/^[A-Za-z][A-Za-z0-9_]{0,63}$/.test(name))) {
    throw new TypeError("Invalid Firestore patch fields.");
  }
  const encodeValue = (value) => {
    if (value === null) return { nullValue: null };
    if (typeof value === "string") return { stringValue: value };
    if (typeof value === "boolean") return { booleanValue: value };
    if (Number.isSafeInteger(value)) return { integerValue: String(value) };
    if (typeof value === "number" && Number.isFinite(value)) return { doubleValue: value };
    if (Array.isArray(value)) return { arrayValue: { values: value.map(encodeValue) } };
    if (value && typeof value === "object") return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([key, item]) => [key, encodeValue(item)])) } };
    throw new TypeError("Unsupported Firestore patch value.");
  };
  const encodedFields = Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, encodeValue(value)]));
  const mask = fieldNames.map((name) => "updateMask.fieldPaths=" + encodeURIComponent(name)).join("&");
  const documentUrl = databaseRoot(env) + "/documents/" + encodeURIComponent(collectionId) + "/" + encodeURIComponent(documentId) + "?" + mask;
  return firestoreRequest(
    documentUrl,
    accessToken,
    { method: "PATCH", body: JSON.stringify({ fields: encodedFields }) },
    fetchImpl,
  );
}
