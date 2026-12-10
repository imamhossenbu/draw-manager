import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The app's motion tokens. Quick and purposeful: things enter with [enter], leave with
/// [exit]; [emphasis] (a small overshoot) is kept for success states only.
abstract final class MotionTokens {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);

  /// Page transitions.
  static const page = Duration(milliseconds: 300);

  /// Theme colour interpolation (light <-> dark).
  static const theme = Duration(milliseconds: 300);

  /// Delay between two items of a staggered list; items after [staggerCap] start with the last.
  static const staggerStep = Duration(milliseconds: 45);
  static const staggerCap = 8;

  /// How far a staggered item rises while it fades in.
  static const staggerRise = 12.0;

  /// How far a pushed page rises, as a fraction of its height.
  static const pageRise = 0.04;

  /// Scale of a pressed button, tile or card.
  static const pressScale = 0.97;

  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve emphasis = Curves.easeOutBack;
}

/// The motion tokens for one context: every duration is zero when the platform asks for
/// reduced motion (`MediaQuery.disableAnimations`).
@immutable
class Motion {
  const Motion({this.reduced = false});

  /// Reads `MediaQuery.disableAnimations` (false without a MediaQuery).
  factory Motion.of(BuildContext context) => Motion(reduced: MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  final bool reduced;

  Duration _d(Duration d) => reduced ? Duration.zero : d;

  Duration get fast => _d(MotionTokens.fast);
  Duration get normal => _d(MotionTokens.normal);
  Duration get slow => _d(MotionTokens.slow);
  Duration get page => _d(MotionTokens.page);
  Duration get theme => _d(MotionTokens.theme);
  Duration get staggerStep => _d(MotionTokens.staggerStep);

  /// When item [index] of a staggered list starts (capped at the 8th item).
  Duration staggerDelay(int index) =>
      staggerStep * (index.clamp(0, MotionTokens.staggerCap - 1));

  /// Total length of a staggered entry: the last item's delay plus one [normal].
  Duration get staggerTotal => staggerDelay(MotionTokens.staggerCap - 1) + normal;
}

/// How a page enters.
enum PageMotion {
  /// Fade plus a 4% rise (forward push); the back pop plays it in reverse.
  push,

  /// Fade only: gates (splash, maintenance, update, blocked) and the login <-> home switch.
  fadeThrough,
}

/// The one page builder every GoRoute uses. Reduced motion turns both kinds into a plain
/// cross-fade (the route still needs a non-zero duration for the system back gesture to work).
CustomTransitionPage<void> appPage(GoRouterState state, Widget child, {PageMotion motion = PageMotion.push}) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      name: state.name,
      arguments: state.extra,
      restorationId: state.pageKey.value,
      transitionDuration: MotionTokens.page,
      reverseTransitionDuration: MotionTokens.page,
      child: child,
      transitionsBuilder: (context, animation, secondary, child) =>
          pageTransition(context, animation, child, motion: motion),
    );

/// The transition [appPage] plays; public so it can be tested on its own.
Widget pageTransition(BuildContext context, Animation<double> animation, Widget child,
    {PageMotion motion = PageMotion.push}) {
  final reduced = Motion.of(context).reduced;
  // CurveTween (not CurvedAnimation) so nothing has to be disposed; the pop plays the same
  // curve backwards, which is the exact reverse of the push.
  final curved = animation.drive(CurveTween(curve: MotionTokens.enter));
  final faded = FadeTransition(opacity: curved, child: child);
  if (reduced || motion == PageMotion.fadeThrough) return faded;
  return SlideTransition(
    position: Tween(begin: const Offset(0, MotionTokens.pageRise), end: Offset.zero).animate(curved),
    child: faded,
  );
}
