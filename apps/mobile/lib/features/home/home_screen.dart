import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/surfaces.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lang_toggle.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../session/session_controller.dart';

bool _isBangla(BuildContext context) => EasyLocalization.of(context)?.locale.languageCode != 'en';

String greetingKey(int hour) {
  if (hour >= 5 && hour < 12) return 'home.greeting.morning';
  if (hour >= 12 && hour < 16) return 'home.greeting.noon';
  if (hour >= 16 && hour < 19) return 'home.greeting.evening';
  return 'home.greeting.night';
}

/// Wall-clock time in Bangladesh (UTC+6), as a plain DateTime comparable with draw dates.
DateTime dhakaNow(DateTime now) {
  final d = now.toUtc().add(const Duration(hours: 6));
  return DateTime(d.year, d.month, d.day, d.hour, d.minute);
}

/// The committee with the soonest next draw (approved, not blocked, has a date).
/// An overdue round is still eligible: it is the most urgent.
CommitteeCard? nearestDraw(List<CommitteeCard> cards) {
  CommitteeCard? best;
  for (final c in cards) {
    if (c.myStatus != MemberStatus.approved || c.isBlocked || c.nextDrawDate == null) continue;
    if (best == null || c.nextDrawDate!.isBefore(best.nextDrawDate!)) best = c;
  }
  return best;
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.clock = DateTime.now});

  /// Injectable for tests.
  final DateTime Function() clock;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late DateTime _now = dhakaNow(widget.clock());
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = dhakaNow(widget.clock()));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(myCommitteesProvider);
    try {
      await ref.read(myCommitteesProvider.future);
    } catch (_) {/* the error state shows it */}
  }

  @override
  Widget build(BuildContext context) {
    final bangla = _isBangla(context);
    final name = ref.watch(sessionProvider).profile?.fullName ?? '';
    final cards = ref.watch(myCommitteesProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(greetingKey(_now.hour).tr(), style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ]),
              ),
              const LangToggle(),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary,
                child: Text(name.isEmpty ? '' : name.characters.first,
                    style: const TextStyle(color: AppColors.onPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
              ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: Icons.logout,
                tooltip: 'home.logout'.tr(),
                onPressed: () async {
                  final s = ref.read(sessionProvider);
                  await s.signOut();
                },
              ),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              backgroundColor: AppColors.surface2,
              onRefresh: _refresh,
              child: cards.when(
                data: (list) => _List(cards: list, now: _now, bangla: bangla),
                loading: () => ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [
                  SizedBox(height: 160),
                  AppLoader.page,
                ]),
                error: (e, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                  EmptyState(
                    icon: Icons.cloud_off,
                    title: friendlyError(e),
                    action: OutlinedButton(onPressed: _refresh, child: Text('home.retry'.tr())),
                  ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Row(children: [
              // Narrow padding + scaleDown keep both labels on one line at 360dp in either language.
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(padding: _barPadding),
                  onPressed: () => context.push('/create'),
                  child: _OneLine('home.create'.tr()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: _barPadding),
                  onPressed: () => context.push('/join'),
                  child: _OneLine('home.join'.tr()),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

const _barPadding = EdgeInsets.symmetric(horizontal: 12);

/// A button label that shrinks instead of wrapping.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
}

class _List extends StatelessWidget {
  const _List({required this.cards, required this.now, required this.bangla});
  final List<CommitteeCard> cards;
  final DateTime now;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) {
      return ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        EmptyState(icon: Icons.groups_outlined, title: 'home.emptyTitle'.tr(), body: 'home.emptyBody'.tr()),
      ]);
    }
    final next = nearestDraw(cards);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        if (next != null) _Hero(card: next, now: now, bangla: bangla),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
          child: Text('home.myCommittees'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.muted)),
        ),
        for (final c in cards) ...[
          c.myStatus == MemberStatus.approved ? _CommitteeTile(card: c, bangla: bangla) : _PendingTile(card: c),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.card, required this.now, required this.bangla});
  final CommitteeCard card;
  final DateTime now;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    final due = card.nextDrawDate!;
    final today = DateTime(now.year, now.month, now.day);
    final overdue = due.isBefore(today);
    final isToday = due == today;
    final left = countdown(now, due);
    String two(int n) {
      final s = n.toString().padLeft(2, '0');
      return bangla ? bnDigits(s) : s;
    }

    // A fixed-size well with its content centred: the Bangla label's tall line box never reaches
    // the bottom edge, and the closed lower lip keeps the edge even against the card.
    Widget box(int n, String labelKey) => SizedBox(
          key: ValueKey('countdown-$labelKey'),
          width: 64,
          height: 70,
          child: InsetBox(
            radius: 12,
            closedEdge: true,
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(two(n),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.primary, height: 1.1)),
              const SizedBox(height: 2),
              Text(labelKey.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.2)),
            ]),
          ),
        );

    final pot = card.nextPot;
    return SoftCard(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        if (overdue || isToday)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text((overdue ? 'home.drawOverdue' : 'home.drawToday').tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: overdue ? AppColors.warning : AppColors.primary)),
          )
        else ...[
          Text('home.nextDraw'.tr(), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              box(left.days, 'home.days'),
              const SizedBox(width: 10),
              box(left.hours, 'home.hours'),
              const SizedBox(width: 10),
              box(left.minutes, 'home.minutes'),
            ]),
          ),
        ],
        Text(pot == null ? card.name : '${card.name} · ${money(pot, bangla: bangla)}',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _CommitteeTile extends StatelessWidget {
  const _CommitteeTile({required this.card, required this.bangla});
  final CommitteeCard card;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    String d(int n) => bangla ? bnDigits('$n') : '$n';
    final total = card.totalRounds ?? 0;
    final subtitle = [
      if (card.isManager) 'home.manager'.tr(),
      if ((card.myShares ?? 0) > 0) 'home.myNames'.tr(namedArgs: {'n': d(card.myShares!)}),
      if (total == 0) 'home.notStarted'.tr(),
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.card),
      onTap: () => context.push('/c/${card.committeeId}'),
      child: SectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(width: 3, color: total > 0 ? AppColors.primary : AppColors.border),
            ),
            child: Text(total > 0 ? '${d(card.drawnRounds ?? 0)}/${d(total)}' : '–',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(card.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ),
          if (card.isBlocked)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text('home.blocked'.tr(), style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            ),
        ]),
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.card});
  final CommitteeCard card;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(AppRadii.card),
        onTap: () => context.push('/c/${card.committeeId}'),
        child: SoftCard(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text.rich(TextSpan(
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
            children: [
              TextSpan(text: '${card.name} · '),
              TextSpan(text: 'home.pending'.tr(), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
            ],
          )),
        ),
      );
}
