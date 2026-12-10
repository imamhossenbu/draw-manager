import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/palette.dart';

/// The app's spinner: a faint ring with a rotating primary arc with rounded ends.
class AppLoader extends StatefulWidget {
  const AppLoader({super.key, this.size = 30, this.stroke = 3.2, this.color, this.track = true});
  final double size;
  final double stroke;
  /// Defaults to the theme's primary.
  final Color? color;

  /// Draws the faint full ring behind the arc.
  final bool track;

  /// Centered loader for a whole page or tab body.
  static Widget page = Center(child: AppLoader());

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              painter: _LoaderPainter(
                t: _c.value,
                color: widget.color ?? context.palette.primary,
                stroke: widget.stroke,
                track: widget.track,
              ),
            ),
          ),
        ),
      );
}

class _LoaderPainter extends CustomPainter {
  _LoaderPainter({required this.t, required this.color, required this.stroke, required this.track});
  final double t;
  final Color color;
  final double stroke;
  final bool track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    if (track) {
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color.withValues(alpha: 0.16),
      );
    }
    // The arc breathes between a short and a long sweep while it turns.
    final sweep = math.pi * (0.45 + 0.75 * (0.5 - 0.5 * math.cos(t * math.pi * 2)));
    canvas.drawArc(
      rect,
      t * math.pi * 2 - math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_LoaderPainter old) => old.t != t || old.color != color;
}
