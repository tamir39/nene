# First officer-to-customer flow

This implements part of BR-01/BR-02/BR-03/BR-05 and TR-03/TR-05/TR-06. The PDF requires officer account creation and requested edits, customer access to their own information, and three banking account types. It does not prescribe the initial account type, currency, opening balance or editable contact fields.

## First-demo decisions

These are provisional implementation defaults for the officer-to-customer flow authorized and discussed on 20 October 2026. They are project decisions, not assignment rules.

| Decision | First implementation | Later change |
| --- | --- | --- |
| Initial account | One checking account | Change new-customer defaults or add account-opening flows; saving and mortgage remain required. |
| Currency | VND, with integer minor units; VND has no fractional minor unit | New accounts may use an explicitly supported currency. Never relabel historical balances or transactions. |
| Opening balance | Zero | Funding is a separate financial operation requiring the chosen identity/2FA checks. |
| Customer edits | Own phone and address | Extend the backend's allowlist and validation deliberately. |
| Officer edits | Customer display name, phone and address, with a customer-request reason | Sign-in email changes need a coordinated Auth flow and are deferred. Role, balance and identity outcome remain protected. |
| Access setup | Officer provisions an unconfirmed Auth identity; customer activates it with a one-time email code and chooses a password | Local Supabase email delivery is implemented. Hosted email delivery and secure persistent sessions remain separate work. |

Creation rules belong in the backend. Mobile forms explain the current defaults but cannot assign a role, currency, balance, account owner or verification result.

## Journey and recovery

1. An existing officer signs in. Officer roles are bootstrapped through trusted local administration; the customer endpoint cannot create officers.
2. The officer enters synthetic customer details, reviews them, and creates the customer. No password is entered or shared by the officer.
3. The backend reserves a request and customer identity, creates or reconciles that exact unconfirmed Supabase Auth identity with a random backend-only bootstrap password, then commits the customer profile and initial checking account together.
4. Supabase sends a one-time activation code to the account email. The customer verifies it in the app and chooses a password. Public signup remains disabled; only an officer-created account can be activated.
5. The customer can request a password-recovery code at sign-in, set a replacement password, and sign in again. Recovery does not reset or bypass an enrolled authenticator or transaction checks.
6. A signed-in customer can change their password after re-entering the current password and, when a verified TOTP authenticator exists, a fresh authenticator code. The app signs out after a successful change.
7. The customer signs in, views their own profile and account, and updates their phone/address. An officer can find the customer and make a permitted change upon request, recording a reason.

Identity remains unverified. No deposit, withdrawal, transfer, saving-rate change or payment is enabled by this slice. Authentication setup is not eKYC; creating a zero-balance account is not a deposit.

```mermaid
sequenceDiagram
    participant Officer as Officer app
    participant API as NestJS
    participant DB as PostgreSQL
    participant Auth as Supabase Auth
    Officer->>API: Create customer + Idempotency-Key
    API->>DB: Reserve request and identity UUID
    API->>DB: Lock reserved request
    API->>Auth: Find reserved UUID; create unconfirmed if absent
    API->>DB: Commit profile + account + completed request
    API->>Auth: Send activation code
    API-->>Officer: Customer, account and delivery status
    Auth-->>Customer: One-time activation code
    Customer->>Auth: Verify code and set first password
    Note over API,Auth: A retry uses the same UUID; Auth and PostgreSQL are not one distributed transaction.
```

An uncertain network outcome retains the creation request in the open form. Retrying sends the same key and customer details. Reusing a key with changed details is a conflict. Auth creation may finish before a database/network failure; the durable reservation allows the backend to reconcile the same identity later. If activation mail delivery fails after the database commit, the customer can request a new code from the sign-in screen. Never adopt another identity merely because its email already exists.

Correction is available after a validation `400` or a `409` carrying the allowlisted `CUSTOMER_EMAIL_EXISTS` code. The duplicate-email code is returned only after Auth reports the conflict and the backend confirms that the reserved identity is absent. These definitive rejections permit **Edit details** and a new request key. A generic `409`, timeout, unavailable service or invalid response retains the original draft/key for **Retry same request**; it does not permit an automatic replacement creation.

The database retains a salted scrypt-derived request fingerprint over customer details, not a password. Password setup and recovery codes are sent only by Supabase Auth, are entered directly in the app, and are not logged or persisted by the app. The random bootstrap password exists only in the backend request to Auth and is never returned to the officer. Local debug traffic uses the emulator loopback development configuration. Hosted activation/recovery requires separately configured, verified email delivery and templates before enabling it.

Password recovery verifies control of the registered email through Supabase's one-time recovery code and changes only the password. It cannot change a role, confirm reference identity, remove an authenticator, recover TOTP, or approve a financial operation. An authenticated password change reauthenticates with the current password and requires fresh TOTP when the account has a verified TOTP factor. A completed password change requests global Auth sign-out and always clears the app's local session; if global revocation cannot be confirmed, the UI reports that limitation. Sessions remain memory-only.

Ordinary app background/resume and token refresh for the same user revalidate the profile without replacing the workspace or pending draft/key. A transient profile-read failure retains that existing workspace; it does not bypass the backend's authorization of subsequent requests. Sign-out, confirmed expiry/access denial, or a changed identity/role clears protected state and invalidates outstanding results.

The current retry form is memory-only. Process termination, an app restart, or clearing the authenticated workspace loses its request key and password. Backgrounding preserves them only while the process and authorized session survive. A completed customer can be found through officer search; an unfinished reservation after a lost form needs trusted local investigation. This does not justify resetting the database or attaching an unrelated Auth user. Recovery after process death is not implemented.

## Data and permission boundaries

```mermaid
erDiagram
    AUTH_USERS ||--o| USER_PROFILES : identifies
    USER_PROFILES ||--o{ BANKING_ACCOUNTS : owns
    USER_PROFILES ||--o{ CUSTOMER_CREATION_REQUESTS : officer_starts
    USER_PROFILES ||--o{ PROFILE_EDIT_AUDIT : actor_or_customer
    USER_PROFILES {
        uuid id PK
        text display_name
        text role
        text status
        text email
        text phone
        text address
    }
    BANKING_ACCOUNTS {
        uuid id PK
        uuid owner_id FK
        bigint account_number UK
        text type
        text currency
        bigint balance_minor
        text status
    }
    CUSTOMER_CREATION_REQUESTS {
        uuid officer_id FK
        uuid idempotency_key
        uuid customer_id
        uuid account_id
        text payload_fingerprint
        timestamptz completed_at
    }
    PROFILE_EDIT_AUDIT {
        uuid actor_id FK
        uuid customer_id FK
        text request_reason
    }
```

The request's reserved customer/account UUIDs exist before Auth/profile/account creation, so they are intentionally not foreign keys. The audit stores the actor, target, reason, submitted field names and time, avoiding copies of old/new personal values.

NestJS checks the active server-owned role on each request. Customer reads/edits are scoped to the authenticated subject. The database API role receives only the columns/operations this flow needs; it cannot update roles, status or financial balances. Mobile-facing Supabase roles remain blocked from the banking schema. Administrative Auth credentials stay on the backend.

## Acceptance evidence

See [API.md](API.md) for the contract and [SETUP.md](SETUP.md) for commands and actual verification results. The meaningful checks are:

- Officer-only customer creation, search and requested edits; no public signup or officer creation endpoint.
- Customer isolation, strict writable-field validation and persistent contact edits.
- Exactly one initial checking account with an explicit currency and zero balance.
- Duplicate email rejection, same-key/concurrent replay, changed-payload conflicts and failure recovery.
- Officer-created accounts remain unconfirmed until the customer verifies the email code and sets a password; public signup stays disabled.
- Email-code recovery and signed-in password change are separate; current-password reauthentication and configured TOTP are enforced without resetting transaction security.
- Correction after definitive validation/duplicate-email rejection, with exact retries retained for uncertain outcomes.
- Same-user background/resume and token-refresh preservation; sign-out, expiry and role-change clearing.
- Retained server-owned roles, private storage and denied direct mobile table access.
- Accurate empty/error/loading states and a usable phone layout.

This slice is not completion of BR-03, BR-04 or BR-05. Saving/mortgage accounts, identity verification, transaction 2FA across operations, hosted email delivery, integrations and all later [roadmap](../ROADMAP.md) items remain required.
