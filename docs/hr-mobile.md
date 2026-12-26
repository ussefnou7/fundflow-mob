# HR in the mobile app

HR ships in the app (brought back from `parked/hr` on 11 Dec 2026, branch
`hr/unpark`). It was kept out of the first store builds (1.0/1.1); the parking
commit is 195959f.

## Where it lives

- Dart: `lib/features/hr` (application, data, domain, presentation); tests
  `test/hr_screens_test.dart`,
  `test/face_liveness_test.dart`, `test/face_consent_repository_test.dart`,
  goldens `test/goldens/hr_*.png`.
- Packages: `geolocator`, `camera`, `google_mlkit_face_detection`.
- Wiring: `lib/main.dart` (HrRepository, DevicePunchSensors),
  `WorkspaceController` (`hr`, `punchSensors`, `hrApprovals`, loaded beside
  the workflow count) and `workspace_shell.dart`.
- Drawer group «الموارد البشرية»:
  - «لوحة الموارد البشرية» for managers (decides on phones/punches, or holds
    `HR_ATTENDANCE_REVIEW`, `HR_REQUESTS_APPROVE` or `HR_PAYROLL_VIEW`);
  - «سجل الحضور» for `HR_ATTENDANCE_PUNCH`: the punch screen opens inside it
    («تسجيل بصمة»); «حضور الفريق» for managers and
    «موافقات الحضور» (`showApprovals`) for those who decide, company-wide for
    `HR_ATTENDANCE_REVIEW`. It reads `/api/hr/timesheets/team` (last 30 days)
    and decides lines through `/api/hr/timesheet-lines/{id}/approve|reject`.
    The drawer count is the HR approval summary's waiting items;
  - «الطلبات» (`HR_REQUESTS_CREATE` or managers), «قسائم المرتب» and
    «ملف الموظف» (punch or request holders; the profile gets the phone's
    installation id for the face consent).
- Notifications: every `HR_` kind shows in the inbox with its title
  (`notification_models.dart`). Opening one goes to «الطلبات» for
  `HR_REQUEST_*` and to «سجل الحضور» for the rest (a `*_PENDING` kind
  refreshes the approval count first).

## Punch card (قرص الوردية)

`presentation/attendance_punch_card.dart`, on the punch screen only.

- Order: shift and standing («لم يُسجَّل الحضور», «حاضر», «تم الانصراف»), the
  server's time, the dial, the other punch type, the place, the day's times.
- The ring shows the share of the shift's time that has passed
  (`HrToday.shiftProgress`), drawn on the phone from the server's clock and
  the shift's times. It is not a record of hours worked. No shift, empty ring.
- The centre is the hold-to-punch button (750 ms, unchanged). It turns
  outlined once the day has a check-out (`HrToday.dayDone`), and grey when the
  phone may not punch. The expected type is chosen; the line under it swaps it.
- The place line says before pressing whether the punch goes with a note to
  HR (out of range, no location, mock location). The rules are unchanged.
- The punch hours show only when the time is outside them.
- «ملخص اليوم» shows only what the card does not: lateness, early leave,
  permission, overtime, a day status other than present, held punches, and
  the worked hours when they differ from the time present.

Two durations, both from the server, never calculated on the phone:

| On screen | Field | Meaning |
| --- | --- | --- |
| «مدة التواجد» | `elapsedMinutes` (`/attendance/me/today`), not stored | first check-in to the last check-out, or to the moment of the request; held punches count |
| «ساعات العمل» | `workedMinutes` (`hr_timesheets.worked_minutes`) | accepted punches, inside the shift only, plus permission; overtime apart; 0 until the check-out |

Example, shift 8:00–16:00, in 7:30, out 17:00: present 9:30, worked 8:00.

## Face punch and the employee's consent (الموافقة على بصمة الوجه)

A face is enrolled only under the employee's own consent to the server's
current consent text (Egypt PDPL 151/2020). Server side: FundFlow
`hr/complete` 681474d / 6757968 (V34), codes in `docs/api-errors.md`
«البصمة وبصمة الوش».

- `GET /api/hr/face/consent` → `{version, text, consented, consentedAt,
  withdrawnAt}` (`HrFaceConsent`); `POST` `{version, installationId}` → 201;
  `DELETE` withdraws and deletes the face. `HrRepository.faceConsent`,
  `giveFaceConsent`, `withdrawFaceConsent`, `faceStatus` (`/face/me`, with
  `consented`).
- Refusals the screens act on come as `HrApiError` with the server's `code`
  and `message` (`hrErrorMessages` holds the Arabic when the server sends
  none): `FACE_CONSENT_REQUIRED` (422, enrolment), `FACE_CONSENT_STALE`
  (409, the text changed), `FACE_CONSENT_NONE` (409, nothing to withdraw),
  `FACE_CONSENT_SELF_ONLY` (403).
- `presentation/face_consent_sheet.dart`: «الموافقة على بصمة الوجه», the
  server's text as it is with its version, «أوافق» / «لا أوافق». A stale
  text is read again and shown with the server's notice. `askFaceConsent`
  returns at once when the consent already stands.
- Punch screen: enrolment asks the consent first when `/me/today` says
  `faceConsentRequired` (no photo is taken before it); «لا أوافق» enrols
  nothing and a notice sends the employee to HR for another attendance
  method. A server that still answers `FACE_CONSENT_REQUIRED` gets the sheet,
  then the same photos. A face enrolled before consent was asked
  (`faceConsentPending`: required and enrolled) keeps punching; a notice with
  «عرض النص» asks once per visit.
- «ملف الموظف» gains «بصمة الوجه» while face punch is on: enrolled or not,
  the consent's date (or its withdrawal), «الموافقة على بصمة الوجه» while
  none stands and «سحب الموافقة» (confirmed: the face is deleted, consent and
  enrolment again to punch by face) while a consent or a face stands. The
  shell passes the phone's `installationId` to `EmployeeProfileScreen`.
- Tests: `test/hr_screens_test.dart` group «face consent»,
  `test/face_consent_repository_test.dart` (the endpoints and codes).

## Site watch (مراقبة مغادرة الموقع): taken out on 16 Dec 2026

The app no longer watches whether an employee leaves the site they punched in
at. Apple refused 1.2.0 (9) on guideline 2.5.4: background location whose only
use is tracking employees is not accepted on the App Store. It was removed on
Android too, so both phones behave the same and Google Play needs no background
location or foreground service declaration.

- The code (Dart, Kotlin, Swift) is in the history: commit 261717b.
- The server and web sides are gone too: migration V38 drops its tables and
  settings, and the boards no longer show «خارج الموقع».
- Next idea (user, 16 Dec): reminder-like. A notification during the shift, the
  employee opens the app and confirms where they are. Location only while the
  app is open. Not designed yet.

## Permissions

Location is used only while the app is open, at the punch.

- Android: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `CAMERA` (camera
  features not required). Do not add `ACCESS_BACKGROUND_LOCATION` or
  `FOREGROUND_SERVICE_LOCATION`.
- iOS: `NSLocationWhenInUseUsageDescription` and `NSCameraUsageDescription`.
  `UIBackgroundModes` holds `remote-notification` only.
- `geolocator` can ask for "Always" by itself;
  `BYPASS_PERMISSION_LOCATION_ALWAYS` (Podfile and `codemagic.yaml`) leaves
  that request out of the iOS build.

Store answers: `docs/store-release-1.2.0.md`.
