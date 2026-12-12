import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/draw/donut_wheel.dart';
import 'package:draw_manager/features/draw/draw_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
  theme: buildTheme(),
  home: Builder(
    builder: (c) => MediaQuery(
      data: MediaQuery.of(c).copyWith(disableAnimations: reduced),
      child: Scaffold(
        body: SingleChildScrollView(child: Center(child: child)),
      ),
    ),
  ),
);

List<WheelSegment> _segs(int n) => [
  for (var i = 0; i < n; i++) WheelSegment(shareId: 's$i', label: 'Name $i', unpaid: i.isEven),
];

DonutWheel _wheel(WidgetTester t) => t.widget<DonutWheel>(find.byType(DonutWheel));

void main() {
  testWidgets('spinTo stops with the winner highlighted after 5.2s', (t) async {
    final c = WheelSpinnerController();
    final stopped = <String>[];
    await t.pumpWidget(_app(WheelSpinner(segments: _segs(5), seed: 'r1', controller: c, onStopped: stopped.add)));
    expect(c.spinning, isFalse);

    var done = false;
    c.spinTo('s3').then((_) => done = true);
    await t.pump();
    expect(c.spinning, isTrue);
    await t.pump(const Duration(milliseconds: 2600));
    expect(_wheel(t).rotation, greaterThan(0));
    expect(_wheel(t).highlightShareId, isNull);
    await t.pump(const Duration(milliseconds: 2500));
    expect(stopped, isEmpty, reason: 'not before 5.2s');

    await t.pump(const Duration(milliseconds: 100));
    expect(stopped, ['s3']);
    expect(done, isTrue);
    expect(c.spinning, isFalse);
    expect(_wheel(t).highlightShareId, 's3');
    expect(_wheel(t).rotation, closeTo(wheelTarget(segments: 5, winnerIndex: 3, seed: 'r1'), 1e-9));
    await t.pumpAndSettle();
  });

  testWidgets('single segment resolves immediately without spinning', (t) async {
    final c = WheelSpinnerController();
    final stopped = <String>[];
    await t.pumpWidget(_app(WheelSpinner(segments: _segs(1), seed: 'r1', controller: c, onStopped: stopped.add)));
    c.spinTo('s0');
    await t.pump();
    expect(stopped, ['s0']);
    expect(_wheel(t).highlightShareId, 's0');
    expect(_wheel(t).rotation, 0);
    await t.pumpAndSettle();
  });

  testWidgets('reduced motion resolves immediately', (t) async {
    final c = WheelSpinnerController();
    final stopped = <String>[];
    await t.pumpWidget(
      _app(WheelSpinner(segments: _segs(6), seed: 'r2', controller: c, onStopped: stopped.add), reduced: true),
    );
    c.spinTo('s4');
    await t.pump();
    expect(stopped, ['s4']);
    expect(c.spinning, isFalse);
    expect(_wheel(t).highlightShareId, 's4');
    expect(_wheel(t).rotation, closeTo(wheelTarget(segments: 6, winnerIndex: 4, seed: 'r2'), 1e-9));
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('resting winner renders the stopped wheel', (t) async {
    final stopped = <String>[];
    await t.pumpWidget(_app(WheelSpinner(segments: _segs(4), seed: 'r3', restingWinner: 's2', onStopped: stopped.add)));
    expect(_wheel(t).rotation, isNot(0));
    expect(_wheel(t).rotation, closeTo(wheelTarget(segments: 4, winnerIndex: 2, seed: 'r3'), 1e-9));
    expect(_wheel(t).highlightShareId, 's2');
    expect(stopped, isEmpty, reason: 'a resting wheel is not a new result');
    await t.pumpAndSettle();
  });

  testWidgets('narrow segments show numbers and a legend', (t) async {
    await t.pumpWidget(_app(DonutWheel(segments: _segs(40), rotation: 0)));
    for (final n in ['১', '৯', '১০', '৪০']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(find.text('Name 39'), findsOneWidget);
  });

  testWidgets('wide segments have no legend', (t) async {
    await t.pumpWidget(_app(DonutWheel(segments: _segs(10), rotation: 0)));
    expect(find.text('১'), findsNothing);
    expect(find.text('Name 0'), findsNothing, reason: 'labels are painted on the wheel');
  });

  testWidgets('empty segments draw without errors', (t) async {
    final c = WheelSpinnerController();
    await t.pumpWidget(_app(WheelSpinner(segments: const [], seed: 'x', controller: c)));
    await c.spinTo('s0');
    await t.pump();
    expect(t.takeException(), isNull);
  });

  test('painter repaints only when rotation changes', () {
    final segs = _segs(5);
    WheelPainter p(double r) => WheelPainter(
      segments: segs,
      rotation: r,
      highlightShareId: null,
      emphasis: 0,
      palette: AppPalette.dark,
      labelStyle: const TextStyle(fontSize: 12),
    );
    expect(p(1).shouldRepaint(p(1)), isFalse);
    expect(p(1).shouldRepaint(p(1.5)), isTrue);
  });

  group('festive wheel colours', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    test('every slice label is readable on its slice (4.5:1)', () {
      for (var i = 0; i < wheelColors.length; i++) {
        final c = wheelColors[i];
        expect(contrast(c.fill, c.ink), greaterThanOrEqualTo(4.5), reason: 'slice colour $i');
      }
    });

    test('neighbouring slices never share a colour, last and first included', () {
      for (var n = 2; n <= 40; n++) {
        for (var i = 0; i < n; i++) {
          final a = wheelColorIndex(i, n), b = wheelColorIndex((i + 1) % n, n);
          expect(a, isNot(b), reason: 'n=$n slices $i and ${(i + 1) % n}');
        }
      }
    });

    test('at least eight distinct colours', () {
      expect(wheelColors.map((c) => c.fill).toSet().length, greaterThanOrEqualTo(8));
    });

    test('the unpaid mark stands out on every slice (3:1)', () {
      expect(contrast(unpaidEdge, unpaidHalo), greaterThanOrEqualTo(3));
      for (final c in wheelColors) {
        final best = [contrast(c.fill, unpaidEdge), contrast(c.fill, unpaidHalo)].reduce((a, b) => a > b ? a : b);
        expect(best, greaterThanOrEqualTo(3), reason: 'slice ${c.fill}');
      }
    });
  });
}
