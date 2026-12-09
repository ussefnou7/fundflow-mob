import 'package:flutter/material.dart';

import '../interaction/app_feedback.dart';
import '../theme/app_theme.dart';

/// The standard page container for screens whose data can be refreshed.
///
/// Keeping [AlwaysScrollableScrollPhysics] here makes pull-to-refresh work
/// even when the page content is shorter than the viewport.
class AppRefreshPage extends StatelessWidget {
  const AppRefreshPage({
    super.key,
    required this.onRefresh,
    required this.children,
    this.padding = const EdgeInsets.all(AppSpace.md),
    this.buildAll = false,
  });

  final RefreshCallback onRefresh;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  /// Builds every child up front, so a deep child can be scrolled to.
  final bool buildAll;

  @override
  Widget build(BuildContext context) {
    final resolvedPadding = padding.resolve(Directionality.of(context));
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return RefreshIndicator(
      onRefresh: () => AppFeedback.refresh(onRefresh),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        cacheExtent: buildAll ? 100000 : null,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: resolvedPadding.copyWith(
          bottom: resolvedPadding.bottom + keyboardInset,
        ),
        children: children,
      ),
    );
  }
}
