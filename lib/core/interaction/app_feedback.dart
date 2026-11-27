import 'package:flutter/services.dart';

/// The app's restrained haptic vocabulary. Keeping it here prevents financial
/// actions from accumulating inconsistent vibration patterns screen by screen.
abstract final class AppFeedback {
  static Future<void> refresh(Future<void> Function() action) {
    HapticFeedback.selectionClick();
    return action();
  }

  static void success() => HapticFeedback.lightImpact();

  static void error() => HapticFeedback.heavyImpact();
}
