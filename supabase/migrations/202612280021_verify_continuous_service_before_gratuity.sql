alter table public.paytech_separation_cases
 add column if not exists continuous_service_verified boolean not null default false,
 add column if not exists continuous_service_notes text;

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
     if not s.continuous_service_verified then raise exception 'HR must verify continuous service before approving gratuity'; end if;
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
