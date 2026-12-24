import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// A colour family. Every feature gets its own so screens feel alive, not uniform.
class Accent {
  const Accent(this.start, this.end, this.soft);

  final Color start;
  final Color end;
  final Color soft;

  LinearGradient get gradient =>
      LinearGradient(colors: [start, end], begin: Alignment.topLeft, end: Alignment.bottomRight);

  static const green = Accent(Color(0xFF14A468), Color(0xFF00623B), Color(0xFFE6F5EC));
  static const blue = Accent(Color(0xFF4C8DF6), Color(0xFF1D4ED8), Color(0xFFEAF2FF));
  static const purple = Accent(Color(0xFF9B73F8), Color(0xFF6D28D9), Color(0xFFF1EBFF));
  static const orange = Accent(Color(0xFFFF9A4D), Color(0xFFEA580C), Color(0xFFFFF0E3));
  static const pink = Accent(Color(0xFFF77FB7), Color(0xFFDB2777), Color(0xFFFDEBF4));
  static const teal = Accent(Color(0xFF2FD3BC), Color(0xFF0F766E), Color(0xFFE3F8F5));
  static const amber = Accent(Color(0xFFFFC53D), Color(0xFFD97706), Color(0xFFFFF5D6));
  static const red = Accent(Color(0xFFFF7A7A), Color(0xFFD92D20), Color(0xFFFEECEA));
  static const indigo = Accent(Color(0xFF8C93FA), Color(0xFF4338CA), Color(0xFFEDEEFF));
}

/// Same wave-cut header language as Home: campus photo, deep green wash, rounded bottom.
class ScreenHero extends StatelessWidget {
  const ScreenHero({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.leading,
    this.compact = false,
    this.titleSize = 28,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? bottom;
  final Widget? leading;
  final bool compact;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(children: [
        Positioned.fill(
          child: ClipPath(
            clipper: _WaveClipper(),
            child: Stack(fit: StackFit.expand, children: [
              Image.asset('assets/images/campus.jpg',
                  fit: BoxFit.cover, cacheWidth: 900, errorBuilder: (_, __, ___) => const SizedBox()),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xF2004D2E), Color(0xE000623B), Color(0xD1008751)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            ]),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + (compact ? 10 : 16), 20, (bottom != null ? 40 : 34)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.1)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(subtitle!,
                          style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 14, height: 1.3)),
                    ),
                ]),
              ),
              ...actions,
            ]),
            if (bottom != null) ...[const SizedBox(height: 16), bottom!],
          ]),
        ),
      ]),
    );
  }
}

class _WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    return Path()
      ..lineTo(0, s.height - 26)
      ..quadraticBezierTo(s.width / 2, s.height + 6, s.width, s.height - 26)
      ..lineTo(s.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Round translucent button for hero action icons.
class HeroAction extends StatelessWidget {
  const HeroAction({super.key, required this.icon, required this.onTap, this.badge = 0, this.tooltip});

  final IconData icon;
  final VoidCallback onTap;
  final int badge;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Tooltip(
        message: tooltip ?? '',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0x29FFFFFF),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x33FFFFFF)),
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            if (badge > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primaryDark, width: 1.5),
                  ),
                  child: Text(badge > 99 ? '99+' : '$badge',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Frosted panel that sits on the hero.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: const Color(0x2EFFFFFF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x3DFFFFFF)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A colourful feature card: gradient icon badge, soft corner glow, arrow.
class FeatureTile extends StatelessWidget {
  const FeatureTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Accent accent;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: const Color(0x99E4E7EC)),
        boxShadow: AppShadows.soft,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            splashColor: accent.end.withOpacity(0.08),
            highlightColor: accent.end.withOpacity(0.04),
            child: Stack(children: [
              Positioned(
                right: -26,
                top: -26,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(color: accent.soft, shape: BoxShape.circle),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(15),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: accent.gradient,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [BoxShadow(color: accent.end.withOpacity(0.28), blurRadius: 12, offset: const Offset(0, 6))],
                      ),
                      child: Icon(icon, color: Colors.white, size: 24),
                    ),
                    const Spacer(),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: accent.end, borderRadius: BorderRadius.circular(20)),
                        child: Text(badge!,
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ),
                  ]),
                  const Spacer(),
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                  const SizedBox(height: 3),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.3, color: AppColors.textSecondary, height: 1.3)),
                    ),
                    Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(color: accent.soft, shape: BoxShape.circle),
                      child: Icon(Icons.arrow_forward_rounded, size: 15, color: accent.end),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Two-column grid of fixed-height tiles that never overflow.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.height = 158});

  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) {
    return GridView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: height,
      ),
      children: children,
    );
  }
}

/// Large gradient call-to-action banner.
class FeatureBanner extends StatelessWidget {
  const FeatureBanner({
    super.key,
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;
  final Accent accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    return Container(
      decoration: BoxDecoration(
        gradient: accent.gradient,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: accent.end.withOpacity(0.32), blurRadius: 22, offset: const Offset(0, 12))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Stack(children: [
            Positioned(
              right: -30,
              bottom: -36,
              child: Icon(icon, size: 150, color: const Color(0x1FFFFFFF)),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(eyebrow.toUpperCase(),
                        style: const TextStyle(
                            color: Color(0xFFFFE08A), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                    const SizedBox(height: 4),
                    Text(title,
                        style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.15)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13.5, height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small stat block: big number over a caption, tinted by an accent.
class StatBlock extends StatelessWidget {
  const StatBlock({super.key, required this.value, required this.label, required this.icon, required this.accent});

  final String value;
  final String label;
  final IconData icon;
  final Accent accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x99E4E7EC)),
        boxShadow: AppShadows.soft,
      ),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: accent.soft, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: accent.end),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.1)),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ]),
        ),
      ]),
    );
  }
}
