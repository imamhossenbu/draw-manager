import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'surfaces.dart';

/// Design B1 colours (dark only in phase 1).
class AppColors {
  static const bg = Color(0xFF0B0F1A);
  static const surface = Color(0xFF121829);
  static const surface2 = Color(0xFF1B2338);
  static const border = Color(0xFF2F3955);
  static const primary = Color(0xFF2DD4BF);
  static const onPrimary = Color(0xFF04201C);
  static const text = Color(0xFFE7EAF2);
  static const muted = Color(0xFF9AA3B8);
  static const danger = Color(0xFFFF9B9B);
  static const warning = Color(0xFFFCD34D);
}

const kFontFamily = 'NotoSansBengali';

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    // Every slot is set so no stock purple/blue Material colour can leak through.
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.surface2,
      onPrimaryContainer: AppColors.primary,
      secondary: AppColors.primary,
      onSecondary: AppColors.onPrimary,
      secondaryContainer: AppColors.surface2,
      onSecondaryContainer: AppColors.text,
      tertiary: AppColors.warning,
      onTertiary: AppColors.bg,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      onSurfaceVariant: AppColors.muted,
      surfaceContainerLowest: AppColors.bg,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.surface,
      surfaceContainerHigh: AppColors.surface2,
      surfaceContainerHighest: AppColors.surface2,
      surfaceTint: Colors.transparent,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
      error: AppColors.danger,
      onError: AppColors.bg,
      inverseSurface: AppColors.surface2,
      onInverseSurface: AppColors.text,
      inversePrimary: AppColors.primary,
      shadow: Colors.black,
      scrim: Colors.black,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: kFontFamily,
  );
  final text = base.textTheme.apply(
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
    fontFamily: kFontFamily,
  );
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 19),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: AppSurfaces.fieldBorder(),
      enabledBorder: AppSurfaces.fieldBorder(),
      disabledBorder: AppSurfaces.fieldBorder(),
      focusedBorder: AppSurfaces.fieldBorder(focused: true),
      errorBorder: AppSurfaces.fieldBorder(error: true),
      focusedErrorBorder: AppSurfaces.fieldBorder(focused: true, error: true),
      labelStyle: const TextStyle(color: AppColors.muted),
      floatingLabelStyle: const TextStyle(color: AppColors.primary),
      hintStyle: const TextStyle(color: AppSurfaces.placeholder),
      errorStyle: const TextStyle(color: AppColors.danger, fontSize: 12, height: 1.4),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.primary,
      selectionColor: AppColors.primary.withValues(alpha: 0.35),
      selectionHandleColor: AppColors.primary,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.muted, fontSize: 15, height: 1.55),
      barrierColor: const Color(0xB3060912),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      modalBackgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      dragHandleColor: AppColors.border,
      modalBarrierColor: Color(0xB3060912),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppSurfaces.cardTop,
        borderRadius: BorderRadius.circular(10),
        boxShadow: AppSurfaces.raisedShadow,
      ),
      textStyle: const TextStyle(fontFamily: kFontFamily, color: AppColors.text, fontSize: 13),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.text,
        disabledForegroundColor: AppColors.muted.withValues(alpha: 0.5),
        highlightColor: AppColors.primary.withValues(alpha: 0.12),
      ),
    ),
    iconTheme: const IconThemeData(color: AppColors.text),
    popupMenuTheme: PopupMenuThemeData(
      color: AppSurfaces.cardTop,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // Style B buttons: the fill, glow, inset well and press scale come from the backgroundBuilder,
    // so the Material itself stays transparent and the ink overlay is off.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        foregroundColor: AppColors.onPrimary,
        disabledForegroundColor: AppColors.muted,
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
        foregroundColor: AppColors.text,
        disabledForegroundColor: AppColors.muted,
        overlayColor: Colors.transparent,
        minimumSize: const Size.fromHeight(50),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 15),
        backgroundBuilder: AppSurfaces.secondaryButton,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.primary),
    ),
    cardTheme: CardThemeData(
      color: AppSurfaces.cardTop,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
      refreshBackgroundColor: AppColors.surface2,
      circularTrackColor: Colors.transparent,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.onPrimary,
      unselectedLabelColor: AppColors.muted,
      dividerColor: Colors.transparent,
      indicatorColor: AppColors.primary,
    ),
    splashColor: AppColors.primary.withValues(alpha: 0.08),
    highlightColor: AppColors.primary.withValues(alpha: 0.06),
  );
}
