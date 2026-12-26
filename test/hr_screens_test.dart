import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/app/app.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/features/auth/application/auth_controller.dart';
import 'package:fundflow_mob/features/auth/domain/auth_gateway.dart';
import 'package:fundflow_mob/features/auth/domain/auth_user.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/notifications/domain/notification_models.dart';
import 'package:fundflow_mob/features/workspace/application/workspace_controller.dart';
import 'package:fundflow_mob/features/workspace/domain/workspace_context.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/time/server_clock.dart';
import 'package:fundflow_mob/features/hr/application/face_liveness.dart';
import 'package:fundflow_mob/features/hr/application/punch_sensors.dart';
import 'package:fundflow_mob/features/hr/data/hr_repository.dart';
import 'package:fundflow_mob/features/hr/domain/hr_models.dart';
import 'package:fundflow_mob/features/hr/presentation/attendance_log_screen.dart';
import 'package:fundflow_mob/features/hr/presentation/attendance_punch_screen.dart';
import 'package:fundflow_mob/features/hr/presentation/employee_profile_screen.dart';
import 'package:fundflow_mob/features/hr/presentation/hr_approvals_screen.dart';
import 'package:fundflow_mob/features/hr/presentation/hr_dashboard_screen.dart';
import 'package:fundflow_mob/features/hr/presentation/hr_requests_screen.dart';

final _now = DateTime(2026, 10, 28, 9, 41);

void main() {
  setUpAll(_loadFonts);

  test('server times keep the server\'s wall clock in any phone zone', () {
    final wall = serverWallTime('2026-10-28T08:04:30+03:00')!;
    expect([wall.hour, wall.minute, wall.second], [8, 4, 30]);
    expect(serverWallTime('2026-10-28T05:04:30Z')!.hour, 5);
    final clock = ServerClock();
    expect(clock.now(), isNull);
    clock.syncFromHeader('Wed, 28 Oct 2026 06:00:00 GMT');
    clock.sync('2026-10-28T09:41:00+03:00');
    expect(clock.now()!.hour, 9);
    // A header never overrides a server timestamp.
    clock.syncFromHeader('Wed, 28 Oct 2026 01:00:00 GMT');
    expect(clock.now()!.hour, 9);
  });

  test('a check-in held outside the shift hours leaves the arrival due', () {
    HrToday day(List<Map<String, dynamic>> punches) =>
        HrToday.fromJson({'punches': punches});
    Map<String, dynamic> checkIn(String status, List<String> flags) => {
      'id': status,
      'punchType': 'IN',
      'status': status,
      'punchedAt': '2026-12-21T01:45:00+02:00',
      'trustFlags': flags,
    };

    final early = checkIn('PENDING', ['OUTSIDE_WINDOW']);
    expect(day([early]).nextPunch, 'IN');
    expect(day([early, checkIn('ACCEPTED', [])]).nextPunch, 'OUT');
    // Held for its place only, it is still the arrival.
    expect(
      day([
        checkIn('PENDING', ['OUT_OF_RANGE']),
      ]).nextPunch,
      'OUT',
    );
  });

  // The ring follows the server's wall clock, past midnight too.
  test('the shift ring measures the time passed', () {
    // One shift on 28 October, read as the server sends it.
    HrToday on(String start, String end) => HrToday.fromJson({
      'dateTrx': '2026-10-28',
      'shift': {
        'startTime': start,
        'endTime': end,
        'punchFrom': '2026-10-28T06:00:00+03:00',
        'punchTo': '2026-10-28T20:00:00+03:00',
      },
    });
    final day = on('08:00:00', '16:00:00');
    // The server's time, parsed the way the clock parses it.
    DateTime at(String time) => serverWallTime('2026-10-$time+03:00')!;
    expect(day.shiftProgress(at('28T07:00:00')), 0);
    expect(day.shiftProgress(at('28T10:00:00')), .25);
    expect(day.shiftProgress(at('28T18:00:00')), 1);
    expect(day.shiftProgress(null), isNull);
    expect(HrToday.fromJson(const {}).shiftProgress(at('28T10:00:00')), isNull);
    final night = on('22:00:00', '06:00:00');
    expect(night.shiftProgress(at('29T02:00:00')), .5);

    expect(day.outsidePunchHours(at('28T05:59:00')), isTrue);
    expect(day.outsidePunchHours(at('28T09:00:00')), isFalse);
    expect(day.outsidePunchHours(at('28T20:01:00')), isTrue);
  });

  // Every state must fit a narrow phone with enlarged text.
  for (final (name, punches) in [
    ('before arrival', <HrPunch>[]),
    ('present', null),
    ('after leaving', _inAndOut),
  ]) {
    testWidgets('the punch card fits a narrow phone, $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 1100);
      addTearDown(tester.view.reset);
      final repository = _FakeHrRepository(punches: punches);
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: AttendancePunchScreen(
              repository: repository,
              sensors: _FakeSensors(const PunchFix(lat: 30.02, lng: 31.02)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(switch (name) {
          'before arrival' => 'لم يُسجَّل الحضور',
          'present' => 'حاضر',
          _ => 'تم الانصراف',
        }),
        findsOneWidget,
      );
    });
  }

  // The finger is told to stay, and letting go early punches nothing.
  testWidgets('holding the print guides the finger', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository();
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: repository,
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('تسجيل الانصراف')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('استمر في الضغط'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_punch_holding_390x844.png'),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('اضغط مطولًا'), findsOneWidget);
    expect(repository.punched, isNull);
  });

  // After leaving, the button turns quiet but still takes a new arrival.
  testWidgets('a finished day keeps the button quiet and usable', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(punches: _inAndOut);
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: repository,
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_punch_done_390x844.png'),
    );
    await _holdToPunch(tester, find.text('تسجيل الحضور'));
    expect(repository.punched?.punchType, 'IN');
  });

  testWidgets('punch screen shows the day and punches out', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository();
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.0001, lng: 31.0001, accuracyM: 8),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    expect(find.text('الحضور والانصراف'), findsOneWidget);
    expect(find.text('تسجيل الانصراف'), findsOneWidget);
    expect(find.text('داخل نطاق موقع كمبوند النخيل'), findsOneWidget);
    expect(find.text('حاضر'), findsOneWidget);
    // An ordinary day repeats nothing under the card.
    expect(find.text('ملخص اليوم'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_punch_390x844.png'),
    );

    // A quick tap does nothing; the print has to fill.
    await tester.tap(find.text('تسجيل الانصراف'));
    await tester.pumpAndSettle();
    expect(repository.punched, isNull);

    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(repository.punched?.punchType, 'OUT');
    expect(repository.punched?.installationId, 'install-1');
    // The screen tells the server which phone asks.
    expect(repository.askedFrom, 'install-1');
    expect(repository.punched?.mockLocation, isFalse);
  });

  testWidgets('out of range asks to confirm and sends a note', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(punches: const []);
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.02, lng: 31.02, accuracyM: 12),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    expect(find.text('خارج نطاق موقع كمبوند النخيل'), findsOneWidget);
    expect(find.textContaining('مع ملاحظة للموارد البشرية'), findsOneWidget);
    await _holdToPunch(tester, find.text('تسجيل الحضور'));
    expect(find.text('تأكيد تسجيل الحضور'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_punch_confirm_390x844.png'),
    );
    await tester.enterText(find.byType(TextField), 'في موقع العميل');
    await tester.tap(find.text('تسجيل البصمة'));
    await tester.pumpAndSettle();
    expect(repository.punched?.punchType, 'IN');
    expect(repository.punched?.note, 'في موقع العميل');
    expect(repository.punched?.lat, 30.02);
  });

  testWidgets('a phone waiting to be bound still punches and says so', (
    tester,
  ) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: _FakeHrRepository(
            onBoundPhone: false,
            bindingRequested: true,
          ),
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('طلب ربط هذا الجهاز بانتظار موافقة مديرك'),
      findsOneWidget,
    );
    expect(find.text('معلّقة للمراجعة'), findsOneWidget);
  });

  testWidgets('another phone punches for the manager to approve', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(onBoundPhone: false);
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: repository,
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('هذا الجهاز غير مربوط بحسابك'), findsOneWidget);
    // The day expects a punch out; the employee punches in again instead.
    await tester.tap(find.text('تسجيل حضور بدلًا من الانصراف'));
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الحضور'));
    expect(repository.punched?.punchType, 'IN');
  });

  testWidgets('the bound phone HR revoked cannot punch', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(deviceStatus: 'REVOKED');
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: repository,
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تم إلغاء اعتماد هذا الجهاز'), findsOneWidget);
    expect(find.text('غير متاح'), findsOneWidget);
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(repository.punched, isNull);
  });

  testWidgets('the manager approves a phone and a punch from another phone', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository();
    var changed = 0;
    await tester.pumpWidget(
      _app(
        HrApprovalsScreen(repository: repository, onChanged: () => changed++),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('موافقات الحضور'), findsOneWidget);
    expect(find.text('مربوط بحساب آخر'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_approvals_390x844.png'),
    );

    // The table row's own answer opens the decision.
    await tester.tap(find.byTooltip('اعتماد'));
    await tester.pumpAndSettle();
    expect(find.text('الموافقة على ربط الجهاز'), findsOneWidget);
    expect(
      find.textContaining('يُلغى ربط الجهاز بالحساب الآخر'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_approvals_device_sheet_390x844.png'),
    );
    await tester.tap(find.text('تأكيد الموافقة'));
    await tester.pumpAndSettle();
    expect(repository.decidedDevice, ('r1', true));
    expect(changed, 1);

    // The phone is done, so the screen moves on to the held punch.
    expect(find.text('محمود سعيد'), findsOneWidget);
    // A tap on the row shows the punch at a glance, with both answers.
    await tester.tap(find.text('محمود سعيد'));
    await tester.pumpAndSettle();
    expect(find.text('بصمة من جهاز غير مربوط'), findsOneWidget);
    expect(find.text('الموبايل فصل شحن'), findsWidgets);
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('رفض')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'ليس جهازك',
    );
    await tester.tap(find.text('تأكيد الرفض'));
    await tester.pumpAndSettle();
    expect(repository.decidedPunch, ('p7', false, 'ليس جهازك'));
  });

  testWidgets('a face punch shows the server\'s action and sends both photos', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
      faceEnrolled: true,
    );
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.0001, lng: 31.0001),
      face: const FaceCapture(
        paths: ['/tmp/turned.jpg', '/tmp/selfie.jpg'],
        livenessOk: true,
        poses: [FacePose.left, FacePose.front],
      ),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الوجه'), findsNothing);
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(sensors.asked, [false]);
    // The camera was asked for the action the server drew.
    expect(sensors.actions, ['TURN_LEFT']);
    expect(repository.punched?.selfiePath, '/tmp/selfie.jpg');
    expect(repository.punched?.actionPath, '/tmp/turned.jpg');
    expect(repository.punched?.challengeId, 'c1');
    expect(repository.punched?.livenessOk, isTrue);
  });

  testWidgets('closing the camera cancels the punch', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
      faceEnrolled: true,
    );
    final sensors = _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001));
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(sensors.asked, [false]);
    expect(repository.punched, isNull);
  });

  testWidgets('a face-required shift cannot submit without a camera', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
      faceEnrolled: true,
    );
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.0001, lng: 31.0001),
      face: const FaceCapture.unavailable('لم يُسمح للتطبيق باستخدام الكاميرا'),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(repository.punched, isNull);
  });

  testWidgets(
    'without face service on the server the employee is told plainly',
    (tester) async {
      _setPhone(tester);
      final repository = _FakeHrRepository(
        faceAvailable: false,
        selfieRequired: true,
        faceEnrolled: false,
      );
      final sensors = _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001));
      await tester.pumpWidget(
        _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
      );
      await tester.pumpAndSettle();
      await _holdToPunch(tester, find.text('تسجيل الانصراف'), settle: false);
      expect(repository.punched, isNull);
      expect(
        find.text('خدمة بصمة الوجه غير متاحة حاليًا؛ تواصل مع الموارد البشرية'),
        findsOneWidget,
      );
      expect(find.textContaining('Bad state'), findsNothing);
    },
  );

  for (final enrolled in [false, true]) {
    testWidgets(
      'location-only shift never requests a face (enrolled: $enrolled)',
      (tester) async {
        _setPhone(tester);
        final repository = _FakeHrRepository(
          faceAvailable: true,
          faceEnrolled: enrolled,
        );
        final sensors = _FakeSensors(
          const PunchFix(lat: 30.0001, lng: 31.0001),
        );
        await tester.pumpWidget(
          _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
        );
        await tester.pumpAndSettle();
        expect(find.text('تسجيل الوجه'), findsNothing);
        await _holdToPunch(tester, find.text('تسجيل الانصراف'));
        expect(sensors.asked, isEmpty);
        expect(repository.enrolled, isNull);
        expect(repository.punched?.punchType, 'OUT');
        expect(repository.punched?.selfiePath, isNull);
      },
    );
  }

  testWidgets('no selfie is taken while face punch is off', (tester) async {
    _setPhone(tester);
    final repository = _FakeHrRepository();
    final sensors = _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001));
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(sensors.asked, isEmpty);
    expect(repository.punched?.selfiePath, isNull);
  });

  testWidgets(
    'first punch enrols the face then verifies and submits the punch',
    (tester) async {
      _setPhone(tester);
      final repository = _FakeHrRepository(
        faceAvailable: true,
        selfieRequired: true,
      );
      final sensors = _FakeSensors(
        const PunchFix(lat: 30.0001, lng: 31.0001),
        face: const FaceCapture(
          paths: ['/tmp/a.jpg', '/tmp/b.jpg', '/tmp/c.jpg'],
          livenessOk: true,
        ),
      );
      await tester.pumpWidget(
        _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
      );
      await tester.pumpAndSettle();
      await _holdToPunch(tester, find.text('تسجيل الانصراف'));
      expect(sensors.asked, [true, false]);
      expect(repository.enrolled, isNotNull);
      expect(repository.punched?.punchType, 'OUT');
      expect(repository.punched?.selfiePath, '/tmp/a.jpg');
    },
  );

  testWidgets('cancelling first face enrolment does not submit a punch', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
    );
    final sensors = _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001));
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الانصراف'));
    expect(sensors.asked, [true]);
    expect(repository.enrolled, isNull);
    expect(repository.punched, isNull);
  });

  testWidgets('failed camera during first enrolment does not submit a punch', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
    );
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.0001, lng: 31.0001),
      face: const FaceCapture.unavailable('تعذر تشغيل الكاميرا'),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    await _holdToPunch(tester, find.text('تسجيل الانصراف'), settle: false);
    expect(repository.enrolled, isNull);
    expect(repository.punched, isNull);
    expect(find.textContaining('تعذر تشغيل الكاميرا'), findsOneWidget);
  });

  testWidgets('the employee enrols their face from the approved phone', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _FakeHrRepository(
      faceAvailable: true,
      selfieRequired: true,
    );
    final sensors = _FakeSensors(
      const PunchFix(lat: 30.0001, lng: 31.0001),
      face: const FaceCapture(
        paths: ['/tmp/a.jpg', '/tmp/b.jpg', '/tmp/c.jpg'],
        livenessOk: true,
      ),
    );
    await tester.pumpWidget(
      _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
    );
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الوجه'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_punch_face_enrol_390x844.png'),
    );
    await tester.tap(find.text('تسجيل'));
    await tester.pumpAndSettle();
    expect(sensors.asked, [true]);
    final (photos, installation, live) = repository.enrolled!;
    expect(photos, ['/tmp/a.jpg', '/tmp/b.jpg', '/tmp/c.jpg']);
    expect(installation, 'install-1');
    expect(live, isTrue);
    // Enrolled now: the card is gone.
    expect(find.text('تسجيل الوجه'), findsNothing);
  });

  testWidgets('another phone is not offered face enrolment', (tester) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: _FakeHrRepository(
            faceAvailable: true,
            selfieRequired: true,
            onBoundPhone: false,
          ),
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الوجه'), findsNothing);
  });

  testWidgets('the clock is the server\'s, not the phone\'s', (tester) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(
        AttendancePunchScreen(
          repository: _FakeHrRepository(),
          sensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('9:41 ص'), findsOneWidget);
    expect(find.text('الأربعاء 28 أكتوبر 2026'), findsOneWidget);
  });

  testWidgets('attendance log summarises the month and opens a day', (
    tester,
  ) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(AttendanceLogScreen(repository: _FakeHrRepository())),
    );
    await tester.pumpAndSettle();
    // The title, and the check-in column of the days table.
    expect(find.text('الحضور'), findsWidgets);
    expect(find.text('أكتوبر 2026'), findsOneWidget);
    expect(find.text('غياب'), findsOneWidget);
    expect(find.text('بصمة ناقصة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_attendance_log_390x844.png'),
    );

    await tester.tap(find.text('الثلاثاء 27/10'));
    await tester.pumpAndSettle();
    expect(find.text('التأثير على المرتب'), findsOneWidget);
    expect(find.text('طلب تصحيح حضور'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_attendance_day_390x844.png'),
    );
  });

  // A manager who is not an employee here has no requests of their own to load.
  testWidgets('a manager outside the staff still sees the team requests', (
    tester,
  ) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(
        HrRequestsScreen(
          repository: _DashboardRepository(),
          canCreate: false,
          showTeam: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل البيانات'), findsNothing);
    expect(find.textContaining('موافقات الفريق'), findsWidgets);
  });

  testWidgets('requests show balances and the form follows the type', (
    tester,
  ) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(HrRequestsScreen(repository: _FakeHrRepository())),
    );
    await tester.pumpAndSettle();
    expect(find.text('الطلبات'), findsOneWidget);
    expect(find.text('الأرصدة'), findsOneWidget);
    expect(find.text('إجازة اعتيادية'), findsWidgets);
    expect(find.text('مرفوض'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_requests_390x844.png'),
    );

    await tester.tap(find.text('طلب جديد'));
    await tester.pumpAndSettle();
    expect(find.text('نوع الإجازة *'), findsOneWidget);
    expect(find.text('إلى تاريخ *'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_request_form_390x844.png'),
    );
    await _chooseType(tester, from: 'إجازة', to: 'إذن');
    expect(find.text('من الساعة *'), findsOneWidget);
    expect(find.text('نوع الإجازة *'), findsNothing);
    await _chooseType(tester, from: 'إذن', to: 'تصحيح حضور');
    expect(find.text('وقت البصمة *'), findsOneWidget);
    expect(find.text('السبب *'), findsOneWidget);
  });

  group('face consent', () {
    const photos = FaceCapture(
      paths: ['/tmp/a.jpg', '/tmp/b.jpg', '/tmp/c.jpg'],
      livenessOk: true,
    );

    Future<(_FakeHrRepository, _FakeSensors)> openEnrolment(
      WidgetTester tester,
    ) async {
      _setPhone(tester);
      final repository = _FakeHrRepository(
        faceAvailable: true,
        selfieRequired: true,
        faceConsentRequired: true,
      );
      final sensors = _FakeSensors(
        const PunchFix(lat: 30.0001, lng: 31.0001),
        face: photos,
      );
      await tester.pumpWidget(
        _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
      );
      await tester.pumpAndSettle();
      await _openSheet(tester, find.text('تسجيل'));
      return (repository, sensors);
    }

    testWidgets('the text comes before the camera, and «أوافق» enrols', (
      tester,
    ) async {
      final (repository, sensors) = await openEnrolment(tester);
      expect(find.text('الموافقة على بصمة الوجه'), findsOneWidget);
      expect(find.text('نسخة النص \u20662026-12-v1\u2069'), findsOneWidget);
      expect(find.textContaining('التحقق من الحضور والانصراف'), findsOneWidget);
      // Nothing of the face is taken before the answer.
      expect(sensors.asked, isEmpty);

      await tester.tap(find.text('أوافق'));
      await tester.pumpAndSettle();
      expect(repository.consentsGiven, [('2026-12-v1', 'install-1')]);
      expect(sensors.asked, [true]);
      expect(repository.enrolled, isNotNull);
      expect(find.text('الموافقة على بصمة الوجه'), findsNothing);
    });

    testWidgets('«لا أوافق» enrols nothing and points to HR', (tester) async {
      final (repository, sensors) = await openEnrolment(tester);
      await tester.tap(find.text('لا أوافق'));
      await tester.pumpAndSettle();
      expect(repository.consentsGiven, isEmpty);
      expect(sensors.asked, isEmpty);
      expect(repository.enrolled, isNull);
      expect(find.text('لم تتم الموافقة على بصمة الوجه'), findsOneWidget);
      expect(
        find.textContaining('الاتفاق مع الموارد البشرية على طريقة حضور أخرى'),
        findsOneWidget,
      );
    });

    testWidgets('a text that changed is read again and agreed to anew', (
      tester,
    ) async {
      final (repository, sensors) = await openEnrolment(tester);
      repository.changeTextBeforeConsent = (
        '2026-12-v2',
        'نص الموافقة بعد التعديل',
      );
      // The sheet stays open, so the button behind it keeps turning.
      await _openSheet(tester, find.text('أوافق'));
      // Still open, on the new text, with the server's word for why.
      expect(find.text('نسخة النص \u20662026-12-v2\u2069'), findsOneWidget);
      expect(find.text('نص الموافقة بعد التعديل'), findsOneWidget);
      expect(find.textContaining('تغيّر نص الموافقة'), findsOneWidget);
      expect(sensors.asked, isEmpty);

      await tester.tap(find.text('أوافق'));
      await tester.pumpAndSettle();
      expect(repository.consentsGiven.map((given) => given.$1), [
        '2026-12-v1',
        '2026-12-v2',
      ]);
      expect(repository.enrolled, isNotNull);
    });

    testWidgets('a face enrolled before consent is asked once, and punches', (
      tester,
    ) async {
      _setPhone(tester);
      final repository = _FakeHrRepository(
        faceAvailable: true,
        selfieRequired: true,
        faceEnrolled: true,
        faceConsentRequired: true,
      );
      final sensors = _FakeSensors(
        const PunchFix(lat: 30.0001, lng: 31.0001),
        face: const FaceCapture(
          paths: ['/tmp/a.jpg', '/tmp/left.jpg'],
          livenessOk: true,
          poses: [FacePose.front, FacePose.left],
        ),
      );
      await tester.pumpWidget(
        _app(AttendancePunchScreen(repository: repository, sensors: sensors)),
      );
      await tester.pumpAndSettle();
      expect(find.text('الموافقة على بصمة الوجه'), findsOneWidget);
      expect(find.text('عرض النص'), findsOneWidget);

      // Punching goes on meanwhile.
      await _holdToPunch(tester, find.text('تسجيل الانصراف'));
      expect(repository.punched?.selfiePath, '/tmp/a.jpg');

      await _openSheet(tester, find.text('عرض النص'));
      await tester.tap(find.text('لا أوافق'));
      await tester.pumpAndSettle();
      // Asked once: the notice is gone, and nothing was sent.
      expect(find.text('عرض النص'), findsNothing);
      expect(repository.consentsGiven, isEmpty);
    });

    testWidgets('the employee withdraws after confirming, and the face goes', (
      tester,
    ) async {
      _setPhone(tester);
      final repository = _FakeHrRepository(
        faceAvailable: true,
        faceEnrolled: true,
        consentedAt: DateTime(2026, 10, 20, 9),
      );
      await tester.pumpWidget(
        _app(EmployeeProfileScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('سحب الموافقة'));
      await tester.pumpAndSettle();
      expect(find.text('بصمة الوجه'), findsOneWidget);
      expect(find.text('تمت في 20/10/2026'), findsOneWidget);
      expect(find.text('مسجل'), findsOneWidget);

      await _openSheet(tester, find.text('سحب الموافقة'));
      expect(find.text('سحب الموافقة على بصمة الوجه'), findsOneWidget);
      expect(find.textContaining('سيتم حذف بصمة الوجه'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(repository.withdrawals, 0);

      await _openSheet(tester, find.text('سحب الموافقة'));
      await tester.tap(find.text('سحب الموافقة').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repository.withdrawals, 1);
      expect(find.text('تم سحب الموافقة وحذف بصمة الوجه'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('سُحبت في 28/10/2026'), findsOneWidget);
      expect(find.text('غير مسجل'), findsOneWidget);
      // Nothing left to withdraw; the text can be agreed to again.
      expect(find.text('سحب الموافقة'), findsNothing);
      expect(find.text('الموافقة على بصمة الوجه'), findsOneWidget);
    });
  });

  testWidgets('employee file is read only', (tester) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(EmployeeProfileScreen(repository: _FakeHrRepository())),
    );
    await tester.pumpAndSettle();
    expect(find.text('ملف الموظف'), findsOneWidget);
    expect(find.text('أحمد محمد علي'), findsOneWidget);
    expect(find.text('البيانات الوظيفية'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hr_profile_390x844.png'),
    );
  });

  testWidgets('the manager resets a report\'s face after confirming', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _DashboardRepository();
    await tester.pumpWidget(
      _app(
        HrDashboardScreen(
          repository: repository,
          companyWideAttendance: false,
          companyWideRequests: false,
          canViewPayroll: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('بصمات وجه الفريق'), findsOneWidget);
    expect(find.text('مسجلة'), findsOneWidget);
    expect(find.text('غير مسجلة'), findsOneWidget);
    // Only an enrolled face can be reset.
    expect(find.byTooltip('إعادة ضبط'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('إعادة ضبط'));
    await tester.tap(find.byTooltip('إعادة ضبط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(repository.reset, isNull);

    await tester.tap(find.byTooltip('إعادة ضبط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة الضبط'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.reset, 'e2');
    expect(find.text('مسجلة'), findsNothing);
    expect(find.text('غير مسجلة'), findsNWidgets(2));
    expect(find.text('تمت إعادة ضبط بصمة وجه كريم عادل'), findsOneWidget);
  });

  testWidgets('the manager approves and rejects the team\'s overtime', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _LinesRepository();
    var changed = 0;
    await tester.pumpWidget(
      _app(
        HrApprovalsScreen(repository: repository, onChanged: () => changed++),
      ),
    );
    await tester.pumpAndSettle();
    // Nothing else waits: the screen opens on the overtime, last 30 days.
    expect(repository.asked, [('2026-09-28', '2026-10-28', false)]);
    expect(find.text('كريم عادل'), findsOneWidget);
    expect(find.text('محمود سعيد'), findsOneWidget);
    expect(find.text('وقت إضافي'), findsNWidgets(2));
    // A penalty is HR's to decide, and a closed day is not offered.
    expect(find.text('تأخير'), findsNothing);
    expect(find.text('سامح فؤاد'), findsNothing);

    await tester.tap(find.byTooltip('اعتماد').first);
    await tester.pumpAndSettle();
    expect(find.text('اعتماد الوقت الإضافي'), findsOneWidget);
    expect(find.textContaining('90 دقيقة'), findsWidgets);
    await tester.tap(find.text('تأكيد الاعتماد'));
    await tester.pumpAndSettle();
    expect(repository.decided, [('ot1', true, 3)]);
    expect(changed, 1);
    expect(find.text('كريم عادل'), findsNothing);

    await tester.tap(find.byTooltip('رفض'));
    await tester.pumpAndSettle();
    expect(find.text('رفض الوقت الإضافي'), findsOneWidget);
    await tester.tap(find.text('تأكيد الرفض'));
    await tester.pumpAndSettle();
    expect(repository.decided.last, ('ot2', false, 0));
    expect(find.text('لا يوجد وقت إضافي معلّق'), findsOneWidget);
  });

  testWidgets('HR\'s reviewer also decides penalties awaiting approval', (
    tester,
  ) async {
    _setPhone(tester);
    final repository = _LinesRepository();
    await tester.pumpWidget(
      _app(HrApprovalsScreen(repository: repository, companyWide: true)),
    );
    await tester.pumpAndSettle();
    expect(repository.asked.single.$3, isTrue);
    expect(find.text('الإضافي والجزاءات'), findsOneWidget);
    expect(find.text('تأخير'), findsOneWidget);
    // The row opens the line at a glance; its answers lead to the decision.
    await tester.tap(find.text('تأخير'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('موافقة'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('اعتماد الجزاء'), findsOneWidget);
    await tester.tap(find.text('تأكيد الاعتماد'));
    await tester.pumpAndSettle();
    expect(repository.decided, [('late1', true, 1)]);
  });

  testWidgets('the attendance log shows the approvals in their own tab', (
    tester,
  ) async {
    _setPhone(tester);
    await tester.pumpWidget(
      _app(
        AttendanceLogScreen(
          repository: _LinesRepository(),
          showTeam: true,
          showApprovals: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('موافقات الحضور'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ربط الأجهزة'), findsWidgets);
    expect(find.textContaining('الوقت الإضافي'), findsWidgets);
    expect(find.text('كريم عادل'), findsOneWidget);
  });

  test('a line decision sends its version to the line\'s endpoint', () async {
    final sent = <(String, String, Object?)>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    final client = ApiClient(dio: dio, cookieJar: CookieJar());
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          sent.add((options.method, options.uri.toString(), options.data));
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: options.path.endsWith('/auth/csrf')
                  ? {'headerName': 'X-XSRF-TOKEN', 'token': 't'}
                  : options.path.contains('/timesheets/team')
                  ? [_dayJson('2026-10-26', 'OVERTIME', 'DRAFT', 'ot1', 3)]
                  : _dayJson('2026-10-26', 'OVERTIME', 'APPLIED', 'ot1', 4),
            ),
          );
        },
      ),
    );
    final repository = HrRepository(
      client,
      clock: ServerClock()..sync('2026-10-28T09:41:00+03:00'),
    );
    final waiting = await repository.awaitingLines();
    expect(waiting.single.line.id, 'ot1');
    expect(
      sent.single.$2,
      'http://localhost/api/hr/timesheets/team?from=2026-09-28&to=2026-10-28',
    );
    final day = await repository.decideTimesheetLine(
      waiting.single.line,
      approve: true,
    );
    expect(day.lines.single.status, 'APPLIED');
    expect(sent.last.$1, 'POST');
    expect(sent.last.$2, 'http://localhost/api/hr/timesheet-lines/ot1/approve');
    expect(sent.last.$3, {'version': 3});
    await repository.decideTimesheetLine(waiting.single.line, approve: false);
    expect(sent.last.$2, endsWith('/hr/timesheet-lines/ot1/reject'));
  });

  group('in the app', () {
    Future<void> pumpShell(
      WidgetTester tester,
      HrRepository hr,
      Set<String> permissions,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final auth = AuthController(_SignedInGateway());
      await auth.initialize();
      final workspace = WorkspaceController.seeded(
        custody: CustodyRepository(
          ApiClient(dio: Dio(), cookieJar: CookieJar()),
        ),
        hr: hr,
        punchSensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        context: WorkspaceContext(
          theme: FundFlowBrand.evergreen,
          companyName: 'شركة العاصمة',
          activeCompanyId: 'company-1',
          permissions: permissions,
          memberships: [
            // HR self-service pages need a user who is an employee here.
            WorkspaceMembership(
              companyId: 'company-1',
              companyName: 'شركة العاصمة',
              departmentName: 'التنفيذ',
              roleName: 'مهندس',
              permissionCodes: permissions,
            ),
          ],
        ),
      );
      await workspace.refreshApprovals();
      await tester.pumpWidget(
        FundFlowApp(authController: auth, workspaceController: workspace),
      );
      await tester.pumpAndSettle();
      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('الموارد البشرية'));
      await tester.pumpAndSettle();
    }

    // The punch screen opens inside the attendance page, not as a route.
    testWidgets('back and the edge swipe close the punch screen first', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final auth = AuthController(_SignedInGateway());
      await auth.initialize();
      final workspace = WorkspaceController.seeded(
        custody: CustodyRepository(
          ApiClient(dio: Dio(), cookieJar: CookieJar()),
        ),
        hr: _FakeHrRepository(),
        punchSensors: _FakeSensors(const PunchFix(lat: 30.0001, lng: 31.0001)),
        context: const WorkspaceContext(
          theme: FundFlowBrand.evergreen,
          companyName: 'شركة العاصمة',
          activeCompanyId: 'company-1',
          permissions: {'HR_ATTENDANCE_PUNCH'},
          memberships: [
            WorkspaceMembership(
              companyId: 'company-1',
              companyName: 'شركة العاصمة',
              departmentName: 'التنفيذ',
              roleName: 'مهندس',
              permissionCodes: {'HR_ATTENDANCE_PUNCH'},
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        FundFlowApp(authController: auth, workspaceController: workspace),
      );
      await tester.pumpAndSettle();
      final edge = find.byKey(const ValueKey('edge-back-target'));
      expect(edge, findsNothing);

      // Opens the punch screen from the attendance log.
      Future<void> openPunch() async {
        await tester.tap(find.text('تسجيل بصمة'));
        await tester.pumpAndSettle();
        expect(find.byType(AttendancePunchScreen), findsOneWidget);
        expect(find.byTooltip('رجوع'), findsNothing);
      }

      await openPunch();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AttendancePunchScreen), findsNothing);
      expect(find.text('تسجيل بصمة'), findsOneWidget);

      await openPunch();
      await tester.drag(edge, const Offset(-90, 0), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(AttendancePunchScreen), findsNothing);
      expect(edge, findsNothing);
    });

    testWidgets('an employee finds HR in the drawer', (tester) async {
      await pumpShell(tester, _FakeHrRepository(), {
        'HR_ATTENDANCE_PUNCH',
        'HR_REQUESTS_CREATE',
      });
      final drawer = find.byType(Drawer);
      for (final label in ['الحضور', 'الطلبات', 'قسائم المرتب', 'ملف الموظف']) {
        expect(
          find.descendant(of: drawer, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(
          of: drawer,
          matching: find.text('لوحة الموارد البشرية'),
        ),
        findsNothing,
      );
    });

    testWidgets('a manager also finds the HR dashboard', (tester) async {
      await pumpShell(tester, _DashboardRepository(), {
        'HR_ATTENDANCE_PUNCH',
        'HR_ATTENDANCE_REVIEW',
      });
      final drawer = find.byType(Drawer);
      expect(
        find.descendant(
          of: drawer,
          matching: find.text('لوحة الموارد البشرية'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: drawer, matching: find.text('الحضور')),
        findsOneWidget,
      );
    });

    test('HR notifications stay in the inbox with their titles', () {
      final inbox = NotificationInbox.fromJson({
        'items': [
          {
            'id': 'n1',
            'kind': 'HR_PUNCH_PENDING',
            'message': 'بصمة',
            'createdAt': '2026-12-11T09:00:00Z',
            'companyId': 'company-1',
            'companyName': 'شركة العاصمة',
          },
        ],
        'total': 1,
        'unreadCount': 1,
      });
      expect(inbox.items.single.title, 'بصمة بانتظار موافقتك');
    });
  });
}

class _DashboardRepository extends _FakeHrRepository {
  String? reset;

  @override
  Future<List<HrTimesheetDay>> teamTimesheet({
    required DateTime from,
    required DateTime to,
    bool companyWide = false,
  }) async => const [];

  @override
  Future<List<HrRequest>> teamRequests({bool companyWide = false}) async =>
      const [];

  @override
  Future<HrApprovalSummary> approvalSummary() async =>
      const HrApprovalSummary(decides: true);

  @override
  Future<List<HrTeamFace>> teamFaces() async => [
    HrTeamFace(
      employee: const HrRef(id: 'e2', code: 'EMP-021', name: 'كريم عادل'),
      enrolled: reset != 'e2',
      enrolledAt: reset == 'e2' ? null : DateTime(2026, 10, 20, 9),
    ),
    const HrTeamFace(
      employee: HrRef(id: 'e3', code: 'EMP-033', name: 'محمود سعيد'),
      enrolled: false,
    ),
  ];

  @override
  Future<void> resetFace(String employeeId) async => reset = employeeId;
}

Map<String, dynamic> _dayJson(
  String date,
  String lineType,
  String status,
  String lineId,
  int version,
) => {
  'id': 'd-$date',
  'employee': {'id': 'e2', 'code': 'EMP-021', 'name': 'كريم عادل'},
  'workDate': date,
  'dayType': 'WORKDAY',
  'status': 'PRESENT',
  'plannedMinutes': 480,
  'workedMinutes': 570,
  'lateMinutes': 0,
  'earlyLeaveMinutes': 0,
  'permissionMinutes': 0,
  'overtimeMinutes': 90,
  'approvedOvertimeMinutes': 0,
  'missingPunch': false,
  'locked': false,
  'lines': [
    {
      'id': lineId,
      'lineType': lineType,
      'status': status,
      'minutes': 90,
      'version': version,
    },
  ],
  'version': 0,
};

/// A manager's team with overtime waiting, a penalty only HR decides and a
/// closed day; nothing else waits.
class _LinesRepository extends _FakeHrRepository {
  final asked = <(String, String, bool)>[];
  final decided = <(String, bool, int)>[];

  @override
  Future<List<HrDeviceRequest>> deviceRequests() async => const [];

  @override
  Future<List<HrPunch>> heldPunches() async => const [];

  HrTimesheetDay _teamDay(
    String id,
    String date,
    HrRef employee,
    List<HrTimesheetLine> lines, {
    bool locked = false,
  }) => HrTimesheetDay(
    id: id,
    employee: employee,
    workDate: date,
    dayType: 'WORKDAY',
    status: 'PRESENT',
    checkIn: DateTime.parse('${date}T07:58:00'),
    checkOut: DateTime.parse('${date}T17:30:00'),
    plannedMinutes: 480,
    workedMinutes: 570,
    lateMinutes: 0,
    earlyLeaveMinutes: 0,
    permissionMinutes: 0,
    overtimeMinutes: 90,
    approvedOvertimeMinutes: 0,
    missingPunch: false,
    locked: locked,
    lines: [
      for (final line in lines)
        if (!decided.any((d) => d.$1 == line.id)) line,
    ],
  );

  @override
  Future<List<HrTimesheetDay>> teamTimesheet({
    required DateTime from,
    required DateTime to,
    bool companyWide = false,
  }) async {
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    asked.add((iso(from), iso(to), companyWide));
    return [
      _teamDay(
        'd1',
        '2026-10-26',
        const HrRef(id: 'e2', code: 'EMP-021', name: 'كريم عادل'),
        const [
          HrTimesheetLine(
            id: 'ot1',
            lineType: 'OVERTIME',
            status: 'DRAFT',
            minutes: 90,
            version: 3,
          ),
        ],
      ),
      _teamDay(
        'd2',
        '2026-10-25',
        const HrRef(id: 'e3', code: 'EMP-033', name: 'محمود سعيد'),
        const [
          HrTimesheetLine(
            id: 'ot2',
            lineType: 'OVERTIME',
            status: 'DRAFT',
            minutes: 45,
          ),
          HrTimesheetLine(
            id: 'late1',
            lineType: 'LATE',
            status: 'DRAFT',
            minutes: 20,
            occurrence: 1,
            version: 1,
          ),
        ],
      ),
      _teamDay(
        'd3',
        '2026-10-01',
        const HrRef(id: 'e4', code: 'EMP-044', name: 'سامح فؤاد'),
        const [
          HrTimesheetLine(
            id: 'ot3',
            lineType: 'OVERTIME',
            status: 'DRAFT',
            minutes: 60,
          ),
        ],
        locked: true,
      ),
    ];
  }

  @override
  Future<HrTimesheetDay> decideTimesheetLine(
    HrTimesheetLine line, {
    required bool approve,
  }) async {
    decided.add((line.id, approve, line.version));
    return (await teamTimesheet(
      from: DateTime(2026, 10, 1),
      to: DateTime(2026, 10, 28),
    )).first;
  }
}

Widget _app(Widget screen) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('ar'),
  builder: (context, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  theme: AppTheme.light(),
  home: Scaffold(body: screen),
);

void _setPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await Future.wait([cairo.load(), lucide.load()]);
}

class _FakeSensors implements PunchSensors {
  _FakeSensors(this.fix, {this.face});
  final PunchFix fix;
  final FaceCapture? face;
  final asked = <bool>[];
  final actions = <String?>[];

  @override
  String get installationId => 'install-1';

  @override
  Future<PunchFix> locate() async => fix;

  @override
  Future<FaceCapture?> captureFace(
    BuildContext context, {
    bool enrol = false,
    String? action,
  }) async {
    asked.add(enrol);
    if (!enrol) actions.add(action);
    return face;
  }
}

class _FakeHrRepository extends HrRepository {
  _FakeHrRepository({
    this.deviceStatus = 'ACTIVE',
    this.onBoundPhone = true,
    this.bindingRequested = false,
    this.faceAvailable = false,
    this.selfieRequired = false,
    this.faceEnrolled = false,
    this.faceConsentRequired = false,
    this.consentedAt,
    List<HrPunch>? punches,
  }) : _punches =
           punches ??
           [
             HrPunch(
               id: 'p1',
               punchType: 'IN',
               punchedAt: DateTime(2026, 10, 28, 8, 4),
               dateTrx: '2026-10-28',
               status: bindingRequested ? 'PENDING' : 'ACCEPTED',
               location: const HrRef(
                 id: 'l1',
                 code: 'L1',
                 name: 'موقع كمبوند النخيل',
               ),
               distanceM: 18,
               gpsAccuracyM: 9,
             ),
           ],
       super(
         ApiClient(dio: Dio(), cookieJar: CookieJar()),
         clock: ServerClock()..sync('2026-10-28T09:41:00+03:00'),
       );

  final String? deviceStatus;
  final bool onBoundPhone;
  final bool bindingRequested;
  final bool faceAvailable;
  final bool selfieRequired;
  bool faceEnrolled;
  bool faceConsentRequired;
  (List<String>, String, bool)? enrolled;

  /// The consent the server holds; null while none stands.
  DateTime? consentedAt;
  DateTime? withdrawnAt;
  String consentVersion = '2026-12-v1';
  String consentText =
      'الموافقة على استخدام بصمة الوجه\n\nالغرض: التحقق من الحضور والانصراف فقط.';

  /// Each consent sent: (version, installationId).
  final consentsGiven = <(String, String?)>[];
  int withdrawals = 0;

  /// The text changes on the server before the next consent arrives.
  (String, String)? changeTextBeforeConsent;

  HrFaceConsent get _consent => HrFaceConsent(
    version: consentVersion,
    text: consentText,
    consented: consentedAt != null,
    consentedAt: consentedAt,
    withdrawnAt: withdrawnAt,
  );

  @override
  Future<HrApprovalSummary> approvalSummary() async =>
      const HrApprovalSummary();

  @override
  Future<HrFaceStatus> faceStatus() async => HrFaceStatus(
    available: faceAvailable,
    enrolled: faceEnrolled,
    consented: consentedAt != null,
  );

  @override
  Future<HrFaceConsent> faceConsent() async => _consent;

  @override
  Future<HrFaceConsent> giveFaceConsent({
    required String version,
    String? installationId,
  }) async {
    consentsGiven.add((version, installationId));
    final change = changeTextBeforeConsent;
    if (change != null) {
      changeTextBeforeConsent = null;
      consentVersion = change.$1;
      consentText = change.$2;
    }
    if (version != consentVersion) {
      throw const HrApiError(
        'FACE_CONSENT_STALE',
        'تغيّر نص الموافقة على بصمة الوجه؛ اقرأ النص الجديد ثم وافق عليه',
      );
    }
    consentedAt = DateTime(2026, 10, 28, 9, 40);
    withdrawnAt = null;
    faceConsentRequired = false;
    return _consent;
  }

  @override
  Future<HrFaceConsent> withdrawFaceConsent() async {
    if (consentedAt == null && !faceEnrolled) {
      throw const HrApiError(
        'FACE_CONSENT_NONE',
        'لا توجد موافقة على بصمة الوجه لسحبها',
      );
    }
    withdrawals++;
    consentedAt = null;
    withdrawnAt = DateTime(2026, 10, 28, 9, 41);
    faceEnrolled = false;
    return _consent;
  }

  String? askedFrom;
  (String, bool)? decidedDevice;
  (String, bool, String?)? decidedPunch;
  bool _deviceDecided = false;
  bool _punchDecided = false;

  @override
  Future<List<HrDeviceRequest>> deviceRequests() async => _deviceDecided
      ? const []
      : [
          HrDeviceRequest(
            id: 'r1',
            employee: const HrRef(id: 'e2', code: 'EMP-021', name: 'كريم عادل'),
            platform: 'ANDROID',
            deviceName: 'Android',
            model: 'Galaxy A54',
            appVersion: '1.4.0',
            takenByOther: true,
            replacesPhone: 'Redmi Note 12',
            requestedAt: DateTime(2026, 10, 28, 8, 12),
            version: 0,
          ),
        ];

  @override
  Future<List<HrPunch>> heldPunches() async => _punchDecided
      ? const []
      : [
          HrPunch(
            id: 'p7',
            punchType: 'IN',
            punchedAt: DateTime(2026, 10, 28, 8, 26),
            dateTrx: '2026-10-28',
            status: 'PENDING',
            employee: const HrRef(
              id: 'e3',
              code: 'EMP-033',
              name: 'محمود سعيد',
            ),
            location: const HrRef(
              id: 'l1',
              code: 'L1',
              name: 'موقع كمبوند النخيل',
            ),
            distanceM: 22,
            trustFlags: const ['OTHER_DEVICE'],
            note: 'الموبايل فصل شحن',
          ),
        ];

  @override
  Future<void> decideDeviceRequest(
    HrDeviceRequest request, {
    required bool approve,
    String? note,
  }) async {
    decidedDevice = (request.id, approve);
    _deviceDecided = true;
  }

  @override
  Future<void> decidePunch(
    HrPunch punch, {
    required bool approve,
    String? note,
  }) async {
    decidedPunch = (punch.id, approve, note);
    _punchDecided = true;
  }

  final List<HrPunch> _punches;
  PunchInput? punched;

  @override
  Future<HrToday> today({String? installationId}) async {
    askedFrom = installationId;
    return _today;
  }

  /// No team lines wait unless a test says so.
  @override
  Future<List<HrTimesheetDay>> teamTimesheet({
    required DateTime from,
    required DateTime to,
    bool companyWide = false,
  }) async => const [];

  HrToday get _today => HrToday(
    employee: const HrRef(id: 'e1', code: 'EMP-014', name: 'أحمد محمد علي'),
    status: 'ACTIVE',
    deviceStatus: deviceStatus,
    onBoundPhone: onBoundPhone,
    bindingRequested: bindingRequested,
    faceAvailable: faceAvailable,
    selfieRequired: selfieRequired,
    faceEnrolled: faceEnrolled,
    faceConsentRequired: faceConsentRequired,
    dateTrx: '2026-10-28',
    shift: HrShiftDay(
      code: 'S1',
      name: 'الوردية الصباحية',
      startTime: '08:00:00',
      endTime: '16:00:00',
      overnight: false,
      punchFrom: DateTime(2026, 10, 28, 6),
      punchTo: DateTime(2026, 10, 28, 20),
    ),
    attendanceType: 'SINGLE',
    places: const [
      HrPlace(
        id: 'l1',
        name: 'موقع كمبوند النخيل',
        lat: 30,
        lng: 31,
        radiusM: 150,
      ),
    ],
    punches: _punches,
    firstIn: _punches.isEmpty ? null : _punches.first.punchedAt,
    lastOut: _punches.where((p) => p.punchType == 'OUT').lastOrNull?.punchedAt,
    elapsedMinutes: _punches.isEmpty ? null : 97,
  );

  @override
  Future<HrFaceChallenge> faceChallenge() async =>
      const HrFaceChallenge(id: 'c1', action: 'TURN_LEFT');

  @override
  Future<HrPunch> punch(PunchInput input) async {
    punched = input;
    return HrPunch(
      id: 'p2',
      punchType: input.punchType,
      punchedAt: _now,
      dateTrx: '2026-10-28',
      status: 'ACCEPTED',
    );
  }

  @override
  Future<HrFaceStatus> enrolFace({
    required List<String> photoPaths,
    required String installationId,
    required bool livenessOk,
  }) async {
    if (faceConsentRequired) {
      throw const HrApiError(
        'FACE_CONSENT_REQUIRED',
        'لا يمكن تسجيل الوجه قبل الموافقة على استخدام بصمة الوجه',
      );
    }
    enrolled = (photoPaths, installationId, livenessOk);
    faceEnrolled = true;
    return HrFaceStatus(
      available: true,
      enrolled: true,
      photos: photoPaths.length,
    );
  }

  @override
  Future<List<HrPunch>> punches({DateTime? from, DateTime? to}) async => [
    HrPunch(
      id: 'p9',
      punchType: 'IN',
      punchedAt: DateTime(2026, 10, 27, 8, 47),
      dateTrx: '2026-10-27',
      status: 'ACCEPTED',
      location: const HrRef(id: 'l1', code: 'L1', name: 'موقع كمبوند النخيل'),
    ),
  ];

  HrTimesheetDay _day(
    String date,
    String status, {
    int late = 0,
    int overtime = 0,
    int worked = 480,
    bool missing = false,
    DateTime? checkIn,
    DateTime? checkOut,
    List<HrTimesheetLine> lines = const [],
  }) => HrTimesheetDay(
    workDate: date,
    shift: const HrRef(id: 's1', code: 'S1', name: 'الوردية الصباحية'),
    shiftStart: DateTime.parse('${date}T08:00:00'),
    shiftEnd: DateTime.parse('${date}T16:00:00'),
    dayType: 'WORKDAY',
    status: status,
    checkIn: checkIn,
    checkOut: checkOut,
    plannedMinutes: 480,
    workedMinutes: status == 'ABSENT' ? 0 : worked,
    lateMinutes: late,
    earlyLeaveMinutes: 0,
    permissionMinutes: 0,
    overtimeMinutes: overtime,
    approvedOvertimeMinutes: 0,
    missingPunch: missing,
    locked: false,
    lines: lines,
  );

  @override
  Future<List<HrTimesheetDay>> timesheet({DateTime? from, DateTime? to}) async {
    // The punch screen asks for today alone.
    if (from != null && from == to) {
      final ins = _punches.where(
        (p) => p.punchType == 'IN' && p.status == 'ACCEPTED',
      );
      return [
        if (ins.isNotEmpty)
          _day(
            '2026-10-28',
            'PRESENT',
            worked: 0,
            checkIn: ins.first.punchedAt,
          ),
      ];
    }
    return _month;
  }

  List<HrTimesheetDay> get _month => [
    _day(
      '2026-10-27',
      'PRESENT',
      late: 32,
      worked: 448,
      checkIn: DateTime(2026, 10, 27, 8, 47),
      checkOut: DateTime(2026, 10, 27, 16, 15),
      lines: const [
        HrTimesheetLine(
          lineType: 'LATE',
          status: 'APPLIED',
          minutes: 32,
          occurrence: 2,
        ),
      ],
    ),
    _day(
      '2026-10-26',
      'PRESENT',
      overtime: 90,
      worked: 570,
      checkIn: DateTime(2026, 10, 26, 7, 58),
      checkOut: DateTime(2026, 10, 26, 17, 30),
    ),
    _day('2026-10-25', 'ABSENT'),
    _day(
      '2026-10-23',
      'PRESENT',
      missing: true,
      checkIn: DateTime(2026, 10, 23, 8, 1),
    ),
    _day('2026-10-22', 'LEAVE', worked: 0),
  ];

  // The month's balance: no extra or short time, so no balance cards show.
  @override
  Future<HrHoursBalance> hoursBalance({
    required DateTime from,
    required DateTime to,
  }) async => const HrHoursBalance(
    days: 0,
    requiredMinutes: 0,
    workedMinutes: 0,
    lateMinutes: 0,
    extraMinutes: 0,
    shortageMinutes: 0,
    netMinutes: 0,
  );

  // The form's choices; the day does not matter to the fake.
  @override
  Future<HrRequestOptions> requestOptions({DateTime? on}) async =>
      const HrRequestOptions(
        leaveTypes: [
          HrLeaveType(
            id: 'lt1',
            code: 'ANN',
            name: 'إجازة اعتيادية',
            paid: true,
            attachmentRequired: false,
            active: true,
          ),
          HrLeaveType(
            id: 'lt2',
            code: 'SICK',
            name: 'إجازة مرضية',
            paid: true,
            attachmentRequired: true,
            active: true,
          ),
        ],
        balances: [
          HrBalance(
            leaveType: HrRef(id: 'lt1', code: 'ANN', name: 'إجازة اعتيادية'),
            year: 2026,
            entitledDays: '21',
            carriedDays: '3',
            usedDays: '7',
            pendingDays: '2',
            remainingDays: '17',
            availableDays: '15',
          ),
          HrBalance(
            leaveType: HrRef(id: 'lt2', code: 'SICK', name: 'إجازة مرضية'),
            year: 2026,
            entitledDays: '15',
            carriedDays: '0',
            usedDays: '1',
            pendingDays: '0',
            remainingDays: '14',
            availableDays: '14',
          ),
        ],
        permissions: HrPermissionUsage(
          fromDate: '2026-10-01',
          toDate: '2026-10-31',
          usedMinutes: 90,
          usedCount: 2,
          maxMinutes: 240,
          maxCount: 4,
        ),
      );

  @override
  Future<List<HrRequest>> requests({DateTime? from, DateTime? to}) async => [
    HrRequest(
      id: 'r1',
      requestType: 'LEAVE',
      leaveType: const HrRef(id: 'lt1', code: 'ANN', name: 'إجازة اعتيادية'),
      fromDate: '2026-11-02',
      toDate: '2026-11-04',
      days: '3',
      reason: 'ظرف عائلي',
      status: 'PENDING',
      createdAt: DateTime(2026, 10, 27, 10),
      attachmentRequired: false,
      cancellable: true,
      version: 0,
    ),
    HrRequest(
      id: 'r2',
      requestType: 'PERMISSION',
      fromDate: '2026-10-20',
      fromTime: '09:00:00',
      toTime: '11:00:00',
      minutes: 120,
      status: 'APPROVED',
      createdAt: DateTime(2026, 10, 19, 15),
      reviewedBy: 'م. خالد سمير',
      attachmentRequired: false,
      cancellable: false,
      version: 1,
    ),
    HrRequest(
      id: 'r3',
      requestType: 'ATTENDANCE_CORRECTION',
      fromDate: '2026-10-15',
      fromTime: '08:05:00',
      punchType: 'IN',
      reason: 'نسيت البصمة',
      status: 'REJECTED',
      reviewNote: 'لا يوجد ما يثبت الحضور في هذا الوقت.',
      createdAt: DateTime(2026, 10, 15, 18),
      attachmentRequired: false,
      cancellable: false,
      version: 1,
    ),
  ];

  @override
  Future<HrEmployeeProfile> profile() async => const HrEmployeeProfile(
    code: 'EMP-014',
    fullName: 'أحمد محمد علي',
    status: 'ACTIVE',
    contractType: 'PERMANENT',
    attendanceType: 'SINGLE',
    department: HrRef(id: 'd1', code: 'D1', name: 'إدارة المشروعات'),
    manager: HrRef(id: 'm1', code: 'EMP-003', name: 'م. خالد سمير'),
    jobTitle: 'مهندس موقع',
    nationalId: '29001011234567',
    phone: '01001234567',
    email: 'ahmed@bonyan.eg',
    birthDate: '1990-01-01',
    hireDate: '2022-03-15',
    shift: HrRef(id: 's1', code: 'S1', name: 'الوردية الصباحية'),
    location: HrRef(id: 'l1', code: 'L1', name: 'موقع كمبوند النخيل'),
    costCenter: HrRef(id: 'c1', code: 'PRJ-021', name: 'كمبوند النخيل'),
    username: 'ahmed',
  );
}

/// Presses the fingerprint until it fills and punches. Without [settle] it
/// stops while a toast is still on screen, to read it.
/// A day already closed: in at 8:04, out at 9:30.
final _inAndOut = [
  HrPunch(
    id: 'in',
    punchType: 'IN',
    punchedAt: DateTime(2026, 10, 28, 8, 4),
    dateTrx: '2026-10-28',
    status: 'ACCEPTED',
  ),
  HrPunch(
    id: 'out',
    punchType: 'OUT',
    punchedAt: DateTime(2026, 10, 28, 9, 30),
    dateTrx: '2026-10-28',
    status: 'ACCEPTED',
  ),
];

Future<void> _holdToPunch(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  final gesture = await tester.startGesture(tester.getCenter(target));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 900));
  await gesture.up();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Taps a button whose action waits on the sheet it opens: its busy mark
/// keeps turning, so the sheet is waited for without settling.
Future<void> _openSheet(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Opens the request form's type select and picks another type.
Future<void> _chooseType(
  WidgetTester tester, {
  required String from,
  required String to,
}) async {
  await tester.tap(
    find.descendant(of: find.byType(BottomSheet), matching: find.text(from)),
  );
  await tester.pumpAndSettle();
  // The open list floats over the sheet, after everything else.
  await tester.tap(find.text(to).last);
  await tester.pumpAndSettle();
}

class _SignedInGateway implements AuthGateway {
  @override
  String get savedTenant => 'SHG';

  @override
  Future<AuthUser?> currentUser() async => const AuthUser(
    id: 'user-1',
    name: 'أحمد محمد',
    username: 'ahmed',
    platformAdmin: false,
  );

  @override
  Future<AuthUser> login({
    required String tenant,
    required String username,
    required String password,
    String? code,
  }) async => (await currentUser())!;

  @override
  Future<void> logout() async {}
}
