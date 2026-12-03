# Demo savings and mortgage provisioning

Implemented 3 November 2026 to support PDF p. 1 officer account administration (BR-02) and p. 2 account information views (BR-05/06/07). This is local demo support, not loan issuance, deposits, withdrawals, interest credits, repayment or completed transaction authorization. AWS and face comparison remain undecided. All seven business groups remain in scope.

## Test in Edge

The user starts local `run.bat`; the runner applies forward migrations and builds the updated app. Do not start Android Studio or the emulator for this check.

1. Sign in as an officer. Use **Find a customer** and open an active customer prepared for the demo. The customer can use any email domain, including a working inbox for activation.
2. Choose **Add demo account**, select **Savings**, enter a reason and acknowledge that the details are synthetic. Create the account. Customer details reload with a savings card at **0 VND**.
3. Add **Mortgage** for the same customer. Enter a sample principal of `12000000` VND and a term of `12` months. Choose **Monthly** or **Every 2 weeks**, enter a reason and acknowledge the sample details. The first option displays **1,000,000 VND** due one calendar month after creation.
4. Sign in as that customer and choose **Refresh accounts**. Checking, saving and mortgage appear in their own views. Another customer cannot see these accounts. An officer can change the savings rate through **Manage savings rate**, then the customer refreshes to see it; a zero balance still produces zero profit.
5. Repeating creation for an existing demo type is rejected. If a reply is lost, use **Retry same request**. If you leave/reload the form, check the customer before starting again; the server still prevents a second account of the same demo type.

The form never stores a request across browser reloads. It freezes the submitted details and UUID in memory during an uncertain outcome. A definitive validation rejection unlocks correction; permission/conflict failures require checking the customer. Session changes discard late results. Navigating away cannot cancel an already accepted server request, so returning to the customer reloads persisted state.

## Explicit project choices, not PDF mandates

- One demo Savings account and one demo Mortgage account per active customer, both in VND with zero generic balance. The limit includes closed demo accounts. Existing checking accounts, currencies and balances stay unchanged.
- No seed balance or opening deposit. A sample mortgage principal belongs only to the labelled demo schedule; it is not available money or a real debt obligation.
- The principal is a positive integer VND amount up to 1 trillion and at least the term of 1–360 months. The **0% sample** monthly amount is `floor(principal / term)`. The biweekly amount is `ceil(monthly amount × 12 / 26)`.
- The first due date is one calendar month or 14 days after creation on Vietnam’s UTC+07 calendar. Monthly dates clamp to the last day of shorter months. The sample has no repayment collection or automatic date advancement.
- These choices permit testing the PDF-required information views; they do not establish a real mortgage interest, approval or amortization policy. Future financial posting must explicitly exclude demo schedules or use a separately reviewed migration/fixture policy, never silently treat them as real liabilities.

## Backend contract and authorization

`POST /api/v1/officer/customers/:customerId/demo-accounts` requires a verified active officer session, a UUID `Idempotency-Key`, and either local demo Auth or the explicitly enabled hosted sandbox. Any active customer is eligible. The officer must confirm that the account details are for the demo.

Savings body: `{ "type": "saving", "reason": "Demo account views", "syntheticConfirmed": true }`.

For `type: "mortgage"`, send `principalMinor` as a canonical integer string, `termMonths` as an integer, and `paymentInterval` as `monthly` or `biweekly`. The server calculates the first due date. Older clients can supply `firstDueOn` (`YYYY-MM-DD`, years 2000–2100) in place of `paymentInterval`. Requests containing both are rejected. Legacy requests retain their original stored date and normalized payload for exact idempotent replay. The reason must be 5–500 trimmed characters with no control characters.

Success and replay return HTTP 201 `{ accountId, customerId }` with `Cache-Control: no-store`. Errors are 400 for invalid input or missing confirmation, 401 for an invalid session, 403 for a restricted role or environment, 404 for a missing or inactive customer, 409 for an already existing demo type or a reused key with changed details, and 503 for a dependency failure. Account reads include `isDemo` so Flutter can label the accounts for both customer and officer.

Within one database transaction the backend serializes the officer/request key, locks the target customer, checks replay and type uniqueness, then inserts the zero-balance account, optional sample schedule and append-only request/audit record. The audit stores officer, customer, account, request ID, normalized synthetic inputs/reason and time. Identical retries return the original IDs; changed details conflict. Account, schedule and audit commit together or roll back together. A unique partial index prevents duplicates across officers, tabs and new request keys.

Migration `20261203000400_mortgage_payment_intervals.sql` adds a nullable, checked interval with a narrow insert grant. Apply it before deploying a backend that reads the new column. An empty interval displays as monthly. RLS requires a demo VND mortgage with zero balance and the documented integer formula. `nene_api` retains its existing balance and schedule update restrictions.

## Verification

The following checks passed on 3 November 2026. Human Edge acceptance and native Android acceptance remain open. No new accounts were added to the normal demo by automated tests.

- Backend lint/build, all 87 unit/HTTP tests, and formatting passed (`npm --prefix backend run check` and `npm --prefix backend run format:check`).
- Flutter analysis, all 176 unit/widget tests and debug web compilation passed. Focused form tests cover local validation, date rejection, immutable same-key retries, duplicate clicks, narrow layout at 200% text, conflict state and late responses after sign-out. Readable widget captures at 390px were inspected with the approved palette; these are rendered-widget evidence, not interactive Edge acceptance. Captures are reproducible with `flutter test --no-pub --dart-define=CAPTURE_DEMO_UI=true test/demo_account_screen_test.dart` and saved locally under `.tmp/demo-account-ui/` (SDK fonts required).
- `node scripts/check-demo-account-provisioning.mjs` exercises the controller and account service with disposable PostgreSQL, the provisioning migrations and the restricted API role. It covers ordinary email addresses, duplicate creation, replay, ownership, rounding, rollback and audit records. The fixture calls the controller directly and uses a minimal Storage schema.
- `node scripts/check-account-information.mjs`: 12 existing read/rate regression checks passed with the new marker column, including unchanged balances and denied schedule updates.

Disposable fixtures use owned containers and loopback test ports in 3001–3005, then clean up.
