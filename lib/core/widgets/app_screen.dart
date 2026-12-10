import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../network/app_error_text.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_press_scale.dart';
import 'app_refresh_page.dart';
import 'app_table.dart';

/// A main action under the hero (add, request, transfer…).
class AppQuickAction {
  const AppQuickAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  /// The one action filled with the brand.
  final bool primary;
}

/// A tab over the screen's tables, with an optional count waiting on the user.
class AppTab<T> {
  const AppTab(this.value, this.label, {this.count = 0});

  final T value;
  final String label;
  final int count;
}

/// The one screen frame. The workspace bar above it (menu | company | bell,
/// with back on inner pages) belongs to the shell; this lays out everything
/// under it in a fixed order and owns refresh, the first-load error and the
/// keyboard inset:
///
/// title card → hero → quick actions → tabs → inline error → body.
class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.title,
    required this.onRefresh,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.backTooltip = 'رجوع',
    this.notice,
    this.hero,
    this.quickActions = const [],
    this.actionsPanel,
    this.tabs,
    this.error,
    this.onRetry,
    this.body = const [],
    this.buildAll = false,
  });

  final String title;
  final String? subtitle;

  /// Up to two icon buttons at the end of the title card.
  final List<Widget> actions;

  /// For a record opened inside a screen (not a shell page): a small back
  /// arrow at the start of the title row.
  final VoidCallback? onBack;
  final String backTooltip;
  final RefreshCallback onRefresh;

  /// A short notice above the hero, such as «آخر بيانات محفوظة».
  final Widget? notice;

  /// Usually an [AppHero], or an [AppHeroPlaceholder] while loading.
  final Widget? hero;
  final List<AppQuickAction> quickActions;

  /// Shown under the quick actions, such as a panel one of them opens.
  final Widget? actionsPanel;

  /// Usually [AppTabs]; omitted when the screen has one table.
  final Widget? tabs;

  /// A failure to show. With no [hero] content yet it replaces everything
  /// under the title; otherwise it shows above the body.
  final Object? error;
  final VoidCallback? onRetry;
  final List<Widget> body;

  /// Builds the whole page up front (see [AppRefreshPage.buildAll]).
  final bool buildAll;

  @override
  Widget build(BuildContext context) {
    final hero = this.hero;
    final blocking = error != null && hero == null;
    return AppRefreshPage(
      onRefresh: onRefresh,
      buildAll: buildAll,
      children: [
        AppScreenTitle(
          title: title,
          subtitle: subtitle,
          actions: actions,
          onBack: onBack,
          backTooltip: backTooltip,
        ),
        const SizedBox(height: AppSpace.sm),
        if (blocking)
          AppErrorPanel(error: error, onRetry: onRetry ?? onRefresh)
        else ...[
          if (notice != null) ...[notice!, const SizedBox(height: 10)],
          if (hero != null) ...[
            AnimatedSwitcher(
              duration: AppMotion.duration(context, AppMotion.enter),
              switchInCurve: AppMotion.curve,
              child: hero,
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          if (quickActions.isNotEmpty) ...[
            AppQuickActions(actions: quickActions),
            ?actionsPanel,
            const SizedBox(height: AppSpace.lg),
          ] else if (hero != null)
            const SizedBox(height: AppSpace.xs),
          if (tabs != null) ...[tabs!, const SizedBox(height: 10)],
          if (error != null) ...[
            AppErrorPanel(error: error, onRetry: onRetry ?? onRefresh),
            const SizedBox(height: 10),
          ],
          ...body,
        ],
      ],
    );
  }
}

/// The screen's title card: a slim white card with the title, an optional
/// subtitle and up to two actions.
class AppScreenTitle extends StatelessWidget {
  const AppScreenTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.backTooltip = 'رجوع',
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// A small back arrow inside the row, never a row of its own.
  final VoidCallback? onBack;
  final String backTooltip;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsetsDirectional.fromSTEB(
        onBack == null ? AppSpace.md : AppSpace.xs,
        AppSpace.xs,
        AppSpace.xs,
        AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: tokens.line),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: [
          BoxShadow(
            color: tokens.brandStrong.withValues(alpha: .035),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            IconButton(
              tooltip: backTooltip,
              onPressed: onBack,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: tokens.sunken,
                minimumSize: const Size(36, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              icon: Icon(LucideIcons.arrowRight, size: 18, color: tokens.ink),
            ),
            const SizedBox(width: AppSpace.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.screenTitle,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption,
                  ),
              ],
            ),
          ),
          for (final action in actions.take(2)) ...[
            const SizedBox(width: AppSpace.xxs),
            action,
          ],
          if (actions.isEmpty) const SizedBox(width: AppSpace.xs),
        ],
      ),
    );
  }
}

/// The quick actions in one row; the primary one is filled with the brand.
class AppQuickActions extends StatelessWidget {
  const AppQuickActions({super.key, required this.actions});

  final List<AppQuickAction> actions;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < actions.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(child: AppActionTile(action: actions[i])),
      ],
    ],
  );
}

class AppActionTile extends StatelessWidget {
  const AppActionTile({super.key, required this.action});

  final AppQuickAction action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final primary = action.primary;
    final onTap = action.onTap;
    final radius = BorderRadius.circular(AppRadius.xl);
    return AppPressScale(
      enabled: onTap != null,
      scale: .97,
      child: Material(
        color: primary ? tokens.brand : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: primary ? BorderSide.none : BorderSide(color: tokens.line),
        ),
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: primary
                        ? Colors.white.withValues(alpha: .14)
                        : tokens.wash,
                    borderRadius: BorderRadius.circular(AppRadius.lg - 1),
                  ),
                  child: Icon(
                    action.icon,
                    size: 20,
                    color: primary ? Colors.white : tokens.brand,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.label.copyWith(
                    fontSize: 12,
                    color: primary ? Colors.white : tokens.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented tabs over a screen's tables. Up to four share the width; more
/// scroll sideways so no label is ever cut.
class AppTabs<T> extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.value,
    required this.tabs,
    required this.onChanged,
  });

  final T value;
  final List<AppTab<T>> tabs;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final scrolls = tabs.length > 4;
    Widget tabFor(AppTab<T> tab) {
      final selected = tab.value == value;
      return AnimatedContainer(
        duration: AppMotion.duration(context, AppMotion.feedback),
        curve: AppMotion.curve,
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md + 2),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: tokens.brandStrong.withValues(alpha: .12),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: selected
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onChanged(tab.value);
                  },
            borderRadius: BorderRadius.circular(AppRadius.md + 2),
            child: Container(
              height: 40,
              padding: scrolls
                  ? const EdgeInsets.symmetric(horizontal: 14)
                  : EdgeInsets.zero,
              child: Row(
                mainAxisSize: scrolls ? MainAxisSize.min : MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: scrolls
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: context.text.label.copyWith(
                        fontSize: 13,
                        color: selected ? tokens.ink : tokens.muted,
                      ),
                    ),
                  ),
                  if (tab.count > 0) ...[
                    const SizedBox(width: 6),
                    AppCountBadge(count: tab.count),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tokens.ink.withValues(alpha: .06),
          tokens.canvas,
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg + 1),
      ),
      child: scrolls
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tab in tabs) ...[
                    tabFor(tab),
                    const SizedBox(width: 2),
                  ],
                ],
              ),
            )
          : Row(
              children: [
                for (final tab in tabs)
                  // Long labels get more room, so four tabs fit uncut.
                  Expanded(
                    flex:
                        (tab.label.length < 6 ? 6 : tab.label.length) +
                        (tab.count > 0 ? 3 : 0),
                    child: tabFor(tab),
                  ),
              ],
            ),
    );
  }
}

class AppCountBadge extends StatelessWidget {
  const AppCountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18),
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.tokens.brand,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        height: 1.1,
        fontFeatures: AppTypography.tabular,
      ),
    ),
  );
}

/// A failed load with a retry, in words the user can read.
class AppErrorPanel extends StatelessWidget {
  const AppErrorPanel({super.key, required this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppTokens.danger.withValues(alpha: .18)),
    ),
    child: AppEmptyState(
      icon: LucideIcons.cloudAlert,
      title: 'تعذّر تحميل البيانات',
      message: appErrorText(error),
      error: true,
      action: onRetry == null
          ? null
          : FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: 17),
              label: const Text('إعادة المحاولة'),
            ),
    ),
  );
}

/// A short informational note (not an error) in its tone, with an optional
/// bold [title] over the message and one [action] under it.
class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.message,
    this.icon = LucideIcons.info,
    this.tone = AppTone.info,
    this.title,
    this.action,
  });

  final String message;
  final IconData icon;
  final AppTone tone;
  final String? title;

  /// A button for what the note asks, such as «تسجيل» or «فتح الإعدادات».
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = tone.foreground(tokens);
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: tone.background(tokens),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: .22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        style: context.text.label.copyWith(color: color),
                      ),
                    Text(
                      message,
                      style: context.text.caption.copyWith(color: tokens.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpace.xs),
            action!,
          ],
        ],
      ),
    );
  }
}

/// A section heading inside a screen: title, an optional quiet note at the
/// end, or a «label ‹» link to the screen behind the section.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader(
    this.title, {
    super.key,
    this.meta,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? meta;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: context.text.section.copyWith(fontSize: 17),
              ),
            ),
          ),
          if (meta != null) Text(meta!, style: context.text.label),
          if (actionLabel != null)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onAction,
                customBorder: const StadiumBorder(),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 36,
                    minWidth: 44,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionLabel!,
                          style: context.text.label.copyWith(
                            fontSize: 12,
                            color: tokens.brand,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.chevronLeft,
                          size: 14,
                          color: tokens.brand,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The frame of a page pushed over the workspace (a record's details): one
/// light row with a small back arrow, the title and up to two actions, then
/// the page. Swipe-back and Android back come from the route itself.
class AppDetailScaffold extends StatelessWidget {
  const AppDetailScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: tokens.canvas,
              shape: Border(bottom: BorderSide(color: tokens.line)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.xs,
                    vertical: AppSpace.xxs,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'رجوع',
                        onPressed: () => Navigator.maybePop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          minimumSize: const Size(40, 40),
                          side: BorderSide(color: tokens.line),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        icon: Icon(
                          LucideIcons.arrowRight,
                          size: 18,
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.screenTitle.copyWith(
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            if (subtitle != null && subtitle!.isNotEmpty)
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.caption,
                              ),
                          ],
                        ),
                      ),
                      for (final action in actions.take(2)) ...[
                        const SizedBox(width: AppSpace.xxs),
                        action,
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
