# HUM LIVE — Completion & QA Tracker

Last updated: 2026-12-20

This file records approved product decisions and the implementation/verification boundary so work can continue without changing settled requirements.

## Current implementation batch

Pull request: https://github.com/ajk005949-pixel/hum-live-app-20269/pull/57

- [x] Add trusted Worker routes for Multiple Guest seat request, host accept/reject, and guest leave.
- [x] Use server-side Firestore transactions to allocate at most five guest seats (six participants total including the host).
- [x] Deny direct client writes to guest request documents.
- [x] Add Flutter host/viewer controls and Agora publisher path for approved guests.
- [x] Add initial Worker validation tests.
- [ ] Complete the latest GitHub Actions Cloudflare validation and Android APK build.
- [ ] Merge only after checks pass.
- [ ] Deploy the Worker only after confirming production environment bindings/secrets.
- [ ] Test on a real Android device: host camera, viewer request, host approval/rejection, guest camera/mic, leave/rejoin, five-seat limit, and host-only room ending.

## Approved requirements — do not regress

- Roles are Super Owner, Agency Owner, and User. Streamer is a user-facing account type/role only where already specified in the approved implementation; do not invent Main Admin, Finance, Moderator, or Agency Manager app roles.
- Agency Owners can access only their own agency and its streamers. Super Owner can access platform-wide dashboards. Streamers see only their own dashboard.
- Revenue split: Streamer 50%, Agency Owner 10%, Super Owner 20%, HUM LIVE Application Fund 20%. Changes to the split affect future transactions only and must be audited.
- Coin conversion: 1 PKR = 5 coins. Approved recharge presets: PKR 100, 300, 500, 750, 1,000, 2,000, 5,000, and 10,000; larger custom amounts only within provider limits.
- Premium: one entry payment per viewer; no repeat entry charge while the same host session remains available. Minimum 15 minutes. Intentional early host ending incurs 30% of that session's host earnings; verified platform failure/genuine technical disconnect is exempt and reviewable.
- Multiple Guest: exactly six total participants — one host plus five guests. Group Party remains removed. PK Battle remains included.
- Keep the existing login screen/layout and Google + email sign-in flow.
- Public profile: editable display name and About Me; fixed signup country; numeric immutable app User ID; never expose email publicly.
- Settings must retain secure Log Out and Delete Account flows.
- Approved launcher icon: soft/light pink heart, HUM LIVE text and small video/play camera mark; no crown.
- Preserve the existing Agora certificate. Never generate or replace it as part of routine changes.

## Remaining implementation and release gates

### Wallet and money movement
- [ ] Connect a real payment provider checkout for each approved method only after merchant credentials, webhook verification, and provider limits are available.
- [ ] Add server-verified recharge intents, signed/provider-verified payment callbacks, idempotency, and immutable ledger entries. Never credit coins from a client callback.
- [ ] Implement withdrawal requests with server-side available-earnings checks, transaction-time payout details, audit history, and Super Owner approval.
- [ ] Connect earnings balances and the approved 50/10/20/20 split to the trusted ledger.
- [ ] Keep unsupported methods clearly unavailable; never imply that a displayed method is already processing payments.

### Live, Premium, PK Battle, and profile
- [ ] Verify host camera preview on-device (previous QA reported an invisible preview).
- [ ] Verify Premium minimum duration, early-end penalty, technical exception, appeals, refunds, and duplicate-payment prevention on the server.
- [ ] Verify PK Battle room entry, opponent flow, scoring, and settlement.
- [ ] Verify numeric User ID allocation at signup and display/search from a second account.
- [ ] Verify Agency Owner dashboard routing and strict cross-agency data isolation.
- [ ] Verify approved pink-heart launcher icon is actually packaged in the APK.

### Release
- [ ] Require successful Android build and retain the exact workflow artifact URL.
- [ ] Install and test the APK on the user's Android phone.
- [ ] Report separately what is code-complete, validated in CI, deployed, and device-tested.

## Safety and implementation rules

- Do not put payment secrets, Agora certificates, or service-account credentials in source code or chat.
- Do not claim payment processing, deployment, APK completion, or device QA until independently verified.
- Prefer small, testable changes and preserve the user's approved UI and product decisions.
