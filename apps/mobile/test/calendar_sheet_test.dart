import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/calendar_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// No EasyLocalization here: tr() returns the key, and digits are Bangla.
void main() {
  testWidgets('past days are disabled; the tapped day is returned', (t) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })),
    ));
    final today = DateTime(2027, 3, 15);
    DateTime? picked;
    var done = false;
    showCalendarSheet(ctx, first: today, last: DateTime(2028, 3, 15), today: today).then((d) {
      picked = d;
      done = true;
    });
    await t.pumpAndSettle();

    // Nothing selected yet: the choose button is disabled.
    final choose = find.widgetWithText(FilledButton, 'calendar.choose');
    expect(t.widget<FilledButton>(choose).onPressed, isNull);

    // A past day does nothing.
    await t.tap(find.byKey(CalendarSheet.dayKey(DateTime(2027, 3, 10))));
    await t.pump();
    expect(t.widget<FilledButton>(choose).onPressed, isNull);

    // Today is ringed and pickable; a future day is returned.
    expect(find.text('১৫'), findsOneWidget);
    await t.tap(find.byKey(CalendarSheet.dayKey(DateTime(2027, 3, 20))));
    await t.pump();
    await t.tap(choose);
    await t.pumpAndSettle();
    expect(done, isTrue);
    expect(picked, DateTime(2027, 3, 20));
  });

  testWidgets('previous month is blocked before the first month; next month works', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })),
    ));
    final today = DateTime(2027, 3, 15);
    showCalendarSheet(ctx, first: today, last: DateTime(2028, 3, 15), today: today);
    await t.pumpAndSettle();
    expect(find.text('মার্চ ২০২৭'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.pumpAndSettle();
    expect(find.text('মার্চ ২০২৭'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    expect(find.text('এপ্রিল ২০২৭'), findsOneWidget);
  });
}
