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
   if v.bonus_rate>8.33 and nullif(trim(v.allocable_surplus_reference),'') is null then raise exception 'A finance/allocable-surplus approval reference is required when bonus exceeds the minimum 8.33 percent rate'; end if;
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

create or replace function public.paytech_create_final_settlement(p_case jsonb,p_settlement jsonb)
returns public.paytech_final_settlements
language plpgsql security invoker set search_path=''
as $$
declare v_case public.paytech_separation_cases; v public.paytech_final_settlements; v_company uuid; v_employee uuid;
begin
 v_company:=(p_case->>'company_id')::uuid;
 v_employee:=(p_case->>'employee_id')::uuid;
 if auth.uid() is null or not private.paytech_can_edit(v_company) then raise exception 'Not authorised to create a final settlement for this company'; end if;
 if not exists(select 1 from public.paytech_employees e where e.id=v_employee and e.company_id=v_company and e.active) then raise exception 'Selected employee is not active in this company'; end if;
 insert into public.paytech_separation_cases(company_id,employee_id,separation_type,initiated_on,last_working_day,reason,is_direct_fixed_term_employee,is_death_or_disablement,continuous_service_verified,continuous_service_notes,status,created_by)
 values(v_company,v_employee,p_case->>'separation_type',(p_case->>'initiated_on')::date,(p_case->>'last_working_day')::date,nullif(trim(p_case->>'reason'),''),coalesce((p_case->>'is_direct_fixed_term_employee')::boolean,false),coalesce((p_case->>'is_death_or_disablement')::boolean,false),coalesce((p_case->>'continuous_service_verified')::boolean,false),nullif(trim(p_case->>'continuous_service_notes'),''),'settlement_pending',auth.uid())
 returning * into v_case;
 insert into public.paytech_final_settlements(
 company_id,separation_case_id,employee_id,salary_due,leave_encashment,bonus_due,gratuity_monthly_wages,gratuity_service_days,gratuity_service_years_credited,gratuity_cap,gratuity_amount,other_earnings,notice_recovery,loan_recovery,advance_recovery,tds_deduction,other_deductions,gross_earnings,total_deductions,net_payable,calculation_snapshot,status,created_by
 )
 values(
 v_company,v_case.id,v_employee,
 coalesce((p_settlement->>'salary_due')::numeric,0),
 coalesce((p_settlement->>'leave_encashment')::numeric,0),
 coalesce((p_settlement->>'bonus_due')::numeric,0),
 coalesce((p_settlement->>'gratuity_monthly_wages')::numeric,0),
 coalesce((p_settlement->>'gratuity_service_days')::integer,0),
 coalesce((p_settlement->>'gratuity_service_years_credited')::integer,0),
 nullif(p_settlement->>'gratuity_cap','')::numeric,
 coalesce((p_settlement->>'gratuity_amount')::numeric,0),
 coalesce((p_settlement->>'other_earnings')::numeric,0),
 coalesce((p_settlement->>'notice_recovery')::numeric,0),
 coalesce((p_settlement->>'loan_recovery')::numeric,0),
 coalesce((p_settlement->>'advance_recovery')::numeric,0),
 coalesce((p_settlement->>'tds_deduction')::numeric,0),
 coalesce((p_settlement->>'other_deductions')::numeric,0),
 coalesce((p_settlement->>'gross_earnings')::numeric,0),
 coalesce((p_settlement->>'total_deductions')::numeric,0),
 coalesce((p_settlement->>'net_payable')::numeric,0),
 coalesce(p_settlement->'calculation_snapshot','{}'::jsonb),
 'draft',auth.uid()
 ) returning * into v;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v_company,'final_settlement_created','final_settlement',v.id,jsonb_build_object('employee_id',v_employee,'separation_case_id',v_case.id,'net_payable',v.net_payable));
 return v;
end $$;
revoke all on function public.paytech_create_final_settlement(jsonb,jsonb) from public,anon;
grant execute on function public.paytech_create_final_settlement(jsonb,jsonb) to authenticated;
