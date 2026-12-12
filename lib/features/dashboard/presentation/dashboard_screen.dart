import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/format/app_value.dart';
import '../../../core/widgets/app_freshness.dart';
import '../../../core/widgets/app_hero.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../custody/domain/custody_models.dart' show money;
import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';
import '../../../core/format/app_time.dart';
import '../../../core/navigation/app_page_route.dart';
import 'team_day_screen.dart';

/// Shell page labels the board opens; they must match the drawer's labels.
abstract final class BoardTargets {
  static const approvals = 'طلبات الموافقة';
  static const custodyRequests = 'طلبات العهدة';
  static const aggregateCustody = 'مجمع العهد';
  static const treasuries = 'الخزن';
  static const extracts = 'المستخلصات';
  static const purchaseRequests = 'طلبات الشراء';
  static const purchaseOrders = 'أوامر الشراء';
  static const receipts = 'أوامر الاستلام';
  static const cashPurchases = 'الفواتير النقدية';
  static const leads = 'العملاء';
  static const inspections = 'المعاينات';
  static const followUps = 'متابعات اليوم';
  static const meetings = 'الاجتماعات';
  static const attendance = 'الحضور';
  static const hrRequests = 'الطلبات';
  static const tasks = 'المهام';
  static const custody = 'العهدة';
}

const _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String _whole(String value) => money(value).replaceFirst(RegExp(r'\.00$'), '');

String _compact(double value) {
  String trim(double v) =>
      v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (value >= 1e6) return '${trim(value / 1e6)}M';
  if (value >= 1e3) return '${trim(value / 1e3)}K';
  return trim(value);
}

/// لوحة المتابعة: each section is drawn only when the API returns it, which is
/// when the viewer holds the permission of the screen it summarises.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.repository,
    required this.onOpen,
  });
  final DashboardRepository repository;
  final ValueChanged<String> onOpen;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  FollowUpBoard? _board;
  DateTime? _cachedAt;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final fresh = widget.repository.load();
      if (_board == null) {
        final cached = await widget.repository.cached();
        if (cached != null && mounted) {
          setState(() {
            _board = cached.$1;
            _cachedAt = cached.$2;
          });
        }
      }
      final board = await fresh;
      if (mounted) {
        setState(() {
          _board = board;
          _cachedAt = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    final open = widget.onOpen;
    return AppScreen(
      title: 'لوحة المتابعة',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      notice: _cachedAt == null
          ? null
          : AppFreshnessNotice(savedAt: _cachedAt!),
      hero: board == null
          ? (_error == null ? const AppHeroPlaceholder() : null)
          : board.liquidity == null
          ? null
          : _liquidityHero(board.liquidity!, board.today, open),
      body: [
        if (board == null)
          const AppSkeletonList(rows: 2)
        else ...[
          _Inbox(items: board.inbox, onOpen: open),
          if (board.alerts.isNotEmpty)
            _Alerts(alerts: board.alerts, onOpen: open),
          if (board.liquidity?.treasuries != null)
            _Treasuries(rows: board.liquidity!.treasuries!, onOpen: open),
          if (board.payables != null)
            _PayablesCard(payables: board.payables!, onOpen: open),
          if (board.purchasing != null)
            _PurchasingSection(purchasing: board.purchasing!, onOpen: open),
          if (board.custodyExpenseTrend != null)
            _TrendSection(
              trend: board.custodyExpenseTrend!,
              today: board.today,
            ),
          if (board.crm != null) _CrmSection(crm: board.crm!, onOpen: open),
          if (board.hr != null)
            _HrSection(
              hr: board.hr!,
              onOpen: open,
              repository: widget.repository,
            ),
          const SizedBox(height: AppSpace.lg),
        ],
      ],
    );
  }
}

/// Board money is rounded for reading: no ".00".
AppValue _boardMoney(String amount, {String currency = ''}) =>
    AppValue.money(amount, currency: currency, dropZeroDecimals: true);

// ---------------------------------------------------------------- the employee's board

/// لوحة المتابعة for everyone who is not a manager: their attendance today,
/// their tasks, their requests, their custody and, for a quality engineer,
/// the review queue. Each card opens its own page.
class MyBoardScreen extends StatefulWidget {
  const MyBoardScreen({
    super.key,
    required this.repository,
    required this.onOpen,
    required this.reviewLabel,
  });
  final DashboardRepository repository;
  final ValueChanged<String> onOpen;

  /// The page that holds the quality engineer's review queue.
  final String reviewLabel;

  @override
  State<MyBoardScreen> createState() => _MyBoardScreenState();
}

class _MyBoardScreenState extends State<MyBoardScreen> {
  MyBoard? _board;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final board = await widget.repository.mine();
      if (mounted) setState(() => _board = board);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  static String _clock(DateTime? at) => appTime(at);

  static String _span(int? minutes) {
    if (minutes == null) return '—';
    final h = minutes ~/ 60, m = minutes % 60;
    return h == 0 ? '$m د' : '$h س $m د';
  }

  static const _site = {
    'INSIDE': 'داخل الموقع',
    'OUTSIDE': 'خارج الموقع',
    'LOCATION_OFF': 'خدمة الموقع مغلقة',
    'NO_CONTACT': 'انقطع الاتصال',
  };

  Widget? _hero(MyAttendance? a) {
    if (a == null) return null;
    // The big line holds one short figure, so the time goes there and the
    // words under it: a sentence there is cut off on a phone.
    final value = a.firstIn == null
        ? 'لم تبصم'
        : a.stillIn
        ? _clock(a.firstIn)
        : _clock(a.lastOut);
    final caption = a.firstIn == null
        ? 'لم تسجّل حضورك اليوم بعد'
        : a.stillIn
        ? 'حاضر منذ هذا الوقت · مدة العمل ${_span(a.elapsedMinutes)}'
        : 'وقت الانصراف · مدة العمل ${_span(a.elapsedMinutes)}';
    final away = a.siteState != null && a.siteState != 'INSIDE';
    void open() => widget.onOpen(BoardTargets.attendance);
    return AppHero(
      key: const ValueKey('attendance-hero'),
      label: 'حضور اليوم',
      value: AppValue.text(value),
      caption: away ? '$caption · يصل إشعار لمديرك' : caption,
      // The site watch's state sits at the end of the label row, so the shift
      // keeps the whole width below.
      status: a.siteState == null ? null : _site[a.siteState] ?? a.siteState,
      onValueTap: open,
      metrics: [
        AppMetric(
          'الوردية',
          AppValue.text('من ${_clock(a.shiftStart)} إلى ${_clock(a.shiftEnd)}'),
          icon: LucideIcons.clock,
          tone: AppTone.success,
          onTap: open,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    final open = widget.onOpen;
    return AppScreen(
      title: 'لوحة المتابعة',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      hero: board == null
          ? (_error == null ? const AppHeroPlaceholder() : null)
          : _hero(board.attendance),
      body: [
        if (board == null)
          const AppSkeletonList(rows: 2)
        else ...[
          if (board.team != null)
            _HrSection(
              hr: board.team!,
              onOpen: open,
              repository: widget.repository,
            ),
          if (board.tasks != null) ...[
            _SectionHead(
              'المهام',
              link: 'المهام',
              onLink: () => open(BoardTargets.tasks),
            ),
            AppStatGrid(
              children: [
                _mini(
                  icon: LucideIcons.listTodo,
                  tone: _Tone.brand,
                  value: AppValue.count(board.tasks!.today),
                  label: 'مهمة اليوم',
                  onTap: () => open(BoardTargets.tasks),
                ),
                _mini(
                  icon: LucideIcons.clock,
                  tone: _Tone.danger,
                  value: AppValue.count(board.tasks!.overdue),
                  label: 'مهمة متأخرة',
                  onTap: () => open(BoardTargets.tasks),
                ),
              ],
            ),
          ],
          if (board.requests != null) ...[
            _SectionHead(
              'الطلبات',
              link: 'الطلبات',
              onLink: () => open(BoardTargets.hrRequests),
            ),
            AppStatGrid(
              stretchLast: true,
              children: [
                _mini(
                  icon: LucideIcons.fileClock,
                  tone: _Tone.info,
                  value: AppValue.count(board.requests!),
                  label: 'طلب بانتظار الرد',
                  onTap: () => open(BoardTargets.hrRequests),
                ),
              ],
            ),
          ],
          if (board.custody != null) ...[
            _SectionHead(
              'العهدة',
              link: 'العهدة',
              onLink: () => open(BoardTargets.custody),
            ),
            AppStatGrid(
              children: [
                _mini(
                  icon: LucideIcons.wallet,
                  tone: _Tone.brand,
                  value: _boardMoney(board.custody!.balance),
                  label: 'الرصيد الحالي',
                  onTap: () => open(BoardTargets.custody),
                ),
                _mini(
                  icon: LucideIcons.receipt,
                  tone: _Tone.warning,
                  value: AppValue.count(board.custody!.pendingExpenses),
                  label: 'مصروف بانتظار المراجعة',
                  onTap: () => open(BoardTargets.custody),
                ),
              ],
            ),
          ],
          if (board.review != null) ...[
            _SectionHead(
              'المراجعة',
              link: widget.reviewLabel,
              onLink: () => open(widget.reviewLabel),
            ),
            AppStatGrid(
              stretchLast: true,
              children: [
                _mini(
                  icon: LucideIcons.shieldCheck,
                  tone: _Tone.warning,
                  value: AppValue.count(board.review!),
                  label: 'بند بانتظار المراجعة',
                  onTap: () => open(widget.reviewLabel),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpace.lg),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- shared pieces

class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, {this.meta, this.link, this.onLink});
  final String title;
  final String? meta;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) =>
      AppSectionHeader(title, meta: meta, actionLabel: link, onAction: onLink);
}

/// «label ‹»: a small pill link in the page's own font, with the arrow pointing on.
class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final brand = context.tokens.brand;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: brand,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronLeft, size: 14, color: brand),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _cardDecoration(BuildContext context, {Color? color}) =>
    BoxDecoration(
      color: color ?? Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.tokens.line),
      boxShadow: [
        BoxShadow(
          color: context.tokens.brandStrong.withValues(alpha: .035),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );

enum _Tone {
  danger(AppTone.danger),
  warning(AppTone.warning),
  info(AppTone.info),
  brand(AppTone.brand);

  const _Tone(this.app);
  final AppTone app;
}

(Color, Color) _toneColors(BuildContext context, _Tone tone) => switch (tone) {
  _Tone.danger => (AppTokens.danger, AppTokens.dangerTint),
  _Tone.warning => (AppTokens.warning, AppTokens.warningTint),
  _Tone.info => (AppTokens.info, AppTokens.infoTint),
  _Tone.brand => (context.tokens.brand, context.tokens.wash),
};

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.tone});
  final IconData icon;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _toneColors(context, tone);
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 16, color: fg),
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.text, {this.size = 14, this.color});
  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textDirection: TextDirection.ltr,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: color ?? context.tokens.brandStrong,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

// ---------------------------------------------------------------- liquidity

/// The liquidity summary on the shared hero: the treasuries' total in each
/// currency, then custody held and this month's custody spending.
Widget _liquidityHero(Liquidity l, String today, ValueChanged<String> onOpen) {
  final totals = l.treasuryTotals;
  final day = int.tryParse(today.length >= 10 ? today.substring(8, 10) : '');
  final month = int.tryParse(today.length >= 7 ? today.substring(5, 7) : '');
  final shown = totals == null
      ? null
      : (totals.isEmpty
            ? const [CurrencyAmount(code: '', arabicCode: '', amount: '0')]
            : totals);
  String first(List<CurrencyAmount> rows) =>
      rows.isEmpty ? '0' : rows.first.amount;
  return AppHero(
    key: const ValueKey('liquidity-hero'),
    label: totals != null ? 'السيولة المتاحة في الخزائن' : 'السيولة',
    value: shown == null
        ? null
        : _boardMoney(shown.first.amount, currency: shown.first.arabicCode),
    extraValues: [
      for (final total in shown?.skip(1) ?? const <CurrencyAmount>[])
        _boardMoney(total.amount, currency: total.arabicCode),
    ],
    onValueTap: totals == null ? null : () => onOpen(BoardTargets.treasuries),
    concealable: true,
    metrics: [
      if (l.custody != null)
        AppMetric(
          'العهد لدى الموظفين',
          _boardMoney(first(l.custody!.balances)),
          icon: LucideIcons.wallet,
          tone: AppTone.success,
          note: '${l.custody!.holders} عهدة نشطة',
          onTap: () => onOpen(BoardTargets.aggregateCustody),
        ),
      if (l.monthCustodyExpenses != null)
        AppMetric(
          'مصروفات العهد',
          _boardMoney(first(l.monthCustodyExpenses!)),
          icon: LucideIcons.receipt,
          tone: AppTone.success,
          note: month == null || day == null
              ? null
              : '${_months[month - 1]} حتى يوم $day',
          onTap: () => onOpen(BoardTargets.aggregateCustody),
        ),
    ],
  );
}

// ---------------------------------------------------------------- required actions

class _Inbox extends StatelessWidget {
  const _Inbox({required this.items, required this.onOpen});
  final List<InboxItem> items;
  final ValueChanged<String> onOpen;

  static const _meta = <String, (String, IconData, _Tone, String)>{
    'APPROVALS': (
      'اعتمادات معلقة',
      LucideIcons.shieldCheck,
      _Tone.danger,
      BoardTargets.approvals,
    ),
    'MEASUREMENTS_PENDING': (
      'حصر بانتظار الاعتماد',
      LucideIcons.ruler,
      _Tone.warning,
      BoardTargets.approvals,
    ),
    'APPROVALS_TO_COMPLETE': (
      'مستندات معتمدة بانتظار الإتمام',
      LucideIcons.clipboardCheck,
      _Tone.info,
      BoardTargets.approvals,
    ),
    'CUSTODY_REQUESTS_UNPAID': (
      'طلبات عهدة غير مصروفة',
      LucideIcons.wallet,
      _Tone.warning,
      BoardTargets.custodyRequests,
    ),
    'PURCHASE_REQUESTS_WITHOUT_ORDER': (
      'طلبات شراء بلا أمر شراء',
      LucideIcons.shoppingCart,
      _Tone.warning,
      BoardTargets.purchaseRequests,
    ),
    'ORDERS_AWAITING_RECEIPT': (
      'أوامر شراء بانتظار الاستلام',
      LucideIcons.packageCheck,
      _Tone.info,
      BoardTargets.receipts,
    ),
    'FOLLOW_UPS_DUE': (
      'متابعات مستحقة',
      LucideIcons.userRoundCheck,
      _Tone.info,
      BoardTargets.followUps,
    ),
    'INSPECTIONS_TODAY': (
      'معاينات اليوم',
      LucideIcons.house,
      _Tone.brand,
      BoardTargets.inspections,
    ),
    'MEETINGS_TODAY': (
      'اجتماعات اليوم',
      LucideIcons.calendarDays,
      _Tone.brand,
      BoardTargets.meetings,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final shown = items
        .where((i) => _meta.containsKey(i.kind))
        .where((i) => i.kind == 'APPROVALS' || i.count > 0)
        .toList();
    final total = items.fold<int>(0, (sum, i) => sum + i.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHead(
          'الإجراءات المطلوبة',
          meta: total == 0 ? 'لا توجد إجراءات مطلوبة' : '$total بندًا',
        ),
        AppStatGrid(
          stretchLast: true,
          children: [
            for (final item in shown)
              AppStatCard(
                label: _meta[item.kind]!.$1,
                value: AppValue.count(item.count),
                icon: _meta[item.kind]!.$2,
                tone: _meta[item.kind]!.$3.app,
                figureFirst: true,
                caption: item.amount == null
                    ? null
                    : _boardMoney(item.amount!).display,
                onTap: () => onOpen(_meta[item.kind]!.$4),
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- alerts

class _Alerts extends StatelessWidget {
  const _Alerts({required this.alerts, required this.onOpen});
  final List<BoardAlert> alerts;
  final ValueChanged<String> onOpen;

  (String, String, String)? _text(BoardAlert a) => switch (a.kind) {
    'STALE_CUSTODY' => (
      '${a.count} عهدة دون تصفية منذ 7 أيام أو أكثر',
      a.subject == null
          ? ''
          : 'أقدمها: ${a.subject}${a.days == null ? '' : ' — ${a.days} يومًا'}',
      BoardTargets.aggregateCustody,
    ),
    'OVERDUE_EXTRACTS' => (
      '${a.count} مستخلص مقاول معتمد منذ 30 يومًا أو أكثر',
      a.amount == null ? '' : 'بإجمالي ${_whole(a.amount!)} دون سداد',
      BoardTargets.extracts,
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final rows = [
      for (final a in alerts)
        if (_text(a) case final text?) (a, text),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHead('تنبيهات', meta: '${rows.length}'),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: _cardDecoration(context),
          child: Material(
            color: Colors.white,
            child: Column(
              children: [
                for (final (i, (alert, text)) in rows.indexed) ...[
                  if (i > 0) Divider(height: 1, color: tokens.line),
                  InkWell(
                    onTap: () => onOpen(text.$3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: alert.level == 'DANGER'
                                  ? AppTokens.dangerTint
                                  : AppTokens.warningTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '!',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: alert.level == 'DANGER'
                                    ? AppTokens.danger
                                    : AppTokens.warning,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  text.$1,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.ink,
                                  ),
                                ),
                                if (text.$2.isNotEmpty)
                                  Text(
                                    text.$2,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: tokens.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronLeft,
                            size: 16,
                            color: tokens.faint,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- treasuries

class _Treasuries extends StatelessWidget {
  const _Treasuries({required this.rows, required this.onOpen});
  final List<TreasuryBalance> rows;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHead(
        'أرصدة الخزائن',
        link: 'كل الخزائن',
        onLink: () => onOpen(BoardTargets.treasuries),
      ),
      AppDataTable<TreasuryBalance>(
        rows: rows,
        columns: const [
          AppTableColumn('الخزينة', 150),
          AppTableColumn('العملة', 64),
          AppTableColumn('الرصيد', 120, numeric: true),
        ],
        cells: (t) => [
          Text(
            t.name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(t.arabicCode, style: TextStyle(color: context.tokens.muted)),
          _Number(_whole(t.balance), size: 13),
        ],
        onTap: (_) => onOpen(BoardTargets.treasuries),
        empty: const AppEmptyState(
          icon: LucideIcons.landmark,
          title: 'لا توجد خزائن نشطة',
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- payables

class _PayablesCard extends StatelessWidget {
  const _PayablesCard({required this.payables, required this.onOpen});
  final Payables payables;
  final ValueChanged<String> onOpen;

  static const _ranges = {
    'UNDER_30': ('أقل من 30 يومًا', null),
    'FROM_30_TO_60': ('30 – 60 يومًا', Color(0xFFD69A4A)),
    'OVER_60': ('أكثر من 60 يومًا', AppTokens.danger),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final total = double.tryParse(payables.total) ?? 0;
    Color colorOf(String range) => _ranges[range]?.$2 ?? tokens.brand;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHead('المستحقات'),
        Container(
          decoration: _cardDecoration(context),
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'مستخلصات المقاولين غير المسددة',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                  _LinkButton(
                    label: 'التفاصيل',
                    onTap: () => onOpen(BoardTargets.extracts),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  _Number(_whole(payables.total), size: 26),
                  Text(
                    '${payables.extracts} مستخلص · ${payables.contractors} مقاول',
                    style: TextStyle(fontSize: 11.5, color: tokens.muted),
                  ),
                ],
              ),
              if (total > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        for (final b in payables.aging)
                          if ((double.tryParse(b.amount) ?? 0) > 0)
                            Expanded(
                              flex: math.max(
                                1,
                                ((double.tryParse(b.amount) ?? 0) /
                                        total *
                                        1000)
                                    .round(),
                              ),
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 1.5,
                                ),
                                color: colorOf(b.range),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, b) in payables.aging.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.sunken,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: colorOf(b.range),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    _ranges[b.range]?.$1 ?? b.range,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            _Number(
                              _whole(b.amount),
                              size: 13.5,
                              color: tokens.ink,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: tokens.sunken,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.line),
          ),
          child: Row(
            children: [
              const _Tile(icon: LucideIcons.fileText, tone: _Tone.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مستخلصات العملاء غير المحصلة',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    Text(
                      'تظهر بعد اكتمال عقود العملاء ومستخلصاتهم',
                      style: TextStyle(fontSize: 11, color: tokens.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- mini figure cards

/// A small figure card on the board, on the shared [AppStatCard].
Widget _mini({
  required IconData icon,
  required _Tone tone,
  required AppValue value,
  required String label,
  required VoidCallback onTap,
}) => AppStatCard(
  label: label,
  value: value,
  icon: icon,
  tone: tone.app,
  figureFirst: true,
  onTap: onTap,
);

class _PurchasingSection extends StatelessWidget {
  const _PurchasingSection({required this.purchasing, required this.onOpen});
  final Purchasing purchasing;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHead(
        'المشتريات والمخازن',
        link: 'أوامر الشراء',
        onLink: () => onOpen(BoardTargets.purchaseOrders),
      ),
      AppStatGrid(
        stretchLast: true,
        children: [
          _mini(
            icon: LucideIcons.packageCheck,
            tone: _Tone.info,
            value: AppValue.count(purchasing.openOrders),
            label: 'بانتظار الاستلام',
            onTap: () => onOpen(BoardTargets.receipts),
          ),
          _mini(
            icon: LucideIcons.shieldCheck,
            tone: _Tone.warning,
            value: AppValue.count(purchasing.ordersAwaitingApproval),
            label: 'بانتظار الاعتماد',
            onTap: () => onOpen(BoardTargets.purchaseOrders),
          ),
          if (purchasing.monthCashPurchases != null)
            _mini(
              icon: LucideIcons.wallet,
              tone: _Tone.brand,
              value: _boardMoney(purchasing.monthCashPurchases!),
              label: 'مشتريات نقدية هذا الشهر',
              onTap: () => onOpen(BoardTargets.cashPurchases),
            ),
        ],
      ),
    ],
  );
}

class _CrmSection extends StatelessWidget {
  const _CrmSection({required this.crm, required this.onOpen});
  final CrmSummary crm;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHead(
        'العملاء المحتملون',
        link: 'كل العملاء',
        onLink: () => onOpen(BoardTargets.leads),
      ),
      AppStatGrid(
        stretchLast: true,
        children: [
          _mini(
            icon: LucideIcons.users,
            tone: _Tone.brand,
            value: AppValue.count(crm.newLeadsThisWeek),
            label: 'جديد هذا الأسبوع',
            onTap: () => onOpen(BoardTargets.leads),
          ),
          _mini(
            icon: LucideIcons.calendarDays,
            tone: _Tone.info,
            value: AppValue.count(crm.upcomingInspections),
            label: 'معاينة قادمة',
            onTap: () => onOpen(BoardTargets.inspections),
          ),
          _mini(
            icon: LucideIcons.clock,
            tone: _Tone.danger,
            value: AppValue.count(crm.overdueFollowUps),
            label: 'متابعة متأخرة',
            onTap: () => onOpen(BoardTargets.followUps),
          ),
        ],
      ),
    ],
  );
}

/// Today's attendance: the company's for its reviewers, فريقي اليوم for a
/// direct manager. Each figure opens حضور اليوم by name, filtered to what it
/// counts.
class _HrSection extends StatelessWidget {
  const _HrSection({
    required this.hr,
    required this.onOpen,
    required this.repository,
  });
  final HrToday hr;
  final ValueChanged<String> onOpen;
  final DashboardRepository repository;

  @override
  Widget build(BuildContext context) {
    void list(TeamFilter filter) => Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => TeamDayScreen(repository: repository, initial: filter),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hr.team
            ? _SectionHead(
                'فريقي اليوم',
                link: 'حضور اليوم',
                onLink: () => list(TeamFilter.all),
              )
            : _SectionHead(
                'الموارد البشرية اليوم',
                link: 'الحضور',
                onLink: () => onOpen(BoardTargets.attendance),
              ),
        AppStatGrid(
          stretchLast: true,
          children: [
            _mini(
              icon: LucideIcons.userCheck,
              tone: _Tone.brand,
              value: AppValue.count(hr.present),
              label: 'حاضر',
              onTap: () => list(TeamFilter.present),
            ),
            _mini(
              icon: LucideIcons.userX,
              tone: _Tone.danger,
              value: AppValue.count(hr.absent),
              label: 'غائب',
              onTap: () => list(TeamFilter.absent),
            ),
            _mini(
              icon: LucideIcons.clock,
              tone: _Tone.warning,
              value: AppValue.count(hr.late),
              label: 'متأخر',
              onTap: () => list(TeamFilter.late),
            ),
            _mini(
              icon: LucideIcons.calendarOff,
              tone: _Tone.info,
              value: AppValue.count(hr.onLeave),
              label: 'إجازة أو مأمورية',
              onTap: () => list(TeamFilter.leave),
            ),
            _mini(
              icon: LucideIcons.mapPinOff,
              tone: _Tone.danger,
              value: AppValue.count(hr.offSite),
              label: 'خارج الموقع',
              onTap: () => list(TeamFilter.offSite),
            ),
            _mini(
              icon: LucideIcons.fingerprint,
              tone: _Tone.warning,
              value: AppValue.count(hr.heldPunches),
              label: 'بصمة للمراجعة',
              onTap: () => list(TeamFilter.held),
            ),
            if (hr.pendingRequests != null)
              _mini(
                icon: LucideIcons.fileClock,
                tone: _Tone.info,
                value: AppValue.count(hr.pendingRequests!),
                label: 'طلب للموافقة',
                onTap: () => onOpen(BoardTargets.hrRequests),
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- custody expense trend

class _TrendSection extends StatefulWidget {
  const _TrendSection({required this.trend, required this.today});
  final List<MonthTotal> trend;
  final String today;

  @override
  State<_TrendSection> createState() => _TrendSectionState();
}

class _TrendSectionState extends State<_TrendSection> {
  int? _selected;

  static const _axis = 36.0;
  static const _plotHeight = 150.0;

  /// A clean top for the axis: 1, 2, 2.5 or 5 times a power of ten, in 4 steps.
  static double _niceTop(double max) {
    if (max <= 0) return 4;
    final raw = max / 4;
    final pow = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step = [
      1,
      2,
      2.5,
      5,
      10,
    ].map((m) => m * pow).firstWhere((m) => m >= raw);
    return step * 4;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final trend = widget.trend;
    final first = trend.expand((m) => m.totals).firstOrNull;
    final code = first?.code;
    final values = [
      for (final m in trend)
        double.tryParse(
              m.totals.where((t) => t.code == code).firstOrNull?.amount ?? '0',
            ) ??
            0,
    ];
    final empty = values.every((v) => v == 0);
    final last = trend.length - 1;
    final day = widget.today.length >= 10
        ? int.tryParse(widget.today.substring(8, 10))
        : null;
    final complete = values.take(math.max(0, last)).toList();
    final average = complete.isEmpty
        ? 0.0
        : complete.reduce((a, b) => a + b) / complete.length;
    final top = _niceTop(values.fold(0.0, math.max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHead('مصروفات العهد — آخر 6 شهور', meta: first?.arabicCode),
        Container(
          decoration: _cardDecoration(context),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: empty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'لا توجد مصروفات عهد معتمدة في آخر 6 شهور',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: tokens.muted),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Kpi(
                            label:
                                '${_months[trend[last].month - 1]}${day == null ? '' : ' حتى يوم $day'}',
                            value: _whole(values[last].toStringAsFixed(2)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _Kpi(
                            label: 'متوسط الشهور المكتملة',
                            value: _whole(average.toStringAsFixed(2)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: _plotHeight,
                      child: LayoutBuilder(
                        builder: (context, box) => _plot(
                          context,
                          box.maxWidth,
                          values,
                          top,
                          average,
                          last,
                          day,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: _axis),
                      child: Row(
                        children: [
                          for (final (i, m) in trend.indexed)
                            Expanded(
                              child: Text(
                                _months[m.month - 1],
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: i == last
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  color: i == last
                                      ? tokens.brandStrong
                                      : tokens.muted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _plot(
    BuildContext context,
    double width,
    List<double> values,
    double top,
    double average,
    int last,
    int? day,
  ) {
    final tokens = context.tokens;
    final trend = widget.trend;
    final columnWidth = (width - _axis) / trend.length;
    double y(double v) => v / top * _plotHeight;
    final selected = _selected;
    // RTL: column i is laid from the right edge, after the axis.
    double centreFromRight(int i) => _axis + (i + .5) * columnWidth;
    final label = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      color: tokens.muted,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var k = 0; k <= 4; k++)
          Positioned(
            left: 0,
            right: 0,
            bottom: y(top / 4 * k),
            child: Container(
              height: 1,
              color: k == 0 ? tokens.line : tokens.line.withValues(alpha: .55),
            ),
          ),
        for (var k = 0; k <= 4; k++)
          Positioned(
            right: 0,
            bottom: y(top / 4 * k) - 7,
            child: Text(k == 0 ? '0' : _compact(top / 4 * k), style: label),
          ),
        if (average > 0)
          Positioned(
            left: 0,
            right: _axis,
            bottom: y(average),
            child: CustomPaint(
              size: const Size(double.infinity, 1),
              painter: _DashedLine(tokens.brandStrong.withValues(alpha: .35)),
            ),
          ),
        if (average > 0)
          Positioned(
            left: 0,
            bottom: y(average) + 2,
            child: Text(
              'المتوسط',
              style: label.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
          ),
        Positioned.fill(
          right: _axis,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, v) in values.indexed)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        setState(() => _selected = _selected == i ? null : i),
                    child: Semantics(
                      button: true,
                      label:
                          '${_months[trend[i].month - 1]} ${trend[i].year}: ${_whole(v.toStringAsFixed(2))}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (i == last)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: _Number(_compact(v), size: 10.5),
                            ),
                          _Bar(
                            height: math.max(v > 0 ? 2 : 0, y(v)),
                            partial: i == last,
                            active: selected == i,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (selected != null)
          Positioned(
            // Columns in the left half open their tooltip to the right, into the chart.
            right: selected < values.length / 2
                ? centreFromRight(selected) + 14
                : null,
            left: selected >= values.length / 2
                ? width - centreFromRight(selected) + 14
                : null,
            bottom: math.max(0, y(values[selected]) - 26),
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: tokens.brandStrong,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .25),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                      spreadRadius: -8,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${_months[trend[selected].month - 1]} ${trend[selected].year}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xBFFFFFFF),
                      ),
                    ),
                    _Number(
                      _whole(values[selected].toStringAsFixed(2)),
                      size: 13,
                      color: Colors.white,
                    ),
                    if (selected == last)
                      Text(
                        'الشهر الجاري${day == null ? '' : ' — حتى يوم $day'}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFF5C38A),
                        ),
                      )
                    else if (selected > 0 && values[selected - 1] > 0)
                      Text(
                        '${_signedPercent(values[selected], values[selected - 1])} عن ${_months[trend[selected - 1].month - 1]}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFF5C38A),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  static String _signedPercent(double now, double before) {
    final pct = ((now - before) / before * 100).round();
    return '${pct > 0 ? '+' : ''}$pct%';
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: context.tokens.sunken,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: context.tokens.muted,
          ),
        ),
        _Number(value, size: 15),
      ],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.height,
    required this.partial,
    required this.active,
  });
  final double height;
  final bool partial;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fill = active
        ? tokens.brandStrong
        : tokens.brand.withValues(alpha: .78);
    return AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.feedback),
      width: 18,
      height: height,
      decoration: BoxDecoration(
        color: partial ? null : fill,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        border: partial ? Border.all(color: fill, width: 1.5) : null,
      ),
      // The running month is hatched: it is not over, so it must not read as a fall.
      child: partial
          ? ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
              ),
              child: CustomPaint(painter: _Hatch(fill, tokens.washStrong)),
            )
          : null,
    );
  }
}

class _Hatch extends CustomPainter {
  _Hatch(this.stripe, this.ground);
  final Color stripe;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final paint = Paint()
      ..color = stripe
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Hatch old) =>
      old.stripe != stripe || old.ground != ground;
}

class _DashedLine extends CustomPainter {
  _DashedLine(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(math.min(x + 4, size.width), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => old.color != color;
}
