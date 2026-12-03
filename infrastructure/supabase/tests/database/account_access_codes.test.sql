-- Access-code state is backend-only and created for each new customer.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

insert into auth.users (id, email) values
 ('d7100000-0000-4000-8000-000000000001', 'access-officer@example.invalid'),
 ('d7100000-0000-4000-8000-000000000002', 'access-customer@example.invalid');
insert into bank.user_profiles (id, email, display_name, role)
values
 ('d7100000-0000-4000-8000-000000000001', 'access-officer@example.invalid', 'Officer', 'officer'),
 ('d7100000-0000-4000-8000-000000000002', 'access-customer@example.invalid', 'Customer', 'customer');
insert into bank.customer_account_access (customer_id)
values ('d7100000-0000-4000-8000-000000000002');

select ok(
  (select relrowsecurity and relforcerowsecurity from pg_class
   where oid = 'bank.customer_account_access'::regclass),
  'Account access state forces row security'
);
select ok(
  has_table_privilege('nene_api', 'bank.customer_account_access', 'SELECT')
    and has_table_privilege('nene_api', 'bank.customer_account_access', 'INSERT')
    and has_table_privilege('nene_api', 'bank.customer_account_access', 'UPDATE'),
  'Backend can manage account access state'
);
select ok(
  not has_table_privilege('authenticated', 'bank.customer_account_access', 'SELECT'),
  'Mobile role cannot read account access state'
);
select ok(
  not has_table_privilege('service_role', 'bank.customer_account_access', 'SELECT'),
  'Supabase service role cannot read account access state'
);

grant usage on schema extensions to nene_api;
set local role nene_api;
select lives_ok(
  $$update bank.customer_account_access
    set code_hash = repeat('a', 64), code_purpose = 'activate',
        code_expires_at = now() + interval '10 minutes', code_sent_at = now()
    where customer_id = 'd7100000-0000-4000-8000-000000000002'$$,
  'Backend can store a digested activation code'
);
select throws_ok(
  $$update bank.customer_account_access set code_hash = '123456'
    where customer_id = 'd7100000-0000-4000-8000-000000000002'$$,
  '23514', null, 'Plaintext/short codes are rejected by the digest constraint'
);
select throws_ok(
  $$delete from bank.customer_account_access$$,
  '42501', null, 'Backend cannot delete account access history'
);
reset role;

select * from finish();
rollback;