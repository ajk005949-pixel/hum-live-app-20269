# HUM LIVE Firestore Access Audit

Status: source-code audit only. Narrow live-room rules have now been added to the checked-in rules file, but no Firestore rules have been deployed. The complete ruleset remains unfinished.

## Scope reviewed

The current Flutter source paths reviewed on 2026-12-18:

- `lib/screens/login_page.dart`
- `lib/screens/home_page.dart`
- `lib/screens/profile_page.dart`
- `lib/screens/settings_page.dart`
- `lib/screens/live_page.dart`
- `lib/screens/chat_page.dart`
- `lib/screens/explore_page.dart`
- `lib/screens/notifications_page.dart`
- `lib/screens/wallet_page.dart`
- `lib/screens/withdrawal_approval_page.dart`

## Observed collection access

| Collection/path | Client operations observed | Security requirements before rules can be finalized |
| --- | --- | --- |
| `users/{uid}` | Create on first login; read own profile; update profile/settings; read other profiles; increment follower/following counts | Separate self-editable profile fields from server-controlled fields. Never trust profile `role` or `coins`. Define which public profile fields may be read by signed-in users. Prevent clients changing privileged roles, balances, and counters directly. |
| `users/{uid}/following/{targetUid}` | Read, create, delete in follow/unfollow transaction | Require authenticated owner UID to match path; validate target UID and transaction effects. |
| `users/{uid}/followers/{followerUid}` | Create/delete in follow/unfollow transaction; read follower lists | Ensure only the follower relationship's authenticated participants can mutate it; validate counter updates server-side or constrain atomic updates. |
| `users/{uid}/notifications/{notificationId}` | Read own notifications; update read/readAt; batch mark read | Restrict reads and updates to the notification owner; only allow read-state fields to change. Identify trusted notification creation path. |
| `live_rooms/{roomId}` | Query live rooms; create room; query own live room; update status/endedAt | Require host UID to equal authenticated UID on create; prevent clients changing host identity, seats, participant state, or other protected fields. Define participant read/update behavior and trusted room lifecycle. |
| `chats/{chatId}` | Read chats where participants include current UID; create/update chat metadata | Require authenticated UID in participants; validate participant list and prevent arbitrary participant or metadata changes. |
| `chats/{chatId}/messages/{messageId}` | Read ordered messages; create messages and update parent chat metadata in a batch | Require sender UID to equal authenticated UID and sender to be a chat participant; constrain message fields and immutable content. |
| `withdrawal_requests/{requestId}` | User creates own pending request; owner reads own; Super Owner queries pending and transactionally approves/rejects | Existing rules cover basic create/read/update constraints; audit them against every field and current UI before any replacement. |
| `agencies/{agencyId}`, `agency_members/{uid}` | No active client access path found yet | Canonical membership records must be server-owned. Client should be read-only; activation, approval, transfer, suspension, owner assignment, and revenue attribution must be trusted backend operations. |

## Important findings

1. The checked-in `firestore.rules` now contains narrow matches for `live_rooms` and `withdrawal_requests`. Other paths above still have no matching allow rule and are therefore denied by default if this checked-in file is the deployed ruleset.
2. `chat_page.dart` and `explore_page.dart` read up to 100 documents from the top-level `users` collection. This needs an explicit privacy decision and field-access design before writing permissive profile-read rules.
3. `login_page.dart` creates a user profile with a client-editable `role: User` field. Privileged roles must continue to come only from verified Firebase Auth custom claims.
4. `explore_page.dart` currently changes follower/following counters from the client transaction. These counters are not suitable as financial or authorization evidence and need validation or trusted backend ownership.
5. The app currently has direct client writes for live-room creation/lifecycle and chat metadata/messages. These paths need narrow field-level constraints rather than broad collection write permissions.
6. No canonical agency membership collection access is currently wired into the app. The proposed `agency_members/{uid}` and `agencies/{agencyId}` names are design targets, not confirmed live data.

## Safe implementation order

1. Complete the field-level audit for every read/write path and decide the public-profile visibility contract.
2. Define and test a complete Firestore ruleset against the existing profile, follow, notification, live-room, chat, and withdrawal flows. The current live-room rule addition is source-only and does not complete this broader task.
3. Separately implement trusted backend ownership for agency creation and membership approval. The Flutter client must not create or approve revenue-bearing memberships.
4. Add a read-only Agency Owner dashboard against the canonical membership records once the schema and rules are ready.
5. Only then connect the same trusted membership snapshot to wallet/gift/revenue transactions.

## Deployment boundary

This audit does not authorize deployment. Do not deploy Firestore rules, Worker code, secrets, or payment changes without separate explicit user approval. Do not deploy the current partial rules file as a full replacement: the user/profile, chat, and notification rules still require a complete field-level design. Do not enable real wallet debit, recharge, gift settlement, or revenue posting until the trusted server transaction flow is implemented and tested.
