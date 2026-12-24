# Batch 8 UI design notes (Zetra · CONNECT)

Aim: a calm, trustworthy marketplace feel that is clearly part of CONNECT. Not compiled or screenshot-tested yet.
Verify every item under "Eyeball on a device" on a real low-end Android phone.

## Tokens (all in `BizTheme`, `businesses_core.dart`)

| Token | Value | Use |
|---|---|---|
| `primary` / `primaryDark` | `#008751` / `#00623B` | actions, gradients, selected states |
| `background` / `surface` | `#F7F9F8` / `#E8F5EE` | screens / soft tints |
| `hero` | primaryDark to primary gradient | directory header, admin hub header, ad placeholder, entry icons |
| `shadow` | 16 px blur, 6 px down, 7% black | cards, tiles (the only elevation used) |
| `gold` | `#B8860B` | Featured only. Never used for Verified |
| Radius | 16 (panels), 20 (cards), 28 (hero sheets) | |

Brand mark: the small-caps line `ZETRA · CONNECT` appears on the directory hero and the admin hub header.

## Patterns

* **Skeleton loading** (`BizShimmer`, `BizBone`, `BizListSkeleton`) replaces spinners on list screens. One animation controller, no packages.
* **Trust signals** are consistent everywhere: green shield-check = Verified (earned by review), gold star = Featured (paid). They are separate on purpose.
* **Business card**: 16:10 cover with a soft bottom gradient, category chip (icon per category) on the image, Verified pill bottom-right, Featured badge top-left.
* **Profile**: full-bleed gallery with photo counter, rounded sheet pulled over it, one-tap quick actions (Call, WhatsApp, Directions, Email), product grid with a detail sheet, sticky bottom contact bar.
* **Owner dashboard**: profile-strength ring with a tappable checklist; status panel; live ad preview while writing a campaign (the preview is the same `AdBannerCard` students see).
* **Admin hub**: gradient header with "N items need attention" and per-queue count badges (hidden if the role cannot read a queue).
* **Ads**: one component, `AdBannerCard`, for Home, launch screen and preview. Always labelled "Sponsored". A branded gradient is used when no image is uploaded.
* **Motion**: only the skeleton shimmer, page dots and a 160 ms dot width change. No heavy animation.

## Eyeball on a device

- [ ] Directory hero looks right under the status bar (light status icons) and the search field is easy to tap
- [ ] Category chips scroll smoothly; the selected chip is clearly different
- [ ] Cards: text never overlaps the image chips; long names and categories truncate cleanly
- [ ] Profile: the rounded sheet overlaps the gallery by about 26 px with no gap; back button is visible on bright photos
- [ ] Quick actions row looks balanced with 1, 2, 3 and 4 buttons
- [ ] Product grid cards do not overflow with large system font sizes (Settings > Display > Font size: largest)
- [ ] Sticky bottom bar does not hide the last content (scroll to the bottom) and respects the gesture bar
- [ ] Skeletons look calm, not flickery, on a slow phone
- [ ] Campaign preview updates as you type and with a long title
- [ ] Admin hub badges show correct counts for an admin and are hidden for a moderator
- [ ] Dark mode: not supported in this batch (CONNECT screens use the light palette)
