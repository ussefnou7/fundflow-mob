import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/settings/domain/cost_center_financial_detail.dart';

// The executing company's assignment account on its centre (design §7), read
// from the server's field names, and its absence on an ordinary centre.
void main() {
  Map<String, dynamic> centre({Map<String, dynamic>? executed}) => {
    'id': 'c1',
    'code': 'EX-1',
    'name': 'مشروع الرحاب',
    'type': 'PROJECT',
    'active': true,
    'extractCount': 1,
    'contractors': {'due': '0', 'paid': '0', 'debt': '0', 'items': []},
    'snag': {'total': '0', 'items': [], 'unmarked': []},
    'administrative': {'total': '0', 'items': []},
    'actual': {
      'deposits': '40000.00',
      'spent': '45000.00',
      'difference': '-5000.00',
    },
    'executedAssignments': executed,
  };

  // Reads claimed 60k, received 40k, due 20k, cost 45k and profit 15k.
  test('reads the executed assignments account', () {
    final detail = CostCenterFinancialDetail.fromJson(
      centre(
        executed: {
          'claimed': '60000.00',
          'received': '40000.00',
          'due': '20000.00',
          'cost': '45000.00',
          'profit': '15000.00',
        },
      ),
    );

    final executed = detail.executedAssignments!;
    expect(executed.claimed, '60000.00');
    expect(executed.received, '40000.00');
    expect(executed.due, '20000.00');
    expect(executed.cost, '45000.00');
    expect(executed.profit, '15000.00');
  });

  // A centre that executes no assignment has no such section.
  test('an ordinary centre has no executed assignments', () {
    expect(
      CostCenterFinancialDetail.fromJson(centre()).executedAssignments,
      isNull,
    );
  });
}
