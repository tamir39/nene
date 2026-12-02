-- BR-08: give freshly provisioned synthetic customers a one-time cash pool.
-- Preserve the original opening amount for existing rows and manual fixtures.
alter table bank.demo_cash_balances
  drop constraint demo_cash_balances_opening_minor_check,
  add constraint demo_cash_balances_opening_minor_check
    check (opening_minor in (3000000, 10000000000));

create function bank.prepare_new_customer_cash()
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
     and customer.email like '%@example.invalid'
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

revoke all on function bank.prepare_new_customer_cash()
  from public, anon, authenticated, service_role, nene_api;

create trigger prepare_new_customer_cash
after update of completed_at on bank.customer_creation_requests
for each row
when (old.completed_at is null and new.completed_at is not null)
execute function bank.prepare_new_customer_cash();
