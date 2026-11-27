# رد Apple: Guideline 2.1 (Information Needed)

Apple طلبت (27 نوفمبر 2026) تسجيل شاشة بالإضافة لخمس إجابات في خانة **Notes** بتاعة App Review Information، وبعدها إعادة تقديم.

## تسجيل الشاشة (على آيفون حقيقي)

1. Control Center ← زرار **Screen Recording**. لو مش ظاهر: Settings ← Control Center ← ضيفه.
2. ابدأ التسجيل **من الشاشة الرئيسية**، وبعدين دوس أيقونة Monetizer. Apple طالبة إن التسجيل يبدأ من فتح التطبيق.
3. التسلسل (دقيقتين لـ 3 تقريباً):
   1. شاشة الدخول: اكتب كود العميل التجريبي واسم الدخول والباسورد، وادخل.
   2. لوحة المتابعة.
   3. العهدة: الرصيد والحركات، وبعدها **إضافة بند** مصروف مع تصوير فاتورة.
   4. طلبات العهدة: طلب جديد، أو موافقة على طلب.
   5. طلبات الموافقة: افتح طلب ووافق عليه.
   6. ملف مركز تكلفة، والمعاينات.
   7. جرس الإشعارات.
   8. القايمة الجانبية: افتح **سياسة الخصوصية**، وبعدها **الدعم الفني** (فيها فورم طلب حذف الحساب).
   9. تسجيل الخروج.
4. وقّف التسجيل. الفيديو بيتحفظ في الصور.
5. ارفعه في خانة **Attachment** في App Review Information. لو الحجم كبير، ارفعه **Unlisted** على YouTube أو كلينك Google Drive متاح لأي حد معاه اللينك، وحط اللينك في أول سطر من النص اللي تحت.

استخدم **الحساب التجريبي** بس، علشان ما تظهرش بيانات أي عميل حقيقي في التسجيل.

## النص اللي يتحط في Notes (بالإنجليزي)

```
1. SCREEN RECORDING
Attached to this submission (recorded on a physical iPhone running the latest iOS). It starts at app launch and shows sign-in, the dashboard, custody and expenses (adding an expense with an invoice photo), custody requests, the approvals inbox, a cost-centre file, inspections, notifications, the privacy and support pages, and sign-out.
[If the attachment is too large: <video link>]

2. PURPOSE AND TARGET AUDIENCE
Monetizer is a business-to-business SaaS for contracting and multi-branch companies. Each subscribing company manages employee custody (cash advances), expenses with invoice photos, approval chains, project cost centres, contractor extracts, purchasing and warehouses, and customer inspections.
It replaces paper receipts, spreadsheets and phone approvals: employees record expenses and photograph invoices on site, managers approve requests from their phone and get notified instantly, and the company sees custody balances and project costs in real time.
Target audience: employees, site engineers, accountants and managers of companies that subscribe to Monetizer. It is offered to any company that subscribes, not built for a single organisation; each company's data is isolated and its administrator creates its users.

3. HOW TO ACCESS THE APP
Demo account (production server, sample data in every screen):
- Customer code: <DEMO CUSTOMER CODE>
- Username: <demo username>
- Password: <demo password>
On the login screen enter the customer code, username and password, then tap "تسجيل الدخول" (Sign in). The interface is Arabic.
If the app offers to link the device for Face ID sign-in, tap "دخول فقط" (Sign in only).
Main features after sign-in: open the menu (top right). The dashboard opens first. Custody ("العهدة") shows the balance and movements; "إضافة بند" adds an expense with a camera photo. "طلبات الموافقة" lists requests waiting for approval. Notifications are under the bell icon.

Accounts and deletion: there is no account creation in the app. Each company's administrator creates its users from the web system. Users can request deletion of their account and data from the support link in the app menu, or at https://fundflow-stg.up.railway.app/delete-account. The policy is at https://fundflow-stg.up.railway.app/privacy.
The app has no user-generated content shared publicly, no social features, no messaging and no paid content or in-app purchases. Companies subscribe outside the app.

4. EXTERNAL SERVICES
- Our own backend API (hosted on Railway cloud servers): all business data and sign-in.
- Google Firebase Cloud Messaging with Apple Push Notification service: push notifications only (no record contents beyond the notification text).
- Inspection addresses open in the device's maps app via a standard Google Maps link.
No third-party sign-in, no payment processors, no advertising or analytics SDKs, no AI services.

5. REGIONAL DIFFERENCES
None. The app works the same in all regions. The interface is Arabic; amounts are shown in each company's currencies (for example EGP and SAR).

6. REGULATED INDUSTRY
Not applicable. Monetizer is an internal bookkeeping and approval tool for companies. It does not move, hold or transfer money, and offers no banking, lending, payment, investment or insurance services. Amounts recorded in the app reflect money handled by the company outside the app.
```

## قبل إعادة التقديم

- بدّل `<DEMO CUSTOMER CODE>` وبيانات الدخول بالقيم الحقيقية للحساب التجريبي، وجرّب الدخول بيها من موبايلك.
- لو ما ارفعتش الفيديو في Attachment، حط اللينك مكان `<video link>`، وإلا امسح السطر ده.
- خانة Notes حدها 4000 حرف، والنص ده حوالي 3000.
- بعد ما تحفظ: **Resolution Center** ← اكتب رد قصير، زي «We've added the screen recording and the requested information to the App Review notes.». وبعدها **Submit for Review** تاني.

## لو Apple ردّت بـ Guideline 3.2 (تطبيق لشركة معينة)

الرد: التطبيق SaaS متاح لأي شركة تشترك، ومش معمول لمؤسسة واحدة، والجزء 2 فوق بيوضح ده. ولو أصرّوا، البديل **Unlisted App Distribution**: التطبيق يفضل على الـ App Store بس من غير ما يظهر في البحث، ويتنزّل باللينك. بيتطلب من فورم Apple:
https://developer.apple.com/support/unlisted-app-distribution/
