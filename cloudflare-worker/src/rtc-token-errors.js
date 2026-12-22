export function createRtcTokenFailureResponse(json, error, requestId = "") {
  // Map expected failures to useful HTTP statuses without exposing internal details.
  const message = String(error?.message || "");
  const statusCode = Number(error?.status);
  let status = 500;
  let errorMessage = "Token request failed.";

  if (/Firebase ID token|Invalid Firebase user/i.test(message)) {
    status = 401;
    errorMessage = "Authentication required. Please sign in again.";
  } else if (message.toLowerCase().includes("not configured")) {
    status = 503;
    errorMessage = "Streaming service is not configured.";
  } else if (error instanceof SyntaxError) {
    status = 400;
    errorMessage = "A valid JSON request is required.";
  } else if (statusCode === 404) {
    status = 404;
    errorMessage = "Live room not found or not active.";
  } else if (statusCode === 403) {
    status = 403;
    errorMessage = "Access to the live room was denied. Check Firestore read permissions.";
  } else if (statusCode === 401) {
    status = 401;
    errorMessage = "Authentication required. Please sign in again.";
  } else if (statusCode === 429 || statusCode >= 500) {
    status = 503;
    errorMessage = "Streaming service is temporarily unavailable.";
  } else if (statusCode >= 400 && statusCode < 500) {
    status = statusCode;
    errorMessage = "The streaming request was rejected.";
  } else if (error instanceof TypeError) {
    status = 502;
    errorMessage = "Could not reach the streaming service. Please try again.";
  }

  return json({
    error: errorMessage,
    ...(requestId ? { requestId } : {}),
  }, status);
}
