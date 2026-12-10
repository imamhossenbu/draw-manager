import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'palette.dart';

export 'palette.dart';

/// Style B "soft elevated" surfaces: borderless inset fields, gradient cards with a drop shadow
/// (and, in dark, a 1px top highlight), and a primary button with a soft teal glow. Colours and
/// shadows come from the theme's [AppPalette]. Widgets in lib/widgets/ use these; screens should
/// not hand-roll decorations.
class AppRadii {
  static const field = 14.0;
  static const card = 20.0;
  static const button = 16.0;
}

class AppSurfaces {
  static const fieldHeight = 54.0;
  static const ringWidth = 1.5;
  static const pressedScale = MotionTokens.pressScale;
  static const pressDuration = MotionTokens.fast;

  /// Gradient card with the theme's drop shadow and no border. Pair with [CardHighlightPainter].
  static BoxDecoration card(AppPalette p, {double radius = AppRadii.card}) => BoxDecoration(
        gradient: p.cardGradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: p.cardShadow,
      );

  /// A ring drawn over a card (use as a foregroundDecoration so it never shifts the layout);
  /// transparent when [color] is null so it can animate in and out.
  static BoxDecoration ring(Color? color, {double radius = AppRadii.card}) => BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color ?? Colors.transparent, width: ringWidth),
      );

  /// Raised round button (top bar, home header, steppers).
  static BoxDecoration raisedCircle(AppPalette p) =>
      BoxDecoration(color: p.circleFill, shape: BoxShape.circle, boxShadow: p.raisedShadow);

  /// The field border for a state: no outline at rest, a primary ring when focused, a danger
  /// ring on error.
  static SoftFieldBorder fieldBorder(AppPalette p, {bool focused = false, bool error = false}) => SoftFieldBorder(
        fill: focused ? p.fieldFillFocused : p.fieldFill,
        shadow: p.insetShadow,
        borderSide: error
            ? BorderSide(color: p.danger, width: ringWidth)
            : focused
                ? BorderSide(color: p.primary, width: ringWidth)
                : BorderSide.none,
      );

  /// Background of a filled primary button (FilledButton's backgroundBuilder): fill, glow,
  /// a darker fill and a 0.97 scale while pressed. Colours default to the current palette.
  static ButtonLayerBuilder primaryButton({bool danger = false}) => (context, states, child) {
        final p = context.palette;
        final disabled = states.contains(WidgetState.disabled);
        final down = states.contains(WidgetState.pressed);
        final fill = danger ? p.danger : p.primary;
        final pressed = danger ? Color.lerp(fill, Colors.black, 0.12)! : p.primaryPressed;
        final shadow = danger
            ? [BoxShadow(color: p.dangerGlow, offset: const Offset(0, 8), blurRadius: 20, spreadRadius: -8)]
            : p.primaryShadow;
        return AnimatedScale(
          scale: down ? pressedScale : 1,
          duration: Motion.of(context).fast,
          curve: MotionTokens.enter,
          child: AnimatedContainer(
            duration: pressDuration,
            decoration: BoxDecoration(
              color: disabled ? p.fieldFill : (down ? pressed : fill),
              borderRadius: BorderRadius.circular(AppRadii.button),
              boxShadow: disabled ? null : shadow,
            ),
            child: child,
          ),
        );
      };

  /// Background of a secondary button (OutlinedButton's backgroundBuilder): the inset well.
  static Widget secondaryButton(BuildContext context, Set<WidgetState> states, Widget? child) {
    final p = context.palette;
    final down = states.contains(WidgetState.pressed);
    return AnimatedScale(
      scale: down ? pressedScale : 1,
      duration: Motion.of(context).fast,
      curve: MotionTokens.enter,
      child: CustomPaint(
        painter: InsetPainter(
          fill: down ? p.fieldFillFocused : p.fieldFill,
          shadow: p.insetShadow,
          radius: AppRadii.button,
        ),
        child: child,
      ),
    );
  }
}

/// Paints a rounded fill with an inner shadow (CSS `inset` box-shadow) clipped to [rrect].
void paintInset(Canvas canvas, RRect rrect, {Color? fill, required BoxShadow shadow}) {
  if (fill != null) canvas.drawRRect(rrect, Paint()..color = fill);
  canvas.save();
  canvas.clipRRect(rrect);
  final blur = shadow.blurRadius;
  final hole = rrect.shift(shadow.offset).deflate(shadow.spreadRadius);
  final path = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(rrect.outerRect.inflate(blur * 2 + shadow.offset.distance + 2))
    ..addRRect(hole);
  final paint = Paint()..color = shadow.color;
  // CSS blur radius = 2 sigma.
  if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2);
  canvas.drawPath(path, paint);
  canvas.restore();
}

/// An inset well: [fill] with the inner shadow, optionally a ring inside the edge.
class InsetPainter extends CustomPainter {
  const InsetPainter({required this.fill, required this.shadow, this.radius = AppRadii.field, this.ring, this.edge});
  final Color fill;
  final BoxShadow shadow;
  final double radius;
  final BorderSide? ring;

  /// Optional second inner shadow, e.g. [AppPalette.wellEdge] for a closed bottom edge.
  final BoxShadow? edge;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    paintInset(canvas, rrect, fill: fill, shadow: shadow);
    if (edge != null) paintInset(canvas, rrect, shadow: edge!);
    if (ring != null && ring!.style != BorderStyle.none && ring!.width > 0) {
      canvas.drawRRect(rrect.deflate(ring!.width / 2), ring!.toPaint());
    }
  }

  @override
  bool shouldRepaint(InsetPainter old) => old.fill != fill || old.shadow != shadow || old.radius != radius || old.ring != ring || old.edge != edge;
}

/// The 1px top highlight of a card; paint it as a foreground over the card. Paints nothing when
/// [highlight] is null (the light theme has none).
class CardHighlightPainter extends CustomPainter {
  const CardHighlightPainter({this.highlight, this.radius = AppRadii.card});
  final BoxShadow? highlight;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (highlight == null) return;
    paintInset(canvas, RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)), shadow: highlight!);
  }

  @override
  bool shouldRepaint(CardHighlightPainter old) => old.radius != radius || old.highlight != highlight;
}

/// Borderless input "border" for style B: paints the field fill, the inner shadow and, when
/// [borderSide] is set, a ring inside the edge. The InputDecorator animates between states.
class SoftFieldBorder extends InputBorder {
  const SoftFieldBorder({
    required this.fill,
    required this.shadow,
    this.radius = AppRadii.field,
    super.borderSide = BorderSide.none,
  });

  final Color fill;
  final BoxShadow shadow;
  final double radius;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  SoftFieldBorder copyWith({BorderSide? borderSide, Color? fill, BoxShadow? shadow, double? radius}) =>
      SoftFieldBorder(
        borderSide: borderSide ?? this.borderSide,
        fill: fill ?? this.fill,
        shadow: shadow ?? this.shadow,
        radius: radius ?? this.radius,
      );

  @override
  ShapeBorder scale(double t) => copyWith(borderSide: borderSide.scale(t), radius: radius * t);

  RRect _rrect(Rect rect) => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect));

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is SoftFieldBorder) {
      return SoftFieldBorder(
        fill: Color.lerp(a.fill, fill, t)!,
        shadow: BoxShadow.lerp(a.shadow, shadow, t)!,
        radius: lerpDouble(a.radius, radius, t)!,
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is SoftFieldBorder) return b.lerpFrom(this, t);
    return super.lerpTo(b, t);
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    canvas.save();
    canvas.translate(rect.left, rect.top);
    InsetPainter(fill: fill, shadow: shadow, radius: radius, ring: borderSide).paint(canvas, rect.size);
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      other is SoftFieldBorder &&
      other.fill == fill &&
      other.shadow == shadow &&
      other.radius == radius &&
      other.borderSide == borderSide;

  @override
  int get hashCode => Object.hash(fill, shadow, radius, borderSide);
}
