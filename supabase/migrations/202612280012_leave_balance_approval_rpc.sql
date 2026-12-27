create or replace function public.paytech_review_leave_request(p_request_id uuid,p_status text,p_review_note text default null)
returns public.paytech_leave_requests
language plpgsql security definer set search_path=''
as $$
declare v_req public.paytech_leave_requests; v_paid boolean; v_fy text; v_balance public.paytech_leave_balances;
begin
 if p_status not in ('approved','rejected') then raise exception 'Review status must be approved or rejected'; end if;
 select * into v_req from public.paytech_leave_requests where id=p_request_id for update;
 if not found then raise exception 'Leave request not found'; end if;
 if not private.paytech_can_edit(v_req.company_id) then raise exception 'Not authorised to review this leave request'; end if;
 if v_req.status <> 'pending' then raise exception 'Only pending leave requests can be reviewed'; end if;
 if p_status='approved' then
   select is_paid into v_paid from public.paytech_leave_types where id=v_req.leave_type_id and company_id=v_req.company_id;
   if v_paid is null then raise exception 'Leave type not found'; end if;
   if v_paid then
     v_fy := case when extract(month from v_req.from_date)>=4
       then extract(year from v_req.from_date)::int::text||'-'||right((extract(year from v_req.from_date)::int+1)::text,2)
       else (extract(year from v_req.from_date)::int-1)::text||'-'||right(extract(year from v_req.from_date)::int::text,2) end;
     select * into v_balance from public.paytech_leave_balances
       where employee_id=v_req.employee_id and leave_type_id=v_req.leave_type_id and financial_year=v_fy for update;
     if not found then raise exception 'No leave balance exists for this employee and financial year (%)',v_fy; end if;
     if v_balance.closing_balance < v_req.days then raise exception 'Insufficient leave balance. Available: %, requested: %',v_balance.closing_balance,v_req.days; end if;
     update public.paytech_leave_balances set availed=availed+v_req.days,closing_balance=closing_balance-v_req.days
       where id=v_balance.id;
   end if;
 end if;
 update public.paytech_leave_requests set status=p_status,reviewer_id=auth.uid(),reviewed_at=now(),review_note=p_review_note
 where id=p_request_id returning * into v_req;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v_req.company_id,'leave_'||p_status,'leave_request',v_req.id,jsonb_build_object('employee_id',v_req.employee_id,'days',v_req.days,'leave_type_id',v_req.leave_type_id));
 return v_req;
end $$;
revoke all on function public.paytech_review_leave_request(uuid,text,text) from public;
grant execute on function public.paytech_review_leave_request(uuid,text,text) to authenticated;
