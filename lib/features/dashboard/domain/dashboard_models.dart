/// The follow-up board (لوحة المتابعة), as GET /api/dashboard returns it.
///
/// A section the viewer has no permission for comes back null and is not drawn.
/// Money stays a decimal string and is never added across currencies.
class FollowUpBoard {
  const FollowUpBoard({
    required this.today,
    required this.inbox,
    required this.liquidity,
    required this.alerts,
    required this.payables,
    required this.purchasing,
    required this.crm,
    required this.custodyExpenseTrend,
    this.hr,
  });

  /// `yyyy-MM-dd` in the server's application zone.
  final String today;
  final List<InboxItem> inbox;
  final Liquidity? liquidity;
  final List<BoardAlert> alerts;
  final Payables? payables;
  final Purchasing? purchasing;
  final CrmSummary? crm;
  final List<MonthTotal>? custodyExpenseTrend;

  /// Today's attendance; null without the right to review it.
  final HrToday? hr;

  factory FollowUpBoard.fromJson(Map<String, dynamic> json) => FollowUpBoard(
    today: json['today'] as String? ?? '',
    inbox: _list(json['inbox'], InboxItem.fromJson),
    liquidity: _object(json['liquidity'], Liquidity.fromJson),
    alerts: _list(json['alerts'], BoardAlert.fromJson),
    payables: _object(json['payables'], Payables.fromJson),
    purchasing: _object(json['purchasing'], Purchasing.fromJson),
    crm: _object(json['crm'], CrmSummary.fromJson),
    custodyExpenseTrend: json['custodyExpenseTrend'] == null
        ? null
        : _list(json['custodyExpenseTrend'], MonthTotal.fromJson),
    // Before the HR section the server sent a placeholder without figures.
    hr: json['hr'] is Map && (json['hr'] as Map).containsKey('present')
        ? HrToday.fromJson(Map<String, dynamic>.from(json['hr'] as Map))
        : null,
  );
}

class CurrencyAmount {
  const CurrencyAmount({
    required this.code,
    required this.arabicCode,
    required this.amount,
  });
  final String code;
  final String arabicCode;
  final String amount;

  factory CurrencyAmount.fromJson(Map<String, dynamic> json) => CurrencyAmount(
    code: json['currencyCode'] as String? ?? '',
    arabicCode:
        json['currencyCodeAr'] as String? ??
        json['currencyCode'] as String? ??
        '',
    amount: '${json['amount'] ?? '0'}',
  );
}

class InboxItem {
  const InboxItem({required this.kind, required this.count, this.amount});
  final String kind;
  final int count;
  final String? amount;

  factory InboxItem.fromJson(Map<String, dynamic> json) => InboxItem(
    kind: json['kind'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    amount: json['amount'] as String?,
  );
}

class Liquidity {
  const Liquidity({
    required this.treasuries,
    required this.treasuryTotals,
    required this.custody,
    required this.monthCustodyExpenses,
    required this.previousMonthCustodyExpenses,
  });
  final List<TreasuryBalance>? treasuries;
  final List<CurrencyAmount>? treasuryTotals;
  final CustodyHoldings? custody;
  final List<CurrencyAmount>? monthCustodyExpenses;
  final List<CurrencyAmount>? previousMonthCustodyExpenses;

  factory Liquidity.fromJson(Map<String, dynamic> json) => Liquidity(
    treasuries: _nullableList(json['treasuries'], TreasuryBalance.fromJson),
    treasuryTotals: _nullableList(
      json['treasuryTotals'],
      CurrencyAmount.fromJson,
    ),
    custody: _object(json['custody'], CustodyHoldings.fromJson),
    monthCustodyExpenses: _nullableList(
      json['monthCustodyExpenses'],
      CurrencyAmount.fromJson,
    ),
    previousMonthCustodyExpenses: _nullableList(
      json['previousMonthCustodyExpenses'],
      CurrencyAmount.fromJson,
    ),
  );
}

class TreasuryBalance {
  const TreasuryBalance({
    required this.id,
    required this.name,
    required this.arabicCode,
    required this.balance,
  });
  final String id;
  final String name;
  final String arabicCode;
  final String balance;

  factory TreasuryBalance.fromJson(Map<String, dynamic> json) =>
      TreasuryBalance(
        id: '${json['id']}',
        name: json['name'] as String? ?? '',
        arabicCode:
            json['currencyCodeAr'] as String? ??
            json['currencyCode'] as String? ??
            '',
        balance: '${json['balance'] ?? '0'}',
      );
}

class CustodyHoldings {
  const CustodyHoldings({required this.holders, required this.balances});
  final int holders;
  final List<CurrencyAmount> balances;

  factory CustodyHoldings.fromJson(Map<String, dynamic> json) =>
      CustodyHoldings(
        holders: (json['holders'] as num?)?.toInt() ?? 0,
        balances: _list(json['balances'], CurrencyAmount.fromJson),
      );
}

class BoardAlert {
  const BoardAlert({
    required this.kind,
    required this.level,
    required this.count,
    this.subject,
    this.days,
    this.amount,
  });
  final String kind;
  final String level;
  final int count;
  final String? subject;
  final int? days;
  final String? amount;

  factory BoardAlert.fromJson(Map<String, dynamic> json) => BoardAlert(
    kind: json['kind'] as String? ?? '',
    level: json['level'] as String? ?? 'INFO',
    count: (json['count'] as num?)?.toInt() ?? 0,
    subject: json['subject'] as String?,
    days: (json['days'] as num?)?.toInt(),
    amount: json['amount'] as String?,
  );
}

class Payables {
  const Payables({
    required this.total,
    required this.extracts,
    required this.contractors,
    required this.aging,
  });
  final String total;
  final int extracts;
  final int contractors;
  final List<AgingBucket> aging;

  factory Payables.fromJson(Map<String, dynamic> json) => Payables(
    total: '${json['total'] ?? '0'}',
    extracts: (json['extracts'] as num?)?.toInt() ?? 0,
    contractors: (json['contractors'] as num?)?.toInt() ?? 0,
    aging: _list(json['aging'], AgingBucket.fromJson),
  );
}

class AgingBucket {
  const AgingBucket({
    required this.range,
    required this.extracts,
    required this.amount,
  });

  /// UNDER_30, FROM_30_TO_60 or OVER_60.
  final String range;
  final int extracts;
  final String amount;

  factory AgingBucket.fromJson(Map<String, dynamic> json) => AgingBucket(
    range: json['range'] as String? ?? '',
    extracts: (json['extracts'] as num?)?.toInt() ?? 0,
    amount: '${json['amount'] ?? '0'}',
  );
}

class Purchasing {
  const Purchasing({
    required this.openOrders,
    required this.ordersAwaitingApproval,
    this.monthCashPurchases,
  });

  /// Approved or partly received orders: the ones still waiting for goods.
  final int openOrders;
  final int ordersAwaitingApproval;
  final String? monthCashPurchases;

  factory Purchasing.fromJson(Map<String, dynamic> json) => Purchasing(
    openOrders: (json['openOrders'] as num?)?.toInt() ?? 0,
    ordersAwaitingApproval:
        (json['ordersAwaitingApproval'] as num?)?.toInt() ?? 0,
    monthCashPurchases: json['monthCashPurchases'] as String?,
  );
}

class CrmSummary {
  const CrmSummary({
    required this.newLeadsThisWeek,
    required this.upcomingInspections,
    required this.overdueFollowUps,
  });
  final int newLeadsThisWeek;
  final int upcomingInspections;
  final int overdueFollowUps;

  factory CrmSummary.fromJson(Map<String, dynamic> json) => CrmSummary(
    newLeadsThisWeek: (json['newLeadsThisWeek'] as num?)?.toInt() ?? 0,
    upcomingInspections: (json['upcomingInspections'] as num?)?.toInt() ?? 0,
    overdueFollowUps: (json['overdueFollowUps'] as num?)?.toInt() ?? 0,
  );
}

/// The company's attendance today, as the attendance screen counts it.
class HrToday {
  const HrToday({
    required this.present,
    required this.absent,
    required this.onLeave,
    required this.late,
    required this.heldPunches,
    required this.offSite,
    this.pendingRequests,
    this.team = false,
  });
  final int present, absent, onLeave, late, heldPunches, offSite;

  /// Null without the right to decide requests.
  final int? pendingRequests;

  /// Counted over the viewer's direct reports (فريقي اليوم), not the whole company.
  final bool team;

  factory HrToday.fromJson(Map<String, dynamic> json) {
    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    return HrToday(
      present: count('present'),
      absent: count('absent'),
      onLeave: count('onLeave'),
      late: count('late'),
      heldPunches: count('heldPunches'),
      offSite: count('offSite'),
      pendingRequests: (json['pendingRequests'] as num?)?.toInt(),
      team: json['team'] == true,
    );
  }
}

class MonthTotal {
  const MonthTotal({
    required this.year,
    required this.month,
    required this.totals,
  });
  final int year;
  final int month;
  final List<CurrencyAmount> totals;

  factory MonthTotal.fromJson(Map<String, dynamic> json) => MonthTotal(
    year: (json['year'] as num?)?.toInt() ?? 0,
    month: (json['month'] as num?)?.toInt() ?? 1,
    totals: _list(json['totals'], CurrencyAmount.fromJson),
  );
}

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is List
    ? value.whereType<Map<String, dynamic>>().map(parse).toList()
    : <T>[];

List<T>? _nullableList<T>(
  Object? value,
  T Function(Map<String, dynamic>) parse,
) => value == null ? null : _list(value, parse);

T? _object<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is Map<String, dynamic> ? parse(value) : null;

/// The employee's own board (لوحة المتابعة for everyone who is not a
/// manager), as GET /api/dashboard/me returns it. A section that does not
/// apply comes back null.
class MyBoard {
  const MyBoard({
    required this.today,
    this.attendance,
    this.tasks,
    this.requests,
    this.custody,
    this.review,
    this.team,
  });

  final String today;
  final MyAttendance? attendance;
  final MyTasks? tasks;
  final int? requests;
  final MyCustody? custody;
  final int? review;

  /// فريقي اليوم, for a direct manager.
  final HrToday? team;

  factory MyBoard.fromJson(Map<String, dynamic> json) => MyBoard(
    today: json['today'] as String? ?? '',
    attendance: _object(json['attendance'], MyAttendance.fromJson),
    tasks: _object(json['tasks'], MyTasks.fromJson),
    requests: (json['requests'] as Map?)?['pending'] is num
        ? ((json['requests'] as Map)['pending'] as num).toInt()
        : null,
    custody: _object(json['custody'], MyCustody.fromJson),
    review: (json['review'] as Map?)?['waiting'] is num
        ? ((json['review'] as Map)['waiting'] as num).toInt()
        : null,
    team: _object(json['team'], HrToday.fromJson),
  );
}

/// حضور اليوم.
class MyAttendance {
  const MyAttendance({
    required this.shiftStart,
    required this.shiftEnd,
    required this.stillIn,
    this.firstIn,
    this.lastOut,
    this.elapsedMinutes,
    this.siteState,
  });

  final DateTime? shiftStart, shiftEnd, firstIn, lastOut;
  final int? elapsedMinutes;
  final bool stillIn;

  /// INSIDE, OUTSIDE, LOCATION_OFF or NO_CONTACT while a site watch runs.
  final String? siteState;

  static DateTime? _at(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

  factory MyAttendance.fromJson(Map<String, dynamic> json) => MyAttendance(
    shiftStart: _at(json['shiftStart']),
    shiftEnd: _at(json['shiftEnd']),
    firstIn: _at(json['firstIn']),
    lastOut: _at(json['lastOut']),
    elapsedMinutes: (json['elapsedMinutes'] as num?)?.toInt(),
    stillIn: json['stillIn'] == true,
    siteState: json['siteState'] as String?,
  );
}

class MyTasks {
  const MyTasks({required this.today, required this.overdue});
  final int today, overdue;

  factory MyTasks.fromJson(Map<String, dynamic> json) => MyTasks(
    today: (json['today'] as num?)?.toInt() ?? 0,
    overdue: (json['overdue'] as num?)?.toInt() ?? 0,
  );
}

class MyCustody {
  const MyCustody({
    required this.balance,
    required this.pendingExpenses,
    required this.pendingAmount,
  });
  final String balance, pendingAmount;
  final int pendingExpenses;

  factory MyCustody.fromJson(Map<String, dynamic> json) => MyCustody(
    balance: '${json['balance'] ?? '0'}',
    pendingExpenses: (json['pendingExpenses'] as num?)?.toInt() ?? 0,
    pendingAmount: '${json['pendingAmount'] ?? '0'}',
  );
}

/// حضور اليوم by name (GET /api/hr/attendance/team-day): the whole company
/// for an attendance reviewer, the manager's direct reports when [team].
class TeamDay {
  const TeamDay({required this.team, required this.rows});
  final bool team;
  final List<TeamDayRow> rows;

  factory TeamDay.fromJson(Map<String, dynamic> json) => TeamDay(
    team: json['team'] == true,
    rows: _list(json['rows'], TeamDayRow.fromJson),
  );
}

class TeamDayRow {
  const TeamDayRow({
    required this.employeeId,
    required this.name,
    required this.code,
    required this.status,
    this.checkIn,
    this.checkOut,
    this.lateMinutes = 0,
    this.missingPunch = false,
    this.heldPunches = 0,
    this.siteState,
    this.siteSince,
    this.location,
  });
  final String employeeId, name, code, status;
  final DateTime? checkIn, checkOut, siteSince;
  final int lateMinutes, heldPunches;
  final bool missingPunch;

  /// INSIDE, OUTSIDE, LOCATION_OFF or NO_CONTACT while a site watch runs.
  final String? siteState;
  final String? location;

  bool get away =>
      siteState == 'OUTSIDE' ||
      siteState == 'LOCATION_OFF' ||
      siteState == 'NO_CONTACT';

  static DateTime? _at(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

  factory TeamDayRow.fromJson(Map<String, dynamic> json) {
    final employee = json['employee'] is Map
        ? Map<String, dynamic>.from(json['employee'] as Map)
        : const <String, dynamic>{};
    return TeamDayRow(
      employeeId: employee['id']?.toString() ?? '',
      name: employee['name']?.toString() ?? '',
      code: employee['code']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      checkIn: _at(json['checkIn']),
      checkOut: _at(json['checkOut']),
      lateMinutes: (json['lateMinutes'] as num?)?.toInt() ?? 0,
      missingPunch: json['missingPunch'] == true,
      heldPunches: (json['heldPunches'] as num?)?.toInt() ?? 0,
      siteState: json['siteState'] as String?,
      siteSince: _at(json['siteSince']),
      location: json['location'] as String?,
    );
  }
}
