import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/theme.dart';

/// Pill segmented control: "বাং" | "EN". Tapping switches the app language (persisted by
/// easy_localization's saveLocale) and every screen re-renders at once.
class LangToggle extends StatelessWidget {
  const LangToggle({super.key});

  /// Translation lookup reads a global, so widgets do not rebuild by themselves when the locale
  /// changes. After the new locale is applied, mark every element dirty (state is kept: typed
  /// text, scroll positions and pushed routes stay as they were).
  static Future<void> _switch(BuildContext context, Locale locale) async {
    await context.setLocale(locale);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      void dirty(Element e) {
        e.markNeedsBuild();
        e.visitChildren(dirty);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(dirty);
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final isEn = EasyLocalization.of(context)?.locale.languageCode == 'en';

    Widget seg(String label, String semantic, bool selected, Locale locale) => Semantics(
          button: true,
          selected: selected,
          label: semantic,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: selected ? null : () => _switch(context, locale),
            child: Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.onPrimary : AppColors.muted,
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(18)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('বাং', 'বাংলা', !isEn, const Locale('bn')),
        seg('EN', 'English', isEn, const Locale('en')),
      ]),
    );
  }
}
