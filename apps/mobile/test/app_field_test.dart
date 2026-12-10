import 'package:draw_manager/core/surfaces.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Style B field: no outline at rest, a primary ring when focused (checked on the decoration).
void main() {
  testWidgets('AppField: no outline unfocused, primary ring when focused', (t) async {
    final ctl = TextEditingController();
    addTearDown(ctl.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: AppField(controller: ctl, label: 'Name', hint: 'e.g. Karim'),
        ),
      ),
    ));

    InputDecoration deco() => t.widget<InputDecorator>(find.byType(InputDecorator)).decoration;

    var border = deco().border!;
    expect(border, isA<SoftFieldBorder>());
    expect(border.borderSide, BorderSide.none);
    expect(deco().enabledBorder!.borderSide, BorderSide.none);
    expect((border as SoftFieldBorder).fill, AppPalette.dark.fieldFill);
    expect(t.getSize(find.byType(InputDecorator)).height, closeTo(AppSurfaces.fieldHeight, 4));

    await t.tap(find.byType(TextFormField));
    await t.pumpAndSettle();

    border = deco().focusedBorder!;
    expect(t.widget<InputDecorator>(find.byType(InputDecorator)).isFocused, isTrue);
    expect(border.borderSide.color, AppPalette.dark.primary);
    expect(border.borderSide.width, AppSurfaces.ringWidth);
    expect((border as SoftFieldBorder).fill, AppPalette.dark.fieldFillFocused);
  });
}
