# HUM LIVE Private Chat Inbox and Unread State Contract

## Approved behavior
- Messages tab opens a recent-chat inbox, ordered by latest activity.
- Each chat row shows the other participant's display name/photo, latest message preview, activity time, and unread count for the signed-in user.
- Opening a conversation marks only that user's unread messages as read.
- Sending a message increments only the recipient's unread count.
- A sender must never be able to mark the recipient's messages as read or clear the recipient's unread count.
- Blocked users cannot create new conversations or send/read private messages; reporting remains available through the conversation safety menu.

## Data model
- Keep `chats/{chatId}` as the canonical conversation document with sorted `participants`, participant display names, `lastMessage`, `lastSenderId`, and `updatedAt`.
- Add `chats/{chatId}/user_state/{uid}` for per-participant inbox state:
  - `uid`: document owner UID
  - `unreadCount`: non-negative integer
  - `lastReadAt`: server timestamp
  - `lastReadMessageId`: optional message ID
  - `muted`: optional boolean, owned by that participant
- Each participant may read only their own `user_state/{uid}` document.
- Clients may update only their own read state and mute preference. They may not increment/decrement arbitrary unread counts.
- Sending a message must use a trusted Worker endpoint to create the immutable message, update conversation preview, and increment the receiver's unread count atomically. The sender UID is derived from the verified Firebase token, never request JSON.
- Opening a conversation calls a trusted mark-read endpoint; it verifies the caller is a participant and sets only the caller's unread count to zero. It must not modify the other participant's state.

## API endpoints
- `POST /api/chat/send`: authenticated; validates chat participants, blocks, message type/text length, and idempotency key; atomically creates message + updates chat preview + recipient unread count.
- `POST /api/chat/mark-read`: authenticated; validates participant membership; marks only caller's unread state as read.
- `GET /api/chat/inbox`: authenticated; returns only caller's chats and their own unread state, paginated and sorted by activity.

## Rules and privacy
- Do not expose private email addresses in inbox/profile search.
- Never trust client-supplied sender UID, receiver UID, unread count, or participant list.
- Direct client writes to unread counts and message delivery metadata must be denied once the trusted endpoints are enabled.
- Keep existing text chat read/write rules during staged rollout; do not switch off client writes until the Worker endpoints and Flutter integration are deployed and tested together.
- Test two-account send/read flows, blocked pairs, forged sender/receiver IDs, duplicate idempotency keys, unauthorized inbox reads, and concurrent messages.
