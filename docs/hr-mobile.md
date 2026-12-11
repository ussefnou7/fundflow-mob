# HR in the mobile app

HR ships in the app (brought back from `parked/hr` on 11 Dec 2026, branch
`hr/unpark`). It was kept out of the first store builds (1.0/1.1); the parking
commit is 195959f.

## Where it lives

- Dart: `lib/features/hr` (application, data, domain, presentation); tests
  `test/hr_screens_test.dart`, `test/site_watch_test.dart`,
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
    («تسجيل بصمة»), with the site watch; «حضور الفريق» for managers and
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

## Site watch (مراقبة مغادرة الموقع)

The manager hears when an employee leaves the site they punched in at, turns
location off, or their phone goes silent, from the punch-in to the punch-out.
Nothing is tracked: the phone sends only its distance from the site. Design:
the Claude Docs page «تصميم تنبيه مغادرة موقع البصمة».

Server side (FundFlow, V27): `/api/hr/site-watch/*`, company switch in HR
settings («مراقبة مغادرة الموقع»), off by default.

Code:

- Dart: `lib/features/hr/application/site_watch.dart` (native interface +
  `SiteWatchCoordinator`), `presentation/site_watch_card.dart` (status card +
  the stores' disclosure), wired in `attendance_punch_screen.dart` through the
  optional `siteWatch:` argument. `HrToday.siteWatch` and
  `HrRepository.siteWatchToken` carry the server's side.
- Native: `android/app/src/main/kotlin/com/monetizer/app/sitewatch/*.kt`,
  `ios/Runner/SiteWatch.swift`.

The native side runs with the app closed and reports with the watch's own
token (`X-Site-Watch-Token`), since the app's session lives only in memory.

Location sets: the server's watch carries `sites` (the punch site first, then
every other open site of the employee's location set, each with its id,
lat/lng and watched radius; `HrSiteWatch.sites`). The Dart side hands them to
the native side in `start` as `sites: [{id, name, lat, lng, radiusM}]`. The
phone registers a circle per site (geofence id = location id on Android, up
to 100; region `site:<id>` on iOS, up to 20, the punch site always first),
measures its distance from every site, and is inside while inside any of
them (`SiteWatchRules` in `SiteWatchSites.kt`, `decisive` in
`SiteWatch.swift`: a reading blurred beyond the widest circle decides
nothing, as on the server). Heartbeats and events send the nearest distance
as `distanceM` plus `sites: [{locationId, distanceM}]` (nearest 50); an exit
from one circle while still inside another is not sent. Radii, the minimum
radius and the grace stay the server's. With no `sites` (an older server, or
a watch saved before) the single circle is watched as before and reports
carry `distanceM` alone. Server side: FundFlow `hr/complete` 5f9a254.

### Native wiring

- Android: `android/app/src/main/kotlin/com/monetizer/app/sitewatch/`,
  registered in `MainActivity.kt` (`configureFlutterEngine`, and
  `onRequestPermissionsResult` hands the answers to the plugin). Dependencies
  in `android/app/build.gradle.kts`: `play-services-location:21.3.0`,
  `core-ktx:1.13.1`. Manifest: the service (`foregroundServiceType=location`),
  the geofence receiver and the boot receiver (`BOOT_COMPLETED`,
  `MY_PACKAGE_REPLACED`), plus the permissions below.
- iOS: `ios/Runner/SiteWatch.swift` in the Runner target;
  `AppDelegate.swift` calls `SiteWatch.shared.resumeIfNeeded()` on launch
  (iOS relaunches the app in the background for a crossing) and registers the
  channel with the registrar of a plugin named `SiteWatch`.

### Permissions

Android (`AndroidManifest.xml`): `ACCESS_FINE_LOCATION`,
`ACCESS_COARSE_LOCATION`, `CAMERA` (with `android.hardware.camera*` features
not required), `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`,
`FOREGROUND_SERVICE_LOCATION`, `RECEIVE_BOOT_COMPLETED`
(`POST_NOTIFICATIONS` was already there).

iOS (`Info.plist`): `UIBackgroundModes` gains `location`;
`NSLocationWhenInUseUsageDescription`,
`NSLocationAlwaysAndWhenInUseUsageDescription` and the face wording in
`NSCameraUsageDescription` (texts in the plist).

### Before a store submission with HR

1. Play Console: the Location permissions declaration (background location,
   with a short video of the feature), the foreground service type
   declaration (location), and the Data safety answers (location and photos
   collected, for app functionality, not shared).
2. App Store Connect: the privacy labels (precise location and photos linked
   to the user, app functionality) and review notes: what the watch does, a
   test account with a site and a punch ready, and that it stops at the
   punch-out.
3. Privacy: the web `/privacy` page gains the paragraph matching the
   disclosure (when location is used, what is sent, who sees it, when it
   stops), and the face consent.
4. Pushes: the server mutes `HR_` kinds
   (`fundflow.firebase.muted-kind-prefixes`); lift it when HR ships.
5. Test on real phones (see the design page's checklist), Xiaomi/Realme
   included, before turning the site watch on for a real company.
