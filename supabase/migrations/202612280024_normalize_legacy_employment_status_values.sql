create or replace function public.paytech_normalize_employee_employment_status()
returns trigger
language plpgsql
security invoker
set search_path=''
as $$
begin
 if NEW.employment_status in ('active','inactive','separated') then
   NEW.employment_status:=coalesce(nullif(NEW.employment_type,''),'permanent');
 end if;
 return NEW;
end;
$$;
revoke all on function public.paytech_normalize_employee_employment_status() from public,anon,authenticated;
drop trigger if exists paytech_normalize_employee_employment_status on public.paytech_employees;
create trigger paytech_normalize_employee_employment_status
before insert or update of employment_status,employment_type
on public.paytech_employees
for each row execute function public.paytech_normalize_employee_employment_status();
