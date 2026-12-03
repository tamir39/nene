-- Older clients and existing schedules keep their chosen date and read as monthly.
alter table bank.mortgage_schedule
  add column payment_interval text check(payment_interval in ('monthly','biweekly'));

grant insert(payment_interval) on bank.mortgage_schedule to nene_api;
