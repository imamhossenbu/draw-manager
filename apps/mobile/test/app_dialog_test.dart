import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> _pump(WidgetTester t) async {
  late BuildContext ctx;
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })),
  ));
  return ctx;
}

// No EasyLocalization here: tr() returns the key.
void main() {
  testWidgets('confirm returns true', (t) async {
    final ctx = await _pump(t);
    bool? result;
    confirmDialog(ctx, title: 'T', body: 'B', confirmLabel: 'Yes').then((v) => result = v);
    await t.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    await t.tap(find.text('Yes'));
    await t.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(AppDialog), findsNothing);
  });

  testWidgets('cancel returns false; danger confirm is danger-filled', (t) async {
    final ctx = await _pump(t);
    bool? result;
    confirmDialog(ctx, title: 'T', confirmLabel: 'Delete', danger: true).then((v) => result = v);
    await t.pumpAndSettle();
    final fill = t.widget<AnimatedContainer>(find.descendant(
        of: find.widgetWithText(FilledButton, 'Delete'), matching: find.byType(AnimatedContainer)));
    expect((fill.decoration! as BoxDecoration).color, AppPalette.dark.danger);
    await t.tap(find.text('common.cancel'));
    await t.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('prompt returns the typed text, null on cancel', (t) async {
    final ctx = await _pump(t);
    String? typed = 'unset';
    promptDialog(ctx, title: 'Rename', initial: 'a', confirmLabel: 'Save').then((v) => typed = v);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'নতুন');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(typed, 'নতুন');

    promptDialog(ctx, title: 'Rename', initial: 'a', confirmLabel: 'Save').then((v) => typed = v);
    await t.pumpAndSettle();
    await t.tap(find.text('common.cancel'));
    await t.pumpAndSettle();
    expect(typed, isNull);
  });
}
