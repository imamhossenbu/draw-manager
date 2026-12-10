import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../core/theme_mode.dart';
import 'soft_surfaces.dart';

/// 44px round button next to the language toggle: a sun in dark mode (go light), a moon in
/// light mode (go dark). The icon turns and fades as it swaps.
class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key, this.onHero = false});

  /// Translucent backing and white icon, for the auth hero.
  final bool onHero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final label = dark ? 'theme.toLight'.tr() : 'theme.toDark'.tr();
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: RaisedCircle(
          onHero: onHero,
          onTap: () {
            HapticFeedback.selectionClick();
            ref.read(themeModeProvider.notifier).toggle(brightness);
          },
          child: AnimatedSwitcher(
            duration: Motion.of(context).normal,
            switchInCurve: MotionTokens.enter,
            switchOutCurve: MotionTokens.exit,
            transitionBuilder: (child, anim) => RotationTransition(
              turns: Tween(begin: 0.6, end: 1.0).animate(anim),
              child: ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
            ),
            child: Icon(
              dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              key: ValueKey(dark),
              size: 22,
              color: onHero ? context.palette.onHero : context.palette.text,
            ),
          ),
        ),
      ),
    );
  }
}
