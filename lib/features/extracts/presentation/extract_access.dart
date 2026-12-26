import '../domain/extract_models.dart';

/// What the reader may do on extracts, by the server's own permissions.
class ExtractAccess {
  // Reads the permission codes of the active company.
  const ExtractAccess(this.permissions);

  final Set<String> permissions;

  // Whether one permission is granted.
  bool _has(String code) => permissions.contains(code);

  /// Reading any extract at all.
  bool get view => _has('CONTRACTOR_EXTRACT_VIEW');

  /// Creating one, and editing one whose prices the reader sees.
  bool get create => _has('CONTRACTOR_EXTRACT_CREATE');
  bool get approve => _has('CONTRACTOR_EXTRACT_APPROVE');

  /// Sending a measurement: the engineer, or whoever approves.
  bool get measure => addItem || approve;

  /// Adding a line needs the measuring permission itself; approving alone
  /// does not grant it.
  bool get addItem => _has('CONTRACTOR_EXTRACT_MEASURE');
  bool get clientPrice => _has('CONTRACTOR_EXTRACT_CLIENT_PRICE');

  /// The server refuses payment filters to whoever does not see prices.
  bool get prices => approve || _has('CONTRACTOR_EXTRACT_PRICES');
}

/// The work lines free to measure: approved, with no measurement waiting.
List<ExtractItem> measurableItems(ContractorExtract extract) => [
  for (final item in extract.items)
    if (item.behaviour == 'WORK' &&
        item.status == 'APPROVED' &&
        item.pendingMeasurementId == null)
      item,
];
