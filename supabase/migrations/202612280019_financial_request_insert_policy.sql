drop policy if exists paytech_financial_requests_insert on public.paytech_employee_financial_requests;
create policy paytech_financial_requests_insert on public.paytech_employee_financial_requests
for insert to authenticated
with check (
 private.paytech_can_edit(company_id)
 and requested_by=auth.uid()
 and exists (
   select 1 from public.paytech_employees e
   where e.id=public.paytech_employee_financial_requests.employee_id
     and e.company_id=public.paytech_employee_financial_requests.company_id
 )
);
