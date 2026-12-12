import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'draw_providers.dart';

/// Daily committees: "collected / pot" for [roundId] with a bar that grows to it, and the carry
/// from earlier rounds when there is one. Takes its place quietly while it loads or fails.
class RoundProgress extends ConsumerWidget {
  const RoundProgress({super.key, required this.roundId});
  final String roundId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(roundCollectedProvider(roundId)).value;
    final p = context.palette;
    final bangla = isBangla(context);
    final fraction = c == null || c.pot <= 0 ? 0.0 : (c.collected / c.pot).clamp(0.0, 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Track and fill; the fill grows from its old width to the new one.
      InsetBox(
        radius: 5,
        child: SizedBox(
          height: 10,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraction),
            duration: Motion.of(context).slow,
            curve: MotionTokens.enter,
            builder: (_, v, _) => FractionallySizedBox(
              key: const ValueKey('daily-progress-fill'),
              alignment: AlignmentDirectional.centerStart,
              widthFactor: v,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(5)),
              ),
            ),
          ),
        ),
      ),
      AnimatedSize(
        duration: Motion.of(context).normal,
        curve: MotionTokens.enter,
        alignment: Alignment.topCenter,
        child: c == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'draw.daily.progress'.tr(namedArgs: {
                      'collected': grouped(c.collected, bangla: bangla),
                      'pot': grouped(c.pot, bangla: bangla),
                    }),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text, height: 1.4),
                  ),
                  if (c.carry > 0)
                    Text('draw.daily.carry'.tr(namedArgs: {'carry': grouped(c.carry, bangla: bangla)}),
                        style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4)),
                ]),
              ),
      ),
    ]);
  }
}
