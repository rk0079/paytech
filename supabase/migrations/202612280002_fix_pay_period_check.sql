alter table public.paytech_payroll_runs
  drop constraint if exists paytech_payroll_runs_pay_period_check;
alter table public.paytech_payroll_runs
  add constraint paytech_payroll_runs_pay_period_check
  check (pay_period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$');