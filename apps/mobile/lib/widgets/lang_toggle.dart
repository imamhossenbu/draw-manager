import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'soft_surfaces.dart';

/// Pill segmented control: "বাং" | "EN". Tapping switches the app language (persisted by
/// easy_localization's saveLocale) and every screen re-renders at once.
class LangToggle extends StatelessWidget {
  const LangToggle({super.key, this.onHero = false});

  /// Translucent backing and light text, for the auth hero.
  final bool onHero;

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

  static const _segWidth = 46.0;
  static const _segHeight = 36.0;

  @override
  Widget build(BuildContext context) {
    final isEn = EasyLocalization.of(context)?.locale.languageCode == 'en';
    final m = Motion.of(context);
    final p = context.palette;

    Widget seg(String label, String semantic, bool selected, Locale locale) => Semantics(
          button: true,
          selected: selected,
          label: semantic,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: selected
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    _switch(context, locale);
                  },
            child: SizedBox(
              width: _segWidth,
              height: _segHeight,
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: m.normal,
                  curve: MotionTokens.enter,
                  style: TextStyle(
                    fontFamily: kFontFamily,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? (onHero ? p.heroMid : p.onPrimary)
                        : (onHero ? p.heroTagline : p.muted),
                  ),
                  child: Text(label),
                ),
              ),
            ),
          ),
        );

    // The selected pill sits behind the two labels and slides to the chosen one.
    return InsetBox(
      fill: onHero ? p.heroScrim : null,
      padding: const EdgeInsets.all(3),
      radius: 18,
      child: SizedBox(
        width: _segWidth * 2,
        height: _segHeight,
        child: Stack(children: [
          AnimatedAlign(
            duration: m.normal,
            curve: MotionTokens.enter,
            alignment: isEn ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(
              key: const ValueKey('lang-pill'),
              width: _segWidth,
              height: _segHeight,
              decoration: BoxDecoration(
                color: onHero ? p.onHero : p.primary,
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            seg('বাং', 'বাংলা', !isEn, const Locale('bn')),
            seg('EN', 'English', isEn, const Locale('en')),
          ]),
        ]),
      ),
    );
  }
}
