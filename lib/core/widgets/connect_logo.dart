import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The CONNECT mark: a bold "C" whose open ends are two connected nodes,
/// with a gold spark between them. Same geometry as the Android app icon.
class ConnectMark extends StatelessWidget {
  const ConnectMark({
    super.key,
    this.size = 40,
    this.color = Colors.white,
    this.accent = const Color(0xFFFFC83D),
  });

  final double size;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _MarkPainter(color, accent));
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.accent);

  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.save();
    canvas.scale(k);
    canvas.translate(50 - 48.7, 0);

    const r = 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(50, 50), radius: r),
      40 * math.pi / 180,
      280 * math.pi / 180,
      false,
      stroke,
    );

    final top = Offset(50 + r * math.cos(-40 * math.pi / 180), 50 + r * math.sin(-40 * math.pi / 180));
    final bottom = Offset(50 + r * math.cos(40 * math.pi / 180), 50 + r * math.sin(40 * math.pi / 180));
    final fill = Paint()..color = color;
    canvas.drawCircle(top, 9.5, fill);
    canvas.drawCircle(bottom, 9.5, fill);

    final link = Paint()
      ..color = color.withOpacity(0.59)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(top, bottom, link);
    canvas.drawCircle(Offset(top.dx, 50), 6, Paint()..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.color != color || old.accent != accent;
}

class ConnectLogo extends StatelessWidget {
  const ConnectLogo({
    super.key,
    this.light = false,
    this.size = 36,
    this.showWordmark = true,
    this.tagline,
  });

  final bool light;
  final double size;
  final bool showWordmark;
  final String? tagline;

  @override
  Widget build(BuildContext context) {
    final textColor = light ? Colors.white : AppColors.primaryDark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: light ? Colors.white : AppColors.primary,
            borderRadius: BorderRadius.circular(size * 0.26),
          ),
          child: ConnectMark(size: size * 0.86, color: light ? AppColors.primary : Colors.white),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CONNECT',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: size * 0.52,
                    letterSpacing: 1.1,
                    height: 1.1,
                  ),
                ),
                if (tagline != null)
                  Text(
                    tagline!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: textColor, fontSize: 10.5, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
