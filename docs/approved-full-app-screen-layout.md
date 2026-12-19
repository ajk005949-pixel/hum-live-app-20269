# HUM LIVE — Approved Full App Screen Layout

Date: 19 December 2026
Status: User-approved layout direction; implementation and Android device verification pending.
Authority: Supplements the Complete Master Plan. It does not replace existing authentication, wallet, role, Firebase, Cloudflare, Premium, PK, or Multi Guest business/security rules.

## 1. Main navigation

Exactly five fixed bottom-navigation items, in this order:
1. Home
2. Discover
3. Go Live
4. Wallet
5. Profile

Chat/Messages remains available as a separate feature outside the five-item bottom navigation. Do not add a sixth bottom-navigation item for Messages.

## 2. Home

Vertical order:
1. HUM LIVE header.
2. One compact, single-line, horizontally scrollable category strip.
3. One combined search/filter field immediately below the category strip.
4. Host Live Room feed.
5. Fixed five-item bottom navigation.

Category strip exact order:
- HOT
- Popular
- Premium
- PK
- Multiple Guest
- Following

Following remains in the Home category strip and is revealed by horizontal finger scrolling. Do not move it to Discover. Categories use small, consistent text, equal visual weight, plain styling, and no decorative star/crown icons. Do not wrap the strip onto a second line.

Combined search/filter field:
- Left side: search icon and numeric app-generated User ID search input.
- Right side, inside the same field/container: country selector.
- Country selector opens a searchable worldwide list of country names and flags. Do not show telephone calling codes.
- Selecting a country filters the Home Live Rooms feed. All Countries clears the filter.
- User ID search finds profiles by the immutable numeric app-generated ID, not display name.

Host Live Room feed:
- Real Firestore live-room records only; no mock/decorative live tiles.
- Two-column card layout with actual room preview where available, LIVE status, host display name, and viewer count where available.
- Tapping a card opens that actual room.
- Show clean loading, empty, and error states.

## 3. Discover

Discover is for user-generated social content, not the Home live-room feed.
- Show photo posts and uploaded video posts in a visual feed/grid.
- Include All, Popular, HOT, Following, Music, Gaming, and Online discovery filters where supported by actual data.
- Support post owner/display name, photo/video playback or viewing, Like, Comment, and Share actions.
- Following filter shows content from accounts the current user follows.
- Do not place the Host Live Room feed or live-room cards here. Live streaming remains in Home and Go Live.

## 4. Go Live

Show a camera preview before the user starts a session, then let the host choose:
- Normal Live
- Premium
- Multiple Guest
- PK Battle

Provide live title, front/back camera, microphone controls, and applicable room/guest settings. Start Live begins the chosen flow. Preserve all approved Premium entry, minimum-session, early-end penalty/appeal, PK, and Multi Guest rules. Multi Guest capacity is exactly one host plus five guests.

## 5. Wallet

Keep separate Coins Balance and Earnings Balance. Include:
- Recharge packages and custom amount where supported.
- Approved payment methods: JazzCash, Easypaisa, bank transfer/account, Google Play, Visa debit card, and credit card.
- Withdraw request and transaction history.
- Gift sent/received, Premium earnings, and refunds history where available.
- No UI-only success: payment/recharge must be server/provider verified. Do not store payout details in advance; collect them at transaction time.
- Preserve the approved revenue split: Streamer 50%, Agency Owner 10%, Super Owner 20%, HUM LIVE Application Fund 20%, and 1 PKR = 5 coins.

## 6. Profile

Profile page contains:
- Profile photo, editable display name, immutable numeric User ID, signup country (fixed/non-editable), and editable Bio/About Me.
- Followers, Following, and Posts counts.
- My Photos & Videos, Liked Posts, My Gifts, and Live History where connected.
- A role-authorized Dashboard entry. Dashboard is not embedded as profile content and is not a separate bottom-navigation tab. A small Dashboard shortcut may appear in the Profile header; Settings must not appear as a top-corner icon.
- Dashboard access is role-scoped: User only sees own permitted data; Agency Owner only their agency and its streamers; Super Owner sees platform-wide authorized dashboards. Preserve trusted role claims and Firestore rules.
- Do not show email on public profile.

## 7. Settings

Settings is opened from a normal Settings row inside the Profile page. Do not place a Settings gear in the Profile top corner.
Organize settings into:
- Account information
- Password & security
- Privacy
- Notifications
- Language
- Appearance (Light/Dark)
- Live & camera settings
- Sound settings
- General/app settings
- Help & Support
- Terms & Conditions
- Privacy Policy
- About HUM LIVE

Log Out and Delete Account appear only once, at the bottom of Settings. Remove duplicate Log Out/Delete Account entries from Profile. Keep secure confirmation for both. Preserve the approved secure account-deletion request and 7-day deletion expectation; do not claim immediate deletion.

## 8. Preservation and acceptance

- Preserve the existing Google and Email login screen/layout and flows; do not redesign authentication.
- Preserve Firebase and Cloudflare integrations, existing security rules, role claims, dashboards, and live-room authorization.
- Preserve all approved Premium, PK Battle, Multi Guest, wallet, and payment rules.
- No fabricated live rooms, posts, viewers, payment success, or balances.
- Verify responsive Android layout, category horizontal scrolling, ID search, worldwide flag country filtering, Discover post actions, Go Live mode selection, five bottom-nav destinations, Profile/Settings, and role-scoped Dashboard.
- Run CI/build and relevant tests; physical Android device verification is required before calling the work complete.
