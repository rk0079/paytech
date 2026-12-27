-- Phase 3: bonus awards, employee separation and full-and-final settlement
create table if not exists public.paytech_employee_bonus_awards (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 accounting_year text not null check(accounting_year ~ '^[0-9]{4}-[0-9]{2}$'),
 eligible_work_days integer not null check(eligible_work_days between 0 and 366),
 monthly_wages_for_eligibility numeric(14,2) not null check(monthly_wages_for_eligibility>=0),
 eligibility_wage_ceiling numeric(14,2) not null check(eligibility_wage_ceiling>0),
 eligibility_ceiling_source text not null,
 calculation_wage_ceiling numeric(14,2) not null check(calculation_wage_ceiling>0),
 minimum_wage_monthly numeric(14,2) not null check(minimum_wage_monthly>=0),
 bonus_wage_base numeric(14,2) not null check(bonus_wage_base>=0),
 bonus_rate numeric(5,2) not null check(bonus_rate between 8.33 and 20),
 bonus_amount numeric(14,2) not null check(bonus_amount>=0),
 allocable_surplus_reference text,
 calculation_snapshot jsonb not null default '{}'::jsonb,
 status text not null default 'draft' check(status in ('draft','approved','rejected','paid')),
 requested_by uuid references auth.users(id),
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text,
 paid_at timestamptz,
 payment_reference text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(company_id,employee_id,accounting_year)
);
create index if not exists paytech_bonus_awards_company_period_idx on public.paytech_employee_bonus_awards(company_id,accounting_year,status);

create table if not exists public.paytech_separation_cases (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete restrict,
 separation_type text not null check(separation_type in ('resignation','retirement','superannuation','termination','contract_expiry','death','disablement','other')),
 initiated_on date not null default current_date,
 last_working_day date not null,
 reason text,
 is_direct_fixed_term_employee boolean not null default false,
 is_death_or_disablement boolean not null default false,
 notice_period_days integer check(notice_period_days is null or notice_period_days>=0),
 notice_served_days integer check(notice_served_days is null or notice_served_days>=0),
 status text not null default 'draft' check(status in ('draft','settlement_pending','settled','cancelled')),
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(last_working_day>=initiated_on or separation_type in ('death','disablement'))
);
create index if not exists paytech_separation_cases_company_idx on public.paytech_separation_cases(company_id,status,last_working_day desc);

create table if not exists public.paytech_final_settlements (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 separation_case_id uuid not null unique references public.paytech_separation_cases(id) on delete restrict,
 employee_id uuid not null references public.paytech_employees(id) on delete restrict,
 salary_due numeric(14,2) not null default 0 check(salary_due>=0),
 leave_encashment numeric(14,2) not null default 0 check(leave_encashment>=0),
 bonus_due numeric(14,2) not null default 0 check(bonus_due>=0),
 gratuity_monthly_wages numeric(14,2) not null default 0 check(gratuity_monthly_wages>=0),
 gratuity_service_days integer not null default 0 check(gratuity_service_days>=0),
 gratuity_service_years_credited integer not null default 0 check(gratuity_service_years_credited>=0),
 gratuity_cap numeric(14,2) check(gratuity_cap is null or gratuity_cap>0),
 gratuity_amount numeric(14,2) not null default 0 check(gratuity_amount>=0),
 other_earnings numeric(14,2) not null default 0 check(other_earnings>=0),
 notice_recovery numeric(14,2) not null default 0 check(notice_recovery>=0),
 loan_recovery numeric(14,2) not null default 0 check(loan_recovery>=0),
 advance_recovery numeric(14,2) not null default 0 check(advance_recovery>=0),
 tds_deduction numeric(14,2) not null default 0 check(tds_deduction>=0),
 other_deductions numeric(14,2) not null default 0 check(other_deductions>=0),
 gross_earnings numeric(14,2) not null default 0 check(gross_earnings>=0),
 total_deductions numeric(14,2) not null default 0 check(total_deductions>=0),
 net_payable numeric(14,2) not null default 0 check(net_payable>=0),
 calculation_snapshot jsonb not null default '{}'::jsonb,
 status text not null default 'draft' check(status in ('draft','approved','rejected','paid')),
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text,
 paid_at timestamptz,
 payment_reference text,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists paytech_final_settlements_company_idx on public.paytech_final_settlements(company_id,status,created_at desc);

alter table public.paytech_employee_bonus_awards enable row level security;
alter table public.paytech_separation_cases enable row level security;
alter table public.paytech_final_settlements enable row level security;

drop policy if exists paytech_bonus_awards_access on public.paytech_employee_bonus_awards;
create policy paytech_bonus_awards_access on public.paytech_employee_bonus_awards
 for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_bonus_awards_insert on public.paytech_employee_bonus_awards;
create policy paytech_bonus_awards_insert on public.paytech_employee_bonus_awards
 for insert to authenticated with check(private.paytech_can_edit(company_id) and requested_by=auth.uid()
 and exists(select 1 from public.paytech_employees e where e.id=employee_id and e.company_id=paytech_employee_bonus_awards.company_id));
drop policy if exists paytech_bonus_awards_update on public.paytech_employee_bonus_awards;
create policy paytech_bonus_awards_update on public.paytech_employee_bonus_awards
 for update to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));

drop policy if exists paytech_separation_cases_access on public.paytech_separation_cases;
create policy paytech_separation_cases_access on public.paytech_separation_cases
 for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_separation_cases_insert on public.paytech_separation_cases;
create policy paytech_separation_cases_insert on public.paytech_separation_cases
 for insert to authenticated with check(private.paytech_can_edit(company_id) and created_by=auth.uid()
 and exists(select 1 from public.paytech_employees e where e.id=employee_id and e.company_id=paytech_separation_cases.company_id));
drop policy if exists paytech_separation_cases_update on public.paytech_separation_cases;
create policy paytech_separation_cases_update on public.paytech_separation_cases
 for update to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));

drop policy if exists paytech_final_settlements_access on public.paytech_final_settlements;
create policy paytech_final_settlements_access on public.paytech_final_settlements
 for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_final_settlements_insert on public.paytech_final_settlements;
create policy paytech_final_settlements_insert on public.paytech_final_settlements
 for insert to authenticated with check(private.paytech_can_edit(company_id) and created_by=auth.uid()
 and exists(select 1 from public.paytech_separation_cases s where s.id=separation_case_id and s.company_id=paytech_final_settlements.company_id and s.employee_id=paytech_final_settlements.employee_id));
drop policy if exists paytech_final_settlements_update on public.paytech_final_settlements;
create policy paytech_final_settlements_update on public.paytech_final_settlements
 for update to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));

grant select,insert,update on public.paytech_employee_bonus_awards,public.paytech_separation_cases,public.paytech_final_settlements to authenticated;

create or replace function public.paytech_review_employee_bonus_award(p_award_id uuid,p_status text,p_review_note text default null)
returns public.paytech_employee_bonus_awards
language plpgsql security invoker set search_path=''
as $$
declare v public.paytech_employee_bonus_awards;
begin
 if p_status not in ('approved','rejected') then raise exception 'Status must be approved or rejected'; end if;
 select * into v from public.paytech_employee_bonus_awards where id=p_award_id for update;
 if not found then raise exception 'Bonus award not found'; end if;
 if not private.paytech_can_edit(v.company_id) then raise exception 'Not authorised to review this award'; end if;
 if v.status<>'draft' then raise exception 'Only draft bonus awards can be reviewed'; end if;
 if p_status='approved' then
   if v.eligible_work_days<30 then raise exception 'Bonus eligibility requires at least 30 days worked in the accounting year'; end if;
   if v.monthly_wages_for_eligibility>v.eligibility_wage_ceiling then raise exception 'Employee exceeds the configured bonus eligibility wage ceiling'; end if;
   if v.bonus_wage_base<=0 then raise exception 'Bonus wage base must be greater than zero'; end if;
   if v.bonus_amount<>greatest(100::numeric,round(v.bonus_wage_base*v.bonus_rate/100,2)) then raise exception 'Bonus amount does not match the saved wage base and rate'; end if;
 end if;
 update public.paytech_employee_bonus_awards set status=p_status,reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now()
 where id=p_award_id returning * into v;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v.company_id,'bonus_award_'||p_status,'bonus_award',v.id,jsonb_build_object('employee_id',v.employee_id,'accounting_year',v.accounting_year,'amount',v.bonus_amount,'rate',v.bonus_rate));
 return v;
end $$;
revoke all on function public.paytech_review_employee_bonus_award(uuid,text,text) from public,anon;
grant execute on function public.paytech_review_employee_bonus_award(uuid,text,text) to authenticated;

create or replace function public.paytech_mark_bonus_award_paid(p_award_id uuid,p_payment_reference text default null)
returns public.paytech_employee_bonus_awards
language plpgsql security invoker set search_path=''
as $$
declare v public.paytech_employee_bonus_awards;
begin
 select * into v from public.paytech_employee_bonus_awards where id=p_award_id for update;
 if not found then raise exception 'Bonus award not found'; end if;
 if not private.paytech_can_edit(v.company_id) then raise exception 'Not authorised to record payment'; end if;
 if v.status<>'approved' then raise exception 'Only approved bonus awards can be marked paid'; end if;
 update public.paytech_employee_bonus_awards set status='paid',paid_at=now(),payment_reference=nullif(trim(p_payment_reference),''),updated_at=now()
 where id=p_award_id returning * into v;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v.company_id,'bonus_award_paid','bonus_award',v.id,jsonb_build_object('amount',v.bonus_amount,'payment_reference',v.payment_reference));
 return v;
end $$;
revoke all on function public.paytech_mark_bonus_award_paid(uuid,text) from public,anon;
grant execute on function public.paytech_mark_bonus_award_paid(uuid,text) to authenticated;

create or replace function public.paytech_review_final_settlement(p_settlement_id uuid,p_status text,p_review_note text default null)
returns public.paytech_final_settlements
language plpgsql security invoker set search_path=''
as $$
declare v public.paytech_final_settlements; s public.paytech_separation_cases; e public.paytech_employees;
 v_age interval; v_years integer; v_days integer; v_eligible boolean; v_gratuity numeric; v_gross numeric; v_deductions numeric; v_net numeric;
begin
 if p_status not in ('approved','rejected') then raise exception 'Status must be approved or rejected'; end if;
 select * into v from public.paytech_final_settlements where id=p_settlement_id for update;
 if not found then raise exception 'Final settlement not found'; end if;
 if not private.paytech_can_edit(v.company_id) then raise exception 'Not authorised to review final settlement'; end if;
 if v.status<>'draft' then raise exception 'Only draft settlements can be reviewed'; end if;
 select * into s from public.paytech_separation_cases where id=v.separation_case_id for update;
 select * into e from public.paytech_employees where id=v.employee_id;
 if not found or e.date_of_joining is null then raise exception 'Employee date of joining is required'; end if;
 if p_status='approved' then
   if s.last_working_day<e.date_of_joining then raise exception 'Last working day cannot be before date of joining'; end if;
   v_days:=s.last_working_day-e.date_of_joining+1;
   v_age:=age(s.last_working_day,e.date_of_joining);
   v_years:=extract(year from v_age)::int + case when extract(month from v_age)>6 or (extract(month from v_age)=6 and extract(day from v_age)>0) then 1 else 0 end;
   v_eligible:=s.is_death_or_disablement or (s.is_direct_fixed_term_employee and s.last_working_day>=e.date_of_joining+interval '1 year') or (not s.is_direct_fixed_term_employee and not s.is_death_or_disablement and s.last_working_day>=e.date_of_joining+interval '5 years');
   if v_eligible then
     if v.gratuity_monthly_wages<=0 or v.gratuity_cap is null then raise exception 'Gratuity wage basis and the applicable notified cap must be configured before approval'; end if;
     v_gratuity:=least(v.gratuity_cap,round((v.gratuity_monthly_wages/26)*15*v_years,2));
   else
     v_gratuity:=0;
   end if;
   if round(v.gratuity_amount,2)<>round(v_gratuity,2) then raise exception 'Gratuity amount does not match the saved wage basis, service period and cap. Recalculate and review again.'; end if;
   v_gross:=round(v.salary_due+v.leave_encashment+v.bonus_due+v_gratuity+v.other_earnings,2);
   v_deductions:=round(v.notice_recovery+v.loan_recovery+v.advance_recovery+v.tds_deduction+v.other_deductions,2);
   v_net:=round(v_gross-v_deductions,2);
   if round(v.gross_earnings,2)<>v_gross or round(v.total_deductions,2)<>v_deductions or round(v.net_payable,2)<>v_net or v_net<0 then
     raise exception 'Final settlement totals do not reconcile. Refresh calculations and ensure deductions do not exceed earnings.';
   end if;
   update public.paytech_final_settlements set gratuity_service_days=v_days,gratuity_service_years_credited=v_years,gratuity_amount=v_gratuity,status='approved',reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now()
    where id=p_settlement_id returning * into v;
   update public.paytech_separation_cases set status='settlement_pending',updated_at=now() where id=s.id;
 else
   update public.paytech_final_settlements set status='rejected',reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now()
    where id=p_settlement_id returning * into v;
 end if;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v.company_id,'final_settlement_'||p_status,'final_settlement',v.id,jsonb_build_object('employee_id',v.employee_id,'net_payable',v.net_payable));
 return v;
end $$;
revoke all on function public.paytech_review_final_settlement(uuid,text,text) from public,anon;
grant execute on function public.paytech_review_final_settlement(uuid,text,text) to authenticated;

create or replace function public.paytech_mark_final_settlement_paid(p_settlement_id uuid,p_payment_reference text default null)
returns public.paytech_final_settlements
language plpgsql security invoker set search_path=''
as $$
declare v public.paytech_final_settlements; s public.paytech_separation_cases;
begin
 select * into v from public.paytech_final_settlements where id=p_settlement_id for update;
 if not found then raise exception 'Final settlement not found'; end if;
 if not private.paytech_can_edit(v.company_id) then raise exception 'Not authorised to record final settlement payment'; end if;
 if v.status<>'approved' then raise exception 'Only approved final settlements can be marked paid'; end if;
 update public.paytech_final_settlements set status='paid',paid_at=now(),payment_reference=nullif(trim(p_payment_reference),''),updated_at=now()
 where id=p_settlement_id returning * into v;
 update public.paytech_separation_cases set status='settled',updated_at=now() where id=v.separation_case_id returning * into s;
 update public.paytech_employees set active=false,employment_status='separated',date_of_exit=s.last_working_day,date_of_leaving=s.last_working_day,updated_at=now()
 where id=v.employee_id and company_id=v.company_id;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v.company_id,'final_settlement_paid','final_settlement',v.id,jsonb_build_object('employee_id',v.employee_id,'net_payable',v.net_payable,'payment_reference',v.payment_reference));
 return v;
end $$;
revoke all on function public.paytech_mark_final_settlement_paid(uuid,text) from public,anon;
grant execute on function public.paytech_mark_final_settlement_paid(uuid,text) to authenticated;
