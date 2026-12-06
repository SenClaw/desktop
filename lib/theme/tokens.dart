import 'package:flutter/material.dart';

/// SenClaw Console — Ant Design (v5) flavored design tokens.
///
/// This retones the app to match the original antd-based web UI:
/// `colorPrimary: #5BBFE8`, antd dark base `#0D0D1F`, antd radii / control
/// heights / neutral palette. It's a theme layer over Material (the abandoned
/// `ant_design_flutter` pub package only ships a Button), so every existing
/// widget inherits the Ant Design look without a heavyweight dependency.
class AppTokens {
  AppTokens._();

  // ── Brand / accent (antd ConfigProvider tokens from the web app) ────────
  static const Color brand = Color(0xFF5BBFE8); // colorPrimary
  static const Color brandAlt = Color(0xFF722ED1); // antd purple-6
  static const Color cyan = Color(0xFF13C2C2); // antd cyan-6
  static const Color success = Color(0xFF52C41A); // antd green-6
  static const Color warning = Color(0xFFFAAD14); // antd gold-6
  static const Color danger = Color(0xFFFF4D4F); // antd red-5

  // ── Spacing scale (antd 8px base, 4px steps) ────────────────────────────
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;

  // ── Radius (antd: borderRadiusSM 4 / base 6 / LG 8) ─────────────────────
  static const double rSm = 4;
  static const double rMd = 6;
  static const double rLg = 8;
  static const double rXl = 12;
  static const double rTable = 10;
  static const double rInput = 7;
  static const double rFull = 999;

  // ── Control sizing (antd controlHeight = 32) ────────────────────────────
  static const double controlHeight = 32;

  // ── Layout ─────────────────────────────────────────────────────────────
  static const double railWidth = 72;
  static const double sidebarWidth = 264;
  static const double dockMinWidth = 320;
  static const double dockDefaultWidth = 360;
  static const double titleBarHeight = 38;

  // antd default font stack (no bundled font; resolved in AppTheme fallback).
  static const String fontUi = 'AntUi';
  static const String fontMono = 'SFMono-Regular';
}

/// Resolved per-brightness color roles, mapped to antd v5 neutral tokens.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color sidebar;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color bubbleUser;
  final Color bubbleAgent;

  /// Card sitting on a [surface] (nested card, settings group on a card).
  final Color surfaceRaised;

  /// Text/icon on an accent-filled control.
  final Color onAccent;

  /// Background of a log/terminal-like view.
  final Color logBg;

  /// Semantic status foregrounds (pill text, dot, danger button text). Their
  /// soft backgrounds are these colors at low alpha.
  final Color success;
  final Color danger;
  final Color warning;
  final Color cyan;
  final Color purple;

  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.sidebar,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.bubbleUser,
    required this.bubbleAgent,
    required this.surfaceRaised,
    required this.onAccent,
    required this.logBg,
    required this.success,
    required this.danger,
    required this.warning,
    required this.cyan,
    required this.purple,
  });

  // Dark = antd darkAlgorithm with the web's custom bg (#0D0D1F) + 85/65/45%
  // white text and ~5% white borders/containers.
  static const AppColors dark = AppColors(
    bg: Color(0xFF0D0D1F),
    surface: Color(0xFF17182B),
    surfaceAlt: Color(0xFF20223A),
    sidebar: Color(0xFF0A0A17),
    border: Color(0x14FFFFFF), // ~8% white
    borderStrong: Color(0x2EFFFFFF),
    textPrimary: Color(0xD9FFFFFF), // 85%
    textSecondary: Color(0xA6FFFFFF), // 65%
    textMuted: Color(0x73FFFFFF), // 45%
    accent: AppTokens.brand,
    accentSoft: Color(0x265BBFE8),
    bubbleUser: Color(0xFF15324A),
    bubbleAgent: Color(0xFF17182B),
    surfaceRaised: Color(0xFF1D1E36),
    onAccent: Color(0xFF0A0A17),
    logBg: Color(0xFF0A0A17),
    success: Color(0xFF95DE64),
    danger: Color(0xFFFF9C99),
    warning: Color(0xFFFFC53D),
    cyan: Color(0xFF5CDBD3),
    purple: Color(0xFFC9A3F2),
  );

  // Light = antd defaultAlgorithm: bgBase #F0F2F5, container #fff, split #f0f0f0.
  static const AppColors light = AppColors(
    bg: Color(0xFFF0F2F5),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFFAFAFA),
    sidebar: Color(0xFFFFFFFF),
    border: Color(0xFFF0F0F0),
    borderStrong: Color(0xFFD9D9D9),
    textPrimary: Color(0xE6000000), // 88%
    textSecondary: Color(0xA6000000), // 65%
    textMuted: Color(0x73000000), // 45%
    accent: AppTokens.brand,
    accentSoft: Color(0x1A5BBFE8),
    bubbleUser: Color(0xFFE6F4FB),
    bubbleAgent: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFAFAFA),
    onAccent: Color(0xFF0A0A17),
    logBg: Color(0xFFF5F6F8),
    success: Color(0xFF389E0D),
    danger: Color(0xFFCF1322),
    warning: Color(0xFFD48806),
    cyan: Color(0xFF08979C),
    purple: Color(0xFF722ED1),
  );

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? sidebar,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? bubbleUser,
    Color? bubbleAgent,
    Color? surfaceRaised,
    Color? onAccent,
    Color? logBg,
    Color? success,
    Color? danger,
    Color? warning,
    Color? cyan,
    Color? purple,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      sidebar: sidebar ?? this.sidebar,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      bubbleUser: bubbleUser ?? this.bubbleUser,
      bubbleAgent: bubbleAgent ?? this.bubbleAgent,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      onAccent: onAccent ?? this.onAccent,
      logBg: logBg ?? this.logBg,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      cyan: cyan ?? this.cyan,
      purple: purple ?? this.purple,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      bubbleUser: Color.lerp(bubbleUser, other.bubbleUser, t)!,
      bubbleAgent: Color.lerp(bubbleAgent, other.bubbleAgent, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      logBg: Color.lerp(logBg, other.logBg, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
    );
  }
}

/// Convenience accessor: `context.colors.surface`.
extension AppColorsX on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.dark;
}
