# HUM LIVE PK Battle Settlement Contract

## Authoritative result

The Cloudflare Worker is the sole authority for PK Battle settlement. Clients must never submit or decide the score, active viewer count, winner, loser, or draw result.

A battle may settle only after its server-owned `endsAt` timestamp has passed. Settlement is idempotent: a battle with a persisted terminal result cannot be settled or paid out again.

## Verified gift score

For each side, sum `coinPrice` from server-created `gift_transactions` whose `roomId` is that side's room and whose `senderUid` differs from `receiverUid`. Ignore client-submitted counters, unverified gift events, and self-sent gifts. The receiver must be the Host of the corresponding battle room. Store the two final totals on the battle record.

## Active-viewer tie-break

If verified gift totals are equal, compare the number of distinct non-host viewers whose server-maintained presence is connected to each battle room at the exact settlement instant. Do not use cumulative views, joins, visits, historical audience totals, or client-reported `viewerCount`. The presence write path must be authenticated and server-validated, with stale connections excluded by server timestamps/leases. If presence cannot be authoritatively verified, settlement must fail closed and remain pending for retry/reconciliation; it must not guess a winner.

## Terminal result

Persist one of:
- `winner`: host UID and room ID for the side with the higher verified gift total, or higher active-viewer count after a gift tie.
- `loser`: the other host UID and room ID.
- `draw`: when both verified gift totals and active-viewer counts are equal.

Persist `settledAt`, both verified gift totals, both active-viewer counts, the tie-break method, and the terminal result atomically on the `pk_battles/{battleId}` record. Create idempotent result notifications for both Hosts and viewers of both rooms. Both Live Rooms should receive the same terminal result reference so their clients can display the same Winner/Loser/Draw state.

## Required safeguards and tests

- Reject settlement before `endsAt`.
- Reject malformed or mismatched battle/room/host relationships.
- Exclude self-sent gifts and gifts sent to anyone other than the side's Host.
- Count distinct connected viewers at settlement time; exclude both Hosts from audience counts.
- Gift tie + viewer-count tie produces Draw.
- Repeated settlement calls return the stored result without duplicate notifications or financial writes.
- Missing/unverifiable presence never produces a guessed result.
- Only server-side verified records may influence the result.
