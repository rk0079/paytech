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
 update public.paytech_employees set active=false,date_of_exit=s.last_working_day,date_of_leaving=s.last_working_day,updated_at=now()
 where id=v.employee_id and company_id=v.company_id;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v.company_id,'final_settlement_paid','final_settlement',v.id,jsonb_build_object('employee_id',v.employee_id,'net_payable',v.net_payable,'payment_reference',v.payment_reference));
 return v;
end $$;
revoke all on function public.paytech_mark_final_settlement_paid(uuid,text) from public,anon;
grant execute on function public.paytech_mark_final_settlement_paid(uuid,text) to authenticated;
