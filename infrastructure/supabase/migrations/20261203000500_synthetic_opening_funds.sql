-- A fixed synthetic opening credit for newly provisioned demo customers.
-- This is not a deposit, a real external-provider transaction, or user-funded money.
comment on column bank.banking_accounts.balance_minor is
  'Integer minor units. Customer provisioning may post only the fixed synthetic opening credit through its restricted function; no general balance-write grant exists.';

alter table bank.account_history drop constraint account_history_kind_check;
alter table bank.account_history add constraint account_history_kind_check
  check(kind in (
    'deposit','withdrawal','transfer','interbank_transfer','payment',
    'interest','mortgage_repayment','synthetic_opening'
  ));

create table bank.synthetic_opening_funds (
  operation_id uuid primary key,
  account_id uuid not null unique references bank.banking_accounts(id) on delete restrict,
  customer_id uuid not null references bank.user_profiles(id) on delete restrict,
  amount_minor bigint not null check(amount_minor=15000000),
  currency text not null check(currency='VND'),
  source_kind text not null check(source_kind='synthetic_external'),
  posted_at timestamptz not null
);
revoke all on bank.synthetic_opening_funds
  from public,anon,authenticated,service_role,nene_api;
alter table bank.synthetic_opening_funds enable row level security;
alter table bank.synthetic_opening_funds force row level security;
comment on table bank.synthetic_opening_funds is
  'Immutable one-time synthetic external opening credits for newly provisioned demo checking accounts. Not a real deposit or provider settlement.';

create function bank.post_synthetic_opening_funds(p_customer uuid,p_account uuid)
returns void language plpgsql security definer set search_path=pg_catalog as $$
declare
  account bank.banking_accounts%rowtype;
  existing bank.synthetic_opening_funds%rowtype;
  operation_id uuid:=gen_random_uuid();
  entry_id uuid:=gen_random_uuid();
  posted_at timestamptz:=clock_timestamp();
begin
  if p_customer is null or p_account is null then
    raise exception 'Customer and account are required';
  end if;

  perform 1 from bank.user_profiles
   where id=p_customer and role='customer' and status='active'
   for share;
  if not found then
    raise exception 'Synthetic customer required';
  end if;

  perform 1 from bank.customer_creation_requests
   where customer_id=p_customer and account_id=p_account and completed_at is not null;
  if not found then
    raise exception 'Completed customer creation required';
  end if;

  select * into account
    from bank.banking_accounts
   where id=p_account and owner_id=p_customer
   for update;
  if not found or account.type is distinct from 'checking' or
     account.currency is distinct from 'VND' or account.status is distinct from 'active' or
     account.is_demo is distinct from true then
    raise exception 'Synthetic VND checking account required';
  end if;

  select * into existing
    from bank.synthetic_opening_funds
   where account_id=p_account;
  if found then
    if existing.customer_id is distinct from p_customer or
       existing.amount_minor is distinct from 15000000 or
       existing.currency is distinct from 'VND' or
       existing.source_kind is distinct from 'synthetic_external' then
      raise exception 'Opening funds do not match';
    end if;
    return;
  end if;

  if account.balance_minor<>0 or exists(
    select 1 from bank.account_history where account_id=p_account
  ) then
    raise exception 'Opening account must be empty';
  end if;

  insert into bank.synthetic_opening_funds
    (operation_id,account_id,customer_id,amount_minor,currency,source_kind,posted_at)
  values
    (operation_id,p_account,p_customer,15000000,'VND','synthetic_external',posted_at);
  update bank.banking_accounts
     set balance_minor=15000000
   where id=p_account and owner_id=p_customer and balance_minor=0;
  if not found then
    raise exception 'Opening account changed';
  end if;
  insert into bank.account_history
    (id,account_id,operation_id,kind,direction,amount_minor,currency,posted_at)
  values
    (entry_id,p_account,operation_id,'synthetic_opening','credit',15000000,'VND',posted_at);
end
$$;

revoke all on function bank.post_synthetic_opening_funds(uuid,uuid)
  from public,anon,authenticated,service_role,nene_api;
grant execute on function bank.post_synthetic_opening_funds(uuid,uuid) to nene_api;
