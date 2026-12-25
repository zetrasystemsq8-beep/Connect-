import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/error_state.dart';
import '../data/creator_repository.dart';

// ============================================================ colour tokens
Color white(double o) => Color.fromRGBO(255, 255, 255, o);
Color tint(Color c, double o) => c.withAlpha((o * 255).round());

class CP {
  static const gold = Color(0xFFF2B33D);
  static const goldSoft = Color(0xFFFFF5DC);
  static const blue = Color(0xFF2F6FED);
  static const blueSoft = Color(0xFFE8F0FE);
  static const violet = Color(0xFF7B5CE0);
  static const violetSoft = Color(0xFFEFEAFD);
  static const rose = Color(0xFFE5484D);
  static const roseSoft = Color(0xFFFDECEC);
  static const amber = Color(0xFFE07B12);
  static const amberSoft = Color(0xFFFFEFD9);
  static const slate = Color(0xFF64748B);
  static const slateSoft = Color(0xFFEEF1F5);
  static const ink = Color(0xFF10261B);
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.primaryDark, AppColors.primary],
  );
  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF8A5A00), Color(0xFFE2A21B)],
  );
  static const nightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B1F16), Color(0xFF1C4A33)],
  );
}

// ================================================================== helpers
Map<String, dynamic> asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> asList(dynamic v) =>
    v is List ? v.map((e) => asMap(e)).toList() : <Map<String, dynamic>>[];
num numOf(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
String str(dynamic v, [String d = '']) => v == null ? d : v.toString();
String kobo(dynamic v) => formatNaira(numOf(v));

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  try {
    return DateTime.parse(v.toString()).toLocal();
  } catch (_) {
    return null;
  }
}

String fmtDate(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';
}

String fmtMonth(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${_months[d.month - 1]} ${d.year}';
}

String fmtShortMonth(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '';
  return _months[d.month - 1].substring(0, 3);
}

String fmtDateTime(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${fmtDate(d)}, $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// "3d 4h left", "5h left", "Overdue by 2d"
String timeLeft(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '';
  final diff = d.difference(DateTime.now());
  final abs = diff.abs();
  final text = abs.inDays >= 1
      ? '${abs.inDays}d ${abs.inHours % 24}h'
      : abs.inHours >= 1
          ? '${abs.inHours}h ${abs.inMinutes % 60}m'
          : '${abs.inMinutes}m';
  return diff.isNegative ? 'Overdue by $text' : '$text left';
}

bool isOverdue(dynamic v) {
  final d = parseDate(v);
  return d != null && d.isBefore(DateTime.now());
}

DateTime firstOfMonth(DateTime d) => DateTime(d.year, d.month, 1);
DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n, 1);

String titleCase(String s) {
  final t = s.replaceAll('_', ' ').trim();
  if (t.isEmpty) return t;
  return t[0].toUpperCase() + t.substring(1);
}

// ============================================================= status styles
class StatusStyle {
  const StatusStyle(this.label, this.fg, this.bg, this.icon);
  final String label;
  final Color fg;
  final Color bg;
  final IconData icon;
}

const Map<String, StatusStyle> _styles = {
  'draft': StatusStyle('Draft', CP.slate, CP.slateSoft, Icons.edit_note_rounded),
  'submitted': StatusStyle('Submitted', CP.blue, CP.blueSoft, Icons.send_rounded),
  'under_review': StatusStyle('Under review', CP.violet, CP.violetSoft, Icons.manage_search_rounded),
  'revision_requested': StatusStyle('Revision requested', CP.amber, CP.amberSoft, Icons.published_with_changes_rounded),
  'resubmitted': StatusStyle('Resubmitted', CP.blue, CP.blueSoft, Icons.replay_rounded),
  'approved': StatusStyle('Approved', AppColors.primary, AppColors.surfaceGreen, Icons.check_circle_rounded),
  'rejected': StatusStyle('Rejected', CP.rose, CP.roseSoft, Icons.cancel_rounded),
  'published': StatusStyle('Published', AppColors.primaryDark, AppColors.surfaceGreen, Icons.public_rounded),
  'archived': StatusStyle('Archived', CP.slate, CP.slateSoft, Icons.inventory_2_rounded),
  'cancelled': StatusStyle('Cancelled', CP.slate, CP.slateSoft, Icons.block_rounded),
  'active': StatusStyle('Active', AppColors.primary, AppColors.surfaceGreen, Icons.bolt_rounded),
  'suspended': StatusStyle('Suspended', CP.amber, CP.amberSoft, Icons.pause_circle_rounded),
  'expired': StatusStyle('Expired', CP.slate, CP.slateSoft, Icons.hourglass_bottom_rounded),
  'terminated': StatusStyle('Terminated', CP.rose, CP.roseSoft, Icons.do_not_disturb_on_rounded),
  'offered': StatusStyle('Offer pending', Color(0xFF9A6A00), CP.goldSoft, Icons.local_offer_rounded),
  'completed': StatusStyle('Completed', CP.slate, CP.slateSoft, Icons.verified_rounded),
  'superseded': StatusStyle('Replaced', CP.slate, CP.slateSoft, Icons.swap_horiz_rounded),
  'withdrawn': StatusStyle('Withdrawn', CP.slate, CP.slateSoft, Icons.undo_rounded),
  'invited': StatusStyle('Invited', CP.blue, CP.blueSoft, Icons.mail_rounded),
  'applied': StatusStyle('Applied', CP.blue, CP.blueSoft, Icons.how_to_reg_rounded),
  'calculated': StatusStyle('Calculated', CP.blue, CP.blueSoft, Icons.calculate_rounded),
  'closed': StatusStyle('Closed', CP.slate, CP.slateSoft, Icons.lock_rounded),
  'open': StatusStyle('Open', AppColors.primary, AppColors.surfaceGreen, Icons.lock_open_rounded),
  'recorded': StatusStyle('Awaiting confirmation', CP.amber, CP.amberSoft, Icons.pending_rounded),
  'confirmed': StatusStyle('Paid', AppColors.primary, AppColors.surfaceGreen, Icons.paid_rounded),
  'voided': StatusStyle('Voided', CP.slate, CP.slateSoft, Icons.block_rounded),
  'proposed': StatusStyle('Proposed', CP.violet, CP.violetSoft, Icons.lightbulb_rounded),
  'funded': StatusStyle('Funded', Color(0xFF9A6A00), CP.goldSoft, Icons.savings_rounded),
  'excellent': StatusStyle('Excellent', AppColors.primaryDark, AppColors.surfaceGreen, Icons.workspace_premium_rounded),
  'good': StatusStyle('Good', CP.blue, CP.blueSoft, Icons.thumb_up_rounded),
  'needs_improvement': StatusStyle('Needs improvement', CP.amber, CP.amberSoft, Icons.trending_up_rounded),
  'review_required': StatusStyle('Review required', CP.rose, CP.roseSoft, Icons.flag_rounded),
};

StatusStyle statusStyle(String? s) =>
    _styles[s] ?? StatusStyle(titleCase(s ?? 'unknown'), CP.slate, CP.slateSoft, Icons.circle_outlined);

IconData categoryIcon(String? c) {
  switch (c) {
    case 'graphic':
      return Icons.palette_rounded;
    case 'infographic':
      return Icons.insights_rounded;
    default:
      return Icons.auto_stories_rounded;
  }
}

Color categoryColor(String? c) {
  switch (c) {
    case 'graphic':
      return CP.violet;
    case 'infographic':
      return CP.blue;
    default:
      return AppColors.primary;
  }
}

String categoryLabel(String? c) {
  switch (c) {
    case 'graphic':
      return 'Graphic design';
    case 'infographic':
      return 'Infographic';
    default:
      return 'Written content';
  }
}

// ================================================================= animation
class FadeSlide extends StatelessWidget {
  const FadeSlide({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;

  @override
  Widget build(BuildContext context) {
    final total = 450 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}

class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.builder});
  final double value;
  final Widget Function(double v) builder;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => builder(v),
    );
  }
}

// ==================================================================== layout
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.gradient,
    this.border = true,
    this.margin = EdgeInsets.zero,
  });
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final bool border;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: gradient == null ? (color ?? Colors.white) : null,
            gradient: gradient,
            borderRadius: BorderRadius.circular(20),
            border: border && gradient == null ? Border.all(color: AppColors.border) : null,
            boxShadow: const [BoxShadow(color: Color(0x0F0F2A1E), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class GradientHero extends StatelessWidget {
  const GradientHero({
    super.key,
    required this.child,
    this.gradient = CP.heroGradient,
    this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 22),
  });
  final Widget child;
  final Gradient gradient;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        decoration: BoxDecoration(gradient: gradient),
        child: Stack(children: [
          Positioned(right: -46, top: -46, child: _Orb(size: 170, opacity: 0.09)),
          Positioned(left: -34, bottom: -58, child: _Orb(size: 140, opacity: 0.07)),
          Positioned(right: 60, bottom: -30, child: _Orb(size: 70, opacity: 0.06)),
          Padding(padding: padding, child: child),
        ]),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.opacity});
  final double size;
  final double opacity;
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: white(opacity)));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(4, 22, 4, 10)});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(
          child: Text(title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(action!,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
          ),
      ]),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppColors.primary,
    this.soft = AppColors.surfaceGreen,
    this.onTap,
    this.caption,
  });
  final IconData icon;
  final String label;
  final String value;
  final String? caption;
  final Color color;
  final Color soft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(height: 12),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(caption!, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.dense = false, this.label});
  final String? status;
  final bool dense;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = statusStyle(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(s.icon, size: dense ? 12 : 14, color: s.fg),
        const SizedBox(width: 4),
        Text(label ?? s.label,
            style: TextStyle(fontSize: dense ? 10.5 : 11.5, fontWeight: FontWeight.w800, color: s.fg)),
      ]),
    );
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.icon, required this.text, this.color = CP.slate, this.soft = CP.slateSoft});
  final IconData icon;
  final String text;
  final Color color;
  final Color soft;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.bold = false});
  final String label;
  final String value;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 4, child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))),
          Expanded(
            flex: 6,
            child: Text(value,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.textPrimary)),
          ),
        ]),
      );
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.size = 44});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: CP.heroGradient),
      child: Text(initials,
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
    );
  }
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({super.key, required this.icon, required this.title, required this.message, this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(color: AppColors.surfaceGreen, shape: BoxShape.circle),
            child: Icon(icon, size: 38, color: AppColors.primary),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.textSecondary)),
          if (action != null) Padding(padding: const EdgeInsets.only(top: 18), child: action),
        ]),
      );
}

// ============================================================ loading / error
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 12});
  final double height;
  final double? width;
  final double radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1.6 + 3.2 * t, 0),
              end: Alignment(-0.6 + 3.2 * t, 0),
              colors: const [Color(0xFFE6ECE6), Color(0xFFF5F8F5), Color(0xFFE6ECE6)],
            ),
          ),
        );
      },
    );
  }
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 4, this.hero = true});
  final int count;
  final bool hero;
  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (hero) const Skeleton(height: 150, radius: 28),
        if (hero) const SizedBox(height: 16),
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                Skeleton(height: 16, width: 180),
                SizedBox(height: 10),
                Skeleton(height: 12),
                SizedBox(height: 6),
                Skeleton(height: 12, width: 120),
              ]),
            ),
          ),
      ],
    );
  }
}

class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.builder, this.onRetry, this.skeleton});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final Widget? skeleton;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => skeleton ?? const SkeletonList(),
      error: (e, _) => ListView(children: [
        SizedBox(
          height: 420,
          child: ErrorState(message: creatorErrorMessage(e), onRetry: onRetry ?? () {}),
        ),
      ]),
      data: builder,
    );
  }
}

// ==================================================================== charts
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.value,
    this.max = 100,
    this.size = 120,
    this.stroke = 12,
    this.color = AppColors.primary,
    this.track = const Color(0xFFE3ECE5),
    this.center,
  });
  final double value;
  final double max;
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final target = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      builder: (context, p, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RingPainter(p, stroke, color, track), child: Center(child: center)),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.stroke, this.color, this.track);
  final double progress;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.stroke != stroke;
}

class BarChartView extends StatelessWidget {
  const BarChartView({
    super.key,
    required this.values,
    required this.labels,
    this.color = AppColors.primary,
    this.height = 140,
    this.highlightLast = true,
    this.valueLabel,
  });
  final List<double> values;
  final List<String> labels;
  final Color color;
  final double height;
  final bool highlightLast;
  final String Function(double v)? valueLabel;

  @override
  Widget build(BuildContext context) {
    final mx = values.fold<double>(0, math.max);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, p, _) => Column(children: [
        SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (valueLabel != null && values[i] > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(valueLabel!(values[i]),
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                      ),
                    Container(
                      height: 6 + (height - 34) * (mx <= 0 ? 0 : values[i] / mx) * p,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            (highlightLast && i == values.length - 1) ? color : tint(color, 0.55),
                            (highlightLast && i == values.length - 1) ? tint(color, 0.75) : tint(color, 0.3),
                          ],
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          for (final l in labels)
            Expanded(
              child: Text(l,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ),
        ]),
      ]),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.color = AppColors.primary, this.height = 8, this.track});
  final double value;
  final Color color;
  final double height;
  final Color? track;
  @override
  Widget build(BuildContext context) {
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0).toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: v),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, p, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: p,
          minHeight: height,
          backgroundColor: track ?? const Color(0xFFE3ECE5),
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ),
    );
  }
}

// ==================================================================== inputs
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.tonal = false,
    this.danger = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool tonal;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final Color bg = danger ? CP.rose : (tonal ? AppColors.surfaceGreen : AppColors.primary);
    final Color fg = tonal ? AppColors.primaryDark : Colors.white;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      child: loading
          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
          : Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 8)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ]),
    );
  }
}

class CField extends StatelessWidget {
  const CField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.maxLines = 1,
    this.minLines,
    this.keyboard,
    this.maxLength,
    this.onChanged,
    this.prefix,
    this.enabled = true,
  });
  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboard;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final String? prefix;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        minLines: minLines,
        keyboardType: keyboard,
        maxLength: maxLength,
        onChanged: onChanged,
        enabled: enabled,
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, prefixText: prefix),
      ),
    );
  }
}

class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.options, required this.selected, required this.onSelected});
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final e in options.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(e.value),
                selected: selected == e.key,
                onSelected: (_) => onSelected(e.key),
                showCheckmark: false,
                selectedColor: AppColors.primary,
                backgroundColor: Colors.white,
                side: BorderSide(color: selected == e.key ? AppColors.primary : AppColors.border),
                labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: selected == e.key ? Colors.white : AppColors.textPrimary),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
            ),
        ],
      ),
    );
  }
}

// ================================================================== feedback
void toast(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    backgroundColor: error ? CP.rose : null,
    content: Row(children: [
      Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(message)),
    ]),
  ));
}

/// Runs a backend action, shows a friendly message, returns true on success.
Future<bool> runAction(BuildContext context, Future<dynamic> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) toast(context, success);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, creatorErrorMessage(e), error: true);
    return false;
  }
}

Future<String?> showReasonSheet(
  BuildContext context, {
  required String title,
  String? message,
  String hint = 'Write a reason',
  String confirmLabel = 'Confirm',
  int minLength = 5,
  bool danger = false,
  bool allowEmpty = false,
}) {
  final ctrl = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final ok = allowEmpty || ctrl.text.trim().length >= minLength;
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(message, style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
            ),
          const SizedBox(height: 14),
          TextField(
            controller: ctrl,
            minLines: 2,
            maxLines: 5,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: hint),
          ),
          const SizedBox(height: 14),
          BigButton(
            label: confirmLabel,
            danger: danger,
            onPressed: ok ? () => Navigator.pop(ctx, ctrl.text.trim()) : null,
          ),
        ]),
      );
    }),
  );
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirmLabel = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Text(message, style: const TextStyle(height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: danger ? CP.rose : AppColors.primary),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r == true;
}

/// Opens a full-height sheet with a title, used for forms and details.
Future<T?> showFormSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          builder(ctx),
        ]),
      ),
    ),
  );
}

/// Parses a naira amount typed by a person ("12,500" or "12500.50") into kobo.
int? nairaToKobo(String input) {
  final cleaned = input.replaceAll(',', '').replaceAll('₦', '').trim();
  final v = double.tryParse(cleaned);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}
