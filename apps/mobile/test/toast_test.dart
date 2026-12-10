import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> _pump(WidgetTester t) async {
  late BuildContext ctx;
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }),
  ));
  return ctx;
}

void main() {
  testWidgets('toast shows its message and leaves by itself', (t) async {
    final ctx = await _pump(t);
    showOk(ctx, 'সংরক্ষণ হয়েছে');
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('সংরক্ষণ হয়েছে'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await t.pump(kToastDuration);
    await t.pumpAndSettle();
    expect(find.text('সংরক্ষণ হয়েছে'), findsNothing);
  });

  testWidgets('a new toast replaces the current one; tap dismisses and runs onTap', (t) async {
    final ctx = await _pump(t);
    var tapped = 0;
    showError(ctx, 'first');
    await t.pump(const Duration(milliseconds: 300));
    showInfo(ctx, 'second', title: 'Title', onTap: () => tapped++);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    await t.tap(find.text('second'));
    await t.pumpAndSettle();
    expect(tapped, 1);
    expect(find.text('second'), findsNothing);
  });

  testWidgets('swiping up dismisses', (t) async {
    final ctx = await _pump(t);
    showError(ctx, 'oops');
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.drag(find.text('oops'), const Offset(0, -80));
    await t.pumpAndSettle();
    expect(find.text('oops'), findsNothing);
  });
}
