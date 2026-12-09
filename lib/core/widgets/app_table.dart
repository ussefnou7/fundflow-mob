import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_buttons.dart';
import 'monetizer_loader.dart';
import '../theme/app_theme.dart';
import '../theme/app_text.dart';

export '../theme/app_text.dart' show AppTone;

class AppTableColumn {
  const AppTableColumn(this.label, this.width, {this.numeric = false});
  final String label;
  final double width;

  /// Numbers line up on the left edge, as in an accounting ledger.
  final bool numeric;
}

/// The ledger table used by every statement screen: a card with a header row
/// and tappable rows that open details in a sheet.
///
/// On a phone a wide table keeps its first column (what the row is) pinned at
/// the start while the other columns scroll sideways under it, with a soft
/// shadow on each side that still has columns to show. A narrow table simply
/// stretches to the card.
class AppDataTable<T> extends StatefulWidget {
  const AppDataTable({
    super.key,
    required this.columns,
    required this.rows,
    required this.cells,
    this.onTap,
    this.rowColor,
    this.loading = false,
    this.empty,
    this.pinFirst = true,
  });

  final List<AppTableColumn> columns;
  final List<T> rows;
  final List<Widget> Function(T row) cells;
  final ValueChanged<T>? onTap;
  final Color? Function(T row)? rowColor;
  final bool loading;
  final Widget? empty;

  /// Keeps the first column in place when the table scrolls sideways.
  final bool pinFirst;

  static const headerHeight = 40.0;
  static const rowHeight = 58.0;

  @override
  State<AppDataTable<T>> createState() => _AppDataTableState<T>();
}

class _AppDataTableState<T> extends State<AppDataTable<T>> {
  final _scroll = ScrollController();
  bool _before = false;
  bool _after = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_measure);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _measure() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final before = position.extentBefore > 1;
    final after = position.extentAfter > 1;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
  }

  Widget _header(BuildContext context, int i, double width) => _Cell(
    width: width,
    numeric: widget.columns[i].numeric,
    child: Text(
      widget.columns[i].label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: context.tokens.muted,
      ),
    ),
  );

  /// One column band (the pinned one or the scrolling rest): its header and
  /// the same slice of every row, all at fixed heights so both bands line up.
  Widget _band(
    BuildContext context, {
    required List<int> indexes,
    required List<double> widths,
    required List<List<Widget>> cells,
  }) {
    final tokens = context.tokens;
    final rows = widget.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: AppDataTable.headerHeight,
          decoration: BoxDecoration(
            color: tokens.sunken,
            border: Border(bottom: BorderSide(color: tokens.line)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final i in indexes) _header(context, i, widths[i])],
          ),
        ),
        for (final (r, row) in rows.indexed)
          Material(
            color: widget.rowColor?.call(row) ?? Colors.white,
            child: InkWell(
              onTap: widget.onTap == null || widget.loading
                  ? null
                  : () => widget.onTap!(row),
              child: Container(
                height: AppDataTable.rowHeight,
                decoration: r == 0
                    ? null
                    : BoxDecoration(
                        border: Border(top: BorderSide(color: tokens.line)),
                      ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final i in indexes)
                      _Cell(
                        width: widths[i],
                        numeric: widget.columns[i].numeric,
                        child: cells[r][i],
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _shadow({required bool visible, required bool start}) =>
      PositionedDirectional(
        top: 0,
        bottom: 0,
        start: start ? 0 : null,
        end: start ? null : 0,
        width: 14,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: AppMotion.duration(context, AppMotion.feedback),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: start
                      ? AlignmentDirectional.centerStart
                      : AlignmentDirectional.centerEnd,
                  end: start
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  colors: [
                    Colors.black.withValues(alpha: .08),
                    Colors.black.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final columns = widget.columns;
    if (widget.rows.isEmpty) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.line),
        ),
        child: widget.loading
            ? const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: MonetizerLoader()),
              )
            : widget.empty ??
                  const AppEmptyState(
                    icon: LucideIcons.inbox,
                    title: 'لا توجد بيانات مطابقة',
                  ),
      );
    }
    final natural = columns.fold<double>(0, (sum, c) => sum + c.width);
    final cells = [for (final row in widget.rows) widget.cells(row)];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fits = natural <= constraints.maxWidth;
          // Narrow tables stretch to the card.
          final scale = fits ? constraints.maxWidth / natural : 1.0;
          final widths = [for (final c in columns) c.width * scale];
          final pin = !fits && widget.pinFirst && columns.length > 1;
          final all = [for (var i = 0; i < columns.length; i++) i];
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
          final scrolling = SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: _band(
              context,
              indexes: pin ? all.sublist(1) : all,
              widths: widths,
              cells: cells,
            ),
          );
          return AnimatedOpacity(
            opacity: widget.loading ? .55 : 1,
            duration: AppMotion.duration(context, AppMotion.feedback),
            child: fits
                ? scrolling
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (pin) ...[
                        _band(
                          context,
                          indexes: const [0],
                          widths: widths,
                          cells: cells,
                        ),
                        Container(
                          width: 1,
                          height:
                              AppDataTable.headerHeight +
                              widget.rows.length * AppDataTable.rowHeight,
                          color: tokens.line,
                        ),
                      ],
                      Expanded(
                        child: Stack(
                          children: [
                            scrolling,
                            _shadow(visible: _before, start: true),
                            _shadow(visible: _after, start: false),
                          ],
                        ),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.width, required this.child, this.numeric = false});

  final double width;
  final Widget child;
  final bool numeric;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    alignment: numeric
        ? AlignmentDirectional.centerEnd
        : AlignmentDirectional.centerStart,
    child: DefaultTextStyle.merge(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: context.tokens.ink,
      ),
      child: child,
    ),
  );
}

/// A cell with a bold first line and a small second line, optionally led by
/// a coloured dot that tells the row's kind at a glance.
class AppTableTitle extends StatelessWidget {
  const AppTableTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.dot,
  });

  final String title;
  final String? subtitle;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (dot != null) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: tokens.muted,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

enum AppMoneyTone { plain, incoming, voided }

/// An amount cell: tabular digits, signed, green for money coming in and
/// struck through when the entry no longer counts.
class AppMoney extends StatelessWidget {
  const AppMoney(
    this.text, {
    super.key,
    this.tone = AppMoneyTone.plain,
    this.size = 13.5,
  });

  final String text;
  final AppMoneyTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Text(
      text,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: switch (tone) {
          AppMoneyTone.incoming => AppTokens.success,
          AppMoneyTone.voided => tokens.muted,
          AppMoneyTone.plain => tokens.ink,
        },
        decoration: tone == AppMoneyTone.voided
            ? TextDecoration.lineThrough
            : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// A small status label. Colour is never the only signal: the text says it.
class AppTag extends StatelessWidget {
  const AppTag(this.label, {super.key, this.tone = AppTone.neutral, this.icon});

  final String label;
  final AppTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final (fg, bg) = (tone.foreground(tokens), tone.background(tokens));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: tone == AppTone.neutral ? Border.all(color: tokens.line) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          // A narrow table cell shortens the label rather than overflow.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An empty or failed state inside a card.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.error = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StateIllustration(
            icon: icon,
            color: error ? AppTokens.danger : tokens.brand,
            tint: error ? AppTokens.dangerTint : tokens.wash,
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.8,
                  color: tokens.muted,
                ),
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 150),
              child: action!,
            ),
          ],
        ],
      ),
    );
  }
}

class _StateIllustration extends StatelessWidget {
  const _StateIllustration({
    required this.icon,
    required this.color,
    required this.tint,
  });

  final IconData icon;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 78,
    height: 68,
    child: Stack(
      alignment: Alignment.center,
      children: [
        PositionedDirectional(
          top: 4,
          start: 4,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
          ),
        ),
        PositionedDirectional(
          end: 0,
          bottom: 3,
          child: Container(
            width: 28,
            height: 12,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: .12)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .1),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Icon(icon, size: 27, color: color),
        ),
      ],
    ),
  );
}

/// The row above a table: its name, how many records it holds and the one
/// "add" for it. Every tabbed screen puts its add here, never in a row of
/// its own. Without [onAdd] (no permission) only the title shows.
class AppTableHeader extends StatelessWidget {
  const AppTableHeader({
    super.key,
    required this.title,
    this.count,
    this.addLabel,
    this.onAdd,
    this.addIcon,
    this.trailing,
  });

  final String title;

  /// Records in the table; null hides the count (not known yet).
  final int? count;
  final String? addLabel;
  final VoidCallback? onAdd;

  /// Replaces the «+» when the action manages rather than adds.
  final IconData? addIcon;

  /// Another small control instead of, or beside, the add button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 2, 0, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (count != null)
                        TextSpan(
                          text: '  ·  $count',
                          style: TextStyle(
                            color: tokens.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: tokens.ink,
                  ),
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpace.xs),
              trailing!,
            ],
            if (addLabel != null && onAdd != null) ...[
              const SizedBox(width: AppSpace.xs),
              AppAddButton(
                label: addLabel!,
                onPressed: onAdd,
                icon: addIcon ?? LucideIcons.plus,
                compact: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
