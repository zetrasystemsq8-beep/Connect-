# Polish pack (Secret Matching + Batch 8)

Never compiled or seen on a device. Everything plays once (no looping), uses no packages, uses only CONNECT design-kit
colours and widgets, and is skipped when the phone has "remove animations" turned on.

## Pack A: Secret Matching (replaces lib/features/secret_matching/matching_screens.dart)

1. Live preview in Join and Settings: "How others see you" updates while you type your name, line and interests.
2. Profile preview: gradient cover with the photo overlapping it, photo pops in once, and the action button sits in a sticky bottom bar.
3. Match celebration: soft glow around both photos, "You both like ..." shared-interest chips, a fuller burst (circles, bars, diamonds, staggered).
4. Spark sent: a one-shot sparkle badge and stars over the card, medium haptic, then the card slides away.
5. Sparks-left ring that fills once, with the number in the centre.
6. Received count counts up once.
7. Tabs fade and slide in once when you switch.
8. Discover loading skeleton shaped like a real card.

## Pack B: Batch 8 (new file + three small anchored edits)

New: lib/features/businesses/businesses_polish.dart. The script docs/polish/apply_pack_b.sh then edits existing files in place
(it never overwrites a file, and can be run twice):

1. Business pages open with a soft fade and small rise (bizPush uses bizFadeRoute).
2. Tap any photo on a business profile to open a full-screen viewer: swipe, pinch to zoom, double-tap to zoom in and out.
3. The Verified badge on a profile pops in once.

If the script prints SKIPPED for a step, that part of the file looks different from what it expects. Nothing is changed for that step.

## Eyeball on a device

- [ ] Join and Settings: the preview card updates as you type and matches how Discover shows you
- [ ] Profile preview: avatar overlaps the cover with no clipping; sticky button does not hide content when you scroll
- [ ] Spark a person: sparkle plays, then the card collapses smoothly
- [ ] Celebration with shared interests shows the chips; without shared interests it looks right with no empty gap
- [ ] Turn on "Remove animations" (Android accessibility): celebration and sparkles show their end state instantly
- [ ] Business profile: tap photo, pinch, double-tap, swipe between photos, close
- [ ] Verified business: the badge pops once; directory cards do not animate
