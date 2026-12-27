-- Enforce immutable payroll and approved attendance at the database layer.
create or replace function public.paytech_guard_payroll_run()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if tg_op='INSERT' then
   if new.status <> 'draft' then raise exception 'Payroll runs must start in draft status'; end if;
   return new;
 end if;
 if old.status='draft' then
   if new.status not in ('draft','approved','cancelled') then raise exception 'Invalid payroll status transition'; end if;
   if new.status='approved' and (new.approved_at is null or new.approved_by is null) then raise exception 'Payroll approval actor and timestamp are required'; end if;
 elsif old.status='approved' then
   if new.status not in ('approved','paid') then raise exception 'Approved payroll can only remain approved or be marked paid'; end if;
   if new.status='paid' then
     if new.paid_at is null then raise exception 'Payment timestamp is required'; end if;
     if (to_jsonb(new)-'status'-'paid_at') <> (to_jsonb(old)-'status'-'paid_at') then raise exception 'Approved payroll values are immutable'; end if;
   elsif to_jsonb(new) <> to_jsonb(old) then raise exception 'Approved payroll is immutable';
   end if;
 else raise exception 'Cancelled or paid payroll runs are immutable';
 end if;
 return new;
end $$;
drop trigger if exists paytech_guard_payroll_run on public.paytech_payroll_runs;
create trigger paytech_guard_payroll_run before insert or update on public.paytech_payroll_runs for each row execute function public.paytech_guard_payroll_run();

create or replace function public.paytech_guard_payroll_item()
returns trigger language plpgsql security definer set search_path=''
as $$
declare rid uuid; run_status text;
begin
 rid := case when tg_op='DELETE' then old.run_id else new.run_id end;
 select status into run_status from public.paytech_payroll_runs where id=rid;
 if run_status is distinct from 'draft' then raise exception 'Payroll items can only be changed while the run is draft'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
drop trigger if exists paytech_guard_payroll_item on public.paytech_payroll_items;
create trigger paytech_guard_payroll_item before insert or update or delete on public.paytech_payroll_items for each row execute function public.paytech_guard_payroll_item();

create or replace function public.paytech_guard_attendance_period()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if tg_op='INSERT' then
   if new.status <> 'draft' then raise exception 'Attendance periods must start in draft status'; end if;
   return new;
 end if;
 if old.status <> 'draft' then raise exception 'Approved attendance periods are immutable'; end if;
 if new.status not in ('draft','approved') then raise exception 'Invalid attendance period status'; end if;
 if new.status='approved' then new.approved_by := auth.uid(); end if;
 return new;
end $$;
drop trigger if exists paytech_guard_attendance_period on public.paytech_attendance_periods;
create trigger paytech_guard_attendance_period before insert or update on public.paytech_attendance_periods for each row execute function public.paytech_guard_attendance_period();

create or replace function public.paytech_guard_attendance_entry()
returns trigger language plpgsql security definer set search_path=''
as $$
declare pid uuid; period_status text;
begin
 pid := case when tg_op='DELETE' then old.period_id else new.period_id end;
 select status into period_status from public.paytech_attendance_periods where id=pid;
 if period_status is distinct from 'draft' then raise exception 'Attendance entries are locked after period approval'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $$;
drop trigger if exists paytech_guard_attendance_entry on public.paytech_attendance_entries;
create trigger paytech_guard_attendance_entry before insert or update or delete on public.paytech_attendance_entries for each row execute function public.paytech_guard_attendance_entry();
