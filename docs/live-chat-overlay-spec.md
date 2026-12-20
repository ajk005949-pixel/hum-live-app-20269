# HUM LIVE — Approved Live Chat Overlay Behavior

Status: approved behavior implemented in the feature branch; CI/build, Firebase deployment, and physical-device validation remain required.

## Viewer experience
- Render live-room messages as a transparent scrolling overlay on top of the live video, rising upward like a live-streaming chat.
- Keep the video playing while the viewer types. The composer uses the hint text "Say something..." and opens the keyboard on tap.
- Provide a viewer-local eye/eye-off control. Hiding chat affects only that viewer's screen; it must not change room settings or other viewers' experience.
- When locally hidden, hide both message overlay and composer while leaving video and stream controls available. Tapping the eye control restores them.

## Host moderation
- Provide a host-only room-wide Chat ON/OFF control.
- The host setting is stored on the live room document (for example, `chatEnabled`, defaulting to true) so every connected viewer receives the same room-wide state.
- When the host disables chat, hide the chat overlay/composer and reject new client message writes for that room. When re-enabled, chat resumes.
- Viewers cannot write the room-wide setting.

## Data and security requirements
- Keep message documents immutable after creation and bound text length.
- Firestore rules must permit changing `chatEnabled` only for the authenticated room host, only while the room is live, and only as a boolean field; do not broaden other room update permissions.
- Viewer-local visibility is client state and must never be written to the room document.
- Preserve room-scoped message reads; do not expose chat across rooms.

## Acceptance checks
1. New messages appear over the playing video and move upward.
2. Viewer A hides chat; Viewer B still sees it and can send messages.
3. Host disables chat; all viewers stop seeing chat and cannot send messages.
4. Host re-enables chat; messages and composer return.
5. Opening the keyboard does not stop or disconnect Agora video/audio.
6. Viewer hide/show preference does not alter host or other viewers' settings.

## Implementation boundary
Flutter LiveRoomPage and Firestore rules have now been updated on this branch. GitHub Actions build is pending; Firebase rules have not been deployed and physical-device checks are still outstanding.
