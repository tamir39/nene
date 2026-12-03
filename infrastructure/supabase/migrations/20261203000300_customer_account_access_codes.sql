-- Email-code account activation and password recovery.
-- Existing identities already have a password; new customer profiles do not.
create table bank.customer_account_access (
  customer_id uuid primary key references bank.user_profiles(id) on delete cascade,
  password_set_at timestamptz,
  code_hash text check (code_hash is null or code_hash ~ '^[a-f0-9]{64}$'),
  code_purpose text check (code_purpose is null or code_purpose in ('activate', 'reset')),
  code_expires_at timestamptz,
  code_sent_at timestamptz,
  failed_attempts integer not null default 0 check (failed_attempts between 0 and 5),
  code_used_at timestamptz,
  check (
    (code_hash is null and code_purpose is null and code_expires_at is null and
      code_sent_at is null and code_used_at is null and failed_attempts = 0)
    or
    (code_hash is not null and code_purpose is not null and
      code_expires_at is not null and code_sent_at is not null)
  )
);
comment on table bank.customer_account_access is
  'Server-only password activation/reset state. Codes are HMAC digests, expire after ten minutes, and are one-use with a five-attempt limit.';

insert into bank.customer_account_access (customer_id, password_set_at)
select id, now() from bank.user_profiles where role = 'customer'
on conflict (customer_id) do nothing;

revoke all on bank.customer_account_access from public, anon, authenticated, service_role;
grant select, insert, update on bank.customer_account_access to nene_api;
alter table bank.customer_account_access enable row level security;
alter table bank.customer_account_access force row level security;
create policy api_manage_customer_account_access
  on bank.customer_account_access for all to nene_api
  using (exists (
    select 1 from bank.user_profiles
    where id = customer_id and role = 'customer'
  ))
  with check (exists (
    select 1 from bank.user_profiles
    where id = customer_id and role = 'customer'
  ));
