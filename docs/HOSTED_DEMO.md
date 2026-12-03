# Hosted sandbox demo

Added 24 November 2026 so the Google Play build (TR-04) can reach a real backend. Until now every money flow ran only against local loopback Supabase; a hosted API refused to enable them.

## What the switch does

`DEMO_DEPLOYMENT=hosted-sandbox` is an exact, opt-in marker read by [environment.ts](../backend/src/config/environment.ts). It requires `NODE_ENV=production`, which already forces HTTPS Auth and verified PostgreSQL TLS. With the marker, these features may run on the hosted API:

| Feature | Still required |
| --- | --- |
| Same-bank, cash and fictional other-bank operations | Its own `*_ENABLED=true` flag **and** its database setting, enabled only by the seed below |
| VNPay checkout, bills, phone, movie tickets | `VNPAY_SANDBOX_ENABLED=true`, sandbox terminal, secret and public return URL |
| Officer creates demo customers / demo accounts | `SUPABASE_SECRET_KEY` on the API; officer role |
| Walking route | Public FOSSGIS Valhalla instance, existing per-instance rate limit |

The optional [assistant AI fallback](ASSISTANT.md#optional-ai-fallback) has its own switch. Set `ASSISTANT_AI_ENABLED=true` and `GEMINI_API_KEY` on the API to enable Gemini. To enable OpenAI on the Oregon API, add `OPENAI_API_KEY` in Render's **Environment** settings and select **Save and deploy** to apply it to the existing build. Leave the OpenAI key blank to use the existing Gemini sequence. Check provider terms and keep the [privacy policy](PRIVACY_POLICY.md) available to testers and aligned with the providers in use.

Unchanged everywhere: synthetic data only, sandbox provider only, transaction-bound TOTP on every money movement, the 5,000,000 VND limit, no public signup and no client-selected roles. Without the marker, hosted enablement still fails closed (see `environment.spec.ts`).

## Shape

Android app → `https://<render-service>.onrender.com/api/v1` (NestJS on Render) → Supabase cloud (Auth, PostgreSQL through the session pooler, private Storage). VNPay sandbox calls back to the same Render host. Supabase's Data API is disabled; banking tables are reachable only through NestJS.

## Oregon API for Android build 10

Build `1.0.9+10` uses `https://nene-api-oregon.onrender.com/api/v1`. Its NestJS service runs on Render Oregon and uses the existing Singapore Supabase project for Auth, PostgreSQL and private Storage. The region change requires no database migration. Build `1.0.8+9` has the Singapore Render URL compiled in, so the Singapore service remains available for that version during the rollout.

The sandbox terminal accepted the Singapore return address and rejected checkout with the Oregon address. During the rollout, `VNPAY_RETURN_URL` on Oregon uses `https://nene-43ej.onrender.com/api/v1/payments/vnpay/return`. Oregon creates the checkout and reads its status. Singapore verifies the signed browser return and records the result in the shared database. The scheduled demo health check continues to keep Singapore available for that callback. When VNPay accepts the Oregon return address, verify the signed Oregon return before moving the callback and scheduled check there. Provider-originated IPN delivery remains unverified.

Check sign-in and roles, account history, transaction-bound authentication and money posting, Gemini through the Oregon API, and the signed VNPay sandbox return before distributing the Android build. The public `/api/v1/health` endpoint checks process liveness.

On 3 December 2026, Oregon passed Auth, role and account ownership, private reference storage, synthetic officer provisioning, authenticator enrollment, Gemini, deposit, same-bank transfer and withdrawal checks. VNPay accepted its published test card for a checkout started on Oregon. Singapore recorded the signed browser return and Oregon read the same order as paid with no fulfillment.

Android build `1.0.11+12` uses the same Oregon API. The **Back to Nene** button on the VNPay return page opens the Android app using the fixed `nene://payments/return` link and targets the Nene package. The link carries no payment data. The app resumes its existing screen when the activity is still open and uses its normal sign-in flow on a cold start. Older builds and browsers can use the short switch-back instruction. The signed VNPay callback and the app's own payment status remain authoritative.

## Oregon API for Android build 13

Build `1.0.12+13` uses the same Oregon API and Supabase project. Apply the account-access and mortgage migrations (`20261203000300`, `20261203000400` and `20261203000600`) before deploying the matching API. Build 12 officer clients can still send an initial password and an explicit mortgage due date. The new mortgage form sends a repayment interval and the API calculates its first due date in Vietnam time.

Account email delivery is off by default. On Render Free, configure a verified Resend sender in `RESEND_FROM` and a sending-only key in `RESEND_API_KEY`, then opt in with `ACCOUNT_ACCESS_ENABLED=true`. Check activation and password reset with controlled test inboxes before distributing with email enabled. While delivery is off, officers can continue provisioning with an initial password. The existing Singapore VNPay callback serves both builds.

## Oregon API for Android build 14

Build `1.0.13+14` uses the same Oregon API. Apply `20261203000800_demo_transfer_all_emails.sql` before deploying the matching API. Active customers can use prepared demo VND checking accounts for same-bank transfers, Other bank transfers and VNPay sandbox checkout regardless of email domain. The existing reference, authenticator, and transfer limit checks still apply. Build 14 keeps a valid session when a payment screen encounters a routine error.

Build `1.0.14+15` updates the officer screen to match the [demo account provisioning rules](DEMO_ACCOUNT_PROVISIONING.md). Staff can open one demo Savings and one demo Mortgage account per active customer with any email address. Build 15 uses the existing Oregon API and requires no database migration.

## Setup checklist

Never paste passwords or keys into chat, commits or screenshots.

1. **Supabase project:** Free plan, region Southeast Asia (Singapore), **Data API disabled**. Save the generated database password privately; only migrations need it.
2. **Migrations** (your own terminal, from the repo root):
   ```powershell
   npx supabase login
   npx supabase link --project-ref <project-ref> --workdir infrastructure
   npx supabase db push --workdir infrastructure --dry-run
   npx supabase db push --workdir infrastructure
   ```
   `link` asks for the database password. `db push` only applies `infrastructure/supabase/migrations`; it does not push `config.toml`.
3. **Restricted API role** (Dashboard → SQL Editor). Generate a new letters-and-digits password, different from the database password:
   ```sql
   alter role nene_api login password '<new-nene-api-password>';
   ```
4. **Auth settings** (Dashboard → Authentication), matching `infrastructure/supabase/config.toml`:
   - Disable "Allow new users to sign up". Keep the email provider on.
   - Minimum password length 12.
   - Multi-factor: TOTP enabled (default). If recovery-code settings exist, enable them; otherwise backup-code recovery is unavailable in the hosted demo. Authenticator setup and transaction codes do not depend on it.
5. **First officer:** Authentication → Users → Add user (synthetic `@example.invalid` email, auto-confirm). Copy its UUID, then in the SQL Editor:
   ```sql
   insert into bank.user_profiles (id, display_name, role, email)
   values ('<auth-user-uuid>', 'Demo officer', 'officer', '<officer-email>');
   ```
6. **Render web service:** connect the GitHub repo, root directory `backend`, build `npm ci --include=dev && npm run face-models && npm run build` (with `NODE_ENV=production`, plain `npm ci` skips the TypeScript compiler; `face-models` downloads the pinned face-check models and fails the build on a SHA-256 mismatch), start `npm start`, health check `/api/v1/health`. Set variables from [hosted.env.example](../backend/hosted.env.example), including `ONNXRUNTIME_NODE_INSTALL=skip` (skips the 284 MB CUDA download during `npm ci`) and `MALLOC_ARENA_MAX=2` (keeps memory flat after face checks on the 512 MB instance); `FACE_MATCH_THRESHOLD` is optional (default `0.40`). `MFA_RECOVERY_CODES_ENABLED` defaults to `false` here because the hosted Auth project does not issue recovery codes; see [AUTHENTICATOR_MANAGEMENT.md](AUTHENTICATOR_MANAGEMENT.md#hosted-sandbox-recovery-codes-unavailable). Apply migration `20261126000100_face_verification.sql` and deploy the matching backend together: the migration replaces the posting functions, so a backend without the face-check argument cannot post transfers until it is redeployed (it fails closed). Supabase's public root CA ships as [backend/certs/supabase-root-2021.crt](../backend/certs/supabase-root-2021.crt) (`CN=Supabase Root 2021 CA`, valid to 2031); `DATABASE_SSL_CA_FILE=certs/supabase-root-2021.crt` resolves from Render's `backend` root. `DATABASE_URL` comes from Dashboard → Connect → **Session pooler**, with the user changed from `postgres.<ref>` to `nene_api.<ref>`.
7. **Demo customers and funds:** sign in to the app as the officer and create two customers with `@example.invalid` emails. Then print the seed SQL locally and run it in the SQL Editor:
   ```powershell
   node scripts/hosted-seed-sql.mjs <source-account> <recipient-account>
   ```
   This first-time seed enables the transfer, cash and other-bank settings and prepares the two original test accounts. Existing transfer rules and their opening seed continue to apply to transfers.

   With the database cash setting enabled, migration `20261203000700_demo_cash_all_emails.sql` prepares eligible existing checking and saving accounts and brings each active customer's shared simulated cash pool to at least 10,000,000,000 VND once. This includes customers who use a working inbox for email activation. It preserves larger pools, recorded opening amounts, bank balances and transaction history. Newly officer-provisioned customers start with the same simulated cash pool and a zero-balance checking account, regardless of email address.

   Customers can see their available simulated cash in **Deposit**. Each deposit still needs an accepted reference, a fresh authenticator code and an amount below 5,000,000 VND. [Demo deposits and withdrawals](LOCAL_CASH.md)
8. **VNPay (optional until credentials arrive):** register the sandbox with return URL `https://<render-service>.onrender.com/api/v1/payments/vnpay/return` and IPN URL `https://<render-service>.onrender.com/api/v1/payments/vnpay/ipn`, then set the `VNPAY_*` variables and redeploy. Verified 25 Nov 2026 with terminal registration through the sandbox form: the test-card payment succeeded at VNPay, but no IPN arrived because the form has no IPN field and the portal notification page was unavailable. The signed browser return now records the result through the IPN verifier; ask VNPay support to register the IPN URL as well.

## Known limits and unverified points

- Verified 24 Nov: backend lint/build, 168 unit/HTTP tests and the seed SQL printer. All 16 migrations, including the restrictive storage policies, applied to the hosted project, and local/remote history match. Pooler TLS fails with Node's default CA store (`SELF_SIGNED_CERT_IN_CHAIN`) and passes `verify-full` with the bundled Supabase root CA.
- To confirm on first deploy: the Render service itself, and recovery-code availability.
- Render free instances sleep after inactivity; the first request can take about a minute. Supabase free projects pause after about a week without activity, so keep them active through grading.
- VNPay `vnp_IpAddr` records Render's proxy address rather than the phone's address. This is informational in the sandbox.
- The interbank, cash and transfer flows are simulations; the hosted marker does not turn them into real banking services.
