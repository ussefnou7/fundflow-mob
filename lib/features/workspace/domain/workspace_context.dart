import '../../../core/theme/app_theme.dart';

class WorkspaceContext {
  const WorkspaceContext({
    required this.theme,
    required this.companyName,
    required this.permissions,
    this.activeCompanyId,
    this.modules,
    this.memberships = const [],
    this.platformAdmin = false,
    this.tenantName = 'Monetizer',
    this.hasTenantLogo = false,
  });

  factory WorkspaceContext.fromJson(Map<String, dynamic> json) {
    final activeCompanyId = json['activeCompanyId']?.toString();
    final memberships = json['memberships'] as List? ?? const [];
    Map<String, dynamic>? active;
    for (final item in memberships) {
      final membership = Map<String, dynamic>.from(item as Map);
      if (membership['companyId']?.toString() == activeCompanyId) {
        active = membership;
        break;
      }
    }
    final tenant = json['tenant'] is Map
        ? Map<String, dynamic>.from(json['tenant'] as Map)
        : const <String, dynamic>{};
    final parsedMemberships = memberships
        .whereType<Map>()
        .map(
          (item) =>
              WorkspaceMembership.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
    return WorkspaceContext(
      theme: FundFlowBrand.fromApi(tenant['theme']?.toString()),
      companyName:
          active?['companyName']?.toString() ??
          tenant['name']?.toString() ??
          'Monetizer',
      permissions: Set<String>.from(
        active?['permissionCodes'] as List? ?? const [],
      ),
      activeCompanyId: activeCompanyId,
      modules: active?['moduleCodes'] is List
          ? Set<String>.from(active!['moduleCodes'] as List)
          : null,
      memberships: parsedMemberships,
      platformAdmin: json['platformAdmin'] as bool? ?? false,
      tenantName: tenant['name']?.toString() ?? 'Monetizer',
      hasTenantLogo: tenant['hasLogo'] == true,
    );
  }

  final FundFlowBrand theme;
  final String companyName;
  final Set<String> permissions;
  final String? activeCompanyId;

  /// The open company's modules, or null when the server did not send them. The server already
  /// drops module permissions in companies without the module; pages opened by a base
  /// permission such as SETTINGS_VIEW check this too.
  final Set<String>? modules;
  final List<WorkspaceMembership> memberships;
  final bool platformAdmin;
  final String tenantName;
  final bool hasTenantLogo;

  /// Whether the open company uses one of the modules; true when the server sent none.
  bool usesAnyModule(List<String> codes) {
    final companyModules = modules;
    if (companyModules == null) return true;
    return codes.any(companyModules.contains);
  }

  /// The membership of the company this workspace selected; null before a
  /// choice, never another membership in its place.
  WorkspaceMembership? get activeMembership {
    for (final membership in memberships) {
      if (membership.companyId == activeCompanyId) return membership;
    }
    return null;
  }

  /// True when the user is an employee in the open company, so their own HR
  /// screens (الحضور، قسائم المرتب، ملف الموظف، new requests) belong here.
  /// A member who is an employee in another company gets none of them here.
  bool get isEmployeeHere => activeMembership?.employee ?? false;

  /// True when the user must pick a company before the workspace opens.
  /// Platform admins without memberships keep the shell as before.
  bool get needsCompanyChoice =>
      activeCompanyId == null && (memberships.isNotEmpty || !platformAdmin);
}

class WorkspaceMembership {
  const WorkspaceMembership({
    required this.companyId,
    required this.companyName,
    required this.permissionCodes,
    this.holdingName,
    this.departmentName,
    this.roleId,
    this.roleCode,
    this.roleName,
    this.employee = true,
  });

  /// Reads one membership; an older server that does not send `employee`
  /// keeps the earlier behaviour (the own HR screens follow permissions only).
  factory WorkspaceMembership.fromJson(Map<String, dynamic> json) {
    return WorkspaceMembership(
      companyId: json['companyId'].toString(),
      companyName: json['companyName']?.toString() ?? 'شركة',
      holdingName: json['holdingName']?.toString(),
      departmentName: json['departmentName']?.toString(),
      roleId: json['roleId']?.toString(),
      roleCode: json['roleCode']?.toString(),
      roleName: json['roleName']?.toString(),
      permissionCodes: Set<String>.from(
        json['permissionCodes'] as List? ?? const [],
      ),
      employee: json['employee'] as bool? ?? true,
    );
  }

  final String companyId;
  final String companyName;
  final String? holdingName;
  final String? departmentName;
  final String? roleId;
  final String? roleCode;
  final String? roleName;
  final Set<String> permissionCodes;

  /// The user is linked to an employee in this company (server `employee`).
  final bool employee;

  String? get subtitle {
    final department = departmentName?.trim();
    if (department != null && department.isNotEmpty) return department;
    final holding = holdingName?.trim();
    if (holding != null &&
        holding.isNotEmpty &&
        holding != companyName.trim()) {
      return holding;
    }
    return null;
  }
}
