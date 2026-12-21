# HUM LIVE Multiple Guest implementation

## Approved capacity
- Exactly six people can appear in a Multiple Guest room: one Host and five Guest seats.
- The Host is never assigned one of the five guest seats.
- New rooms create exactly seat1 through seat5, initially empty.

## Invitation and acceptance
1. The Host sends a private invitation using the guest's numeric HUM LIVE User ID.
2. The trusted Cloudflare Worker resolves the numeric ID through `user_id_registry` and creates a notification in the invitee's private notification collection.
3. The invite expires after 60 seconds. Sending an invitation does not reserve a seat.
4. The invitee accepts or rejects from Notifications.
5. Acceptance is processed by the trusted Worker. A Firestore transaction claims the first free seat and marks the invitation accepted atomically.
6. The RTC token endpoint recognizes only a UID present in the server-managed room seat map as a guest publisher.
7. The accepted Guest joins Agora as a broadcaster and receives camera/microphone controls.
8. The room renders the Host's local video and all connected guest video tracks in a grid. Audience members render all remote publisher tracks.
9. When a guest leaves the room, the client asks the Worker to release only that authenticated guest's seat. The Worker clears that UID's seat server-side.

## Security boundaries
- Clients cannot create invitations or edit room seats.
- Only the authenticated Host can invite into their own active Multiple Guest room.
- Only the addressed invitee can accept or reject.
- The Host UID is rejected as a guest.
- The Worker enforces the five-seat limit and refuses acceptance when all seats are occupied.
- RTC publishing is granted only when the trusted room seat map contains the authenticated user.
- Agora App Certificate remains a Cloudflare secret and is not regenerated or exposed.

## Validation
Worker bundle validation and the Android release build must pass on the same PR head before the feature is considered build-verified. Device-level testing is still required for camera/microphone permissions, simultaneous six-person video, and seat release after disconnect.
