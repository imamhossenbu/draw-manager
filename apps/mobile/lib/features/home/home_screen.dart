import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/motion.dart';
import '../../core/surfaces.dart';
import '../../widgets/app_mark.dart';
import '../../widgets/common.dart';
import '../notifications/notification_providers.dart';
import '../notifications/notifications_screen.dart';
import 'account_sheet.dart';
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
  return DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);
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

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  late DateTime _now = dhakaNow(widget.clock());
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = dhakaNow(widget.clock()));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    super.dispose();
  }

  /// Back from the background: the bell's number may have moved.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(unreadCountProvider);
  }

  Future<void> _refresh() async {
    ref.invalidate(myCommitteesProvider);
    try {
      await ref.read(myCommitteesProvider.future);
    } catch (_) {/* the error state shows it */}
  }

  void _openAccount(BuildContext context) {
    showAppSheet<void>(context,
        builder: (_) => AccountSheet(
              onLogout: () async => ref.read(sessionProvider).signOut(),
              onOpenProfile: () => context.push('/profile'),
            ));
  }

  @override
  Widget build(BuildContext context) {
    final bangla = _isBangla(context);
    final profile = ref.watch(myProfileProvider);
    final name = profile?.fullName ?? '';
    final cards = ref.watch(myCommitteesProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTopBar.sideInset, 20, AppTopBar.sideInset, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const AppMark(size: 40, onGradient: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('app.name'.tr(),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                const NotificationBell(),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: name,
                  excludeSemantics: true,
                  child: PressScale(
                    builder: (_, pressed) => GestureDetector(
                      key: const ValueKey('home-avatar'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openAccount(context),
                      onTapDown: (_) => pressed(true),
                      onTapUp: (_) => pressed(false),
                      onTapCancel: () => pressed(false),
                      child: UserAvatar(url: profile?.avatarUrl, name: name, size: 44),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 22),
              Text(greetingKey(_now.hour).tr(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: context.palette.muted)),
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              color: context.palette.primary,
              backgroundColor: context.palette.surface2,
              onRefresh: _refresh,
              // A refresh keeps the 'data' state (and the list as it is) until the new data lands.
              child: StateSwitcher(
                state: cards.when(data: (_) => 'data', loading: () => 'loading', error: (_, _) => 'error'),
                child: cards.when(
                  data: (list) => _List(cards: list, now: _now, clock: widget.clock, bangla: bangla),
                  loading: () => const SkeletonList(
                    blocks: [170, 74, 74, 74],
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
                  ),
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
  const _List({required this.cards, required this.now, required this.clock, required this.bangla});
  final List<CommitteeCard> cards;
  final DateTime now;
  final DateTime Function() clock;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) {
      return ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        EmptyState(icon: Icons.groups_outlined, title: 'home.emptyTitle'.tr(), body: 'home.emptyBody'.tr()),
      ]);
    }
    final next = nearestDraw(cards);
    return StaggerGroup(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: staggered([
          if (next != null) _Hero(card: next, now: now, clock: clock, bangla: bangla),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
            child: Text('home.myCommittees'.tr(),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.palette.muted)),
          ),
          for (final c in cards) ...[
            c.myStatus == MemberStatus.approved
                ? _CommitteeTile(key: ValueKey(c.committeeId), card: c, bangla: bangla)
                : _PendingTile(key: ValueKey(c.committeeId), card: c),
            const SizedBox(height: 10),
          ],
        ]),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.card, required this.now, required this.clock, required this.bangla});
  final CommitteeCard card;

  /// The home screen's minute clock: decides the today / overdue labels.
  final DateTime now;

  /// Read every second by the countdown.
  final DateTime Function() clock;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    final due = card.nextDrawDate!;
    final today = DateTime(now.year, now.month, now.day);
    final overdue = due.isBefore(today);
    final isToday = due == today;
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
                    fontSize: 20, fontWeight: FontWeight.w700, color: overdue ? context.palette.warning : context.palette.primary)),
          )
        else ...[
          Text('home.nextDraw'.tr(), style: TextStyle(fontSize: 13, color: context.palette.muted)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: HeroCountdown(due: due, clock: clock, bangla: bangla),
          ),
        ],
        if (pot == null)
          Text(card.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))
        else
          CountUp(
            value: pot,
            builder: (_, v) => Text('${card.name} · ${money(v, bangla: bangla)}',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

/// দিন / ঘণ্টা / মিনিট / সেকেন্ড boxes that tick every second. Only this widget rebuilds on a
/// tick, and the timer stops while the route is covered (TickerMode off) or the app is in the
/// background, and catches up when it comes back.
class HeroCountdown extends StatefulWidget {
  const HeroCountdown({super.key, required this.due, required this.clock, required this.bangla});
  final DateTime due;
  final DateTime Function() clock;
  final bool bangla;

  @override
  State<HeroCountdown> createState() => _HeroCountdownState();
}

class _HeroCountdownState extends State<HeroCountdown> with WidgetsBindingObserver {
  Timer? _timer;
  late DateTime _now = dhakaNow(widget.clock());
  bool _visible = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  /// Runs the 1 s timer only while the countdown can be seen.
  void _sync() {
    final run = _visible && _foreground;
    if (run && _timer == null) {
      _tick();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else if (!run) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _tick() {
    if (!mounted) return;
    final now = dhakaNow(widget.clock());
    if (now != _now) setState(() => _now = now);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = countdown(_now, widget.due);
    String two(int n) {
      final s = n.toString().padLeft(2, '0');
      return widget.bangla ? bnDigits(s) : s;
    }

    // Four fixed-size wells fit the hero at 360dp (4 x 58 + 3 x 8 = 256 of 280); the fixed box
    // (Anek Bangla has no tabular figures) keeps the layout still as the digits change. Content is centred so
    // the Bangla label's tall line box never reaches the bottom edge, and the closed lower lip
    // keeps that edge even against the card.
    Widget box(int n, String labelKey) => SizedBox(
          key: ValueKey('countdown-$labelKey'),
          width: 58,
          height: 70,
          child: InsetBox(
            radius: 12,
            closedEdge: true,
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              _Digits(two(n)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(labelKey.tr(),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(fontSize: 11, color: context.palette.muted, height: 1.2)),
              ),
            ]),
          ),
        );

    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      box(left.days, 'home.days'),
      const SizedBox(width: 8),
      box(left.hours, 'home.hours'),
      const SizedBox(width: 8),
      box(left.minutes, 'home.minutes'),
      const SizedBox(width: 8),
      box(left.seconds, 'home.seconds'),
    ]);
  }
}

/// The number in a countdown box. Each digit has its own fixed-width slot, so only a digit
/// that changes moves: the old one glides up and fades while the new one rises from below,
/// clipped to the slot so nothing around it shifts.
class _Digits extends StatelessWidget {
  const _Digits(this.text);
  final String text;

  static const _size = 26.0;
  static const _height = 1.1;

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // A zero-size marker carrying the whole value (for tests and finders). It is a sibling,
          // not an ancestor, so a new value does not rebuild the slots and cut their animation.
          SizedBox.shrink(key: ValueKey('digits:$text')),
          for (var i = 0; i < chars.length; i++)
            // Keyed by position, so a slot keeps its switcher while its digit changes.
            _DigitSlot(key: ValueKey(i), char: chars[i], size: _size, height: _height),
        ],
      ),
    );
  }
}

class _DigitSlot extends StatelessWidget {
  const _DigitSlot({super.key, required this.char, required this.size, required this.height});
  final String char;
  final double size;
  final double height;

  @override
  Widget build(BuildContext context) {
    final m = Motion.of(context);
    // Clip only above and below (the slide); glyphs may overhang their slot sideways.
    return ClipRect(
      clipper: const _VerticalClip(),
      child: SizedBox(
        width: size * 0.7,
        height: size * height + 4,
        child: AnimatedSwitcher(
          duration: m.reduced ? Duration.zero : const Duration(milliseconds: 450),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) =>
              Stack(alignment: Alignment.center, children: [?current, ...previous]),
          transitionBuilder: (child, anim) {
            final incoming = child.key == ValueKey(char);
            final slide = Tween(begin: Offset(0, incoming ? 0.9 : -0.9), end: Offset.zero).animate(anim);
            final fade = CurvedAnimation(parent: anim, curve: const Interval(0.2, 1));
            return SlideTransition(position: slide, child: FadeTransition(opacity: fade, child: child));
          },
          child: Text(
            char,
            key: ValueKey(char),
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: context.palette.primary, height: height),
          ),
        ),
      ),
    );
  }
}

class _VerticalClip extends CustomClipper<Rect> {
  const _VerticalClip();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-size.width, 0, size.width * 2, size.height);
  @override
  bool shouldReclip(_VerticalClip oldClipper) => false;
}

class _CommitteeTile extends StatelessWidget {
  const _CommitteeTile({super.key, required this.card, required this.bangla});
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
    return SectionCard(
      onTap: () => context.push('/c/${card.committeeId}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(width: 3, color: total > 0 ? context.palette.primary : context.palette.border),
          ),
          child: Text(total > 0 ? '${d(card.drawnRounds ?? 0)}/${d(total)}' : '–',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(card.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (subtitle.isNotEmpty) Text(subtitle, style: TextStyle(fontSize: 13, color: context.palette.muted)),
          ]),
        ),
        if (card.isBlocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: context.palette.danger.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
            child: Text('home.blocked'.tr(), style: TextStyle(fontSize: 12, color: context.palette.danger)),
          ),
      ]),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({super.key, required this.card});
  final CommitteeCard card;

  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: () => context.push('/c/${card.committeeId}'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text.rich(TextSpan(
          style: TextStyle(fontSize: 13, color: context.palette.muted),
          children: [
            TextSpan(text: '${card.name} · '),
            TextSpan(text: 'home.pending'.tr(), style: TextStyle(color: context.palette.primary, fontWeight: FontWeight.w700)),
          ],
        )),
      );
}
