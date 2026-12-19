# HUM LIVE Numeric User ID — secure implementation contract

## Product behavior
- Every HUM LIVE account receives one permanent, globally unique, cryptographically random-looking **9-digit** numeric User ID (range 100000000–999999999).
- The ID is generated using the Worker runtime's cryptographic random source, never by Flutter or a sequential visible counter.
- The ID is displayed on the owner's profile and is the only identifier used by the Home/Chat user-ID search.
- Firebase Auth UID remains private/internal and is never shown as the public ID.
- Existing accounts receive an ID lazily on their next authenticated profile bootstrap; new accounts receive one during the same bootstrap.
- IDs are immutable after they meet the approved 9-digit format. Repeated requests return the previously assigned ID.
- Any legacy/test ID shorter than 9 digits is upgraded once by the trusted Worker in the same transaction that replaces its reverse index; clients never edit or choose IDs.

## Storage contract
- `users/{uid}.userId`: positive Firestore integer, writeable only by the trusted Worker.
- `user_id_counters/global.lastIssued`: last allocated positive integer.
- `user_ids/{decimalUserId}.uid`: reverse lookup mapping, created atomically with the user profile update.
- `public_profiles/{uid}.userId`: public numeric ID mirrored by the Worker for search display; clients must not be allowed to change it.

## Allocation algorithm
1. Verify the Firebase ID token and derive UID from its signed `sub`; ignore any UID supplied in request JSON.
2. Begin a Firestore read/write transaction and read both `users/{uid}` and `user_id_counters/global`.
3. If the user already has a valid positive integer ID, return it unchanged.
4. Otherwise generate a cryptographically random 9-digit candidate, verify its reverse-index document is unused, then atomically update the user, public profile, last-issued audit counter, and reverse mapping documents in the same transaction. On collision, retry with a fresh candidate.
5. Retry only transaction-aborted conflicts a bounded number of times. Never fall back to client-generated IDs.
6. If a mapping already exists for a candidate ID, abort and retry; never overwrite another account's mapping.

## API contract
- `POST /api/profile/ensure-user-id`: authenticated; no client-supplied UID or ID. Returns `{ ok: true, userId: 100000001 }`.
- `GET /api/users/by-id/{numericId}`: authenticated; validates a decimal ID with a bounded length, resolves `user_ids/{numericId}`, then returns only email-free public profile fields (`userId`, `name`, `country`, `photoUrl`, `aboutMe`, `isPrivate`). Private profiles are not discoverable to other users.

## Security and rollout
- Firestore client rules must deny client writes to `userId`, `user_id_counters`, and `user_ids`.
- Client profile bootstrap must call ensure-user-id after authentication and before rendering the profile; failure must show a retry state and must not display a Firebase UID or fabricate a number.
- Numeric search must call the Worker endpoint; it must not scan public_profiles or search by display name.
- Deploy Worker and Firestore rules before enabling the UI. Test simultaneous allocations for different accounts, duplicate/retry requests for one account, collision protection, private-profile lookup, invalid IDs, and unauthenticated requests.
- Existing IDs are not backfilled by client code. Any migration/backfill must use the same trusted allocator and preserve already-issued IDs.
