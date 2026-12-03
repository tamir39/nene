alter table bank.customer_account_access
  add column code_id uuid,
  add column last_requested_at timestamptz,
  add column request_window_start timestamptz,
  add column request_count integer not null default 0 check (request_count between 0 and 5);

-- Preserve the password state and resend cooldown when upgrading a local demo
-- that issued codes under the original digest format.
update bank.customer_account_access
set last_requested_at = code_sent_at,
    request_window_start = code_sent_at,
    request_count = 1,
    code_hash = null,
    code_purpose = null,
    code_expires_at = null,
    code_sent_at = null,
    code_used_at = null,
    failed_attempts = 0
where code_sent_at is not null;

alter table bank.customer_account_access
  add constraint account_access_code_id_required check ((code_id is null) = (code_hash is null)),
  add constraint account_access_request_window_complete check (
    (request_count = 0 and request_window_start is null and last_requested_at is null)
    or (request_count > 0 and request_window_start is not null and last_requested_at is not null)
  );
