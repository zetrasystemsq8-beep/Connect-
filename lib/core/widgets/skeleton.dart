import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A soft shimmering placeholder shown while content loads (better than a spinner).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius = 10});

  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.0 + 2.4 * _c.value, 0),
            end: Alignment(0.4 + 2.4 * _c.value, 0),
            colors: const [Color(0xFFEAEFEC), Color(0xFFF7FAF8), Color(0xFFEAEFEC)],
          ),
        ),
      ),
    );
  }
}

/// A list of card-shaped placeholders. Use inside a Scaffold body or an Expanded.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(children: [
        for (var i = 0; i < count; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: AppShadows.soft,
            ),
            child: const Row(children: [
              Skeleton(width: 48, height: 48, radius: 24),
              SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Skeleton(width: 160, height: 14),
                  SizedBox(height: 10),
                  Skeleton(height: 11),
                  SizedBox(height: 7),
                  Skeleton(width: 120, height: 11),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}
