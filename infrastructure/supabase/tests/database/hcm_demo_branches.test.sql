-- BR-13/TR-03: verify both office catalogues after the forward migration.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(5);

select is(
  (select count(*) from bank.branches where id like 'nene-hcm-%'),
  179::bigint,
  'The city catalogue includes all validated sample offices'
);
select is(
  (select count(*) from bank.branches
   where id like 'nene-hcm-%' and area like U&'C\00F4n \0110\1EA3o%'),
  9::bigint,
  'The city catalogue includes Con Dao with its Vietnamese spelling'
);
select is(
  (select name from bank.branches where id = 'nene-hcm-tdtu-demo'),
  U&'Nene T\00F4n \0110\1EE9c Th\1EAFng',
  'Vietnamese accents survive migration'
);
select results_eq(
  $$select name from bank.branches
    where id in ('nene-north-demo', 'nene-tan-phong-demo', 'nene-tdtu-demo') order by id$$,
  $$values ('Nene North demo'), ('Nene Tan Phong demo'), ('Nene TDTU demo')$$,
  'Installed builds retain all three ASCII labels'
);
select ok(
  has_table_privilege('nene_api', 'bank.branches', 'SELECT')
  and not has_table_privilege('nene_api', 'bank.branches', 'INSERT,UPDATE,DELETE')
  and not has_table_privilege('authenticated', 'bank.branches', 'SELECT'),
  'The office table remains server-read-only'
);

select * from finish();
rollback;
