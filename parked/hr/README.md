# HR (parked)

The HR module is kept out of the mobile app for the store release: no HR
screen, notification, permission or native plugin ships in the Android or iOS
build. The code is kept here, with the same paths it had, so it can come back.

## Bringing it back

1. Move the code and tests back:
   - `parked/hr/lib/features/hr` → `lib/features/hr`
   - `parked/hr/test/*.dart` → `test/`
   - `parked/hr/test/goldens/*.png` → `test/goldens/`
2. Add the packages back to `pubspec.yaml` (listed there in a comment):
   `geolocator`, `camera`, `google_mlkit_face_detection`.
3. Add back the permissions:
   - Android `AndroidManifest.xml`: `ACCESS_FINE_LOCATION`,
     `ACCESS_COARSE_LOCATION` and `CAMERA`.
   - iOS `Info.plist`: `NSLocationWhenInUseUsageDescription`, and the face
     photo wording in `NSCameraUsageDescription`.
4. Re-wire it, using the commit that parked it as the guide:
   `lib/main.dart` (HrRepository, DevicePunchSensors),
   `WorkspaceController` (hr, punchSensors, approvals) and
   `workspace_shell.dart` (HR pages, drawer group, push routing).
   Remove the `HR_` filter in `notification_models.dart` and add the HR
   titles back.
   «موافقات الحضور» is a tab of «سجل الحضور» (`showApprovals: true`); give it
   `companyWide: true` for holders of `HR_ATTENDANCE_REVIEW`, so penalties
   awaiting approval show beside the overtime. It reads
   `/api/hr/timesheets/team` (last 30 days) and decides lines through
   `/api/hr/timesheet-lines/{id}/approve|reject`.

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
  enrolment again to punch by face) while a consent or a face stands. Pass
  the phone's `installationId` to `EmployeeProfileScreen` when re-wiring.
- Tests: `test/hr_screens_test.dart` group «face consent»,
  `test/face_consent_repository_test.dart` (the endpoints and codes).

## Site watch (مراقبة مغادرة الموقع)

The manager hears when an employee leaves the site they punched in at, turns
location off, or their phone goes silent, from the punch-in to the punch-out.
Nothing is tracked: the phone sends only its distance from the site. Design:
the Claude Docs page «تصميم تنبيه مغادرة موقع البصمة».

Server side (FundFlow, V27): `/api/hr/site-watch/*`, company switch in HR
settings («مراقبة مغادرة الموقع»), off by default.

Code kept here:

- Dart: `lib/features/hr/application/site_watch.dart` (native interface +
  `SiteWatchCoordinator`), `presentation/site_watch_card.dart` (status card +
  the stores' disclosure), wired in `attendance_punch_screen.dart` through the
  optional `siteWatch:` argument. `HrToday.siteWatch` and
  `HrRepository.siteWatchToken` carry the server's side.
- Native: `native/android/kotlin/com/monetizer/app/sitewatch/*.kt`,
  `native/ios/SiteWatch.swift`.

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

### Bringing the site watch back (after HR itself, above)

1. Dart: pass the coordinator to «سجل الحضور» where the shell builds it; it
   hands it on to the punch screen, which now opens inside the log (the
   «تسجيل بصمة» button), not as its own route:
   ```dart
   AttendanceLogScreen(
     repository: hr,
     sensors: punchSensors,
     siteWatch: SiteWatchCoordinator(
       native: const MethodChannelSiteWatch(),
       issueToken: hr.siteWatchToken,
       baseUrl: AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), ''),
     ),
   )
   ```
2. Android:
   - Copy `native/android/kotlin/com/monetizer/app/sitewatch/` to
     `android/app/src/main/kotlin/com/monetizer/app/sitewatch/`.
   - `android/app/build.gradle.kts` dependencies:
     `implementation("com.google.android.gms:play-services-location:21.3.0")`
     and `implementation("androidx.core:core-ktx:1.13.1")`.
   - `MainActivity.kt`:
     ```kotlin
     private var siteWatch: SiteWatchPlugin? = null

     override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
         super.configureFlutterEngine(flutterEngine)
         siteWatch = SiteWatchPlugin(this, flutterEngine.dartExecutor.binaryMessenger)
     }

     override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
         super.onRequestPermissionsResult(code, permissions, results)
         siteWatch?.let { it.onPermissionResult(code) || it.onBackgroundResult(code) }
     }
     ```
   - `AndroidManifest.xml`, besides HR's own location permissions:
     ```xml
     <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION"/>
     <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
     <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
     <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>

     <service android:name=".sitewatch.SiteWatchService"
         android:exported="false"
         android:foregroundServiceType="location"/>
     <receiver android:name=".sitewatch.SiteWatchGeofenceReceiver" android:exported="false"/>
     <receiver android:name=".sitewatch.SiteWatchBootReceiver" android:exported="false">
         <intent-filter>
             <action android:name="android.intent.action.BOOT_COMPLETED"/>
             <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
         </intent-filter>
     </receiver>
     ```
   - Play Console: the Location permissions declaration (background location,
     with a short video of the feature) and the foreground service type
     declaration (location).
3. iOS:
   - Add `native/ios/SiteWatch.swift` to the Runner target in Xcode.
   - `AppDelegate.swift`: in `didFinishLaunchingWithOptions` call
     `SiteWatch.shared.resumeIfNeeded()` (iOS relaunches the app in the
     background for a crossing), and in `didInitializeImplicitFlutterEngine`
     `SiteWatch.shared.register(messenger: engineBridge.applicationRegistrar.messenger())`
     (or the registrar of a plugin named `SiteWatch`).
   - `Info.plist`: `UIBackgroundModes` gains `location`;
     `NSLocationAlwaysAndWhenInUseUsageDescription` =
     «نستخدم موقعك أثناء الدوام فقط لمعرفة إذا غادرت موقع العمل الذي بصمت منه. لا نحفظ مسارك.»;
     `NSLocationWhenInUseUsageDescription` =
     «نستخدم موقعك عند البصمة للتأكد أنك في موقع العمل.».
   - App Review notes: what the watch does, a test account with a site and a
     punch ready, and that it stops at the punch-out.
4. Privacy: the web `/privacy` page gains the paragraph matching the
   disclosure (when location is used, what is sent, who sees it, when it stops).
5. Pushes: the server mutes `HR_` kinds (`fundflow.firebase.muted-kind-prefixes`);
   lift it for `HR_SITE_` when HR ships.
6. Test on real phones (see the design page's checklist), Xiaomi/Realme
   included, before turning the switch on for a real company.
