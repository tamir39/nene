-- BR-03/BR-04: Simulated transfer eligibility follows active customer and demo account status.
-- Replacing the existing routines preserves their signatures, owners and execute grants.

create or replace function bank.post_local_transfer(p_id uuid,p_customer uuid,p_session uuid,p_digest text,p_source uuid,p_destination uuid,p_amount bigint,p_case uuid,p_version integer,p_revision integer,p_evidence uuid,p_face_check uuid)
returns void language plpgsql security definer set search_path=pg_catalog as $$
declare c bank.transaction_confirmations%rowtype; s bank.banking_accounts%rowtype; d bank.banking_accounts%rowtype; t timestamptz;
begin
  if not exists(select 1 from bank.local_transfer_settings where id and enabled) then raise exception 'Local transfers disabled'; end if;
  if p_amount is null or p_amount<=0 or p_amount>50000000 or p_source=p_destination then raise exception 'Unsupported transfer'; end if;
  select * into c from bank.transaction_confirmations where id=p_id for update;
  if not found or c.customer_id<>p_customer or c.session_id<>p_session or c.review_digest<>p_digest or c.purpose<>'local_transfer' then raise exception 'Invalid proof binding'; end if;
  if c.state='posted' then
    if not exists(select 1 from bank.local_transfers where id=p_id and source_id=p_source and destination_id=p_destination and amount_minor=p_amount) then raise exception 'Changed posted details';end if;
    return;
  end if;
  if c.state<>'factor_confirmed' or c.confirmed_until is null or c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() then raise exception 'Proof unavailable';end if;
  perform 1 from bank.authenticator_setup where customer_id=p_customer and state='ready' and factor_id=c.factor_id and revision=c.security_revision for update;
  if not found then raise exception 'Security changed';end if;
  -- The daily total is read while this customer's authenticator row is locked.
  if bank.transfer_face_check_required(p_customer,p_amount) then
    update bank.face_checks set used_at=clock_timestamp()
      where id=p_face_check and customer_id=p_customer and review_id=p_id and review_digest=p_digest
        and purpose='local_transfer' and outcome='matched' and used_at is null and expires_at>clock_timestamp();
    if not found then raise exception 'Face check required' using errcode='NF001';end if;
  end if;
  -- Stable account order prevents opposing transfers from deadlocking.
  perform 1 from bank.banking_accounts where id in(p_source,p_destination) order by id for update;
  select * into s from bank.banking_accounts where id=p_source;
  select * into d from bank.banking_accounts where id=p_destination;
  if s.id is null or d.id is null or s.owner_id<>p_customer or not s.is_demo or not d.is_demo or s.type<>'checking' or d.type<>'checking' or s.currency<>'VND' or d.currency<>'VND' or s.status<>'active' or d.status<>'active' or s.balance_minor<p_amount or d.balance_minor>9223372036854775807-p_amount then raise exception 'Accounts or funds unavailable';end if;
  perform 1 from bank.user_profiles where id in(s.owner_id,d.owner_id) order by id for share;
  if exists(select 1 from bank.user_profiles where id in(s.owner_id,d.owner_id) and (status<>'active' or role<>'customer')) then raise exception 'Active customer profiles required';end if;
  perform 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id join bank.user_profiles p on p.id=i.customer_id
    where i.id=p_case and i.customer_id=p_customer and i.version=p_version and i.revision=p_revision and i.evidence_id=p_evidence and i.state='reference_accepted' and i.profile_name=p.display_name and i.expires_at>clock_timestamp()
      and e.case_id=i.id and e.revision=i.revision and e.status='ready' and e.deleted_at is null and e.expires_at>clock_timestamp() for share of i,e;
  if not found then raise exception 'Reference unavailable';end if;
  -- Check time again after all potentially blocking locks.
  if not exists(select 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id where i.id=p_case and i.expires_at>clock_timestamp() and e.expires_at>clock_timestamp()) then raise exception 'Reference expired';end if;
  if c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() or c.lease_until<=clock_timestamp() then raise exception 'Proof expired';end if;
  t:=clock_timestamp();
  update bank.banking_accounts set balance_minor=balance_minor-p_amount where id=p_source;
  update bank.banking_accounts set balance_minor=balance_minor+p_amount where id=p_destination;
  insert into bank.local_transfers(id,customer_id,source_id,destination_id,amount_minor,currency,posted_at) values(p_id,p_customer,p_source,p_destination,p_amount,'VND',t);
  insert into bank.account_history(id,account_id,operation_id,kind,direction,amount_minor,currency,posted_at) values
    (gen_random_uuid(),p_source,p_id,'transfer','debit',p_amount,'VND',t),
    (gen_random_uuid(),p_destination,p_id,'transfer','credit',p_amount,'VND',t);
  update bank.transaction_confirmations set state='posted' where id=p_id;
end $$;

create or replace function bank.post_local_interbank(
  p_id uuid,p_customer uuid,p_session uuid,p_digest text,p_source uuid,p_destination uuid,
  p_bank_code text,p_bank_name text,p_account_number text,p_recipient_name text,p_amount bigint,
  p_case uuid,p_version integer,p_revision integer,p_evidence uuid,p_face_check uuid
) returns void language plpgsql security definer set search_path=pg_catalog as $$
declare
  c bank.transaction_confirmations%rowtype;
  s bank.banking_accounts%rowtype;
  d bank.demo_external_recipients%rowtype;
  b bank.demo_external_banks%rowtype;
  t timestamptz;
begin
  perform 1 from bank.local_interbank_settings where id and enabled for share;
  if not found then raise exception 'Local other-bank simulation disabled';end if;
  if p_id is null or p_customer is null or p_session is null or p_digest is null or
     p_source is null or p_destination is null or p_bank_code is null or p_bank_name is null or
     p_account_number is null or p_recipient_name is null or p_amount is null or
     p_case is null or p_version is null or p_revision is null or p_evidence is null or
     p_amount<=0 or p_amount>50000000 then raise exception 'Unsupported transfer';end if;
  select * into c from bank.transaction_confirmations where id=p_id for update;
  if not found or c.customer_id is distinct from p_customer or c.session_id is distinct from p_session or
     c.review_digest is distinct from p_digest or c.purpose is distinct from 'local_interbank'
     then raise exception 'Invalid proof binding';end if;
  if c.state='posted' then
    if not exists(select 1 from bank.local_interbank_transfers where id=p_id and customer_id=p_customer and
      source_account_id=p_source and destination_recipient_id=p_destination and
      destination_bank_code=p_bank_code and destination_bank_name=p_bank_name and
      destination_account_number=p_account_number and destination_recipient_name=p_recipient_name and
      amount_minor=p_amount and currency='VND' and simulated)
      then raise exception 'Changed posted details';end if;
    return;
  end if;
  if c.state is distinct from 'factor_confirmed' or c.confirmed_until is null or
     c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() or
     c.lease_until<=clock_timestamp() then raise exception 'Proof unavailable';end if;
  perform 1 from bank.authenticator_setup where customer_id=p_customer and state='ready' and
    factor_id=c.factor_id and revision=c.security_revision for update;
  if not found then raise exception 'Security changed';end if;
  -- The daily total is read while this customer's authenticator row is locked.
  if bank.transfer_face_check_required(p_customer,p_amount) then
    update bank.face_checks set used_at=clock_timestamp()
      where id=p_face_check and customer_id=p_customer and review_id=p_id and review_digest=p_digest
        and purpose='local_interbank' and outcome='matched' and used_at is null and expires_at>clock_timestamp();
    if not found then raise exception 'Face check required' using errcode='NF001';end if;
  end if;
  -- Every financial path locks the source account before its balance is read.
  -- No second Nene account exists for this simulated external recipient.
  select * into s from bank.banking_accounts where id=p_source for update;
  if not found or s.owner_id is distinct from p_customer or s.is_demo is distinct from true or
     s.type is distinct from 'checking' or s.currency is distinct from 'VND' or
     s.status is distinct from 'active' or s.balance_minor<p_amount
     then raise exception 'Account or funds unavailable';end if;
  perform 1 from bank.user_profiles where id=p_customer and status='active' and role='customer' for share;
  if not found then raise exception 'Active customer profile required';end if;
  select * into b from bank.demo_external_banks where code=p_bank_code for share;
  if not found or b.active is distinct from true or b.name is distinct from p_bank_name
    then raise exception 'Demo bank changed or unavailable';end if;
  select * into d from bank.demo_external_recipients where id=p_destination for update;
  if not found or d.active is distinct from true or d.bank_code is distinct from p_bank_code or
     d.account_number is distinct from p_account_number or d.recipient_name is distinct from p_recipient_name or
     d.balance_minor>9223372036854775807-p_amount
     then raise exception 'Demo recipient changed or unavailable';end if;
  perform 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id
    join bank.user_profiles p on p.id=i.customer_id
    where i.id=p_case and i.customer_id=p_customer and i.version=p_version and i.revision=p_revision and
      i.evidence_id=p_evidence and i.state='reference_accepted' and i.profile_name=p.display_name and
      i.expires_at>clock_timestamp() and e.case_id=i.id and e.revision=i.revision and e.status='ready' and
      e.deleted_at is null and e.expires_at>clock_timestamp() for share of i,e;
  if not found then raise exception 'Reference unavailable';end if;
  -- Time is checked again after all potentially blocking locks.
  if not exists(select 1 from bank.identity_cases i join bank.identity_evidence e on e.id=i.evidence_id
    where i.id=p_case and i.expires_at>clock_timestamp() and e.expires_at>clock_timestamp())
    then raise exception 'Reference expired';end if;
  if c.confirmed_until<=clock_timestamp() or c.expires_at<=clock_timestamp() or c.lease_until<=clock_timestamp()
    then raise exception 'Proof expired';end if;
  t:=clock_timestamp();
  update bank.banking_accounts set balance_minor=balance_minor-p_amount where id=p_source;
  update bank.demo_external_recipients set balance_minor=balance_minor+p_amount where id=p_destination;
  insert into bank.local_interbank_transfers(id,customer_id,source_account_id,destination_recipient_id,
    destination_bank_code,destination_bank_name,destination_account_number,destination_recipient_name,
    amount_minor,currency,simulated,posted_at)
    values(p_id,p_customer,p_source,p_destination,p_bank_code,p_bank_name,p_account_number,p_recipient_name,
      p_amount,'VND',true,t);
  insert into bank.account_history(id,account_id,operation_id,kind,direction,amount_minor,currency,posted_at)
    values(gen_random_uuid(),p_source,p_id,'interbank_transfer','debit',p_amount,'VND',t);
  update bank.transaction_confirmations set state='posted' where id=p_id;
end $$;
