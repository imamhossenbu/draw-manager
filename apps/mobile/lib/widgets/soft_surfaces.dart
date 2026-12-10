import 'package:flutter/material.dart';

import '../core/surfaces.dart';
import 'motion_widgets.dart';

/// Style B card: vertical gradient, deep drop shadow, 1px top highlight, no border.
/// [ring] draws a ring over the edge (selected state) without moving the content.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadii.card,
    this.ring,
    this.width,
    this.animate = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? ring;
  final double? width;

  /// Animate ring changes (option cards).
  final bool animate;

  /// Makes the card tappable, with the press scale.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final inner = CustomPaint(
      foregroundPainter: CardHighlightPainter(highlight: context.palette.topHighlight, radius: radius),
      child: Padding(padding: padding, child: child),
    );
    final fg = ring == null && !animate ? null : AppSurfaces.ring(ring, radius: radius);
    final card = animate
        ? AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: width,
            decoration: AppSurfaces.card(context.palette, radius: radius),
            foregroundDecoration: fg,
            child: inner,
          )
        : Container(
            width: width,
            decoration: AppSurfaces.card(context.palette, radius: radius),
            foregroundDecoration: fg,
            child: inner,
          );
    return onTap == null ? card : Pressable(onTap: onTap, radius: radius, child: card);
  }
}

/// Style B inset well (field-like container): fill with an inner shadow, no border.
class InsetBox extends StatelessWidget {
  const InsetBox({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = AppRadii.field,
    this.fill,
    this.ring,
    this.closedEdge = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Defaults to the theme's field fill.
  final Color? fill;

  /// Adds a faint lower lip so a small well reads as complete against the card below it.
  final bool closedEdge;

  /// Optional ring inside the edge (e.g. a warning accent).
  final Color? ring;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: InsetPainter(
          fill: fill ?? context.palette.fieldFill,
          shadow: context.palette.insetShadow,
          radius: radius,
          ring: ring == null ? null : BorderSide(color: ring!, width: AppSurfaces.ringWidth),
          edge: closedEdge ? context.palette.wellEdge : null,
        ),
        child: Padding(padding: padding, child: child),
      );
}

/// 44px raised round button surface (top bar, home header, steppers).
class RaisedCircle extends StatelessWidget {
  const RaisedCircle({super.key, required this.child, this.size = 44, this.onTap, this.onHero = false});
  final Widget child;
  final double size;
  final VoidCallback? onTap;

  /// Translucent dark backing instead of the raised fill, for use on the auth hero.
  final bool onHero;

  @override
  Widget build(BuildContext context) => PressScale(
        builder: (context, pressed) => DecoratedBox(
          decoration: onHero
              ? BoxDecoration(color: context.palette.heroScrim, shape: BoxShape.circle)
              : AppSurfaces.raisedCircle(context.palette),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onHighlightChanged: pressed,
              child: SizedBox.square(dimension: size, child: child),
            ),
          ),
        ),
      );
}
