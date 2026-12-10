import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Every colour and style B elevation value of one theme. Screens and widgets read the current
/// one with `context.palette`; no widget outside lib/core holds a colour of its own.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.text,
    required this.muted,
    required this.danger,
    required this.onDanger,
    required this.warning,
    required this.placeholder,
    required this.label,
    required this.fieldFill,
    required this.fieldFillFocused,
    required this.insetShadow,
    required this.wellEdge,
    required this.cardTop,
    required this.cardBottom,
    required this.cardShadow,
    required this.topHighlight,
    required this.circleFill,
    required this.raisedShadow,
    required this.primaryPressed,
    required this.primaryShadow,
    required this.dangerGlow,
    required this.barrier,
    required this.heroTop,
    required this.heroMid,
    required this.heroEnd,
    required this.onHero,
    required this.heroTagline,
    required this.heroScrim,
    required this.heroTile,
    required this.overlayStyle,
  });

  final Brightness brightness;
  final Color bg;
  final Color surface;

  /// Pills, avatars and tinted chips.
  final Color surface2;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color text;
  final Color muted;
  final Color danger;

  /// Text on a danger-filled button.
  final Color onDanger;
  final Color warning;

  // ── Fields / inset wells ──
  final Color placeholder;

  /// The label above a field.
  final Color label;
  final Color fieldFill;
  final Color fieldFillFocused;

  /// The inner shadow of a well (CSS `inset`).
  final BoxShadow insetShadow;

  /// A faint lower lip that closes a small well's bottom edge against the card.
  final BoxShadow wellEdge;

  // ── Cards ──
  final Color cardTop;
  final Color cardBottom;
  final List<BoxShadow> cardShadow;

  /// The 1px inner top highlight of a card; null when the theme has none.
  final BoxShadow? topHighlight;

  // ── Round buttons ──
  final Color circleFill;
  final List<BoxShadow> raisedShadow;

  // ── Buttons ──
  final Color primaryPressed;
  final List<BoxShadow> primaryShadow;

  /// Glow under a danger confirm button.
  final Color dangerGlow;

  /// The dimmed backdrop behind dialogs and sheets.
  final Color barrier;

  // ── Auth hero (coloured header) ──
  final Color heroTop;
  final Color heroMid;

  /// Where the hero gradient fades out: the page background.
  final Color heroEnd;

  /// Title and icons on the hero.
  final Color onHero;
  final Color heroTagline;

  /// Translucent dark backing for the toggles and the back button on the hero.
  final Color heroScrim;

  /// Translucent logo tile on the hero.
  final Color heroTile;

  /// Status and navigation bar colours and icon brightness.
  final SystemUiOverlayStyle overlayStyle;

  bool get isDark => brightness == Brightness.dark;

  LinearGradient get cardGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [cardTop, cardBottom],
      );

  /// Design B1, dark.
  static const dark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0B0F1A),
    surface: Color(0xFF121829),
    surface2: Color(0xFF1B2338),
    border: Color(0xFF2F3955),
    primary: Color(0xFF2DD4BF),
    onPrimary: Color(0xFF04201C),
    text: Color(0xFFE7EAF2),
    muted: Color(0xFF9AA3B8),
    danger: Color(0xFFFF9B9B),
    onDanger: Color(0xFF2A0909),
    warning: Color(0xFFFCD34D),
    placeholder: Color(0xFF6B7590),
    label: Color(0xFFC9CFDD),
    fieldFill: Color(0xFF161D30),
    fieldFillFocused: Color(0xFF1B2438),
    // CSS `inset 0 2px 4px rgba(0,0,0,.35)`.
    insetShadow: BoxShadow(color: Color(0x59000000), offset: Offset(0, 2), blurRadius: 4),
    // CSS `inset 0 -1px 0 rgba(255,255,255,.05)`.
    wellEdge: BoxShadow(color: Color(0x0DFFFFFF), offset: Offset(0, -1)),
    cardTop: Color(0xFF1A2236),
    cardBottom: Color(0xFF141B2D),
    // CSS `0 18px 30px -12px rgba(0,0,0,.8)`.
    cardShadow: [BoxShadow(color: Color(0xCC000000), offset: Offset(0, 18), blurRadius: 30, spreadRadius: -12)],
    // CSS `inset 0 1px 0 rgba(255,255,255,.06)`.
    topHighlight: BoxShadow(color: Color(0x0FFFFFFF), offset: Offset(0, 1)),
    circleFill: Color(0xFF1A2236),
    raisedShadow: [BoxShadow(color: Color(0xCC000000), offset: Offset(0, 8), blurRadius: 16, spreadRadius: -6)],
    primaryPressed: Color(0xFF22B5A3),
    // CSS `0 8px 20px -8px rgba(45,212,191,.6)`.
    primaryShadow: [BoxShadow(color: Color(0x992DD4BF), offset: Offset(0, 8), blurRadius: 20, spreadRadius: -8)],
    dangerGlow: Color(0x99FF9B9B),
    barrier: Color(0xB3060912),
    heroTop: Color(0xFF14B8A6),
    heroMid: Color(0xFF0F766E),
    heroEnd: Color(0xFF0B0F1A),
    onHero: Color(0xFFFFFFFF),
    heroTagline: Color(0xFFCCFBF1),
    heroScrim: Color(0x40000000),
    heroTile: Color(0x26FFFFFF),
    overlayStyle: SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF0B0F1A),
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Color(0x00000000),
    ),
  );

  /// Style B translated to light.
  static const light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4F6FB),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE9EDF5),
    border: Color(0xFFE2E8F0),
    primary: Color(0xFF0D9488),
    onPrimary: Color(0xFFFFFFFF),
    text: Color(0xFF0F172A),
    muted: Color(0xFF64748B),
    danger: Color(0xFFDC2626),
    onDanger: Color(0xFFFFFFFF),
    warning: Color(0xFFB45309),
    placeholder: Color(0xFF94A3B8),
    label: Color(0xFF334155),
    fieldFill: Color(0xFFEEF1F7),
    fieldFillFocused: Color(0xFFFFFFFF),
    // CSS `inset 0 1px 2px rgba(15,23,42,.08)`.
    insetShadow: BoxShadow(color: Color(0x140F172A), offset: Offset(0, 1), blurRadius: 2),
    // CSS `inset 0 -1px 0 rgba(255,255,255,.9)`.
    wellEdge: BoxShadow(color: Color(0xE6FFFFFF), offset: Offset(0, -1)),
    cardTop: Color(0xFFFFFFFF),
    cardBottom: Color(0xFFF8FAFD),
    // CSS `0 12px 24px -10px rgba(15,23,42,.18), 0 1px 2px rgba(15,23,42,.06)`.
    cardShadow: [
      BoxShadow(color: Color(0x2E0F172A), offset: Offset(0, 12), blurRadius: 24, spreadRadius: -10),
      BoxShadow(color: Color(0x0F0F172A), offset: Offset(0, 1), blurRadius: 2),
    ],
    topHighlight: null,
    circleFill: Color(0xFFE9EDF5),
    raisedShadow: [
      BoxShadow(color: Color(0x240F172A), offset: Offset(0, 6), blurRadius: 14, spreadRadius: -6),
      BoxShadow(color: Color(0x0F0F172A), offset: Offset(0, 1), blurRadius: 2),
    ],
    primaryPressed: Color(0xFF0F766E),
    // CSS `0 8px 20px -8px rgba(13,148,136,.45)`.
    primaryShadow: [BoxShadow(color: Color(0x730D9488), offset: Offset(0, 8), blurRadius: 20, spreadRadius: -8)],
    dangerGlow: Color(0x66DC2626),
    barrier: Color(0x660F172A),
    heroTop: Color(0xFF14B8A6),
    heroMid: Color(0xFF0F766E),
    heroEnd: Color(0xFFF4F6FB),
    onHero: Color(0xFFFFFFFF),
    heroTagline: Color(0xFFCCFBF1),
    heroScrim: Color(0x40000000),
    heroTile: Color(0x26FFFFFF),
    overlayStyle: SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFFF4F6FB),
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: Color(0x00000000),
    ),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<BoxShadow> l(List<BoxShadow> a, List<BoxShadow> b) => BoxShadow.lerpList(a, b, t)!;
    final near = t < 0.5 ? this : other;
    return AppPalette(
      brightness: near.brightness,
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      surface2: c(surface2, other.surface2),
      border: c(border, other.border),
      primary: c(primary, other.primary),
      onPrimary: c(onPrimary, other.onPrimary),
      text: c(text, other.text),
      muted: c(muted, other.muted),
      danger: c(danger, other.danger),
      onDanger: c(onDanger, other.onDanger),
      warning: c(warning, other.warning),
      placeholder: c(placeholder, other.placeholder),
      label: c(label, other.label),
      fieldFill: c(fieldFill, other.fieldFill),
      fieldFillFocused: c(fieldFillFocused, other.fieldFillFocused),
      insetShadow: BoxShadow.lerp(insetShadow, other.insetShadow, t)!,
      wellEdge: BoxShadow.lerp(wellEdge, other.wellEdge, t)!,
      cardTop: c(cardTop, other.cardTop),
      cardBottom: c(cardBottom, other.cardBottom),
      cardShadow: l(cardShadow, other.cardShadow),
      topHighlight: BoxShadow.lerp(topHighlight, other.topHighlight, t),
      circleFill: c(circleFill, other.circleFill),
      raisedShadow: l(raisedShadow, other.raisedShadow),
      primaryPressed: c(primaryPressed, other.primaryPressed),
      primaryShadow: l(primaryShadow, other.primaryShadow),
      dangerGlow: c(dangerGlow, other.dangerGlow),
      barrier: c(barrier, other.barrier),
      heroTop: c(heroTop, other.heroTop),
      heroMid: c(heroMid, other.heroMid),
      heroEnd: c(heroEnd, other.heroEnd),
      onHero: c(onHero, other.onHero),
      heroTagline: c(heroTagline, other.heroTagline),
      heroScrim: c(heroScrim, other.heroScrim),
      heroTile: c(heroTile, other.heroTile),
      overlayStyle: near.overlayStyle,
    );
  }
}

extension PaletteContext on BuildContext {
  /// The current theme's palette (dark when the theme has none, e.g. a bare test app).
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
