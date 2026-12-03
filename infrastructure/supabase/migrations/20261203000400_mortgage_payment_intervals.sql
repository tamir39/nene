-- Keep the existing monthly amount calculation; store the selected display schedule.
alter table bank.mortgage_schedule
  add column payment_interval text not null default 'monthly'
  check(payment_interval in ('monthly','biweekly'));
grant insert(payment_interval) on bank.mortgage_schedule to nene_api;
