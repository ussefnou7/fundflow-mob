import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The plain white surface with a hairline border that summaries, documents
/// and record lists share, so every screen's cards look the same.
BoxDecoration appPanelDecoration(AppTokens tokens) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(AppRadius.lg),
  border: Border.all(color: tokens.line),
);
