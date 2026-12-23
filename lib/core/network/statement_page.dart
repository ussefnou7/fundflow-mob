import 'api_page.dart';

/// One page of a statement with a running balance, as
/// `{items, total, page, size, openingBalance, closingBalance}`. The server
/// computes both balances from the whole statement, so the screen never adds
/// anything up itself.
class StatementPage<T> {
  const StatementPage({
    required this.lines,
    required this.openingBalance,
    required this.closingBalance,
  });

  /// Reads the server's page, turning each line with [row].
  factory StatementPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> row) row,
  ) => StatementPage(
    lines: ApiPage.fromJson(json, row),
    openingBalance: json['openingBalance']?.toString() ?? '0',
    closingBalance: json['closingBalance']?.toString() ?? '0',
  );

  /// The page's lines and how many the whole statement holds.
  final ApiPage<T> lines;

  /// The balance after the last line before this page; zero on the first.
  final String openingBalance;

  /// The balance after this page's last line.
  final String closingBalance;
}
