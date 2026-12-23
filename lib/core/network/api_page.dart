/// One page of a list the server pages: the rows of this page and how many
/// rows the whole filtered list holds, as `{items, total, page, size}`.
class ApiPage<T> {
  const ApiPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });

  /// Reads the server's page, turning each row with [row].
  factory ApiPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> row) row,
  ) {
    final items = (json['items'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => row(Map<String, dynamic>.from(item)))
        .toList(growable: false);
    return ApiPage(
      items: items,
      total: (json['total'] as num?)?.toInt() ?? items.length,
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? items.length,
    );
  }

  /// No rows, as a screen shows before its first answer.
  const ApiPage.empty({this.page = 0, this.size = 20})
    : items = const [],
      total = 0;

  final List<T> items;
  final int total;
  final int page;
  final int size;

  /// The same page with one row swapped for its changed copy.
  ApiPage<T> replacing(bool Function(T row) matches, T changed) => ApiPage(
    items: [for (final row in items) matches(row) ? changed : row],
    total: total,
    page: page,
    size: size,
  );
}
