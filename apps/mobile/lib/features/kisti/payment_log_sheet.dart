import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import 'kisti_models.dart';
import 'kisti_providers.dart';

/// Every instalment the manager added, changed or deleted, newest first. With [roundId] it
/// opens on that round, with a toggle to show every round.
Future<void> showPaymentLogSheet(BuildContext context, {required String committeeId, String? roundId}) =>
    showAppSheet<void>(context, builder: (_) => PaymentLogSheet(committeeId: committeeId, roundId: roundId));

class PaymentLogSheet extends ConsumerStatefulWidget {
  const PaymentLogSheet({super.key, required this.committeeId, this.roundId});
  final String committeeId;
  final String? roundId;

  @override
  ConsumerState<PaymentLogSheet> createState() => _PaymentLogSheetState();
}

class _PaymentLogSheetState extends ConsumerState<PaymentLogSheet> {
  late bool _onlyRound = widget.roundId != null;

  void _retry() {
    ref
      ..invalidate(paymentLogProvider(widget.committeeId))
      ..invalidate(membersProvider(widget.committeeId))
      ..invalidate(roundsProvider(widget.committeeId));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final log = ref.watch(paymentLogProvider(widget.committeeId));
    final members = ref.watch(membersProvider(widget.committeeId));
    final rounds = ref.watch(roundsProvider(widget.committeeId));
    final err = log.error ?? members.error ?? rounds.error;
    final ready = log.hasValue && members.hasValue && rounds.hasValue;

    final Widget body;
    final String state;
    if (err != null) {
      state = 'error';
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          Text(friendlyError(err), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _retry, child: Text('committee.retry'.tr())),
        ]),
      );
    } else if (!ready) {
      state = 'loading';
      body = const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: AppLoader()));
    } else {
      state = 'data';
      body = _list(context, log.requireValue, members.requireValue, rounds.requireValue);
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('kisti.log.title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('kisti.log.body'.tr(), style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
          if (widget.roundId != null) ...[
            const SizedBox(height: 14),
            SlidingToggle(
              labels: ['kisti.log.thisRound'.tr(), 'kisti.log.all'.tr()],
              selected: _onlyRound ? 0 : 1,
              onChanged: (i) => setState(() => _onlyRound = i == 0),
            ),
          ],
          const SizedBox(height: 12),
          Flexible(child: StateSwitcher(state: state, child: body)),
        ]),
      ),
    );
  }

  Widget _list(BuildContext context, List<PaymentLogEntry> log, List<Member> members, List<RoundLite> rounds) {
    final entries = _onlyRound ? log.where((e) => e.roundId == widget.roundId).toList() : log;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('kisti.log.empty'.tr(), textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
      );
    }
    final labels = {for (final m in members) for (final s in m.shares) s.id: s.label};
    final names = {for (final m in members) if (m.userId != null) m.userId!: m.displayName};
    final numbers = {for (final r in rounds) r.id: r.number};
    final now = DateTime.now();
    return StaggerGroup(
      // Keyed by the filter so switching it replays the entry.
      key: ValueKey(_onlyRound),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: staggered([
          for (final e in entries) ...[
            _LogTile(
              entry: e,
              label: labels[e.shareId],
              roundNumber: numbers[e.roundId],
              actor: names[e.actorId] ?? 'kisti.log.manager'.tr(),
              now: now,
            ),
            const SizedBox(height: 10),
          ],
        ]),
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry, required this.label, required this.roundNumber, required this.actor, required this.now});
  final PaymentLogEntry entry;
  final String? label;
  final int? roundNumber;
  final String actor;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final e = entry;
    final (icon, tone) = switch (e.action) {
      'insert' => (Icons.add_task_rounded, p.primary),
      'delete' => (Icons.remove_circle_outline_rounded, p.danger),
      _ => (Icons.edit_calendar_outlined, p.warning),
    };
    final title = [
      ?label,
      if (roundNumber != null) 'kisti.roundChip'.tr(namedArgs: {'n': ordinal(roundNumber!, bangla: bangla)}),
      // Daily committees: the day the instalment is for.
      if (e.forDate != null) 'kisti.daily.forDate'.tr(namedArgs: {'date': dateShort(e.forDate!, bangla: bangla)}),
      '${'kisti.log.${e.action}'.tr()} ${money(e.amount, bangla: bangla)}',
    ].join(' · ');
    // The log keeps no old method: a changed date shows old → new with the method; an unchanged
    // one (only the method changed) says what the method is now.
    final method = PayMethod.parse(e.method)?.labelKey.tr();
    final String? change;
    if (e.action != 'update') {
      change = null;
    } else if (e.oldPaidOn != null && e.paidOn != null && e.oldPaidOn != e.paidOn) {
      change = [
        '${dateShort(e.oldPaidOn!, bangla: bangla)} → ${dateShort(e.paidOn!, bangla: bangla)}',
        ?method,
      ].join(' · ');
    } else {
      change = method == null ? null : 'kisti.log.methodNow'.tr(namedArgs: {'method': method});
    }

    return InsetBox(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: tone),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4)),
            if (change != null) Text(change, style: TextStyle(fontSize: 13.5, color: tone, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('$actor · ${timeAgo(e.at.toLocal(), now, bangla: bangla)}',
                style: TextStyle(fontSize: 12.5, color: p.muted)),
          ]),
        ),
      ]),
    );
  }
}

/// Two-or-more option pill toggle; the selected pill slides between the options.
class SlidingToggle extends StatelessWidget {
  const SlidingToggle({super.key, required this.labels, required this.selected, required this.onChanged});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = Motion.of(context);
    const height = 38.0;
    final n = labels.length;
    return InsetBox(
      radius: 20,
      padding: const EdgeInsets.all(3),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          AnimatedAlign(
            duration: m.normal,
            curve: MotionTokens.enter,
            alignment: AlignmentDirectional(n == 1 ? 0 : -1 + 2 * selected / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              child: Container(
                height: height,
                decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(17)),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < n; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: i == selected
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: m.normal,
                        curve: MotionTokens.enter,
                        style: TextStyle(
                          fontFamily: kFontFamily,
                          fontSize: 13.5,
                          fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                          color: i == selected ? p.onPrimary : p.muted,
                        ),
                        child: Text(labels[i]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
