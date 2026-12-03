-- DESTRUCTIVE: run only in the local Nene Supabase SQL editor.
-- Deletes all Auth users, all bank profiles/accounts/history, pending access
-- requests, and private identity evidence. This also removes the officer;
-- create a new local officer before using the app again.
begin;

delete from storage.objects where bucket_id = 'identity-evidence';
truncate table bank.user_profiles cascade;
delete from auth.users;

commit;