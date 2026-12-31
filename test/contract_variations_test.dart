import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/settings/domain/cost_center_financial_detail.dart';

// Protect decimal strings and the extract-only fallback used by older servers.
void main() {
  // Only the collection response describes actual cash received.
  test('reads a fixed agreement after a variation and a partial receipt', () {
    final summary = ClientContractSummary.fromJson({
      'billingType': 'FIXED_PRICE',
      'totalValue': '110000.00',
      'remaining': '90000.00',
      'collection': {'settled': '20000.00', 'advanceRemaining': '10000.00'},
    });
    expect(summary.collection?.settled, '20000.00');
    expect(summary.collection?.advanceRemaining, '10000.00');
    expect(summary.billingType, 'FIXED_PRICE');
    final contract = ClientContract.fromJson({
      'addenda': [
        {'description': 'VO-001', 'amount': '10000.00'},
      ],
    });
    expect(contract.addenda.single.amount, '10000.00');
    expect(ClientContractSummary.fromJson({}).billingType, 'EXTRACTS');
    expect(ClientContractSummary.fromJson({}).collection, isNull);
  });
}
