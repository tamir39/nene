-- Persist the repayment cycle chosen by an officer for the sample schedule.
alter table bank.mortgage_schedule
  add column repayment_frequency text not null default 'monthly'
  check(repayment_frequency in ('monthly','biweekly'));

grant insert(repayment_frequency) on bank.mortgage_schedule to nene_api;
