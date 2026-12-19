# HUM LIVE — Approved Home Page Layout Addendum

Date: 19 December 2026  
Status: User-approved layout direction; implementation and device verification pending.  
Authority: This addendum records the user's latest home-screen decisions and supplements the existing HUM LIVE Complete Master Plan. It does not replace other approved product, security, wallet, live-streaming, role, or authentication requirements.

## 1. Home screen structure

The Home tab uses this vertical order:

1. HUM LIVE app header with notification action.
2. One compact, horizontally arranged category strip.
3. One combined search/filter bar.
4. Live Rooms feed.
5. Fixed bottom navigation.

## 2. Category strip

Show all five categories on one compact horizontal line, reducing spacing/font size as needed and allowing horizontal scrolling on narrow devices. Do not wrap categories onto a second row.

Exact order and labels:
- Popular
- HOT
- Premium
- Multiple Guest
- PK

Do not show For You. Use the short label PK (not PK Battle) in this strip. Multiple Guest and PK must remain on the same row as the other categories.

## 3. Combined search and country control

Place the search bar immediately below the category strip. It is one single field/container:
- Left side: search icon and input placeholder “Search User ID”; users can search by the app-generated numeric User ID.
- Right side, inside the same search bar: country/globe control.
- Tapping the country control opens a searchable worldwide country list with country flags. The user selects one country to filter the Live Rooms feed.
- Do not show phone calling codes in this country picker.

## 4. Live Rooms feed

Place the Live Rooms heading below the combined search bar. Render actual live rooms, not decorative placeholder tiles:
- Two-column card grid.
- Each card shows the live host's actual video/room preview where available, LIVE status, host display name, and viewer count when available.
- The feed scrolls vertically and loads live rooms from the existing live-room data source.
- Tapping a card opens that host's actual Live Room.
- Apply the selected country filter to the room feed.
- Empty/loading/error states must be handled cleanly; never fabricate viewers or live rooms.

## 5. Fixed bottom navigation

Exactly five items, in this order:
1. Home
2. Discover
3. Live
4. Wallet
5. Profile

The Message/Chat feature remains part of the product and must not be deleted; it is simply not one of these five bottom-navigation items. Keep existing settings access and role-specific dashboards available without changing their security rules.

## 6. Preservation and implementation constraints

- Preserve the existing Google and Email login screens/flows; do not redesign authentication.
- Preserve Firebase and Cloudflare integrations, current security rules, role claims, dashboards, and live-room authorization.
- Do not replace real live streams with mock/demo content.
- Do not change approved business rules for Premium, PK, Multi Guest capacity (one host plus five guests), wallet splits, or payment methods.
- Keep the overall HUM LIVE approved brand direction and responsive Android layout.
- Build and test before treating the implementation as complete. Physical-device checks are required for country filtering, User ID search, live-room card navigation, and all five bottom-navigation destinations.

## 7. Acceptance checklist

- [ ] Categories appear on one row in the exact order above.
- [ ] For You is absent.
- [ ] Search User ID and country selector are inside one shared bar.
- [ ] Country selector lists worldwide flags and no phone codes.
- [ ] Live Rooms use a two-column real-data feed with usable preview, LIVE status, host name, and available viewer count.
- [ ] Selecting a room opens the actual room.
- [ ] Bottom navigation is exactly Home, Discover, Live, Wallet, Profile.
- [ ] Chat remains accessible elsewhere in the app.
- [ ] Existing auth, Firebase/Cloudflare integrations, roles, dashboards, and security remain intact.
- [ ] CI build and relevant tests pass; Android device verification is completed.
