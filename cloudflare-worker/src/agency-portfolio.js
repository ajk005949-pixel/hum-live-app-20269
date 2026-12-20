export function buildAgencyPortfolioEntry({
  id,
  name,
  totalMembers,
  activeStreamers,
  pendingRequests,
  earningsMinor,
}) {
  if (typeof id !== "string" || !id ||
      typeof name !== "string" ||
      ![totalMembers, activeStreamers, pendingRequests, earningsMinor].every(
        (value) => Number.isSafeInteger(value) && value >= 0,
      )) {
    throw new TypeError("Invalid agency portfolio entry.");
  }
  return { id, name, totalMembers, activeStreamers, pendingRequests, earningsMinor };
}
