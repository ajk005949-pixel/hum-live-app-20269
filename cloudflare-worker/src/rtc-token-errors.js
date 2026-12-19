export function createRtcTokenFailureResponse(json) {
  // Keep the client response generic; never forward internal exception details.
  return json({ error: "Token request failed." }, 401);
}
