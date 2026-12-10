import 'package:draw_manager/core/fmt.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (c) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: reduced),
          child: Scaffold(body: child),
        ),
      ),
    );

double _opacity(WidgetTester t, String text) => t
    .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
    .opacity
    .value;

void main() {
  testWidgets('stagger plays once and does not replay on rebuild', (t) async {
    late StateSetter rebuild;
    var label = 'a';
    await t.pumpWidget(_app(StatefulBuilder(builder: (c, set) {
      rebuild = set;
      return StaggerGroup(
        child: ListView(children: staggered([Text('$label-0'), const SizedBox(height: 4), Text('$label-1')])),
      );
    })));
    expect(_opacity(t, 'a-0'), 0, reason: 'starts hidden');
    await t.pump(const Duration(milliseconds: 100));
    expect(_opacity(t, 'a-0'), greaterThan(_opacity(t, 'a-1')), reason: 'the second item starts 45ms later');
    await t.pumpAndSettle();
    expect(_opacity(t, 'a-0'), 1);
    expect(_opacity(t, 'a-1'), 1);

    rebuild(() => label = 'b');
    await t.pump();
    expect(_opacity(t, 'b-0'), 1, reason: 'a rebuild does not replay the entry');
    expect(_opacity(t, 'b-1'), 1);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('stagger caps the delay at the 8th item', (t) async {
    await t.pumpWidget(_app(StaggerGroup(
      child: Column(children: staggered([for (var i = 0; i < 12; i++) Text('i$i')])),
    )));
    await t.pump(const Duration(milliseconds: 400));
    expect(_opacity(t, 'i11'), _opacity(t, 'i7'));
    await t.pumpAndSettle();
    expect(_opacity(t, 'i11'), 1);
  });

  testWidgets('stagger shows everything at once with reduced motion', (t) async {
    await t.pumpWidget(_app(StaggerGroup(child: Column(children: staggered([const Text('x')]))), reduced: true));
    await t.pump();
    expect(_opacity(t, 'x'), 1);
  });

  testWidgets('a tappable card scales to 0.97 while pressed and springs back', (t) async {
    var taps = 0;
    await t.pumpWidget(_app(Center(child: SectionCard(onTap: () => taps++, child: const Text('card')))));
    double scale() => t
        .widget<ScaleTransition>(find.ancestor(of: find.text('card'), matching: find.byType(ScaleTransition)).first)
        .scale
        .value;
    expect(scale(), 1);
    final g = await t.startGesture(t.getCenter(find.text('card')));
    await t.pump(const Duration(milliseconds: 120)); // past the tap-down delay
    await t.pump(MotionTokens.fast);
    expect(scale(), closeTo(MotionTokens.pressScale, 1e-9));
    await g.up();
    await t.pumpAndSettle();
    expect(scale(), 1);
    expect(taps, 1);
  });

  testWidgets('a quick tap on a round button still dips and comes back', (t) async {
    await t.pumpWidget(_app(Center(child: CircleIconButton(icon: Icons.add, tooltip: 'add', onPressed: () {}))));
    double scale() => t
        .widget<ScaleTransition>(find.descendant(of: find.byType(RaisedCircle), matching: find.byType(ScaleTransition)).first)
        .scale
        .value;
    await t.tap(find.byType(RaisedCircle));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(scale(), lessThan(1));
    await t.pumpAndSettle();
    expect(scale(), 1);
  });

  testWidgets('option card presses to 0.97', (t) async {
    await t.pumpWidget(_app(Center(child: OptionCard(title: 'opt', selected: false, onTap: () {}))));
    final g = await t.startGesture(t.getCenter(find.text('opt')));
    await t.pump(const Duration(milliseconds: 120));
    await t.pump(MotionTokens.fast);
    final s = t.widget<ScaleTransition>(find.ancestor(of: find.text('opt'), matching: find.byType(ScaleTransition)).first);
    expect(s.scale.value, closeTo(0.97, 1e-9));
    await g.up();
    await t.pumpAndSettle();
  });

  testWidgets('count-up starts at 0 and ends at the exact value', (t) async {
    await t.pumpWidget(_app(CountUp(value: 1250000, builder: (_, v) => Text(money(v, bangla: true)))));
    expect(find.text('০ ৳'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 150));
    final mid = t.widget<Text>(find.byType(Text)).data!;
    expect(mid, isNot('০ ৳'));
    expect(mid, isNot('১২,৫০,০০০ ৳'));
    await t.pumpAndSettle();
    expect(find.text('১২,৫০,০০০ ৳'), findsOneWidget);
  });

  testWidgets('count-up lands on odd values exactly and is instant with reduced motion', (t) async {
    await t.pumpWidget(_app(CountUp(value: 7, builder: (_, v) => Text('$v'))));
    await t.pump(MotionTokens.slow);
    await t.pump();
    expect(find.text('7'), findsOneWidget);
    await t.pumpWidget(_app(CountUp(key: const ValueKey('r'), value: 999, builder: (_, v) => Text('$v')), reduced: true));
    await t.pump();
    expect(find.text('999'), findsOneWidget);
  });

  testWidgets('skeleton stands still under reduced motion', (t) async {
    await t.pumpWidget(_app(const SkeletonList(), reduced: true));
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('state switcher cross-fades only when the state changes', (t) async {
    Widget sw(String state, String text) => _app(StateSwitcher(state: state, child: Text(text)));
    await t.pumpWidget(sw('loading', 'L'));
    await t.pumpWidget(sw('data', 'D1'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('L'), findsOneWidget, reason: 'old state fading out');
    expect(find.text('D1'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('L'), findsNothing);
    await t.pumpWidget(sw('data', 'D2'));
    await t.pump(const Duration(milliseconds: 16));
    expect(find.text('D1'), findsNothing, reason: 'same state: the content updates in place');
    expect(find.text('D2'), findsOneWidget);
    expect(_opacity(t, 'D2'), 1, reason: 'no cross-fade');
  });
}
