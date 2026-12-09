import '../../../core/format/exact_decimal.dart';

String accountMoney(String? value) =>
    (ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero).money();
