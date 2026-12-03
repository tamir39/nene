-- BR-08: prepare simulated cash for enabled demo customers regardless of email.
-- Replacing these existing functions preserves their owners and execution grants.
create or replace function bank.prepare_new_customer_cash()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
begin
  if not exists (select 1 from bank.local_cash_settings where id and enabled) then
    return new;
  end if;

  update bank.banking_accounts as account
     set is_demo = true
    from bank.user_profiles as customer
   where account.id = new.account_id
     and account.owner_id = new.customer_id
     and account.type = 'checking'
     and account.currency = 'VND'
     and account.status = 'active'
     and account.balance_minor = 0
     and customer.id = account.owner_id
     and customer.role = 'customer'
     and customer.status = 'active'
     and not exists (
       select 1 from bank.account_history where account_id = account.id
     );

  if found then
    insert into bank.demo_cash_balances (customer_id, balance_minor, opening_minor)
    values (new.customer_id, 10000000000, 10000000000)
    on conflict (customer_id) do nothing;
  end if;
  return new;
end
$$;

create or replace function bank.post_local_cash(p_id uuid,p_customer uuid,p_session uuid,p_digest text,p_account uuid,p_kind text,p_amount bigint,p_case uuid,p_version integer,p_revision integer,p_evidence uuid)
returns void language plpgsql security definer set search_path=pg_catalog as $$
declare c bank.transaction_confirmations%rowtype; a bank.banking_accounts%rowtype; cash bigint; t timestamptz;
begin
  if not exists(select 1 from bank.local_cash_settings where id and enabled) then raise exception 'Local cash disabled';end if;
  if p_kind is null or p_kind not in ('deposit','withdrawal') or p_amount is null or p_amount<=0 or p_amount>=5000000 then raise exception 'Unsupported operation';end if;
  select * into c from bank.transaction_confirmations where id=p_id for update;
  if not found or c.customer_id is distinct from p_customer or c.session_id is distinct from p_session or c.review_digest is distinct from p_digest or c.purpose is distinct from 'local_'||p_kind then raise exception 'Invalid proof binding';end if;
  if c.state='posted' then
    if not exists(select 1 from bank.local_cash_operations where id=p_id and account_id=p_account and kind=p_kind and amount_minor=p_amount) then raise exception 'Changed posted details';end if;
    return;
  end if;
  if c.state<>'factor_confirmed' or c.confirmed_until is null or c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() then raise exception 'Proof unavailable';end if;
  perform 1 from bank.authenticator_setup where customer_id=p_customer and state='ready' and factor_id=c.factor_id and revision=c.security_revision for update;
  if not found then raise exception 'Security changed';end if;
  select * into a from bank.banking_accounts where id=p_account for update;
  if not found or a.owner_id<>p_customer or not a.is_demo or a.type not in ('checking','saving') or a.currency<>'VND' or a.status<>'active' then raise exception 'Account unavailable';end if;
  perform 1 from bank.user_profiles where id=p_customer and status='active' and role='customer' for share;
  if not found then raise exception 'Active customer required';end if;
  select balance_minor into cash from bank.demo_cash_balances where customer_id=p_customer for update;
  if not found then raise exception 'Cash simulation not prepared';end if;
  if (p_kind='deposit' and (cash<p_amount or a.balance_minor>9223372036854775807-p_amount)) or
     (p_kind='withdrawal' and (a.balance_minor<p_amount or cash>9223372036854775807-p_amount)) then raise exception 'Funds unavailable';end if;
  perform 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id join bank.user_profiles p on p.id=i.customer_id
    where i.id=p_case and i.customer_id=p_customer and i.version=p_version and i.revision=p_revision and i.evidence_id=p_evidence and i.state='reference_accepted' and i.profile_name=p.display_name and i.expires_at>clock_timestamp()
      and e.case_id=i.id and e.revision=i.revision and e.status='ready' and e.deleted_at is null and e.expires_at>clock_timestamp() for share of i,e;
  if not found then raise exception 'Reference unavailable';end if;
  if not exists(select 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id where i.id=p_case and i.expires_at>clock_timestamp() and e.expires_at>clock_timestamp()) then raise exception 'Reference expired';end if;
  if c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() or c.lease_until<=clock_timestamp() then raise exception 'Proof expired';end if;
  t:=clock_timestamp();
  update bank.banking_accounts set balance_minor=balance_minor+(case when p_kind='deposit' then p_amount else -p_amount end) where id=p_account;
  update bank.demo_cash_balances set balance_minor=balance_minor+(case when p_kind='deposit' then -p_amount else p_amount end) where customer_id=p_customer;
  insert into bank.local_cash_operations(id,customer_id,account_id,kind,amount_minor,currency,posted_at) values(p_id,p_customer,p_account,p_kind,p_amount,'VND',t);
  insert into bank.account_history(id,account_id,operation_id,kind,direction,amount_minor,currency,posted_at)
    values(gen_random_uuid(),p_account,p_id,p_kind,case when p_kind='deposit' then 'credit' else 'debit' end,p_amount,'VND',t);
  update bank.transaction_confirmations set state='posted' where id=p_id;
end $$;

-- This floor is applied only by this migration, never during ordinary cash use.
do $backfill$
declare
  cash_enabled boolean;
begin
  select enabled into cash_enabled
  from bank.local_cash_settings
  where id
  for share;

  if cash_enabled is distinct from true then
    return;
  end if;

  -- Drain account writes and row-locking operations before preparing accounts.
  -- This also serializes the backfill with deposits and withdrawals. Plain reads
  -- remain available while the short migration transaction is running.
  lock table bank.banking_accounts in exclusive mode;

  with candidates as materialized (
    select account.id, account.owner_id, account.type, account.is_demo, account.created_at
    from bank.banking_accounts as account
    join bank.user_profiles as customer on customer.id = account.owner_id
    where account.status = 'active'
      and account.currency = 'VND'
      and account.type in ('checking', 'saving')
      and customer.status = 'active'
      and customer.role = 'customer'
  ),
  savings_to_prepare as (
    -- Preserve the existing one-demo-savings constraint, including closed
    -- demo savings. Prefer an existing demo account to any ordinary savings.
    select distinct on (candidate.owner_id) candidate.id
    from candidates as candidate
    where candidate.type = 'saving'
      and not candidate.is_demo
      and not exists (
        select 1
        from bank.banking_accounts as existing
        where existing.owner_id = candidate.owner_id
          and existing.type = 'saving'
          and existing.is_demo
      )
    order by candidate.owner_id, candidate.created_at, candidate.id
  ),
  prepared as (
    update bank.banking_accounts as account
    set is_demo = true
    from candidates as candidate
    where account.id = candidate.id
      and not candidate.is_demo
      and (
        candidate.type = 'checking'
        or candidate.id in (select id from savings_to_prepare)
      )
  )
  insert into bank.demo_cash_balances as pool (customer_id, balance_minor, opening_minor)
  select distinct owner_id, 10000000000, 10000000000
  from candidates
  on conflict (customer_id) do update
  set balance_minor = excluded.balance_minor
  where pool.balance_minor < excluded.balance_minor;
end;
$backfill$;
