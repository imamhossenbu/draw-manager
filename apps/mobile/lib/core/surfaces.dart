import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Style B "soft elevated" surfaces: borderless inset fields, gradient cards with a deep drop
/// shadow and a 1px top highlight, and a primary button with a soft teal glow. Widgets in
/// lib/widgets/ use these; screens should not hand-roll decorations.
class AppRadii {
  static const field = 14.0;
  static const card = 20.0;
  static const button = 16.0;
}

class AppSurfaces {
  // ── Fields / inset wells ──
  static const fieldFill = Color(0xFF161D30);
  static const fieldFillFocused = Color(0xFF1B2438);
  static const fieldHeight = 54.0;
  static const placeholder = Color(0xFF6B7590);
  static const label = Color(0xFFC9CFDD);
  static const ringWidth = 1.5;

  /// CSS `inset 0 2px 4px rgba(0,0,0,.35)`.
  static const insetShadow = BoxShadow(color: Color(0x59000000), offset: Offset(0, 2), blurRadius: 4);

  /// CSS `inset 0 -1px 0 rgba(255,255,255,.05)`: a faint lower lip that closes a well's bottom
  /// edge, where the downward inner shadow leaves it open against the card.
  static const wellEdge = BoxShadow(color: Color(0x0DFFFFFF), offset: Offset(0, -1));

  // ── Cards ──
  static const cardTop = Color(0xFF1A2236);
  static const cardBottom = Color(0xFF141B2D);
  static const cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [cardTop, cardBottom],
  );

  /// CSS `0 18px 30px -12px rgba(0,0,0,.8)`.
  static const cardShadow = [
    BoxShadow(color: Color(0xCC000000), offset: Offset(0, 18), blurRadius: 30, spreadRadius: -12),
  ];

  /// CSS `inset 0 1px 0 rgba(255,255,255,.06)`: the 1px top highlight of a card.
  static const topHighlight = BoxShadow(color: Color(0x0FFFFFFF), offset: Offset(0, 1));

  /// The card shadow scaled for small round buttons (44px).
  static const raisedShadow = [
    BoxShadow(color: Color(0xCC000000), offset: Offset(0, 8), blurRadius: 16, spreadRadius: -6),
  ];

  // ── Buttons ──
  static const primaryPressed = Color(0xFF22B5A3);

  /// CSS `0 8px 20px -8px rgba(45,212,191,.6)`.
  static const primaryShadow = [
    BoxShadow(color: Color(0x992DD4BF), offset: Offset(0, 8), blurRadius: 20, spreadRadius: -8),
  ];
  static const pressedScale = 0.98;
  static const pressDuration = Duration(milliseconds: 120);

  /// Gradient card with the deep drop shadow and no border. Pair with [CardHighlightPainter].
  static BoxDecoration card({double radius = AppRadii.card}) => BoxDecoration(
        gradient: cardGradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: cardShadow,
      );

  /// A ring drawn over a card (use as a foregroundDecoration so it never shifts the layout);
  /// transparent when [color] is null so it can animate in and out.
  static BoxDecoration ring(Color? color, {double radius = AppRadii.card}) => BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color ?? Colors.transparent, width: ringWidth),
      );

  /// Raised round button (top bar, home header, steppers).
  static const raisedCircle = BoxDecoration(color: cardTop, shape: BoxShape.circle, boxShadow: raisedShadow);

  /// The field border for a state: no outline at rest, a primary ring when focused, a danger
  /// ring on error.
  static SoftFieldBorder fieldBorder({bool focused = false, bool error = false}) => SoftFieldBorder(
        fill: focused ? fieldFillFocused : fieldFill,
        borderSide: error
            ? const BorderSide(color: AppColors.danger, width: ringWidth)
            : focused
                ? const BorderSide(color: AppColors.primary, width: ringWidth)
                : BorderSide.none,
      );

  /// Background of a filled primary button (FilledButton's backgroundBuilder): fill, teal glow,
  /// a darker fill and a 0.98 scale while pressed.
  static ButtonLayerBuilder primaryButton({Color fill = AppColors.primary, Color? pressed, Color? glow}) =>
      (context, states, child) {
        final disabled = states.contains(WidgetState.disabled);
        final down = states.contains(WidgetState.pressed);
        final shadow = glow == null
            ? primaryShadow
            : [BoxShadow(color: glow, offset: const Offset(0, 8), blurRadius: 20, spreadRadius: -8)];
        return AnimatedScale(
          scale: down ? pressedScale : 1,
          duration: pressDuration,
          child: AnimatedContainer(
            duration: pressDuration,
            decoration: BoxDecoration(
              color: disabled ? fieldFill : (down ? (pressed ?? Color.lerp(fill, Colors.black, 0.12)!) : fill),
              borderRadius: BorderRadius.circular(AppRadii.button),
              boxShadow: disabled ? null : shadow,
            ),
            child: child,
          ),
        );
      };

  /// Background of a secondary button (OutlinedButton's backgroundBuilder): the inset well.
  static Widget secondaryButton(BuildContext context, Set<WidgetState> states, Widget? child) {
    final down = states.contains(WidgetState.pressed);
    return AnimatedScale(
      scale: down ? pressedScale : 1,
      duration: pressDuration,
      child: CustomPaint(
        painter: InsetPainter(fill: down ? fieldFillFocused : fieldFill, radius: AppRadii.button),
        child: child,
      ),
    );
  }
}

/// Paints a rounded fill with an inner shadow (CSS `inset` box-shadow) clipped to [rrect].
void paintInset(Canvas canvas, RRect rrect, {Color? fill, BoxShadow shadow = AppSurfaces.insetShadow}) {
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
  const InsetPainter({this.fill = AppSurfaces.fieldFill, this.radius = AppRadii.field, this.ring, this.edge});
  final Color fill;
  final double radius;
  final BorderSide? ring;

  /// Optional second inner shadow, e.g. [AppSurfaces.wellEdge] for a closed bottom edge.
  final BoxShadow? edge;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    paintInset(canvas, rrect, fill: fill);
    if (edge != null) paintInset(canvas, rrect, shadow: edge!);
    if (ring != null && ring!.style != BorderStyle.none && ring!.width > 0) {
      canvas.drawRRect(rrect.deflate(ring!.width / 2), ring!.toPaint());
    }
  }

  @override
  bool shouldRepaint(InsetPainter old) => old.fill != fill || old.radius != radius || old.ring != ring || old.edge != edge;
}

/// The 1px white top highlight of a card; paint it as a foreground over the card.
class CardHighlightPainter extends CustomPainter {
  const CardHighlightPainter({this.radius = AppRadii.card});
  final double radius;

  @override
  void paint(Canvas canvas, Size size) => paintInset(
        canvas,
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
        shadow: AppSurfaces.topHighlight,
      );

  @override
  bool shouldRepaint(CardHighlightPainter old) => old.radius != radius;
}

/// Borderless input "border" for style B: paints the field fill, the inner shadow and, when
/// [borderSide] is set, a ring inside the edge. The InputDecorator animates between states.
class SoftFieldBorder extends InputBorder {
  const SoftFieldBorder({
    this.fill = AppSurfaces.fieldFill,
    this.radius = AppRadii.field,
    super.borderSide = BorderSide.none,
  });

  final Color fill;
  final double radius;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  SoftFieldBorder copyWith({BorderSide? borderSide, Color? fill, double? radius}) => SoftFieldBorder(
        borderSide: borderSide ?? this.borderSide,
        fill: fill ?? this.fill,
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
    InsetPainter(fill: fill, radius: radius, ring: borderSide).paint(canvas, rect.size);
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      other is SoftFieldBorder && other.fill == fill && other.radius == radius && other.borderSide == borderSide;

  @override
  int get hashCode => Object.hash(fill, radius, borderSide);
}
