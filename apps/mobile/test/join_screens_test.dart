import 'package:draw_manager/core/errors.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/create_committee_screen.dart';
import 'package:draw_manager/features/committees/join_screen.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class FakeRepo extends Mock implements CommitteeRepository {}

const _preview = JoinPreview(
  committeeId: 'c1',
  name: 'মাসিক ৫০০০',
  managerName: 'করিম',
  installment: 5000,
  status: CommitteeStatus.setup,
);

Future<void> pump(WidgetTester t, FakeRepo repo, Widget screen) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: '/x',
    routes: [
      GoRoute(path: '/x', builder: (_, _) => screen),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('HOME')),
      ),
      GoRoute(
        path: '/c/:id',
        builder: (_, s) => Scaffold(body: Text('SHELL ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/c/:id/invite',
        builder: (_, s) => Scaffold(body: Text('INVITE ${s.pathParameters['id']}')),
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [committeeRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() {
    registerFallbackValue(DateTime(2027));
    registerFallbackValue(Cadence.monthlyDay);
    registerFallbackValue(UnpaidRule.exclude);
  });

  testWidgets('scanned code goes through normalize into preview, then request, then home', (t) async {
    final repo = FakeRepo();
    when(() => repo.previewJoinCode('DRW-4K7P')).thenAnswer((_) async => _preview);
    when(() => repo.requestJoin('DRW-4K7P')).thenAnswer((_) async {});
    await pump(t, repo, JoinScreen(scanner: (_) async => ' drw4k7p'));
    await t.tap(find.text('join.scan'));
    await t.pumpAndSettle();
    expect(find.text('join.matched'), findsOneWidget);
    expect(find.text('মাসিক ৫০০০'), findsOneWidget);
    await t.tap(find.text('join.send'));
    await t.pumpAndSettle();
    verify(() => repo.requestJoin('DRW-4K7P')).called(1);
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('typed code with a server error shows no preview and keeps the field', (t) async {
    final repo = FakeRepo();
    when(() => repo.previewJoinCode(any())).thenThrow(const AppException('INVALID_CODE'));
    await pump(t, repo, const JoinScreen());
    await t.enterText(find.byType(TextFormField), 'zzzz');
    await t.tap(find.text('join.check'));
    await t.pumpAndSettle();
    expect(find.text('join.matched'), findsNothing);
    expect(find.text('errors.hint.INVALID_CODE'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
  });

  testWidgets('per_draw preview shows the per-name instalment, no daily wording', (t) async {
    final repo = FakeRepo();
    when(() => repo.previewJoinCode(any())).thenAnswer((_) async => _preview);
    await pump(t, repo, const JoinScreen());
    await t.enterText(find.byType(TextFormField), '4k7p');
    await t.tap(find.text('join.check'));
    await t.pumpAndSettle();
    expect(find.textContaining('join.perShare'), findsOneWidget);
    expect(find.textContaining('join.perDay'), findsNothing);
    expect(find.textContaining('join.dailyPot'), findsNothing);
  });

  testWidgets('daily preview says per day and what each draw pays', (t) async {
    final repo = FakeRepo();
    when(() => repo.previewJoinCode(any())).thenAnswer(
      (_) async => const JoinPreview(
        committeeId: 'c2',
        name: 'দৈনিক',
        managerName: 'করিম',
        installment: 100,
        status: CommitteeStatus.setup,
        kistiMode: KistiMode.daily,
        drawAmount: 10000,
      ),
    );
    await pump(t, repo, const JoinScreen());
    await t.enterText(find.byType(TextFormField), '4k7p');
    await t.tap(find.text('join.check'));
    await t.pumpAndSettle();
    expect(find.textContaining('join.perDay'), findsOneWidget);
    expect(find.textContaining('join.dailyPot'), findsOneWidget);
    expect(find.textContaining('join.perShare'), findsNothing);
  });

  test('JoinPreview.fromRow reads kisti_mode and draw_amount; old rows are per_draw', () {
    final row = {'committee_id': 'c1', 'name': 'দৈনিক', 'manager_name': 'করিম', 'installment': 100, 'status': 'setup'};
    final daily = JoinPreview.fromRow({...row, 'kisti_mode': 'daily', 'draw_amount': 10000});
    expect(daily.kistiMode, KistiMode.daily);
    expect(daily.drawAmount, 10000);
    expect(daily.isDaily, isTrue);
    final old = JoinPreview.fromRow(row);
    expect(old.kistiMode, KistiMode.perDraw);
    expect(old.drawAmount, isNull);
    expect(old.isDaily, isFalse);
  });

  testWidgets('editing the code after a match hides the preview', (t) async {
    final repo = FakeRepo();
    when(() => repo.previewJoinCode(any())).thenAnswer((_) async => _preview);
    await pump(t, repo, const JoinScreen());
    await t.enterText(find.byType(TextFormField), '4k7p');
    await t.tap(find.text('join.check'));
    await t.pumpAndSettle();
    expect(find.text('join.send'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), '4k7q');
    await t.pump();
    expect(find.text('join.send'), findsNothing);
  });

  testWidgets('create: invalid form shows the key and does not call the server; valid one replaces route', (t) async {
    final repo = FakeRepo();
    when(
      () => repo.createCommittee(
        name: any(named: 'name'),
        installment: any(named: 'installment'),
        cadence: any(named: 'cadence'),
        cadenceValue: any(named: 'cadenceValue'),
        firstDraw: any(named: 'firstDraw'),
        unpaidRule: any(named: 'unpaidRule'),
      ),
    ).thenAnswer((_) async => 'abc');
    await pump(t, repo, const CreateCommitteeScreen());
    await t.tap(find.text('create.submit'));
    await t.pumpAndSettle();
    expect(find.text('create.errors.name'), findsOneWidget);
    verifyNever(
      () => repo.createCommittee(
        name: any(named: 'name'),
        installment: any(named: 'installment'),
        cadence: any(named: 'cadence'),
        cadenceValue: any(named: 'cadenceValue'),
        firstDraw: any(named: 'firstDraw'),
        unpaidRule: any(named: 'unpaidRule'),
      ),
    );

    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'মাসিক');
    await t.enterText(fields.at(1), '৫০০০');
    await t.enterText(fields.at(2), '১০');
    await t.tap(find.text('create.pickDate'));
    await t.pumpAndSettle();
    await t.tap(find.text('calendar.choose'));
    await t.pumpAndSettle();
    await t.tap(find.text('create.submit'));
    await t.pumpAndSettle();
    final cap = verify(
      () => repo.createCommittee(
        name: 'মাসিক',
        installment: 5000,
        cadence: Cadence.monthlyDay,
        cadenceValue: 10,
        firstDraw: captureAny(named: 'firstDraw'),
        unpaidRule: UnpaidRule.exclude,
      ),
    )..called(1);
    expect(cap.captured.single, isA<DateTime>());
    expect(find.text('INVITE abc'), findsOneWidget);
  });

  testWidgets('after the date picker closes no text field has focus (keyboard stays closed)', (t) async {
    await pump(t, FakeRepo(), const CreateCommitteeScreen());
    final fields = find.byType(TextFormField);
    await t.tap(fields.at(2));
    await t.pump();
    expect(t.widget<EditableText>(find.byType(EditableText).at(2)).focusNode.hasFocus, isTrue);
    await t.tap(find.text('create.pickDate'));
    await t.pumpAndSettle();
    await t.tap(find.text('calendar.choose'));
    await t.pumpAndSettle();
    for (final e in t.widgetList<EditableText>(find.byType(EditableText))) {
      expect(e.focusNode.hasFocus, isFalse);
    }
  });
}
