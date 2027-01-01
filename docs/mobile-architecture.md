# FundFlow mobile architecture decisions

## Theme tokens

The app reads the tenant theme from `/api/organization/context`. All nine web
themes map into one Flutter `AppTokens` theme extension. Screens use semantic
tokens such as `brand`, `canvas`, `line`, `success`, `warning`, and `danger`
instead of literal colors. Spacing and corner radii use `AppSpace` and
`AppRadius`.

## Mobile interaction conventions

Application screens are RTL from the root. Text starts from the right and page
actions sit on the physical left. Data screens use `AppRefreshPage`; users
refresh them by pulling down, including when a page is shorter than the
viewport. Do not add refresh buttons to page headers.

Primary navigation uses an RTL side drawer, matching the web application. The
drawer shows the active company and lets users switch between their available
company memberships. The choice lives only in this workspace's memory (see
[Company selection](#company-selection)); the company-scoped screens are
rebuilt for the new company.

The drawer lists its groups in the same order as the web sidebar: the board,
tasks, approvals, custody, finance, contractors and extracts, projects,
purchasing and stores, HR, clients and inspections, then settings. Reference
screens such as stores, suppliers and materials close their group. Unlike the
web, the drawer has no module hub pages: every screen opens straight from the
menu, so a phone user reaches it in one tap. `_WorkspaceShellState._leading`
holds the order and `_WorkspaceDrawerState._groupFor` the groups. The shared
plan is in the backend repository's `docs/navigation-menu.md`.

## Going back

No screen draws a back arrow (decided 25 Dec 2026). Going back is the phone's
own back button or gesture, or a swipe inward from the leading edge.

- The company bar (menu, company, notifications) is fixed on every page. It does
  not hide while scrolling. Pages pushed with `AppPageRoute` open under it, in
  the shell's own navigator, and go back through the route itself. Sheets and
  the face camera use the root navigator, so they cover the bar.
- Choosing a menu page, another company or a notification closes the open detail
  pages. If the page on top holds unsaved entries, its question about leaving
  shows instead and nothing else happens.
- A record opened inside a shell page is wrapped in `AppRecordBack`
  (`AppScreen.onBack` does it). Back closes the record first, then returns to
  the previous page. A record on a hidden page never takes the back.
- `AppUnsavedGuard` asks before leaving unsaved entries. It adds its own edge
  swipe, because iOS turns the route's swipe off while leaving is guarded.
- Sheets and the face camera keep their close button.

## Authorization

The mobile app uses the same permission codes returned by the web context API.
Navigation items and page actions are derived from the active membership's
`permissionCodes`; they are never inferred from a role name. Switching company
therefore rebuilds the drawer and the current screen using that company's
permissions. The backend remains responsible for enforcing authorization on
every API request.

## Single-device biometric login

MFA is outside the current mobile scope. Each user may register one mobile
device. The backend device table must enforce a unique `user_id`; registering a
replacement device first revokes and deletes the previous credential.

The app never reads or uploads biometric data. It creates a device-bound private
key in Secure Enclave or Android Keystore, protected by Face ID, Touch ID, or a
strong Android biometric. The backend stores only the public key and device
metadata. After the initial password login, authentication uses a server
challenge signed by that key. An administrator can reset the registered device,
after which password login is required to enroll another device.

Suggested server fields are `user_id`, `device_id`, `platform`, `display_name`,
`public_key`, `created_at`, `last_used_at`, `revoked_at`, and `credential_version`.

## Offline-first synchronization

The mobile database will contain cached read models and an outbox. Every local
mutation receives a stable UUID `clientOperationId`, creation time, payload,
attachment paths, retry count, and one of `pending`, `syncing`, `synced`, or
`failed`. The UI renders local data immediately and shows the synchronization
state beside the affected row.

When connectivity returns, the sync worker sends outbox entries in creation
order. The backend must persist `clientOperationId` per company and return the
original result for a repeated operation, preventing duplicate requests,
expenses, or transfers. Updates carry the server `version`; a version conflict
stops that record and asks the user to refresh or resolve it. Images remain in
app storage until their owning operation succeeds.

Before device reset or logout, the app must report unsynchronized operations.
Resetting a device credential does not silently delete business data waiting in
the outbox.

## Company selection

The server stores no selected company. Each workspace (`WorkspaceController`
with its `ApiClient`) selects one in memory; nothing is persisted, so a restart
or a new login chooses again.

| Step | Request | Result |
| --- | --- | --- |
| Discover | `GET /api/organization/context` without `X-Company-Id` | memberships, `activeCompanyId: null` |
| Validate a choice | `POST /api/organization/context/company` `{companyId}` | `204`, nothing stored |
| Open the company | `GET /api/organization/context` with `X-Company-Id` | the same company as `activeCompanyId`, its permissions |

- After login: no memberships shows «لا توجد شركة متاحة لحسابك» with logout;
  one membership is validated and opened at once; several show «اختيار الشركة».
  A platform admin without memberships keeps the shell as before.
- If membership ends during automatic selection, refresh the list once and
  wait for an explicit choice even if only one company remains.
- A switch validates the new company, then loads its context. The previous
  company's pages, counts and pending replies are dropped.
- `WorkspaceController.reloadContext` (on app resume) loads the context again
  with the current company in `X-Company-Id`, so permission changes apply and
  revoked access is detected without changing company.

## Expected company on API requests

The workspace listener updates the API company and cache before loading approval counts. The client captures the company before CSRF or file preparation and sends it in `X-Company-Id` on every company request, including file uploads and downloads. Authentication (`/auth/`), platform (`/platform/`) and the two context routes above go without the header unless the workspace validates an explicit company. A local switch during CSRF preparation cancels the write, and any company reply that arrives after a switch is discarded (`ApiClient.companyId` advances a generation). Reopen the form under the intended company; nothing is resubmitted. Existing financial receipt keys remain scoped to the account and company.

`ApiClient._rejectCompanyResponse` handles refusals for every request:

| Reply | Effect |
| --- | --- |
| `400 COMPANY_REQUIRED`, `403 COMPANY_ACCESS_REVOKED`, `403 COMPANY_INACTIVE` | The client drops the company and calls `onCompanyAccessLost`. `WorkspaceController.blockCompany` hides the workspace at once, the shell closes open sheets and dialogs, and the Arabic explanation from `companyAccessMessages` is shown. Memberships are refreshed and the user must pick a company even if only one remains; logout stays available. The request throws `CompanyAccessException` and is never retried, financial writes included. |
| `403 PERMISSION_DENIED` | Only that action fails with the server message; the workspace stays open. |
| `401` (`SESSION_EXPIRED`) | The session is cleared and the login screen opens. |

Other errors, including `409` replies, remain ordinary action errors.

Run `flutter test test/company_access_test.dart test/company_request_test.dart test/security_regression_test.dart test/workspace_test.dart` to check company selection, refusals, context changes and financial retries.

### Company currencies

A currency is identified by its global UUID. Requests, comparisons and form
values use `currencyId` (`principalCurrencyId` on a loan); `currencyCode` and
`currencyCodeAr` in responses are labels only. The app converts nothing between
currencies.

`GET /api/currencies`, with the workspace's `X-Company-Id`, returns:

```json
{
  "defaultCurrencyId": "00000000-0000-0000-0000-000000000002",
  "currencies": [
    {
      "id": "00000000-0000-0000-0000-000000000002",
      "code": "SAR",
      "codeAr": "ر.س",
      "nameAr": "ريال سعودي",
      "nameEn": "Saudi Riyal",
      "decimals": 2,
      "active": true
    }
  ]
}
```

The server decides the company's default: it follows the treasury, and is EGP
for a new company without one. The app holds no fixed currency.

| Use | Source | When it fails |
| --- | --- | --- |
| Choosing a purchase order's currency | A fresh catalog each time the form opens (`CurrencyRepository`) | The form shows the error with a retry, and saving waits |
| Label of an amount with its own currency (treasury, loan, purchasing document) | The response | The ISO code is shown |
| Label of an amount without one (custody, extracts, work orders, inspections, cash invoices) | The company default through `CompanyCurrencyScope.labelOf` | The amount is shown without a unit, never with a guessed one |

`CompanyCurrencies` loads the catalog for labels in the background, the first
time a screen needs one, and keeps it in memory. A failed load rests 30 seconds
before another screen build repeats it. Returning to the app rereads a catalog
already in use, so a default changed by the first treasury appears then. A
company switch, refusal or logout drops it, and late replies are ignored.

The follow-up board's cache entry was renamed (`dashboard-currency-ids`), so a
board saved before the IDs is not read. Deploy the backend that accepts
`currencyId` before this version; older app versions still send `currencyCode`.

Run `flutter test test/currency_ids_test.dart` to check these rules.

### Cost direction options

Treasury invoices and custody review read `costDirectionEnabled`, `costDirectionInternalOnly` and `labels` from `/api/settings/cost-directions/options` for the selected company. Deploy with the matching CC-04E.2-A backend. Inactive labels remain available for historical display.
