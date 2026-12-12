import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/fmt.dart';
import '../../core/motion.dart';
import '../../core/palette.dart';
import '../../widgets/app_mark.dart';
import '../../widgets/common.dart';
import 'draw_logic.dart';

/// One slice of the wheel.
@immutable
class WheelSegment {
  const WheelSegment({required this.shareId, required this.label, this.unpaid = false});
  final String shareId;
  final String label;
  final bool unpaid;
}

/// Segments narrower than this carry a number instead of a label, and the wheel gets a legend.
const _labelMinSweep = 36 * math.pi / 180;

/// Equal slices of a full turn; null below two segments (one fills the ring, none draws empty).
double? _sweepOf(int n) => n >= 2 ? segmentSweep(n) : null;

bool _numbered(int n) {
  final s = _sweepOf(n);
  return s != null && s < _labelMinSweep;
}

/// A slice colour and the text colour that reads on it (at least 4.5:1).
@immutable
class WheelColor {
  const WheelColor(this.fill, this.ink);
  final Color fill;
  final Color ink;
}

const _lightInk = Color(0xFFFFFFFF);
const _darkInk = Color(0xFF2B1A00);

/// The festive wheel's slice colours, the same in both themes.
const wheelColors = <WheelColor>[
  WheelColor(Color(0xFF0B7A71), _lightInk), // teal
  WheelColor(Color(0xFFF2A541), _darkInk), // orange
  WheelColor(Color(0xFF3D5A98), _lightInk), // blue
  WheelColor(Color(0xFFE86A5C), Color(0xFF2A0B07)), // coral
  WheelColor(Color(0xFF8E5CC2), _lightInk), // purple
  WheelColor(Color(0xFFF6C453), _darkInk), // gold
  WheelColor(Color(0xFFC2185B), _lightInk), // rose
  WheelColor(Color(0xFF7FD1C7), Color(0xFF0A2422)), // mint
];

/// Colour of slice [i] of [n]: cycles the list, and the last slice avoids matching the first.
int wheelColorIndex(int i, int n) {
  final len = wheelColors.length;
  if (n > 1 && i == n - 1 && i % len == 0) return 1;
  return i % len;
}

/// The unpaid mark: a dark red edge inside a white halo, so it shows on every slice colour.
const unpaidEdge = Color(0xFFB71C1C);
const unpaidHalo = Color(0xFFFFFFFF);

const _rim = Color(0xFF0A2422);
const _gold = Color(0xFFF6C453);
const _rimWidth = 10.0;

/// The donut: a ring of [segments] turned clockwise by [rotation] radians under a fixed top
/// pointer, the app mark in the hole and, when segments are narrow, a numbered legend below.
class DonutWheel extends StatelessWidget {
  const DonutWheel({super.key, required this.segments, required this.rotation, this.highlightShareId, this.size = 300});

  final List<WheelSegment> segments;
  final double rotation;
  final String? highlightShareId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = (Theme.of(context).textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      color: p.onPrimary,
      height: 1.1,
    );
    final geo = _Geometry(size);
    final wheel = SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(highlightShareId),
              tween: Tween(begin: 0, end: highlightShareId == null ? 0 : 1),
              duration: Motion.of(context).slow,
              curve: MotionTokens.emphasis,
              builder: (context, e, _) => CustomPaint(
                size: Size.square(size),
                painter: WheelPainter(
                  segments: segments,
                  rotation: rotation,
                  highlightShareId: highlightShareId,
                  emphasis: e,
                  palette: p,
                  labelStyle: style,
                  bangla: isBangla(context),
                ),
              ),
            ),
          ),
          AppMark(size: geo.inner * 1.15, onGradient: true),
          Positioned.fill(child: CustomPaint(painter: _PointerPainter(p))),
        ],
      ),
    );
    if (!_numbered(segments.length)) return wheel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        wheel,
        const SizedBox(height: 16),
        _Legend(segments: segments, highlightShareId: highlightShareId),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.segments, required this.highlightShareId});
  final List<WheelSegment> segments;
  final String? highlightShareId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final n = segments.length;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (var i = 0; i < n; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: wheelColors[wheelColorIndex(i, n)].fill,
                  borderRadius: BorderRadius.circular(12),
                  border: segments[i].unpaid ? Border.all(color: unpaidEdge, width: 2) : null,
                ),
                child: Text(
                  bangla ? bnDigits('${i + 1}') : '${i + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: wheelColors[wheelColorIndex(i, n)].ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                segments[i].label,
                style: TextStyle(
                  fontSize: 13,
                  color: segments[i].shareId == highlightShareId ? p.primary : p.text,
                  fontWeight: segments[i].shareId == highlightShareId ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Radii for a wheel of side [size]: room above the ring for the pointer and the raised winner.
class _Geometry {
  _Geometry(double size) : outer = size / 2 - 12 - _rimWidth, inner = (size / 2 - 12 - _rimWidth) * 0.42;
  final double outer;
  final double inner;
}

/// Paints the ring. Segment `i` spans `[i, i+1) * sweep` clockwise from the top, then the whole
/// ring turns by [rotation]; [emphasis] (0..~1.1) raises and brightens [highlightShareId].
class WheelPainter extends CustomPainter {
  WheelPainter({
    required this.segments,
    required this.rotation,
    required this.highlightShareId,
    required this.emphasis,
    required this.palette,
    required this.labelStyle,
    this.bangla = true,
  });

  final List<WheelSegment> segments;
  final double rotation;
  final String? highlightShareId;
  final double emphasis;
  final AppPalette palette;
  final TextStyle labelStyle;

  /// Segment numbers in Bangla digits.
  final bool bangla;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final c = size.center(Offset.zero);
    final geo = _Geometry(size.shortestSide);
    final n = segments.length;

    // The dark rim with its lights, turning with the wheel (also what an empty wheel shows).
    final rimR = geo.outer + _rimWidth / 2;
    canvas.drawCircle(c, geo.outer + _rimWidth, Paint()..color = _rim);
    canvas.drawCircle(c, geo.outer, Paint()..color = p.surface2);
    const lights = 24;
    for (var k = 0; k < lights; k++) {
      final a = rotation + k * 2 * math.pi / lights - math.pi / 2;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * rimR,
        2.2,
        Paint()..color = k.isEven ? const Color(0xFFFFE8A3) : Colors.white,
      );
    }
    if (n == 0) {
      canvas.drawCircle(c, geo.inner, Paint()..color = p.surface);
      return;
    }

    final sweep = _sweepOf(n) ?? 2 * math.pi;
    final numbered = _numbered(n);
    final e = emphasis.clamp(0.0, 1.2);
    var winner = -1;
    for (var i = 0; i < n; i++) {
      if (segments[i].shareId == highlightShareId) winner = i;
      if (i != winner) _segment(canvas, c, geo, i, n, sweep, numbered, 0);
    }
    // The winner last, so its raised slice sits over its neighbours.
    if (winner >= 0) _segment(canvas, c, geo, winner, n, sweep, numbered, e);

    canvas.drawCircle(c, geo.inner, Paint()..color = p.surface);
    canvas.drawCircle(
      c,
      geo.inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _gold,
    );
  }

  void _segment(Canvas canvas, Offset c, _Geometry geo, int i, int n, double sweep, bool numbered, double e) {
    final seg = segments[i];
    // Clockwise from the top in screen terms; canvas angles start at +x.
    final start = rotation + i * sweep - math.pi / 2;
    final mid = start + sweep / 2;
    final dir = Offset(math.cos(mid), math.sin(mid));
    final o = c + dir * (8 * e);
    final outer = geo.outer + 4 * e;

    final path = Path();
    if (n == 1) {
      path
        ..addOval(Rect.fromCircle(center: o, radius: outer))
        ..addOval(Rect.fromCircle(center: o, radius: geo.inner))
        ..fillType = PathFillType.evenOdd;
    } else {
      path
        ..arcTo(Rect.fromCircle(center: o, radius: outer), start, sweep, true)
        ..arcTo(Rect.fromCircle(center: o, radius: geo.inner), start + sweep, -sweep, false)
        ..close();
    }

    final colour = wheelColors[wheelColorIndex(i, n)];
    var fill = colour.fill;
    if (e > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = _gold.withValues(alpha: 0.8 * e.clamp(0.0, 1.0))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      fill = Color.lerp(fill, Colors.white, 0.12 * e.clamp(0.0, 1.0))!;
    }
    canvas.drawPath(path, Paint()..color = fill);
    if (n > 1) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Colors.white,
      );
    }

    if (seg.unpaid) {
      const gap = 0.02;
      final r = outer - 4;
      final rect = Rect.fromCircle(center: o, radius: r);
      Paint stroke(double w, Color colour) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..color = colour;
      for (final edge in [stroke(7, unpaidHalo), stroke(4, unpaidEdge)]) {
        if (n == 1) {
          canvas.drawCircle(o, r, edge);
        } else if (sweep > 2 * gap) {
          canvas.drawArc(rect, start + gap, sweep - 2 * gap, false, edge);
        }
      }
    }

    final number = bangla ? bnDigits('${i + 1}') : '${i + 1}';
    _label(canvas, o, geo, outer, mid, sweep, numbered ? number : seg.label, numbered, colour.ink);
  }

  void _label(
    Canvas canvas,
    Offset o,
    _Geometry geo,
    double outer,
    double mid,
    double sweep,
    String text,
    bool numbered,
    Color ink,
  ) {
    final ring = outer - geo.inner;
    final radius = geo.inner + ring / 2;
    // Along the ring (tangent) or across it (radial), whichever leaves more room.
    final tangentRoom = math.min(sweep, math.pi) * radius * 0.8;
    final radialRoom = ring * 0.82;
    final radial = !numbered && radialRoom > tangentRoom;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: (numbered ? labelStyle.copyWith(fontSize: 10) : labelStyle).copyWith(color: ink),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, radial ? radialRoom : tangentRoom));

    final at = o + Offset(math.cos(mid), math.sin(mid)) * (numbered ? outer - ring * 0.22 : radius);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    // Tangent text is upright at the top; radial text reads outward. Flip whatever would be upside down.
    var angle = radial ? mid : mid + math.pi / 2;
    if (math.cos(angle) < 0) angle += math.pi;
    canvas.rotate(angle);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
    tp.dispose();
  }

  @override
  bool shouldRepaint(WheelPainter old) =>
      old.rotation != rotation ||
      old.emphasis != emphasis ||
      old.highlightShareId != highlightShareId ||
      !identical(old.segments, segments) ||
      old.palette != palette ||
      old.labelStyle != labelStyle ||
      old.bangla != bangla;
}

/// The fixed gold pointer at the top, pointing down into the ring, with a soft shadow.
class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.palette);
  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final path = Path()
      ..moveTo(cx - 13, 2)
      ..lineTo(cx + 13, 2)
      ..lineTo(cx, 34)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(path, Paint()..color = _gold);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.palette != palette;
}

/// Drives a [WheelSpinner] from outside.
class WheelSpinnerController {
  _WheelSpinnerState? _state;

  /// Spins to [shareId] (the server's winner) and completes when the wheel has stopped.
  Future<void> spinTo(String shareId) => _state?._spinTo(shareId) ?? Future.value();

  bool get spinning => _state?._spinning ?? false;
}

/// A [DonutWheel] that spins to a given winner: 5.2s with a long slow stop, a haptic tick per
/// segment boundary, then the winner is highlighted and [onStopped] is called. One segment or
/// reduced motion skip the spin. With [restingWinner] it starts already stopped on that winner.
class WheelSpinner extends StatefulWidget {
  const WheelSpinner({
    super.key,
    required this.segments,
    required this.seed,
    this.restingWinner,
    this.onStopped,
    this.controller,
  });

  final List<WheelSegment> segments;
  final String seed;
  final String? restingWinner;
  final ValueChanged<String>? onStopped;
  final WheelSpinnerController? controller;

  @override
  State<WheelSpinner> createState() => _WheelSpinnerState();
}

class _WheelSpinnerState extends State<WheelSpinner> with SingleTickerProviderStateMixin {
  static const _spin = Duration(milliseconds: 5200);
  static const _curve = Cubic(0.12, 0.8, 0.2, 1);
  static const _hapticGap = Duration(milliseconds: 60);

  late final AnimationController _ctrl = AnimationController(vsync: this, duration: _spin)..addListener(_tick);
  double _from = 0;
  double _to = 0;
  double _rotation = 0;
  String? _highlight;
  bool _spinning = false;
  int _lastBoundary = 0;
  Duration? _lastHaptic;
  String? _winner;
  Completer<void>? _done;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _rest(widget.restingWinner);
  }

  @override
  void didUpdateWidget(WheelSpinner old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._state == this) old.controller!._state = null;
      widget.controller?._state = this;
    }
    if (!_spinning && old.restingWinner != widget.restingWinner) _rest(widget.restingWinner);
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller!._state = null;
    _ctrl.dispose();
    _done?.complete();
    super.dispose();
  }

  /// Where a spin to [shareId] stops; the current pose when there is nothing to turn.
  double _target(String shareId) {
    final n = widget.segments.length;
    final i = widget.segments.indexWhere((s) => s.shareId == shareId);
    if (n < 2 || i < 0) return _rotation;
    return wheelTarget(segments: n, winnerIndex: i, seed: widget.seed);
  }

  void _rest(String? winner) {
    _highlight = winner;
    if (winner != null) _rotation = _target(winner);
  }

  Future<void> _spinTo(String shareId) {
    if (_spinning || widget.segments.isEmpty) return Future.value();
    final n = widget.segments.length;
    final known = widget.segments.any((s) => s.shareId == shareId);
    if (n < 2 || !known || Motion.of(context).reduced) {
      setState(() {
        _rotation = _target(shareId);
        _highlight = shareId;
      });
      widget.onStopped?.call(shareId);
      return Future.value();
    }

    final sweep = segmentSweep(n);
    // Same pose, fewer turns: the target always lies well ahead of a start inside one turn.
    _from = _rotation % (2 * math.pi);
    _to = _target(shareId);
    _lastBoundary = (_from / sweep).floor();
    _lastHaptic = null;
    _winner = shareId;
    _done = Completer<void>();
    setState(() {
      _spinning = true;
      _highlight = null;
      _rotation = _from;
    });
    _ctrl.forward(from: 0);
    return _done!.future;
  }

  void _tick() {
    if (!_spinning) return;
    final t = _ctrl.value;
    final r = _from + (_to - _from) * _curve.transform(t);
    final boundary = (r / segmentSweep(widget.segments.length)).floor();
    if (boundary != _lastBoundary) {
      _lastBoundary = boundary;
      final now = _spin * t;
      final last = _lastHaptic;
      if (last == null || now - last >= _hapticGap) {
        _lastHaptic = now;
        HapticFeedback.selectionClick();
      }
    }
    if (t < 1) {
      setState(() => _rotation = r);
      return;
    }
    // Stopped: land exactly on the target, raise the winner, then report it.
    final winner = _winner!;
    setState(() {
      _spinning = false;
      _rotation = _to;
      _highlight = winner;
    });
    widget.onStopped?.call(winner);
    _done?.complete();
    _done = null;
  }

  @override
  Widget build(BuildContext context) =>
      DonutWheel(segments: widget.segments, rotation: _rotation, highlightShareId: _highlight);
}
