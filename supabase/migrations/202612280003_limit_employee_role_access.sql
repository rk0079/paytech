create or replace function private.paytech_can_access(cid uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and (
   exists(select 1 from public.paytech_companies c where c.id=cid and c.owner_id=auth.uid())
   or exists(select 1 from public.paytech_members m where m.company_id=cid and m.user_id=auth.uid()
     and m.role in ('company_admin','hr','payroll_manager','accountant','auditor'))
 )
$$;