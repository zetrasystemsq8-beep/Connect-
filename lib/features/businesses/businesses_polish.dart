// lib/features/businesses/businesses_polish.dart
// CONNECT Batch 8 visual upgrades (additive): zoomable photo viewer, verified badge pop, soft page transition.
// Everything here plays once, uses no packages and respects the phone's "remove animations" setting.

import 'package:flutter/material.dart';

import 'businesses_core.dart';

/// Soft fade + slight rise used for opening business pages (instead of the default slide).
Route<T> bizFadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (context, animation, __, child) {
        if (MediaQuery.of(context).disableAnimations) return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

/// The Verified badge, popping in once when a profile opens.
class VerifiedPop extends StatelessWidget {
  const VerifiedPop({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return VerifiedMark(size: size);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.3, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: VerifiedMark(size: size),
    );
  }
}

/// Full-screen photo viewer: swipe between photos, pinch to zoom, double-tap to zoom in and out.
class BizPhotoViewer extends StatefulWidget {
  const BizPhotoViewer({super.key, required this.photos, this.initialIndex = 0});
  final List<String> photos;
  final int initialIndex;
  @override
  State<BizPhotoViewer> createState() => _BizPhotoViewerState();
}

class _BizPhotoViewerState extends State<BizPhotoViewer> {
  late final PageController _pc = PageController(initialPage: widget.initialIndex);
  late int _i = widget.initialIndex;
  bool _zoomed = false;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos;
    return Scaffold(
      backgroundColor: BizTheme.ink,
      body: Stack(children: [
        PageView.builder(
          controller: _pc,
          physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
          itemCount: p.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => _ZoomPage(path: p[i], onZoomChanged: (z) {
            if (z != _zoomed) setState(() => _zoomed = z);
          }),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              if (p.length > 1)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black.withOpacity(0.4), borderRadius: BorderRadius.circular(20)),
                  child: Text('${_i + 1} / ${p.length}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              const SizedBox(width: 8),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage({required this.path, required this.onZoomChanged});
  final String path;
  final ValueChanged<bool> onZoomChanged;
  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final TransformationController _tc = TransformationController();
  TapDownDetails? _tap;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  bool get _isZoomed => _tc.value.getMaxScaleOnAxis() > 1.05;

  void _toggle() {
    if (_isZoomed) {
      _tc.value = Matrix4.identity();
      widget.onZoomChanged(false);
    } else {
      final p = _tap?.localPosition ?? Offset.zero;
      const s = 2.6;
      _tc.value = Matrix4.identity()
        ..translate(-p.dx * (s - 1), -p.dy * (s - 1))
        ..scale(s);
      widget.onZoomChanged(true);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onDoubleTapDown: (d) => _tap = d,
        onDoubleTap: _toggle,
        child: InteractiveViewer(
          transformationController: _tc,
          minScale: 1,
          maxScale: 4,
          onInteractionEnd: (_) => widget.onZoomChanged(_isZoomed),
          child: Center(child: BizImage(path: widget.path, fit: BoxFit.contain, cacheWidth: 1600)),
        ),
      );
}
