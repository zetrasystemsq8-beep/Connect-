# Batch 8 test checklist

Nothing in this batch has been compiled or run on a device by me. Tick these off on a real phone, with at least three
accounts: an **owner/student**, a **second student**, and two **admins** (one Super Admin).

## A. First build

- [ ] `flutter pub get` and `flutter analyze` show no errors in `lib/features/businesses` and `lib/features/advertising`
- [ ] App builds (GitHub Actions / local) and opens
- [ ] Explore shows "CONNECT Businesses"; Admin shows "Businesses & Ads"

## B. Owner (account 1)

- [ ] Register business: required-field errors show; save creates a draft
- [ ] After the first save, add 1 to 5 photos; the 6th is refused; photos are compressed (small upload, fast)
- [ ] Remove a photo
- [ ] Submit for approval: needs category, 20+ char description, location, valid phone
- [ ] Pending business is NOT visible in the directory for account 2
- [ ] Rejected business shows the admin's reason and can be edited and resubmitted
- [ ] Approved business: name, owner and category become read-only; other fields still editable
- [ ] Add a product with price, a service without price (shows "Ask for price"), set one "Out of stock"
- [ ] Archive an item; the 51st active item is refused
- [ ] 6th business registration is refused

## C. Student directory (account 2)

- [ ] Approved business appears; search by name works; category filter works; pull to refresh works
- [ ] Profile shows gallery, badges, items, contact buttons (WhatsApp, Call, Email, Map, social links)
- [ ] "Enquire" opens WhatsApp with the product name filled in
- [ ] Report a business and a listing; reporting the same thing twice while open is refused; own business cannot be reported
- [ ] Slow/low-end phone: scrolling is smooth, images load progressively, no crashes offline (error + retry shown)

## D. Verification (owner + admin)

- [ ] Verified tab explains the process; with a verification fee configured, submit is blocked until a payment is confirmed
- [ ] Upload identity + proof (photo and PDF); submitted state appears
- [ ] Admin opens each document via the secure link; the link stops working after about 2 minutes
- [ ] A student or other owner cannot open the private path directly (check in a browser: access denied)
- [ ] Approve: badge appears on cards and profile. Reject: reason visible to owner
- [ ] Revoke removes the badge
- [ ] After the Edge Function cleanup runs for a decision older than 30 days, the files disappear from storage (test by temporarily editing `evidence_delete_after` on a test row)
- [ ] Verified and Featured are independent: featuring a business never verifies it

## E. Payments and featured (admins)

- [ ] Record a payment; duplicate reference is refused; future date is refused
- [ ] Same admin cannot confirm; a second admin can
- [ ] Super Admin "Confirm (waiver)" needs a 20+ character reason; payment shows a Waiver badge
- [ ] Confirmed payment cannot be edited; Super Admin can void it (featured/campaign ends)
- [ ] Featured: blocked until the featured price + duration are set and active; works with a confirmed Featured payment; one payment cannot be reused
- [ ] Featured business appears first and in the Featured strip; after the end date it drops out automatically

## F. Advertising

- [ ] Owner requests a campaign (draft, then submit); invalid link (http://) is refused; limits validated
- [ ] Admin approves with a confirmed campaign payment, or Super Admin approves with a logged waiver
- [ ] Home banner appears for a student; closing it hides it for that session
- [ ] Impression counted once; tapping counts one click; repeated opens do not inflate numbers beyond the daily/lifetime limits
- [ ] Per-student daily limit resets at Lagos midnight (check around 00:00 Africa/Lagos)
- [ ] Total impression limit ends the campaign automatically; end date does too
- [ ] Admin pause / resume / end work immediately; a suspended business's ads stop
- [ ] Owner sees analytics only for their own campaigns, aggregates only (no student identities anywhere)
- [ ] Launch screen: works after Batch 7 is wired (see INTEGRATION_BATCH8.md section 6)

## G. Moderation

- [ ] Open report queue shows business, listing and advert reports with the target name and status
- [ ] Dismiss works; hide listing, pause/end advert, suspend business (admin only) work and then close the report
- [ ] A moderator who is not an admin cannot suspend a business (clear error)
- [ ] Existing reports for posts, comments, materials, listings and users still work as before

## H. Security spot checks (SQL editor, as an authenticated non-admin test user)

- [ ] `select * from connect_payments;` fails (no direct table access)
- [ ] Calling `connect_pay_record` as a non-admin fails
- [ ] An owner cannot read another owner's campaign analytics
