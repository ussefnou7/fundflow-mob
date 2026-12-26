import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/time/server_clock.dart';
import '../domain/hr_models.dart';

/// What the phone reports with a punch. Trust flags are worked out by the
/// server from these values; nothing here blocks a punch on its own.
class PunchInput {
  const PunchInput({
    required this.punchType,
    required this.installationId,
    required this.deviceTime,
    required this.mockLocation,
    this.lat,
    this.lng,
    this.gpsAccuracyM,
    this.note,
    this.selfiePath,
    this.livenessOk,
    this.actionPath,
    this.challengeId,
  });

  final String punchType;
  final String installationId;
  final DateTime deviceTime;
  final bool mockLocation;
  final double? lat;
  final double? lng;
  final int? gpsAccuracyM;
  final String? note;

  /// The photo the camera took after the live check, sent beside the punch.
  final String? selfiePath;

  /// Whether that live check passed; sent only with a photo.
  final bool? livenessOk;

  /// The photo of the server's challenge, and the challenge it answers.
  final String? actionPath;
  final String? challengeId;

  PunchInput withSelfie(
    String? path, {
    required bool livenessOk,
    String? actionPath,
    String? challengeId,
  }) => PunchInput(
    punchType: punchType,
    installationId: installationId,
    deviceTime: deviceTime,
    mockLocation: mockLocation,
    lat: lat,
    lng: lng,
    gpsAccuracyM: gpsAccuracyM,
    note: note,
    selfiePath: path,
    livenessOk: path == null ? null : livenessOk,
    actionPath: path == null ? null : actionPath,
    challengeId: path == null ? null : challengeId,
  );
}

/// An API refusal whose code the HR screens act on, such as
/// `FACE_CONSENT_STALE`. [message] is the server's own, or the Arabic of
/// [hrErrorMessages] when the server sent none.
class HrApiError extends ApiError {
  const HrApiError(String code, super.message) : super(code: code);
}

/// The Arabic shown for the HR codes the app acts on when the server's
/// answer carries no message of its own.
const hrErrorMessages = {
  'FACE_CONSENT_REQUIRED':
      'يلزم الموافقة على استخدام بصمة الوجه قبل تسجيل الوجه.',
  'FACE_CONSENT_STALE':
      'تغيّر نص الموافقة على بصمة الوجه؛ اقرأ النص الجديد ثم وافق عليه.',
  'FACE_CONSENT_NONE': 'لا توجد موافقة على بصمة الوجه لسحبها.',
  'FACE_CONSENT_SELF_ONLY': 'الموافقة على بصمة الوجه من الموظف نفسه فقط.',
};

/// [requireMap], keeping the refusal's code for the ones in [hrErrorMessages].
Map<String, dynamic> _requireCoded(Response<dynamic> response) {
  final status = response.statusCode;
  final data = response.data;
  if ((status == 200 || status == 201) && data is Map) {
    return Map<String, dynamic>.from(data);
  }
  final code = data is Map ? data['code']?.toString() : null;
  final fallback = hrErrorMessages[code];
  if (code == null || fallback == null) throw ApiError.fromResponse(response);
  final message = data is Map ? data['message'] : null;
  throw HrApiError(
    code,
    message is String && message.isNotEmpty ? message : fallback,
  );
}

class HrRequestInput {
  const HrRequestInput({
    required this.requestType,
    required this.fromDate,
    this.leaveTypeId,
    this.permissionTypeId,
    this.missionTypeId,
    this.destination,
    this.toDate,
    this.fromTime,
    this.toTime,
    this.punchType,
    this.reason,
    this.minutes,
  });

  final String requestType;
  final String fromDate;
  final String? leaveTypeId;
  final String? permissionTypeId;
  final String? missionTypeId;
  final String? destination;
  final String? toDate;
  final String? fromTime;
  final String? toTime;
  final String? punchType;
  final String? reason;

  /// The length of an overtime request; other kinds leave it null.
  final int? minutes;
}

/// The employee's own HR endpoints; none needs an HR management permission.
/// Every answer keeps [clock] on the server's time.
class HrRepository {
  HrRepository(this._client, {ServerClock? clock})
    : clock = clock ?? ServerClock();
  final ApiClient _client;
  final ServerClock clock;

  Future<Response<dynamic>> _get(String path) async {
    final response = await _client.get(path);
    clock.syncFromHeader(response.headers.value('date'));
    return response;
  }

  /// The server's now, asking it when nothing has synced the clock yet.
  Future<DateTime> serverNow() async {
    final known = clock.now();
    if (known != null) return known;
    try {
      await today();
    } catch (_) {
      await _get('/hr/employees/me');
    }
    return clock.now() ?? (throw StateError('تعذّر معرفة وقت الخادم'));
  }

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _range(DateTime? from, DateTime? to) {
    final query = Uri(
      queryParameters: {
        if (from != null) 'from': _date(from),
        if (to != null) 'to': _date(to),
      },
    ).query;
    return query.isEmpty ? '' : '?$query';
  }

  /// [installationId] says which phone asks, so the answer tells whether it
  /// is the account's bound phone.
  Future<HrToday> today({String? installationId}) async {
    final query = installationId == null
        ? ''
        : '?installationId=${Uri.encodeQueryComponent(installationId)}';
    final today = HrToday.fromJson(
      requireMap(await _get('/hr/attendance/me/today$query')),
    );
    if (today.serverTime != null) clock.sync(today.serverTime!);
    return today;
  }

  /// JSON alone, or multipart with the photos: a `punch` part holding the
  /// same JSON, a `selfie` part and, answering the server's challenge, an
  /// `action` part.
  Future<HrPunch> punch(PunchInput input) async {
    final body = {
      'punchType': input.punchType,
      'installationId': input.installationId,
      'deviceTime': input.deviceTime.toUtc().toIso8601String(),
      'lat': input.lat?.toStringAsFixed(7),
      'lng': input.lng?.toStringAsFixed(7),
      'gpsAccuracyM': input.gpsAccuracyM,
      'mockLocation': input.mockLocation,
      'note': input.note?.trim().isEmpty == true ? null : input.note?.trim(),
      'livenessOk': input.livenessOk,
      'challengeId': input.challengeId,
    };
    final selfie = input.selfiePath;
    return HrPunch.fromJson(
      requireMap(
        selfie == null
            ? await _client.postJson('/hr/attendance/punch', body)
            : await _client.postMultipartParts(
                '/hr/attendance/punch',
                jsonPartName: 'punch',
                json: body,
                files: {
                  'selfie': selfie,
                  if (input.actionPath != null) 'action': input.actionPath!,
                },
              ),
      ),
    );
  }

  /// The action the next face punch shows, drawn by the server.
  Future<HrFaceChallenge> faceChallenge() async => HrFaceChallenge.fromJson(
    requireMap(await _client.postJson('/hr/face/challenge', const {})),
  );

  /// The employee's own face: enrolled or not, and whether they consented.
  Future<HrFaceStatus> faceStatus() async =>
      HrFaceStatus.fromJson(requireMap(await _get('/hr/face/me')));

  /// The current consent text and version, and where the employee stands.
  Future<HrFaceConsent> faceConsent() async =>
      HrFaceConsent.fromJson(requireMap(await _get('/hr/face/consent')));

  /// The employee consents to the text of [version], the one they were
  /// shown; [HrApiError] `FACE_CONSENT_STALE` when the text changed since.
  Future<HrFaceConsent> giveFaceConsent({
    required String version,
    String? installationId,
  }) async => HrFaceConsent.fromJson(
    _requireCoded(
      await _client.postJson('/hr/face/consent', {
        'version': version,
        'installationId': ?installationId,
      }),
    ),
  );

  /// Closes the employee's consent; the server deletes their face with it.
  /// [HrApiError] `FACE_CONSENT_NONE` when there is nothing to withdraw.
  Future<HrFaceConsent> withdrawFaceConsent() async => HrFaceConsent.fromJson(
    _requireCoded(await _client.delete('/hr/face/consent')),
  );

  /// Enrols the employee's face once, from their approved phone, under a
  /// standing consent; [HrApiError] `FACE_CONSENT_REQUIRED` without one.
  Future<HrFaceStatus> enrolFace({
    required List<String> photoPaths,
    required String installationId,
    required bool livenessOk,
  }) async => HrFaceStatus.fromJson(
    _requireCoded(
      await _client.postFieldsAndFiles(
        '/hr/face/me',
        fields: {
          'installationId': installationId,
          'livenessOk': livenessOk.toString(),
        },
        filePartName: 'photos',
        filePaths: photoPaths,
      ),
    ),
  );

  Future<List<HrPunch>> punches({DateTime? from, DateTime? to}) async =>
      requireList(await _get('/hr/attendance/me${_range(from, to)}'))
          .whereType<Map>()
          .map((item) => HrPunch.fromJson(Map<String, dynamic>.from(item)))
          .toList();

  Future<List<HrTimesheetDay>> timesheet({
    DateTime? from,
    DateTime? to,
  }) async => requireList(await _get('/hr/timesheets/me${_range(from, to)}'))
      .whereType<Map>()
      .map((item) => HrTimesheetDay.fromJson(Map<String, dynamic>.from(item)))
      .toList();

  Future<List<HrTimesheetDay>> teamTimesheet({
    required DateTime from,
    required DateTime to,
    bool companyWide = false,
  }) async =>
      requireList(
            await _get(
              '${companyWide ? '/hr/timesheets' : '/hr/timesheets/team'}${_range(from, to)}',
            ),
          )
          .whereType<Map>()
          .map(
            (item) => HrTimesheetDay.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();

  /// The form's choices; [on] is the day whose shift decides whether an
  /// overtime request is taken (today when null).
  Future<HrRequestOptions> requestOptions({DateTime? on}) async =>
      HrRequestOptions.fromJson(
        requireMap(
          await _get(
            '/hr/requests/me/options${on == null ? '' : '?on=${_date(on)}'}',
          ),
        ),
      );

  /// The employee's own hours from [from] to [to], at most 31 days.
  Future<HrHoursBalance> hoursBalance({
    required DateTime from,
    required DateTime to,
  }) async => HrHoursBalance.fromJson(
    requireMap(
      await _get('/hr/hours-balance/me?from=${_date(from)}&to=${_date(to)}'),
    ),
  );

  Future<List<HrRequest>> requests({DateTime? from, DateTime? to}) async =>
      requireList(await _get('/hr/requests/me${_range(from, to)}'))
          .whereType<Map>()
          .map((item) => HrRequest.fromJson(Map<String, dynamic>.from(item)))
          .toList();

  Future<List<HrRequest>> teamRequests({bool companyWide = false}) async =>
      requireList(
            await _get(companyWide ? '/hr/requests' : '/hr/requests/team'),
          )
          .whereType<Map>()
          .map((item) => HrRequest.fromJson(Map<String, dynamic>.from(item)))
          .toList();

  Future<HrRequest> decideRequest(
    HrRequest request, {
    required bool approve,
    String? note,
  }) async => HrRequest.fromJson(
    requireMap(
      await _client.postJson(
        '/hr/requests/${request.id}/${approve ? 'approve' : 'reject'}',
        {'version': request.version, 'note': _note(note)},
      ),
    ),
  );

  Future<HrRequest> createRequest(HrRequestInput input) async =>
      HrRequest.fromJson(
        requireMap(
          await _client.postJson('/hr/requests/me', {
            'requestType': input.requestType,
            'leaveTypeId': input.leaveTypeId,
            'permissionTypeId': input.permissionTypeId,
            'missionTypeId': input.missionTypeId,
            'destination': input.destination?.trim().isEmpty == true
                ? null
                : input.destination?.trim(),
            'fromDate': input.fromDate,
            'toDate': input.toDate,
            'fromTime': input.fromTime,
            'toTime': input.toTime,
            'punchType': input.punchType,
            'minutes': input.minutes,
            'reason': input.reason?.trim().isEmpty == true
                ? null
                : input.reason?.trim(),
          }),
        ),
      );

  Future<HrRequest> attach(HrRequest request, String filePath) async =>
      HrRequest.fromJson(
        requireMap(
          await _client.postMultipart(
            '/hr/requests/${request.id}/attachment',
            jsonPartName: 'request',
            json: {'requestId': request.id},
            filePartName: 'file',
            filePath: filePath,
          ),
        ),
      );

  Future<HrRequest> cancel(HrRequest request, {String? note}) async =>
      HrRequest.fromJson(
        requireMap(
          await _client.postJson('/hr/requests/${request.id}/cancel', {
            'version': request.version,
            'note': note,
          }),
        ),
      );

  // ----- The manager's approvals -----

  Future<HrApprovalSummary> approvalSummary() async =>
      HrApprovalSummary.fromJson(
        requireMap(await _get('/hr/approvals/summary')),
      );

  Future<List<HrDeviceRequest>> deviceRequests() async =>
      requireList(await _get('/hr/device-requests?status=PENDING'))
          .whereType<Map>()
          .map(
            (item) => HrDeviceRequest.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();

  Future<void> decideDeviceRequest(
    HrDeviceRequest request, {
    required bool approve,
    String? note,
  }) async => requireMap(
    await _client.postJson(
      '/hr/device-requests/${request.id}/${approve ? 'approve' : 'reject'}',
      {'version': request.version, 'note': _note(note)},
    ),
  );

  Future<List<HrPunch>> heldPunches() async =>
      requireList(await _get('/hr/attendance/held'))
          .whereType<Map>()
          .map((item) => HrPunch.fromJson(Map<String, dynamic>.from(item)))
          .toList();

  Future<void> decidePunch(
    HrPunch punch, {
    required bool approve,
    String? note,
  }) async => requireMap(
    await _client.postJson(
      '/hr/attendance/${punch.id}/${approve ? 'approve' : 'reject'}',
      {'version': punch.version, 'note': _note(note)},
    ),
  );

  /// What the team's days wait on, from the last 30 days as on the web: the
  /// direct manager decides overtime; HR's reviewers ([companyWide]) also
  /// decide penalties awaiting approval. Closed days are left out, as the
  /// server refuses them.
  Future<List<HrPendingLine>> awaitingLines({bool companyWide = false}) async {
    final now = await serverNow();
    final today = DateTime(now.year, now.month, now.day);
    final days = await teamTimesheet(
      from: today.subtract(const Duration(days: 30)),
      to: today,
      companyWide: companyWide,
    );
    return [
      for (final day in days)
        if (!day.locked)
          for (final line in day.lines)
            if (line.status == 'DRAFT' &&
                (companyWide || line.lineType == 'OVERTIME'))
              (day: day, line: line),
    ]..sort((a, b) {
      final byDate = b.day.workDate.compareTo(a.day.workDate);
      return byDate != 0
          ? byDate
          : (a.day.employee?.name ?? '').compareTo(b.day.employee?.name ?? '');
    });
  }

  /// Applies or rejects one line of a day; the server answers with the day.
  Future<HrTimesheetDay> decideTimesheetLine(
    HrTimesheetLine line, {
    required bool approve,
  }) async => HrTimesheetDay.fromJson(
    requireMap(
      await _client.postJson(
        '/hr/timesheet-lines/${line.id}/${approve ? 'approve' : 'reject'}',
        {'version': line.version},
      ),
    ),
  );

  static String? _note(String? note) =>
      note == null || note.trim().isEmpty ? null : note.trim();

  Future<HrEmployeeProfile> profile() async =>
      HrEmployeeProfile.fromJson(requireMap(await _get('/hr/employees/me')));

  Future<List<HrMissingBasic>> missingBasic() async =>
      requireList(await _get('/hr/payfile/missing-basic'))
          .whereType<Map>()
          .map(
            (item) => HrMissingBasic.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();

  /// The user's direct reports and whether each has a face enrolled.
  Future<List<HrTeamFace>> teamFaces() async =>
      requireList(await _get('/hr/face/team'))
          .whereType<Map>()
          .map((item) => HrTeamFace.fromJson(Map<String, dynamic>.from(item)))
          .toList();

  /// Deletes a report's enrolled face; they enrol again before their next face punch.
  Future<void> resetFace(String employeeId) async {
    await _client.postJson('/hr/face/employees/$employeeId/reset', const {});
  }

  Future<List<HrMyPayslip>> payslips() async =>
      requireList(await _get('/hr/payslips/me'))
          .whereType<Map>()
          .map((item) => HrMyPayslip.fromJson(Map<String, dynamic>.from(item)))
          .toList();
}
