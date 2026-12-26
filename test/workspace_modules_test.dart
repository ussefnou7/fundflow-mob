import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/workspace/domain/workspace_context.dart';

void main() {
  // Reads the open company's modules from the context answer.
  test('the workspace knows the open company modules', () {
    final context = WorkspaceContext.fromJson({
      'activeCompanyId': 'c1',
      'memberships': [
        {
          'companyId': 'c1',
          'companyName': 'شركة',
          'permissionCodes': ['SETTINGS_VIEW'],
          'moduleCodes': ['FINANCE', 'SCM'],
        },
      ],
    });

    expect(context.usesAnyModule(const ['FINANCE']), isTrue);
    expect(context.usesAnyModule(const ['ESTIMATION', 'SCM']), isTrue);
    expect(context.usesAnyModule(const ['CONTRACTORS']), isFalse);
  });

  // An older server sends no modules; pages then follow permissions alone, as before.
  test('without module codes every module counts as on', () {
    final context = WorkspaceContext.fromJson({
      'activeCompanyId': 'c1',
      'memberships': [
        {'companyId': 'c1', 'permissionCodes': <String>[]},
      ],
    });

    expect(context.modules, isNull);
    expect(context.usesAnyModule(const ['CONTRACTORS']), isTrue);
  });
}
