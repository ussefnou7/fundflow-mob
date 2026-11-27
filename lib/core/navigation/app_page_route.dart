import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Keeps the platform-native transition (including iOS edge-back) while
/// giving every pushed app page the same concise timing.
class AppPageRoute<T> extends MaterialPageRoute<T> {
  AppPageRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration => AppMotion.enter;

  @override
  Duration get reverseTransitionDuration => AppMotion.expand;
}
