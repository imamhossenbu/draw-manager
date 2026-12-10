import 'package:flutter/material.dart';

import '../core/motion.dart';
import '../core/palette.dart';

/// Loading placeholder for a list: rounded blocks the shape of the content to come, with a soft
/// highlight sweeping across them. One controller for the whole list; it lives only while the
/// skeleton is on screen (it is disposed as soon as the data replaces it) and stands still
/// under reduced motion. Keep [AppLoader] for buttons and inline states.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.blocks = const [74, 74, 74, 74], this.padding = const EdgeInsets.all(20)});

  /// Height of each block, top to bottom.
  final List<double> blocks;
  final EdgeInsetsGeometry padding;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  static const _period = Duration(milliseconds: 1300);
  late final AnimationController _c = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      _c
        ..stop()
        ..value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = p.surface2;
    // A faint lighter band: towards the text colour in dark, towards white in light.
    final shine = p.isDark ? Color.lerp(base, p.text, 0.07)! : Color.lerp(base, p.surface, 0.8)!;
    final blocks = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < widget.blocks.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        Container(
          height: widget.blocks[i],
          decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(20)),
        ),
      ],
    ]);
    return Semantics(
      label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _c,
              child: blocks,
              builder: (_, child) => ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (rect) {
                  // A band a little wider than the blocks, swept from off the left edge to off the right.
                  final x = -1.0 + 3.0 * _c.value;
                  return LinearGradient(
                    begin: Alignment(x - 1, -0.3),
                    end: Alignment(x + 1, 0.3),
                    colors: [base, shine, base],
                    stops: const [0.3, 0.5, 0.7],
                  ).createShader(rect);
                },
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
