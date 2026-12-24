# CONNECT design system (one look for the whole app)

Every screen, from every account and batch, must use these. Do not invent new colours, card styles or buttons.

## Tokens (lib/core/theme/app_colors.dart)
- Brand: primary #008751, primaryDark #00623B, primaryLight #14A468, accent (gold) #FFC83D
- Surfaces: background #F5F8F6, white cards, surfaceGreen #E8F5EE, surfaceAlt #F0F4F2
- Text: textPrimary #101828, textSecondary #667085, textTertiary #98A2B3; border #E4E7EC
- Status: success, warning, info, error
- Radius: AppRadius.card 20, field 16, button 16, sheet 28, pill 100
- Depth: AppShadows.soft (cards), AppShadows.lifted (floating / hero cards)
- Gradients: AppColors.heroGradient, AppColors.buttonGradient

## Colour families (lib/core/widgets/design_kit.dart, class Accent)
green, blue, purple, orange, pink, teal, amber, red, indigo. Each has start, end, soft and a gradient.
Give each feature its own family and keep it consistent everywhere it appears
(example: Events = pink, Clubs = purple, Marketplace = green, Businesses = amber, Campus Star = indigo).

## Components (use these, do not rebuild them)
- ScreenHero: the campus-photo wave header used by every top-level and list screen. Optional leading, actions, bottom, titleSize.
- HeroAction: round translucent icon button for the hero (back, search, settings, with optional badge).
- GlassCard: frosted panel that sits on the hero.
- FeatureTile + TileGrid: colourful 2-column tiles. FeatureBanner: big call-to-action.
- StatBlock: small number card. SectionHeader: title with a tinted icon and optional action.
- AppCard, NavTile (optional accent), PrimaryButton, SecondaryButton (optional icon, colour).
- EmptyState, ErrorState, Skeleton and ListSkeleton (use skeletons instead of spinners for lists).
- UserAvatar (gradient initial fallback), PickTile, PickerField, AppTextField.

## Rules
1. Top of every screen: ScreenHero (compact for sub-screens). No plain white AppBar screens unless it is a form.
2. Lists and grids sit on the F5F8F6 background in white cards with AppShadows.soft.
3. One primary button per screen (PrimaryButton). Secondary actions use SecondaryButton.
4. Loading = ListSkeleton. Empty = EmptyState with a real action. Errors = ErrorState with Retry.
5. Touch targets at least 44 px, text at least 12 px, support large font sizes (no fixed-height text boxes).
6. Keep animations light for low-end phones: no looping animations except Skeleton.
7. Never hard-code a colour value in a screen. Add it to the tokens first.
8. Money is shown with formatNaira, dates with formatDate / formatDateTime / timeAgo (lib/core/utils/format.dart).
