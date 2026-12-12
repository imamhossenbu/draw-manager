part of 'draw_tab.dart';

/// Who won and how much, with a small pop when it appears; the manager's payout and cancel
/// buttons under it (null hides them).
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.round,
    required this.winner,
    required this.pot,
    this.onPayout,
    this.onCancel,
  });
  final RoundLite round;
  final ShareName? winner;
  final int pot;
  final VoidCallback? onPayout;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: Motion.of(context).slow,
      curve: MotionTokens.emphasis,
      builder: (_, v, child) => Opacity(
        opacity: ((v - 0.85) / 0.15).clamp(0.0, 1.0),
        child: Transform.scale(scale: v, child: child),
      ),
      child: SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.16), shape: BoxShape.circle),
              child: Icon(Icons.emoji_events_rounded, color: p.primary, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('draw.resultTitle'.tr(namedArgs: {'n': ordinal(round.number, bangla: bangla)}),
                    style: TextStyle(fontSize: 13, color: p.muted)),
                const SizedBox(height: 2),
                Text(
                  'draw.won'.tr(namedArgs: {'label': winner?.label ?? '–', 'amount': money(pot, bangla: bangla)}),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.3),
                ),
                if (winner != null && winner!.owner.isNotEmpty)
                  Text(winner!.owner, style: TextStyle(fontSize: 13.5, color: p.muted)),
              ]),
            ),
          ]),
          // Stacked full width, so the longer labels stay on one line.
          if (onPayout != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const ValueKey('payout'),
              onPressed: onPayout,
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: Text(round.isPaidOut ? 'draw.editPayout'.tr() : 'draw.markPayout'.tr(),
                  textAlign: TextAlign.center),
            ),
          ],
          if (onCancel != null) ...[
            SizedBox(height: onPayout != null ? 10 : 16),
            OutlinedButton.icon(
              key: const ValueKey('cancel-draw'),
              style: OutlinedButton.styleFrom(foregroundColor: context.palette.danger),
              onPressed: onCancel,
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: Text('draw.cancelDraw'.tr(), textAlign: TextAlign.center),
            ),
          ],
        ]),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.tone});
  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone)),
      );
}

/// One draw in the list: number, date, state, winner, payout, cancelled draws and a replay.
/// Not [revealed] (its draw is still on the wheel) it shows the round as before the draw.
class _RoundRow extends StatelessWidget {
  const _RoundRow({
    super.key,
    required this.round,
    required this.revealed,
    required this.winner,
    required this.names,
    required this.cancelled,
    required this.focused,
    required this.onTap,
    required this.onReplay,
    this.onChangeDate,
    this.onChangePot,
    this.onPayout,
  });
  final RoundLite round;
  final bool revealed;

  /// The winner with the owner at draw time.
  final ShareName? winner;

  /// Every share's label, for the cancelled draws.
  final Map<String, ShareName> names;
  final List<CancelledDraw> cancelled;
  final bool focused;
  final VoidCallback? onTap;
  final VoidCallback? onReplay;
  final VoidCallback? onChangeDate;

  /// Daily committees: change this upcoming round's pot.
  final VoidCallback? onChangePot;
  final VoidCallback? onPayout;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final drawn = round.isDrawn && revealed;
    final winner = this.winner;
    final paidOn = drawn ? round.payoutGivenAt : null;
    final method = PayMethod.parse(round.payoutMethod);
    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      animate: true,
      ring: focused ? p.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('draw.roundTitle'.tr(namedArgs: {'n': ordinal(round.number, bangla: bangla)}),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          _Chip(
            text: drawn ? 'draw.status.drawn'.tr() : 'draw.status.upcoming'.tr(),
            tone: drawn ? p.primary : p.muted,
          ),
        ]),
        if (round.scheduledDate != null)
          Text(dateLong(round.scheduledDate!, bangla: bangla), style: TextStyle(fontSize: 13, color: p.muted)),
        if (drawn && winner != null) ...[
          const SizedBox(height: 6),
          Text(
            [winner.label, if (winner.owner.isNotEmpty) winner.owner].join(' · '),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ],
        if (paidOn != null) ...[
          const SizedBox(height: 6),
          _Chip(
            text: [
              'draw.paidOut'.tr(),
              dateShort(paidOn.toLocal(), bangla: bangla),
              if (method != null) method.labelKey.tr(),
            ].join(' · '),
            tone: p.primary,
          ),
        ],
        for (final c in cancelled) ...[
          const SizedBox(height: 6),
          Text(
            'draw.cancelledLine'.tr(namedArgs: {'label': names[c.winnerShareId]?.label ?? '–', 'reason': c.reason}),
            style: TextStyle(fontSize: 13, color: p.warning, height: 1.4),
          ),
        ],
        if (onReplay != null) ...[
          const SizedBox(height: 8),
          _Pill(icon: Icons.replay_rounded, label: 'draw.replay'.tr(), onTap: onReplay!),
        ],
        if (onPayout != null) ...[
          const SizedBox(height: 8),
          _Pill(
            key: ValueKey('payout-${round.id}'),
            icon: Icons.payments_outlined,
            label: round.isPaidOut ? 'draw.editPayout'.tr() : 'draw.markPayout'.tr(),
            onTap: onPayout!,
          ),
        ],
        if (onChangeDate != null || onChangePot != null) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (onChangeDate != null)
              _Pill(
                key: ValueKey('date-${round.id}'),
                icon: Icons.edit_calendar_rounded,
                label: 'draw.changeDate'.tr(),
                onTap: onChangeDate!,
              ),
            if (onChangePot != null)
              _Pill(
                key: ValueKey('pot-${round.id}'),
                icon: Icons.price_change_outlined,
                label: 'draw.daily.changePot'.tr(),
                onTap: onChangePot!,
              ),
          ]),
        ],
      ]),
    );
  }
}

/// Daily committees: "collected / pot" for [roundId] with a bar that grows to it, and the carry
/// from earlier rounds when there is one. Takes its place quietly while it loads or fails.
class _DailyProgress extends ConsumerWidget {
  const _DailyProgress({super.key, required this.roundId});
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

/// A small tappable chip with an icon, inside a list row.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      radius: 16,
      onTap: onTap,
      child: InsetBox(
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: p.primary),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary)),
        ]),
      ),
    );
  }
}

/// "Watch again": a fresh wheel with the names that were drawn from, spinning to the winner.
class _ReplaySheet extends StatefulWidget {
  const _ReplaySheet({required this.round, required this.segments, required this.winner, required this.pot});
  final RoundLite round;
  final List<WheelSegment> segments;
  final ShareName? winner;
  final int pot;

  @override
  State<_ReplaySheet> createState() => _ReplaySheetState();
}

class _ReplaySheetState extends State<_ReplaySheet> {
  final _wheel = WheelSpinnerController();
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      final winner = widget.round.winnerShareId;
      if (!mounted || winner == null) return;
      await _wheel.spinTo(winner);
      if (mounted) setState(() => _stopped = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('draw.resultTitle'.tr(namedArgs: {'n': ordinal(widget.round.number, bangla: bangla)}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        WheelSpinner(segments: widget.segments, seed: widget.round.id, controller: _wheel),
        const SizedBox(height: 16),
        AnimatedOpacity(
          opacity: _stopped ? 1 : 0,
          duration: Motion.of(context).slow,
          curve: MotionTokens.enter,
          child: Column(children: [
            Text(
              'draw.won'.tr(namedArgs: {
                'label': widget.winner?.label ?? '–',
                'amount': money(widget.pot, bangla: bangla),
              }),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (widget.winner != null && widget.winner!.owner.isNotEmpty)
              Text(widget.winner!.owner, style: TextStyle(fontSize: 13.5, color: p.muted)),
          ]),
        ),
      ]),
    );
  }
}
