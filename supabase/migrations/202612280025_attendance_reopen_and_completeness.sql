-- Require complete daily attendance before approval, and provide a controlled correction workflow.
create or replace function public.paytech_guard_attendance_period()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
declare
 v_start date;
 v_end date;
 v_employee record;
 v_first date;
 v_expected integer;
 v_actual integer;
begin
 if tg_op='INSERT' then
   if new.status <> 'draft' then
     raise exception 'Attendance periods must start in draft status';
   end if;
   return new;
 end if;

 if old.status='approved'
    and new.status='draft'
    and current_setting('paytech.reopen_attendance_period',true)='true'
    and (to_jsonb(new)-'status'-'updated_at')=(to_jsonb(old)-'status'-'updated_at') then
   return new;
 end if;

 if old.status <> 'draft' then
   raise exception 'Approved attendance periods are immutable. Use the controlled reopen action to correct entries.';
 end if;
 if new.status not in ('draft','approved') then
   raise exception 'Invalid attendance period status';
 end if;

 if new.status='approved' then
   v_start := date_trunc('month',new.period_month)::date;
   v_end := (v_start + interval '1 month - 1 day')::date;

   for v_employee in
     select id,full_name,coalesce(date_of_joining,v_start) as joining_date
     from public.paytech_employees
     where company_id=new.company_id
       and active=true
       and coalesce(date_of_joining,v_start)<=v_end
   loop
     v_first := greatest(v_start,v_employee.joining_date);
     v_expected := (v_end-v_first)+1;
     select count(distinct attendance_date)::integer into v_actual
     from public.paytech_attendance_entries
     where period_id=new.id
       and employee_id=v_employee.id
       and attendance_date between v_first and v_end;

     if v_actual <> v_expected then
       raise exception 'Cannot approve attendance: % has % of % daily entries. Add a status for every calendar day, including weekly offs and holidays.',
         v_employee.full_name,v_actual,v_expected;
     end if;
   end loop;

   new.approved_by := auth.uid();
 end if;
 return new;
end
$$;

create or replace function public.paytech_reopen_attendance_period(p_period_id uuid)
returns public.paytech_attendance_periods
language plpgsql
security invoker
set search_path=''
as $$
declare
 v_period public.paytech_attendance_periods;
begin
 if auth.uid() is null then
   raise exception 'Authentication is required to reopen attendance';
 end if;

 select * into v_period
 from public.paytech_attendance_periods
 where id=p_period_id
 for update;

 if not found then
   raise exception 'Attendance period not found';
 end if;
 if not private.paytech_can_edit(v_period.company_id) then
   raise exception 'Not authorised to reopen this attendance period';
 end if;
 if v_period.status <> 'approved' then
   raise exception 'Only an approved attendance period can be reopened';
 end if;

 perform set_config('paytech.reopen_attendance_period','true',true);
 update public.paytech_attendance_periods
 set status='draft',updated_at=now()
 where id=p_period_id
 returning * into v_period;

 return v_period;
end
$$;

revoke all on function public.paytech_reopen_attendance_period(uuid) from public,anon;
grant execute on function public.paytech_reopen_attendance_period(uuid) to authenticated;
