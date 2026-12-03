-- BR-01/BR-08: officer provisioning prepares simulated cash for new demo customers.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

insert into auth.users (id, email) values
 ('dc910000-0000-4000-8000-000000000001', 'cash-officer-test@example.invalid'),
 ('dc910000-0000-4000-8000-000000000002', 'cash-disabled-test@example.invalid'),
 ('dc910000-0000-4000-8000-000000000003', 'cash-new-test@example.test'),
 ('dc910000-0000-4000-8000-000000000004', 'cash-other-email-test@example.org'),
 ('dc910000-0000-4000-8000-000000000005', 'cash-legacy-test@example.invalid');

insert into bank.user_profiles (id, display_name, role, email) values
 ('dc910000-0000-4000-8000-000000000001', 'Cash test officer', 'officer', 'cash-officer-test@example.invalid');

update bank.local_cash_settings set enabled = false where id;
grant usage on schema extensions to nene_api;
set local role nene_api;

insert into bank.customer_creation_requests
 (officer_id, idempotency_key, customer_id, account_id, fingerprint_salt, payload_fingerprint)
values
 ('dc910000-0000-4000-8000-000000000001', 'dc930000-0000-4000-8000-000000000002',
  'dc910000-0000-4000-8000-000000000002', 'dc920000-0000-4000-8000-000000000002', repeat('a', 32), repeat('b', 64)),
 ('dc910000-0000-4000-8000-000000000001', 'dc930000-0000-4000-8000-000000000003',
  'dc910000-0000-4000-8000-000000000003', 'dc920000-0000-4000-8000-000000000003', repeat('a', 32), repeat('b', 64)),
 ('dc910000-0000-4000-8000-000000000001', 'dc930000-0000-4000-8000-000000000004',
  'dc910000-0000-4000-8000-000000000004', 'dc920000-0000-4000-8000-000000000004', repeat('a', 32), repeat('b', 64)),
 ('dc910000-0000-4000-8000-000000000001', 'dc930000-0000-4000-8000-000000000005',
  'dc910000-0000-4000-8000-000000000005', 'dc920000-0000-4000-8000-000000000005', repeat('a', 32), repeat('b', 64));

insert into bank.user_profiles (id, email, display_name) values
 ('dc910000-0000-4000-8000-000000000002', 'cash-disabled-test@example.invalid', 'Cash disabled customer'),
 ('dc910000-0000-4000-8000-000000000003', 'cash-new-test@example.test', 'New demo customer'),
 ('dc910000-0000-4000-8000-000000000004', 'cash-other-email-test@example.org', 'Other email customer'),
 ('dc910000-0000-4000-8000-000000000005', 'cash-legacy-test@example.invalid', 'Legacy demo customer');

insert into bank.banking_accounts (id, owner_id, type, currency)
select account_id, customer_id, 'checking', 'VND'
from bank.customer_creation_requests
where officer_id = 'dc910000-0000-4000-8000-000000000001';

select lives_ok(
 $$update bank.customer_creation_requests set completed_at = now()
   where idempotency_key = 'dc930000-0000-4000-8000-000000000002'$$,
 'API can finish creating a customer when the cash simulation is disabled'
);
select is(
 (select count(*) from bank.demo_cash_balances where customer_id = 'dc910000-0000-4000-8000-000000000002'),
 0::bigint, 'Disabled cash simulation creates no simulated cash'
);
select is(
 (select is_demo from bank.banking_accounts where id = 'dc920000-0000-4000-8000-000000000002'),
 false, 'Disabled cash simulation keeps the ordinary checking account'
);

reset role;
update bank.local_cash_settings set enabled = true where id;
insert into bank.demo_cash_balances (customer_id, balance_minor)
values ('dc910000-0000-4000-8000-000000000005', 2800000);
set local role nene_api;

select lives_ok(
 $$update bank.customer_creation_requests set completed_at = now()
   where officer_id = 'dc910000-0000-4000-8000-000000000001' and completed_at is null$$,
 'API officer provisioning completes across email domains'
);
select is(
 (select count(*) from bank.demo_cash_balances where customer_id = 'dc910000-0000-4000-8000-000000000003'),
 1::bigint, 'Officer provisioning creates one shared cash row'
);
select results_eq(
 $$select balance_minor, opening_minor from bank.demo_cash_balances
   where customer_id = 'dc910000-0000-4000-8000-000000000003'$$,
 $$values (10000000000::bigint, 10000000000::bigint)$$,
 'The new demo customer has 10 billion VND in simulated cash'
);
select results_eq(
 $$select balance_minor, is_demo from bank.banking_accounts
   where id = 'dc920000-0000-4000-8000-000000000003'$$,
 $$values (0::bigint, true)$$,
 'The initial checking account remains at zero and is eligible for simulated cash'
);
select is(
 (select count(*) from bank.demo_cash_balances where customer_id = 'dc910000-0000-4000-8000-000000000004'),
 1::bigint, 'A different email domain also receives one pool'
);
select is(
 (select is_demo from bank.banking_accounts where id = 'dc920000-0000-4000-8000-000000000004'),
 true, 'That customer’s initial checking account is prepared for simulated cash'
);
select results_eq(
 $$select balance_minor, opening_minor from bank.demo_cash_balances
   where customer_id = 'dc910000-0000-4000-8000-000000000005'$$,
 $$values (2800000::bigint, 3000000::bigint)$$,
 'An existing manual cash seed retains its opening and remaining balances'
);

reset role;
-- Model the approved reference and confirmed proof the normal API flow supplies.
insert into bank.authenticator_setup (customer_id, request_id, session_id, factor_id, state, revision)
values ('dc910000-0000-4000-8000-000000000003', 'dc940000-0000-4000-8000-000000000003',
  'dc950000-0000-4000-8000-000000000003', 'dc960000-0000-4000-8000-000000000003', 'ready', 1);
insert into bank.identity_cases (id, customer_id, profile_name, notice_version, acknowledged_by, acknowledged_role)
values ('dc970000-0000-4000-8000-000000000003', 'dc910000-0000-4000-8000-000000000003',
  'New demo customer', 'reference-demo-v2', 'dc910000-0000-4000-8000-000000000003', 'customer');
insert into bank.identity_evidence
  (id, case_id, revision, object_key, content_hash, content_type, byte_size, status, ready_at, expires_at, profile_name)
values ('dc980000-0000-4000-8000-000000000003', 'dc970000-0000-4000-8000-000000000003',
  1, 'synthetic/auto-demo-cash-test.png', repeat('a', 64), 'image/png', 100, 'ready',
  now(), now() + interval '7 days', 'New demo customer');
update bank.identity_cases set state = 'reference_accepted', evidence_id = 'dc980000-0000-4000-8000-000000000003',
  reviewed_by = 'dc910000-0000-4000-8000-000000000001', reviewed_at = now()
where id = 'dc970000-0000-4000-8000-000000000003';
insert into bank.transaction_confirmations
  (id, customer_id, session_id, review_digest, factor_id, security_revision, state,
   expires_at, confirmed_until, lease_until, purpose)
values ('dc990000-0000-4000-8000-000000000003', 'dc910000-0000-4000-8000-000000000003',
  'dc950000-0000-4000-8000-000000000003', 'deposit-test-digest', 'dc960000-0000-4000-8000-000000000003',
  1, 'factor_confirmed', now() + interval '10 minutes', now() + interval '2 minutes',
  now() + interval '30 seconds', 'local_deposit');
set local role nene_api;

select lives_ok(
 $$select bank.post_local_cash('dc990000-0000-4000-8000-000000000003', 'dc910000-0000-4000-8000-000000000003',
   'dc950000-0000-4000-8000-000000000003', 'deposit-test-digest', 'dc920000-0000-4000-8000-000000000003',
   'deposit', 100000, 'dc970000-0000-4000-8000-000000000003', 1, 1, 'dc980000-0000-4000-8000-000000000003')$$,
 'The same posting function deposits simulated cash for a non-example.invalid customer'
);
select is(
 (select balance_minor from bank.banking_accounts where id = 'dc920000-0000-4000-8000-000000000003'),
 100000::bigint, 'The deposit credits the new checking account'
);
select is(
 (select balance_minor from bank.demo_cash_balances where customer_id = 'dc910000-0000-4000-8000-000000000003'),
 9999900000::bigint, 'Posting the deposit debits the simulated cash'
);
select results_eq(
 $$select kind, direction, amount_minor from bank.account_history
   where operation_id = 'dc990000-0000-4000-8000-000000000003'$$,
 $$values ('deposit'::text, 'credit'::text, 100000::bigint)$$,
 'Posting writes one typed history entry within the same transaction'
);

select lives_ok(
 $$update bank.customer_creation_requests set completed_at = completed_at + interval '1 second'
   where idempotency_key = 'dc930000-0000-4000-8000-000000000003'$$,
 'A repeated completion does not fail'
);
select is(
 (select balance_minor from bank.demo_cash_balances where customer_id = 'dc910000-0000-4000-8000-000000000003'),
 9999900000::bigint, 'A repeated completion does not refill simulated cash'
);
select ok(
 not has_table_privilege('nene_api', 'bank.demo_cash_balances', 'INSERT')
 and not has_table_privilege('nene_api', 'bank.demo_cash_balances', 'UPDATE'),
 'The API has no direct simulated cash write grants'
);
select ok(
 not has_column_privilege('nene_api', 'bank.banking_accounts', 'balance_minor', 'UPDATE')
 and not has_column_privilege('nene_api', 'bank.banking_accounts', 'is_demo', 'UPDATE'),
 'The API cannot directly change checking eligibility or banking balances'
);
select ok(
 (select bool_and(not has_function_privilege(actor,
    'bank.post_local_cash(uuid,uuid,uuid,text,uuid,text,bigint,uuid,integer,integer,uuid)', 'EXECUTE'))
  from (values ('anon'), ('authenticated'), ('service_role')) as roles(actor)),
 'Client and service roles cannot execute the cash posting function'
);

reset role;
select * from finish();
rollback;
