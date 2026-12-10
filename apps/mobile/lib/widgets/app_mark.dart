import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The app mark: a rounded tile with a die (rounded square, three dots). On the auth hero
/// ([onGradient] false) it is a translucent tile with the hero text colour; with [onGradient]
/// the tile is the teal gradient and the die is white (home header).
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 72, this.onGradient = false});
  final double size;
  final bool onGradient;

  static const _sky = Color(0xFF0EA5E9);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onGradient ? null : p.heroTile,
        gradient: onGradient
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.primary, _sky],
              )
            : null,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: CustomPaint(
        painter: _MarkPainter(onGradient ? Colors.white : p.onHero),
      ),
    );
  }
}

/// Drawn on a 72-unit grid and scaled to the tile.
class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 72;
    final c = size.center(Offset.zero);
    final box = Rect.fromCenter(center: c, width: 38 * k, height: 38 * k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(1.2 * k), Radius.circular(8 * k)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * k,
    );
    final dot = Paint()..color = color;
    for (final d in const [Offset(-7, -7), Offset(0, 0), Offset(7, 7)]) {
      canvas.drawCircle(c + d * k, 2.3 * k, dot);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
