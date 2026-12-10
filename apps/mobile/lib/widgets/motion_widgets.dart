import 'package:flutter/material.dart';

import '../core/motion.dart';

/// Plays one staggered entry for the [StaggerIn] items below it: each fades in and rises 12px,
/// 45ms after the one before (capped at the 8th). One controller drives the whole list, and it
/// runs once, when the group first appears: rebuilds, refreshes and items scrolled back into
/// view do not replay it.
class StaggerGroup extends StatefulWidget {
  const StaggerGroup({super.key, required this.child});
  final Widget child;

  @override
  State<StaggerGroup> createState() => _StaggerGroupState();
}

class _StaggerGroupState extends State<StaggerGroup> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final m = Motion.of(context);
    if (m.reduced) {
      _c.value = 1;
    } else {
      _c.duration = m.staggerTotal;
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _StaggerScope(animation: _c, child: widget.child);
}

class _StaggerScope extends InheritedWidget {
  const _StaggerScope({required this.animation, required super.child});
  final AnimationController animation;

  @override
  bool updateShouldNotify(_StaggerScope old) => old.animation != animation;
}

/// Item [index] of the nearest [StaggerGroup]; shown as is without one. The widget tree is the
/// same before, during and after the entry, so the child's state is never lost.
class StaggerIn extends StatelessWidget {
  const StaggerIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final group = context.dependOnInheritedWidgetOfExactType<_StaggerScope>()?.animation;
    if (group == null) return child;
    final total = Motion().staggerTotal.inMicroseconds;
    final start = Motion().staggerDelay(index).inMicroseconds / total;
    final end = start + MotionTokens.normal.inMicroseconds / total;
    final a = group.drive(CurveTween(curve: Interval(start, end.clamp(0, 1), curve: MotionTokens.enter)));
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1 - a.value) * MotionTokens.staggerRise),
          child: child,
        ),
        child: child,
      ),
    );
  }
}

/// Scales its surface to 0.97 while pressed (fast) and springs back on release. A quick tap
/// still shows the full dip: the release waits for the press to finish.
///
/// [builder] gets the callback to wire to the tap source, e.g. an InkWell's
/// `onHighlightChanged` or a GestureDetector's tap down / up / cancel.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.builder});
  final Widget Function(BuildContext context, ValueChanged<bool> onPressed) builder;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: MotionTokens.fast)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && !_down) _c.reverse();
    });
  late final Animation<double> _scale =
      Tween(begin: 1.0, end: MotionTokens.pressScale).animate(_c.drive(CurveTween(curve: MotionTokens.enter)));
  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final d = Motion.of(context).fast;
    _c
      ..duration = d
      ..reverseDuration = d;
  }

  void _set(bool down) {
    if (!mounted) return;
    _down = down;
    if (down) {
      _c.forward();
    } else if (!(_c.isAnimating && _c.status == AnimationStatus.forward)) {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.builder(context, _set));
}

/// A tappable surface with the press scale: an InkWell (rounded to [radius]) around [child].
class Pressable extends StatelessWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.radius = 20});
  final Widget child;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) => PressScale(
        builder: (_, pressed) => InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          onHighlightChanged: pressed,
          child: child,
        ),
      );
}

/// Wraps each child of a list in [StaggerIn] for the [StaggerGroup] above it. Spacers
/// (SizedBox) are left alone and do not count as items; a child's key moves to its wrapper so
/// keyed items keep their state when the list changes.
List<Widget> staggered(List<Widget> children) {
  var i = 0;
  return [
    for (final c in children)
      if (c is SizedBox) c else StaggerIn(key: c.key == null ? null : ValueKey(c.key), index: i++, child: c),
  ];
}

/// A number that counts up from 0 to [value] when it first appears (slow, ease-out), and moves
/// from the old to the new value when it changes. [builder] formats it (money, Bangla digits);
/// the last frame is always exactly [value].
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.builder});
  final int value;
  final Widget Function(BuildContext context, int value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: Motion.of(context).slow,
        curve: MotionTokens.enter,
        builder: (context, v, _) => builder(context, v.round()),
      );
}

/// Cross-fades (normal) when [state] changes: loading -> content -> error / empty. The content
/// does not re-animate while [state] stays the same (a refresh keeps 'data').
class StateSwitcher extends StatelessWidget {
  const StateSwitcher({super.key, required this.state, required this.child});
  final Object state;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.of(context).normal,
        switchInCurve: MotionTokens.enter,
        switchOutCurve: MotionTokens.exit,
        child: KeyedSubtree(key: ValueKey(state), child: child),
      );
}
