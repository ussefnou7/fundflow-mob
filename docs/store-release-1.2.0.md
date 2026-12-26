# إطلاق 1.2.0 على App Store و Google Play

أول نسخة فيها الحضور والانصراف. **من غير متابعة الموقع في الخلفية:** Apple رفضت `1.2.0 (9)` يوم 16 ديسمبر 2026 بسببها (Guideline 2.5.4)، فاتشالت من الآيفون وأندرويد. الموقع بيتاخد لحظة البصمة بس والتطبيق مفتوح.

## 1. السيرفر والويب (قبل أي تقديم)
- [ ] push ونشر الباك إند.
- [ ] push ونشر الويب، و`/privacy` يبقى تاريخها 16 ديسمبر 2026.

## 2. حساب المراجع على الـproduction
- [ ] شركة تجربة، **مش** شركة حقيقية.
- [ ] مستخدم وموظف مربوطين ببعض، من غير موبايل مربوط ومن غير MFA.
- [ ] نوع الحضور **«حر»**، علشان البصمة تتقبل من أي مكان، ووردية شغالة.

## 3. App Store
- [ ] push للتاج، وCodemagic يرفع build جديد على TestFlight.
- [ ] تجربة البصمة على آيفون: إذن الموقع المطلوب «أثناء استخدام التطبيق» بس.
- [ ] في نسخة 1.2.0 المرفوضة: شيل build 9 واختار الجديد.
- [ ] الـNotes تحت، وبعدها الرد على Apple، وبعدها Resubmit.

App Privacy (كل بند: Linked to the user، وApp Functionality، ومن غير tracking): Precise Location، وPhotos or Videos، وSensitive Info (بصمة الوجه الرقمية)، مع البنود القديمة.

### الرد على Apple

```
Hello,

Thank you for the review. We have removed background location from the app. The new build no longer declares "location" in UIBackgroundModes and no longer requests "Always" location access. Employees' locations are not tracked: location is read only while the app is open, at the moment the employee taps check-in or check-out, to confirm they are at the work site.

Please review the new build. Thank you.
```

### Notes للمراجع

```
Monetizer is a business app for construction companies. Accounts are created by each company's administrator; there is no sign-up in the app.

ATTENDANCE
Open the menu, then «الحضور» (Attendance), to check in or out with the demo account.
- Location ("While Using the App" only): read once at check-in/check-out to confirm the employee is at the work site. The app does not use background location.
- Front camera: if the company requires a face check, the employee first sees a consent screen. Photos are matched on our servers and are never shared with third parties.

Fingerprint / Face ID sign-in is handled by iOS on the device.
```

## 4. Google Play
- [ ] بعد ما 1.1.0 (2) تنزل Production.
- [ ] الملف: `build/release-1.2.0/monetizer-1.2.0-3.aab` (versionCode 3).
- [ ] **مش محتاجين** فيديو، ولا Location permissions declaration للخلفية، ولا Foreground service declaration.
- [ ] Data safety: ضيف Location ← **Precise** و**Approximate** (Collected، مش Shared، الغرض App functionality)، وخلّي Photos تشمل صور الوجه.

## 5. What's New

```
- الحضور والانصراف من الموبايل، مع التحقق من الموقع والوجه.
- طلبات الإجازات والأذونات والمأموريات، ومتابعة الموافقات.
- «فريقي اليوم» للمدير: حضور فريقه وغيابه وتأخيره.
- لوحة متابعة جديدة للموظف.
- تحسينات وإصلاحات.
```

## 6. بعد النشر
- [ ] أي حد سجّل وجهه على آيفون قبل 1.2.0: الـHR تعمل له إعادة ضبط للوجه.
