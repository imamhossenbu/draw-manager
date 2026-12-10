import 'package:flutter/material.dart';

import 'surfaces.dart';

export 'motion.dart';
export 'palette.dart';

const kFontFamily = 'AnekBangla';

/// The app theme for [p] ([AppPalette.dark] or [AppPalette.light]); the palette rides along as a
/// ThemeExtension so widgets read it with `context.palette`.
ThemeData buildTheme([AppPalette p = AppPalette.dark]) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    extensions: [p],
    // Every slot is set so no stock purple/blue Material colour can leak through.
    colorScheme: ColorScheme(
      brightness: p.brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: p.surface2,
      onPrimaryContainer: p.primary,
      secondary: p.primary,
      onSecondary: p.onPrimary,
      secondaryContainer: p.surface2,
      onSecondaryContainer: p.text,
      tertiary: p.warning,
      onTertiary: p.isDark ? p.bg : Colors.white,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.muted,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surface2,
      surfaceContainerHighest: p.surface2,
      surfaceTint: Colors.transparent,
      outline: p.border,
      outlineVariant: p.border,
      error: p.danger,
      onError: p.onDanger,
      inverseSurface: p.surface2,
      onInverseSurface: p.text,
      inversePrimary: p.primary,
      shadow: p.isDark ? Colors.black : p.text,
      scrim: Colors.black,
    ),
    scaffoldBackgroundColor: p.bg,
    fontFamily: kFontFamily,
  );
  final text = base.textTheme.apply(
    bodyColor: p.text,
    displayColor: p.text,
    fontFamily: kFontFamily,
  );
  return base.copyWith(
    extensions: [p],
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 19),
      systemOverlayStyle: p.overlayStyle,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: AppSurfaces.fieldBorder(p),
      enabledBorder: AppSurfaces.fieldBorder(p),
      disabledBorder: AppSurfaces.fieldBorder(p),
      focusedBorder: AppSurfaces.fieldBorder(p, focused: true),
      errorBorder: AppSurfaces.fieldBorder(p, error: true),
      focusedErrorBorder: AppSurfaces.fieldBorder(p, focused: true, error: true),
      labelStyle: TextStyle(color: p.muted),
      floatingLabelStyle: TextStyle(color: p.primary),
      hintStyle: TextStyle(color: p.placeholder),
      errorStyle: TextStyle(color: p.danger, fontSize: 12, height: 1.4),
      prefixIconColor: p.muted,
      suffixIconColor: p.muted,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.primary,
      selectionColor: p.primary.withValues(alpha: 0.35),
      selectionHandleColor: p.primary,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      contentTextStyle: text.bodyMedium?.copyWith(color: p.muted, fontSize: 15, height: 1.55),
      barrierColor: p.barrier,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      modalBackgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      dragHandleColor: p.border,
      modalBarrierColor: p.barrier,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.cardTop,
        borderRadius: BorderRadius.circular(10),
        boxShadow: p.raisedShadow,
      ),
      textStyle: TextStyle(fontFamily: kFontFamily, color: p.text, fontSize: 13),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: p.text,
        disabledForegroundColor: p.muted.withValues(alpha: 0.5),
        highlightColor: p.primary.withValues(alpha: 0.12),
      ),
    ),
    iconTheme: IconThemeData(color: p.text),
    popupMenuTheme: PopupMenuThemeData(
      color: p.cardTop,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // Style B buttons: the fill, glow, inset well and press scale come from the backgroundBuilder,
    // so the Material itself stays transparent and the ink overlay is off.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        foregroundColor: p.onPrimary,
        disabledForegroundColor: p.muted,
        overlayColor: Colors.transparent,
        elevation: 0,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 16),
        backgroundBuilder: AppSurfaces.primaryButton(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: p.text,
        disabledForegroundColor: p.muted,
        overlayColor: Colors.transparent,
        minimumSize: const Size.fromHeight(50),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 15),
        backgroundBuilder: AppSurfaces.secondaryButton,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.primary),
    ),
    cardTheme: CardThemeData(
      color: p.cardTop,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
    ),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.primary,
      refreshBackgroundColor: p.surface2,
      circularTrackColor: Colors.transparent,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.onPrimary,
      unselectedLabelColor: p.muted,
      dividerColor: Colors.transparent,
      indicatorColor: p.primary,
    ),
    splashColor: p.primary.withValues(alpha: 0.08),
    highlightColor: p.primary.withValues(alpha: 0.06),
  );
}
