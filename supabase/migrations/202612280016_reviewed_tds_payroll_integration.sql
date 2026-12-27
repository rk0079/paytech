alter table public.paytech_tax_declarations
 add column if not exists approved_monthly_tds numeric(14,2) not null default 0 check(approved_monthly_tds>=0),
 add column if not exists tax_review_status text not null default 'pending' check(tax_review_status in ('pending','reviewed')),
 add column if not exists tax_reviewed_by uuid references auth.users(id),
 add column if not exists tax_reviewed_at timestamptz;
create or replace function public.paytech_create_payroll_run(
 p_company_id uuid,p_pay_period text,p_items jsonb,p_gross_total numeric,p_net_total numeric,p_employer_cost_total numeric
) returns public.paytech_payroll_runs
language plpgsql security invoker set search_path=''
as $$
declare v_run public.paytech_payroll_runs;
begin
 if auth.uid() is null or not private.paytech_can_edit(p_company_id) then raise exception 'Not authorised to create payroll for this company'; end if;
 if p_pay_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then raise exception 'Invalid payroll period'; end if;
 if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 then raise exception 'Payroll must contain at least one employee'; end if;
 insert into public.paytech_payroll_runs(company_id,pay_period,status,employee_count,gross_total,net_total,employer_cost_total,created_by)
 values(p_company_id,p_pay_period,'draft',jsonb_array_length(p_items),p_gross_total,p_net_total,p_employer_cost_total,auth.uid())
 returning * into v_run;
 insert into public.paytech_payroll_items(
 run_id,employee_id,employee_name,employee_code,gross_pay,statutory_wages,employee_pf,employer_pf,employee_esi,employer_esi,
 professional_tax,income_tax_deduction,total_deductions,net_pay,employer_cost,calculation
 )
 select v_run.id,x.employee_id,x.employee_name,x.employee_code,x.gross_pay,x.statutory_wages,x.employee_pf,x.employer_pf,
 x.employee_esi,x.employer_esi,x.professional_tax,coalesce(x.income_tax_deduction,0),x.total_deductions,x.net_pay,x.employer_cost,coalesce(x.calculation,'{}'::jsonb)
 from jsonb_to_recordset(p_items) as x(
 employee_id uuid,employee_name text,employee_code text,gross_pay numeric,statutory_wages numeric,employee_pf numeric,
 employer_pf numeric,employee_esi numeric,employer_esi numeric,professional_tax numeric,income_tax_deduction numeric,total_deductions numeric,
 net_pay numeric,employer_cost numeric,calculation jsonb
 );
 if (select count(*) from public.paytech_payroll_items where run_id=v_run.id) <> jsonb_array_length(p_items) then raise exception 'Not all payroll rows were persisted'; end if;
 return v_run;
end $$;
revoke all on function public.paytech_create_payroll_run(uuid,text,jsonb,numeric,numeric,numeric) from public,anon;
grant execute on function public.paytech_create_payroll_run(uuid,text,jsonb,numeric,numeric,numeric) to authenticated;
