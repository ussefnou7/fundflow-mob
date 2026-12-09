typedef PlanJson = Map<String, dynamic>;

const plansLabel = 'خطط المشاريع';
const _view = 'PROJECT_PLAN_VIEW';
const _selfView = 'PROJECT_PLAN_SELF_VIEW';
const _manage = 'PROJECT_PLAN_MANAGE';

/// What the viewer may do in project planning. Every rule mirrors the
/// server (PlanController / PlanService), so the phone never offers an
/// action the server would refuse; the server still has the last word.
class PlanAccess {
  const PlanAccess(this.permissions, this.userId);

  final Set<String> permissions;
  final String userId;

  /// The page itself: VIEW or SELF_VIEW.
  bool get canView =>
      permissions.contains(_view) || permissions.contains(_selfView);

  /// VIEW sees every plan of the company; SELF_VIEW alone sees only the
  /// plans where this user is the project engineer.
  bool get seesAll => permissions.contains(_view);

  /// MANAGE: create plans, change dates and structure, assign people and
  /// contractors, cancel items, save templates.
  bool get manage => permissions.contains(_manage);

  /// QC_REVIEW: the review queue, and reviewing items of plans where this
  /// user is the named quality engineer.
  bool get review => permissions.contains('PROJECT_PLAN_QC_REVIEW');

  /// SUBMIT: works the items of plans where this user is the engineer.
  bool get submit => permissions.contains('PROJECT_PLAN_SUBMIT');

  bool get canCreate => manage;
  bool get canSeeReviewQueue => review;

  /// The plan's timesheet: full view only (VIEW), like the web's metrics.
  bool get canSeeTimesheet => seesAll;

  /// Start and submit: a manager, or the plan's own engineer with SUBMIT.
  /// The server also needs a project engineer on the plan.
  bool canWork(ProjectPlan plan) =>
      plan.engineerId != null &&
      (manage || (submit && plan.engineerId == userId));

  /// Review: QC_REVIEW, named as this plan's quality engineer, and not the
  /// engineer who executes it.
  bool canReview(ProjectPlan plan) =>
      review && plan.reviewerId == userId && plan.engineerId != userId;

  /// Everything the viewer may do with one item right now.
  PlanItemActions actionsFor(ProjectPlan plan, PlanItem item) {
    final open = item.isOpen;
    final works = open && canWork(plan);
    final startable =
        item.status == PlanState.drafted || item.status == PlanState.rejected;
    final inProgress = item.status == PlanState.inProgress;
    return PlanItemActions(
      start: works && startable,
      resume: item.status == PlanState.rejected,
      submit: works && inProgress && plan.reviewerId != null,
      review: open && canReview(plan) && item.status == PlanState.underReview,
      edit: manage && !item.cancelled,
      assign: manage && !item.cancelled,
      cancel: manage && open,
      blockedReason: works && inProgress && plan.reviewerId == null
          ? 'بانتظار إسناد مهندس الجودة قبل التسليم'
          : open && manage && plan.engineerId == null && startable
          ? 'أسند مهندس المشروع ليبدأ تنفيذ البنود'
          : null,
    );
  }
}

/// The actions open on one item for the current viewer.
class PlanItemActions {
  const PlanItemActions({
    required this.start,
    required this.resume,
    required this.submit,
    required this.review,
    required this.edit,
    required this.assign,
    required this.cancel,
    this.blockedReason,
  });

  final bool start, resume, submit, review, edit, assign, cancel;

  /// Why the next step cannot happen yet, when it is someone else's move.
  final String? blockedReason;

  bool get any => start || submit || review || edit || assign || cancel;
}

enum PlanState {
  drafted('DRAFTED', 'مسودة'),
  inProgress('IN_PROGRESS', 'قيد التنفيذ'),
  underReview('UNDER_REVIEW', 'تحت المراجعة'),
  rejected('REJECTED', 'مرفوض'),
  done('DONE', 'تم');

  const PlanState(this.code, this.label);
  final String code;
  final String label;

  static PlanState parse(String value) =>
      values.firstWhere((state) => state.code == value);
}

List<T> parsePlans<T>(List<dynamic> input, T Function(PlanJson) parse) =>
    input.map((row) => parse(Map<String, dynamic>.from(row as Map))).toList();

class PlanMetrics {
  PlanMetrics.fromJson(PlanJson json)
    : total = json['total'] as int,
      done = json['done'] as int,
      underReview = json['underReview'] as int,
      rejected = json['rejected'] as int,
      overdue = json['overdue'] as int,
      onTime = json['onTime'] as int,
      late = json['late'] as int,
      progress = json['progress'] as num;

  final int total, done, underReview, rejected, overdue, onTime, late;
  final num progress;
}

class ProjectPlan {
  ProjectPlan.fromJson(PlanJson json)
    : id = json['id'] as String,
      projectId = json['costCenterId'] as String,
      code = json['projectCode'] as String,
      name = json['projectName'] as String,
      start = json['startDate'] as String,
      end = json['endDate'] as String,
      engineerId = json['engineerUserId'] as String?,
      engineer = json['engineerName'] as String?,
      reviewerId = json['qcUserId'] as String?,
      reviewer = json['qcName'] as String?,
      status = PlanState.parse(json['status'] as String),
      metrics = PlanMetrics.fromJson(json['metrics'] as PlanJson),
      version = json['version'] as int;

  final String id, projectId, code, name, start, end;
  final String? engineerId, engineer, reviewerId, reviewer;
  final PlanState status;
  final PlanMetrics metrics;
  final int version;
}

class PlanDetails {
  PlanDetails.fromJson(PlanJson json)
    : plan = ProjectPlan.fromJson(json['plan'] as PlanJson),
      sections = parsePlans(json['sections'] as List, PlanSection.fromJson),
      contractors = parsePlans(
        json['contractors'] as List,
        ContractorProgress.fromJson,
      );

  final ProjectPlan plan;
  final List<PlanSection> sections;
  final List<ContractorProgress> contractors;
}

class ContractorProgress {
  ContractorProgress.fromJson(PlanJson json)
    : name = json['name'] as String?,
      metrics = PlanMetrics.fromJson(json['metrics'] as PlanJson);

  final String? name;
  final PlanMetrics metrics;
}

class PlanSection {
  PlanSection.fromJson(PlanJson json)
    : id = json['id'] as String,
      titleId = json['planWorkTitleId'] as String,
      workTitle = json['workTitle'] as String?,
      title = json['title'] as String,
      start = json['startDate'] as String,
      end = json['endDate'] as String,
      contractorId = json['contractorId'] as String?,
      contractor = json['contractorName'] as String?,
      version = json['version'] as int,
      metrics = PlanMetrics.fromJson(json['metrics'] as PlanJson),
      items = parsePlans(json['items'] as List, PlanItem.fromJson);

  final String id, titleId, title, start, end;
  final String? workTitle, contractorId, contractor;
  final int version;
  final PlanMetrics metrics;
  final List<PlanItem> items;
}

class PlanItem {
  PlanItem.fromJson(PlanJson json)
    : id = json['id'] as String,
      planId = json['planId'] as String,
      project = json['projectName'] as String,
      group = json['sectionTitle'] as String?,
      title = json['title'] as String,
      description = json['description'] as String?,
      start = json['startDate'] as String?,
      end = json['endDate'] as String?,
      contractorId = json['contractorId'] as String?,
      contractor = json['contractorName'] as String?,
      note = json['qcNote'] as String?,
      cancelReason = json['cancelReason'] as String?,
      cancelled = json['cancelledAt'] != null,
      overdue = json['overdue'] as bool,
      duration = json['durationDays'] as int,
      version = json['version'] as int,
      status = PlanState.parse(json['status'] as String);

  final String id, planId, project, title;
  final String? group,
      description,
      start,
      end,
      contractorId,
      contractor,
      note,
      cancelReason;
  final bool cancelled, overdue;
  final int duration, version;
  final PlanState status;

  bool get isOpen => !cancelled && status != PlanState.done;
}

class PlanOption {
  PlanOption.fromJson(PlanJson json)
    : id = json['id'] as String,
      name = json['name'] as String,
      code = json['code'] as String?;

  final String id, name;
  final String? code;
}

class PlanOptions {
  PlanOptions.fromJson(PlanJson json)
    : projects = parsePlans(json['projects'] as List, PlanOption.fromJson),
      planned = (json['plannedProjectIds'] as List).cast<String>().toSet(),
      engineers = parsePlans(json['engineers'] as List, PlanOption.fromJson),
      reviewers = parsePlans(json['reviewers'] as List, PlanOption.fromJson),
      contractors = parsePlans(
        json['contractors'] as List,
        PlanOption.fromJson,
      ),
      templates = parsePlans(json['templates'] as List, PlanOption.fromJson);

  final List<PlanOption> projects, engineers, reviewers, contractors, templates;
  final Set<String> planned;

  List<PlanOption> get availableProjects =>
      projects.where((project) => !planned.contains(project.id)).toList();
}
