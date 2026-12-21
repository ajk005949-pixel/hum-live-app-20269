# HUM LIVE — Discover, Profile & Wallet Complete Implementation Specification

Status: Approved requirements consolidated; implementation baseline review started.
Source of truth: HUM LIVE Complete Master Plan and the owner's explicitly approved decisions. This document does not authorize unrelated redesigns or role changes.

## 1. Discover

### Product intent
Discover is a visual content feed, not a user/agency search directory. The only primary categories are:
1. **Hot** — trending users' videos and pictures.
2. **Popular** — popular users' videos and pictures.
3. **Gaming** — gaming-related content, videos, and games.

Do not add separate Shorts, Status, Squad, Music, or Online tabs. Music and Online content may appear naturally inside the three approved feeds where relevant. Do not add an All tab unless the owner explicitly approves it; default landing feed should be Hot.

### Feed behavior and UI
- Render image/video-first cards with creator avatar/name, caption, media, engagement counts, and follow action where appropriate.
- Hot ranking must use genuine engagement/recency signals, not a hard-coded label or arbitrary client-side threshold.
- Popular ranking must use trusted popularity metrics with pagination.
- Gaming feed must include gaming clips/posts and approved game-related content.
- Use responsive media sizing, loading placeholders, empty states, retryable errors, and pagination/infinite scroll.
- Country filtering remains available using the approved worldwide country picker/flag-only presentation; do not show phone calling codes in the filter UI.
- Keep user search by numeric User ID in its approved profile/search flow; do not turn Discover into a directory.
- Respect blocked/private content, moderation state, and authenticated visibility rules.

### Data and security
- Define/confirm a content document schema with owner UID, media type, media URL/storage path, caption, category/tags, country, visibility/moderation status, createdAt, and engagement counters.
- Store media in an approved storage provider; validate ownership and content type on upload.
- Query only published/approved content. Use server-authoritative ranking/counters where possible; prevent clients from writing trusted popularity/hot scores.
- Add indexes for feed category, status, country, createdAt/ranking fields as required.
- Paginate by document cursor; do not load the entire collection.
- Never expose email, private profile fields, or agency-only data in Discover.

### Discover acceptance tests
- Exactly Hot, Popular, Gaming primary categories appear.
- Hot and Popular show videos and pictures; Gaming shows gaming content.
- No separate Shorts/Status/Squad/Music/Online tabs and no agency/user directory.
- Country filter works without phone codes.
- Pagination, empty/error/retry states work; private/blocked/unapproved content is not exposed.

## 2. Profile

### Public profile
- Editable display name/nickname, profile photo, and Bio/About Me.
- Immutable, unique, persistent numeric HUM LIVE User ID generated for every account.
- User ID is visible and searchable by its number; never substitute Firebase UID or an unassigned placeholder.
- If ID assignment is pending, show a clear pending state and a genuine retry action; report a useful failure if retry fails.
- Signup Country is displayed and remains non-editable.
- Do not display email on the public profile.
- Show accurate followers/following and approved profile statistics.
- Respect privacy/block settings and prevent unauthorized profile edits.

### Personal streaming dashboard and history
- “My Streaming Dashboard” is a personal statistics view for the signed-in user (sessions and total hours streamed); it is not a defect merely because it is inside the profile.
- Keep this personal view distinct from role-based agency/platform dashboards.
- Live History must retrieve authenticated completed sessions from the backend, with loading, genuine empty, retryable error, and pagination states.
- Never show another agency's or another user's private dashboard/history.

### Account and security
- Keep existing approved login UI/Google and Email sign-in flow unchanged.
- Preserve secure Log Out and Delete Account flows under Application Settings, including confirmation and the approved deletion grace/processing expectations.
- Role access must come from verified custom claims/server authorization, not editable profile fields.
- Public profile projection must be email-free and contain only approved public fields.

### Profile acceptance tests
- Every new/old account receives one unique persistent numeric User ID; repeated retry does not create duplicates.
- Numeric ID is visible, copyable/searchable, and cannot be edited.
- Name/Bio/photo edits persist to owner and public projection under secure rules.
- Signup country cannot be edited from profile.
- Email is absent from public profile.
- Live History shows real backend records or a true empty state.
- Personal streaming stats remain separate from role-based dashboard permissions.

## 3. Wallet

### Balances and transaction history
- Show server-authoritative coin balance, withdrawable earnings balance, and transaction history.
- Transaction rows include type, amount/coins, method, status/reference, and timestamp where available.
- Include loading, empty, error, and retry states.
- Client must never directly mint coins, change withdrawable balance, or mark a payment as successful.

### Recharge
- Conversion: **1 PKR = 5 coins**.
- Preset packages: Rs 100, 300, 500, 750, 1,000, 2,000, 5,000, and 10,000 (50,000 coins for Rs 10,000).
- Larger custom recharge amounts may be offered only within provider/server verified limits.
- Methods: JazzCash, Easypaisa, bank transfer/account, Google Play, Visa debit card, and credit card.
- Payment/payout details must not be pre-saved. Collect only the minimum details at transaction time through a secure provider flow.
- Backend creates a pending payment intent, verifies provider callback/webhook server-side, validates amount/currency/user/reference, and atomically credits coins once.
- Enforce idempotency and duplicate callback protection. Failed, cancelled, pending, or unverified payments must not credit coins.
- Do not claim a provider is connected until credentials, callback verification, sandbox/live tests, and reconciliation are complete.
- Current user-visible message “Secure recharge provider is not connected yet. No money was charged.” is an honest failure state until real integration is complete; selecting a method is not a completed purchase.

### Withdrawals
- Methods: JazzCash, Easypaisa, bank account/bank transfer.
- Ask for payout details at request time only; do not retain reusable payment credentials or expose them to other users.
- Validate minimum/maximum, available withdrawable balance, account ownership, and request status on the server.
- Create pending request; Super Owner review/approval; server-authorized settlement; audit trail for every state transition.
- No money is transferred merely by submitting a request. Show pending/approved/rejected/completed accurately.

### Revenue split and ledger
For eligible revenue, preserve the approved split exactly:
- Streamer: 50%
- Agency Owner: 10%
- Super Owner: 20%
- HUM LIVE Application Fund: 20%
Total: 100%.
- Apply only to eligible future transactions as configured; Super Owner changes affect future transactions only and must be audited.
- Use an immutable server-side ledger and atomic settlement; prevent double credit/debit and preserve transaction references.
- Enforce strict role/agency data isolation: Agency Owner sees only their own agency and assigned streamers; Super Owner sees platform scope; ordinary users see only their own wallet.

### Wallet acceptance tests
- Presets calculate exact coin values at 5 coins/PKR.
- All six approved recharge methods are represented; Google Play is recharge-only.
- Unconnected providers never charge or credit; UI explains this honestly.
- Valid verified payment credits exactly once; duplicate/invalid callback credits zero.
- Withdrawal request does not imply transfer; payout details are transient and private.
- Ledger split totals 100%, balances reconcile, and role isolation is tested.

## 4. Implementation order and release gates
1. Reconcile current Flutter screens/models/services/rules with this specification; identify existing reusable work before editing.
2. Fix Discover category/feed contract and remove directory-style content from Discover.
3. Complete Profile numeric User ID assignment/retry, public projection, and Live History.
4. Complete Wallet method coverage (including credit card), backend payment verification, idempotent ledger, and secure withdrawal workflow.
5. Update Firestore/Storage rules and indexes only alongside matching server/client schema.
6. Run formatter, static analysis, unit/widget tests, security/rules tests, and Android build.
7. Produce an APK only after checks pass; label any provider integration that remains unconfigured as not live.

## 5. Current baseline observations (repository snapshot reviewed)
- `lib/screens/explore_page.dart` currently has legacy All/Popular/HOT/Music/Gaming/Online categories and user-card/follow directory behavior. This conflicts with the approved three-category visual feed.
- `lib/screens/profile_page.dart` currently derives displayed User ID from Firebase UID in the reviewed section; this does not meet the numeric public User ID requirement. Existing profile edit code writes user/public profile documents and must be checked against deployed Firestore rules.
- `lib/screens/wallet_page.dart` has server balance API scaffolding and preset packages, but the recharge path explicitly reports that the secure provider is not connected. Its method list currently needs credit-card coverage; withdrawal submission currently writes a Firestore request directly and needs security/rules/server workflow review.
- These are baseline findings, not claims that a complete fix has been implemented.

## 6. Explicit non-goals
- Do not redesign the existing login screen.
- Do not add unapproved primary Discover tabs.
- Do not change the approved roles (Super Owner, Agency Owner, User).
- Do not expose email, private user data, or cross-agency records.
- Do not claim payment/live provider integrations are operational before verified end-to-end tests.
