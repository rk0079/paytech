-- Additional per-period statutory inputs. Nullable by design: never fabricate missing return fields.
alter table public.paytech_payroll_items
 add column if not exists epf_wages numeric(14,2),
 add column if not exists eps_wages numeric(14,2),
 add column if not exists edli_wages numeric(14,2),
 add column if not exists eps_contribution numeric(14,2),
 add column if not exists ncp_days integer,
 add column if not exists pf_refunds numeric(14,2),
 add column if not exists esi_days integer,
 add column if not exists esi_zero_days_reason text,
 add column if not exists last_working_day date;
alter table public.paytech_employees
 add column if not exists epf_join_date date,
 add column if not exists eps_join_date date,
 add column if not exists eps_member boolean,
 add column if not exists pf_exempted boolean not null default false,
 add column if not exists esi_exempted boolean not null default false;
do $$ begin
 if not exists(select 1 from pg_constraint where conname='payroll_item_ncp_days_range') then
  alter table public.paytech_payroll_items add constraint payroll_item_ncp_days_range check(ncp_days is null or ncp_days between 0 and 31);
 end if;
 if not exists(select 1 from pg_constraint where conname='payroll_item_esi_days_range') then
  alter table public.paytech_payroll_items add constraint payroll_item_esi_days_range check(esi_days is null or esi_days between 0 and 31);
 end if;
end $$;