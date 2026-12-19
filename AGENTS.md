# FundFlow engineering rules

Read these rules before editing. They cover this repository, including tests.
Follow them for every new or modified method. Leave unrelated legacy code and
other contributors' changes alone. Never hand-edit generated or vendored files.

## Before a refactor

- Read the relevant module docs, callers and tests. Distinguish implemented rules
  from proposals. A draft plan is not approval to change financial behavior.
- Work on one use case at a time. Identify inputs, outputs, side effects and who
  owns the data. Write or locate a test that captures existing behavior first.
- Keep behavior changes separate from structural cleanup. Document any explicitly
  requested change in behavior and test its new expected outcome.

## Company ownership across FundFlow

- Company-owned data belongs to the tenant and active company. Derive the
  holding through that company. Store a holding key for holding-owned data
  only. During the rebuild, document any temporary foreign-key dependency
  on a legacy holding key, constrain it to the owner and remove it when the
  referenced data moves. It never grants access.
- Resolve ownership on the server from a validated membership. Enforce it on
  lists, direct links, mutations, related records, exports and audit events.
  Never trust a client-supplied owner. Check child records through their owner.
- Test switching companies under the same holding with the same account.
  Clear previous company data in the UI and reject stale links on the server.
  Preserve specifically authorized intercompany workflows.

- Set ownership once. Follow the per-request contract verified in S02.1-D.
- Each tab or workspace selects independently in memory. Never persist the
  last company. With no memberships show no access, with one select it on
  the client, with several ask the user. Capture X-Company-Id before async
  work for every company request. Login and company discovery stay accessible.
- Validate the requested company, membership and permissions at request entry.
  Never infer another company from the session or the first membership.
  Request-local caching is allowed. No additional commit-time membership check.
- On COMPANY_ACCESS_REVOKED, block the affected workspace, discard pending
  results and refresh available companies before resuming. A missing permission
  only blocks that action. Never replay a write under a different company.
  Test simultaneous tabs and revocation between opening a form and saving.
- For new or changed scoped repository queries, put tenant ID first, company
  ID second and resource IDs next. Include every module in architecture checks.
  Review inherited reads as well as custom queries for missing owner checks.

## Readability and debugging

- Write a use case as a short sequence of business actions. A reader should
  understand the main path without opening every helper. For example, resolve
  the active company, initialize a draft, validate its details, save it, copy
  optional template items, build the response and record the audit event.
- Name variables for their purpose. Prefer estimate, companyScope and
  previousPriceListId over vague names such as row, s or before when the
  business meaning would otherwise be unclear. Name methods with a specific
  verb and object. Avoid generic names such as apply for business decisions.
- Give validation, calculation and persistence distinct steps. Keep important
  intermediate values visible for breakpoints. Avoid nesting actions that
  change state inside other calls. Keep one source for every shared business rule.
- Split unrelated responsibilities as each use case is touched. Avoid arbitrary
  limits on lines or helpers. During review, walk through success and rejection
  paths and show where to inspect inputs, owner, amounts, writes and audit.

- Use FundFlow's EstimateRepository and CompanyRequestContext as readability
  references. Keep the public operations explicit and the business steps in
  execution order. Make both success and refusal easy to trace in a debugger.
- Separate cache and data-loading details when they obscure business decisions.
  Document or encapsulate special null meanings such as an unloaded collection
  so callers can distinguish it from an empty result.
- Name complex business conditions with a meaningful variable or predicate.
  Use braces for multiline if statements, including multiline conditions.
- Add an abstraction only when it clarifies a responsibility or centralizes a
  rule. Saving a few lines alone does not justify another layer.

## Write for the next reader

- Use plain English names that describe the business action, amount and unit.
  Distinguish dry cost, sale price, agreed fees and collected fees.
- Give a method one responsibility. Put the normal flow in reading order.
  Use early returns for invalid input. Simplify nested branches and long chains.
  Extract a named step when it explains a business decision.
- Prefer straightforward code. Avoid speculative abstractions, unexplained
  constants and duplicate calculations. Use existing configuration for editable
  business lists. Do not embed those lists in code.
- Put a short, specific English comment immediately above every method or named
  function you add or change, including private helpers, constructors, overrides,
  handlers and tests. Place it above annotations or decorators. Update stale
  comments. One sentence is usually enough. Explain the result or business
  purpose and any surprising side effect. A signature repeated in words is
  insufficient. Existing accurate documentation counts.
- Example of a useful comment
  `// Extracts the company share from a receipt that already includes the markup.`

## Keep financial behavior verifiable

- Keep each financial formula in one authoritative place. Preserve currency,
  precision, rounding point, sign, company scope and transaction boundaries.
  Never derive collected income solely from an agreed amount.
- Test the main case and relevant boundaries such as zero, fractional amounts,
  reversal, duplicate submission and cross-company access. For financial changes,
  include actual numbers and expected balances or side effects.
- Never change permissions, erase records or rewrite history as incidental cleanup.

## Documentation and completion

- Document each changed workflow in the relevant module documentation under
  `docs/`. Include purpose, inputs, outputs, validation, errors, ownership and
  side effects where relevant. For a formula, include a worked example and
  rounding rule. Update affected API examples, setup steps and diagrams.
- For internal refactors with unchanged behavior, document the changed structure
  in code and correct any outdated technical references. Keep one source for
  each rule. Match the language of the existing module documentation.
- Review the diff for unnecessary complexity, missing method comments, stale
  docs and unrelated changes. Run relevant checks below and `git diff --check`.
  Report what changed, tests run, failures, skipped checks and remaining risks.

## Flutter and Dart

- Keep business decisions outside widget build methods. Use server values for
  posted amounts. Keep previews consistent with the documented formula.
  Use Dart documentation comments for public methods.
- Run `flutter analyze`, `flutter test` and
  `dart format --output=none --set-exit-if-changed lib test`. Cover the affected
  flow with a focused widget or model test.
