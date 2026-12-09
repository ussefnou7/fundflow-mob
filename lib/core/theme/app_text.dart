import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The app's one type scale. Screens pick a role, never a raw font size, so
/// every screen reads with the same rhythm.
@immutable
class AppTypography {
  const AppTypography._(this._tokens);

  final AppTokens _tokens;

  static const tabular = [FontFeature.tabularFigures()];

  /// A screen's title in its title card.
  TextStyle get screenTitle => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 18,
    height: 1.35,
    fontWeight: FontWeight.w800,
    color: _tokens.brandStrong,
  );

  /// A section or sheet heading.
  TextStyle get section => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w800,
    color: _tokens.ink,
  );

  TextStyle get body => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 14,
    height: 1.55,
    fontWeight: FontWeight.w500,
    color: _tokens.ink,
  );

  /// Field labels, tab labels, small headings.
  TextStyle get label => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 12.5,
    height: 1.35,
    fontWeight: FontWeight.w700,
    color: _tokens.muted,
  );

  /// Secondary lines under a title or a value.
  TextStyle get caption => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 11.5,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: _tokens.muted,
  );

  /// A figure in a card or a cell: aligned digits so columns line up.
  TextStyle get number => TextStyle(
    fontFamily: 'Cairo',
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w800,
    color: _tokens.ink,
    fontFeatures: tabular,
  );

  /// The large figure of a hero card.
  TextStyle get display => const TextStyle(
    fontFamily: 'Cairo',
    fontSize: 36,
    height: 1.25,
    fontWeight: FontWeight.w800,
    letterSpacing: -1,
    fontFeatures: tabular,
  );
}

extension AppTypographyContext on BuildContext {
  AppTypography get text => AppTypography._(tokens);
}

/// The meaning of a figure or a message, mapped to the shared status colours.
enum AppTone { brand, neutral, success, warning, danger, info, snag }

extension AppToneColors on AppTone {
  Color foreground(AppTokens tokens) => switch (this) {
    AppTone.brand => tokens.brand,
    AppTone.neutral => tokens.ink,
    AppTone.success => AppTokens.success,
    AppTone.warning => AppTokens.warning,
    AppTone.danger => AppTokens.danger,
    AppTone.info => AppTokens.info,
    AppTone.snag => AppTokens.snag,
  };

  Color background(AppTokens tokens) => switch (this) {
    AppTone.brand => tokens.wash,
    AppTone.neutral => tokens.sunken,
    AppTone.success => AppTokens.successTint,
    AppTone.warning => AppTokens.warningTint,
    AppTone.danger => AppTokens.dangerTint,
    AppTone.info => AppTokens.infoTint,
    AppTone.snag => AppTokens.snagTint,
  };

  /// The same meaning, readable on the dark brand gradient of a hero card.
  Color get onDark => switch (this) {
    AppTone.brand || AppTone.neutral => const Color(0xB8FFFFFF),
    AppTone.success => const Color(0xFF8FE0B4),
    AppTone.warning => const Color(0xFFF5C38A),
    AppTone.danger || AppTone.snag => const Color(0xFFFFA8A0),
    AppTone.info => const Color(0xFFB9D3F5),
  };
}
