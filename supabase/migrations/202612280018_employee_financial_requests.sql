create table if not exists public.paytech_employee_financial_requests (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 request_type text not null check(request_type in ('loan','salary_advance','reimbursement')),
 title text not null,
 reason text,
 requested_amount numeric(14,2) not null check(requested_amount > 0),
 approved_amount numeric(14,2) check(approved_amount is null or approved_amount > 0),
 installments integer check(installments is null or installments between 1 and 120),
 first_deduction_period text,
 status text not null default 'pending' check(status in ('pending','approved','rejected','in_payroll','settled')),
 requested_by uuid references auth.users(id),
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text,
 payroll_item_id uuid references public.paytech_payroll_items(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint paytech_financial_period_format check(first_deduction_period is null or first_deduction_period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$')
);
create index if not exists paytech_financial_requests_company_idx on public.paytech_employee_financial_requests(company_id,status,created_at desc);
create table if not exists public.paytech_financial_repayments (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 request_id uuid not null references public.paytech_employee_financial_requests(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 pay_period text not null check(pay_period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
 due_amount numeric(14,2) not null check(due_amount > 0),
 status text not null default 'scheduled' check(status in ('scheduled','reserved','deducted')),
 payroll_item_id uuid references public.paytech_payroll_items(id),
 created_at timestamptz not null default now(),
 unique(request_id,pay_period)
);
create index if not exists paytech_financial_repayments_due_idx on public.paytech_financial_repayments(company_id,pay_period,status,employee_id);
alter table public.paytech_employee_financial_requests enable row level security;
alter table public.paytech_financial_repayments enable row level security;
drop policy if exists paytech_financial_requests_access on public.paytech_employee_financial_requests;
create policy paytech_financial_requests_access on public.paytech_employee_financial_requests for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_financial_requests_insert on public.paytech_employee_financial_requests;
create policy paytech_financial_requests_insert on public.paytech_employee_financial_requests for insert to authenticated with check(private.paytech_can_edit(company_id) and requested_by=auth.uid() and exists(select 1 from public.paytech_employees e where e.id=employee_id and e.company_id=company_id));
drop policy if exists paytech_financial_requests_update on public.paytech_employee_financial_requests;
create policy paytech_financial_requests_update on public.paytech_employee_financial_requests for update to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
drop policy if exists paytech_financial_repayments_access on public.paytech_financial_repayments;
create policy paytech_financial_repayments_access on public.paytech_financial_repayments for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_financial_repayments_edit on public.paytech_financial_repayments;
create policy paytech_financial_repayments_edit on public.paytech_financial_repayments for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
alter table public.paytech_payroll_items
 add column if not exists loan_deduction numeric(14,2) not null default 0 check(loan_deduction>=0),
 add column if not exists advance_deduction numeric(14,2) not null default 0 check(advance_deduction>=0),
 add column if not exists reimbursement_amount numeric(14,2) not null default 0 check(reimbursement_amount>=0);
create or replace function public.paytech_review_financial_request(p_request_id uuid,p_status text,p_approved_amount numeric default null,p_installments integer default null,p_first_deduction_period text default null,p_review_note text default null)
returns public.paytech_employee_financial_requests
language plpgsql security invoker set search_path=''
as $$
declare v_req public.paytech_employee_financial_requests; v_i integer; v_part numeric; v_amount numeric; v_period_date date;
begin
 if p_status not in ('approved','rejected') then raise exception 'Review status must be approved or rejected'; end if;
 select * into v_req from public.paytech_employee_financial_requests where id=p_request_id for update;
 if not found then raise exception 'Financial request not found'; end if;
 if not private.paytech_can_edit(v_req.company_id) then raise exception 'Not authorised to review this request'; end if;
 if v_req.status<>'pending' then raise exception 'Only pending requests can be reviewed'; end if;
 if p_status='approved' then
   if p_approved_amount is null or p_approved_amount<=0 or p_approved_amount>v_req.requested_amount then raise exception 'Approved amount must be positive and cannot exceed requested amount'; end if;
   if v_req.request_type in ('loan','salary_advance') then
     if p_installments is null or p_installments<1 or p_installments>120 then raise exception 'Select between 1 and 120 repayment instalments'; end if;
     if p_first_deduction_period is null or p_first_deduction_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'A valid first deduction month is required'; end if;
     v_period_date:=to_date(p_first_deduction_period||'-01','YYYY-MM-DD');
     v_part:=round(p_approved_amount/p_installments,2);
     update public.paytech_employee_financial_requests set status='approved',approved_amount=p_approved_amount,installments=p_installments,first_deduction_period=p_first_deduction_period,reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now() where id=p_request_id returning * into v_req;
     for v_i in 1..p_installments loop
       v_amount:=case when v_i=p_installments then p_approved_amount-v_part*(p_installments-1) else v_part end;
       insert into public.paytech_financial_repayments(company_id,request_id,employee_id,pay_period,due_amount)
       values(v_req.company_id,v_req.id,v_req.employee_id,to_char((v_period_date+((v_i-1)||' months')::interval),'YYYY-MM'),v_amount);
     end loop;
   else
     update public.paytech_employee_financial_requests set status='approved',approved_amount=p_approved_amount,reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now() where id=p_request_id returning * into v_req;
   end if;
 else
   update public.paytech_employee_financial_requests set status='rejected',reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_review_note,updated_at=now() where id=p_request_id returning * into v_req;
 end if;
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details)
 values(v_req.company_id,'financial_request_'||p_status,'employee_financial_request',v_req.id,jsonb_build_object('employee_id',v_req.employee_id,'request_type',v_req.request_type,'approved_amount',v_req.approved_amount,'installments',v_req.installments));
 return v_req;
end $$;
revoke all on function public.paytech_review_financial_request(uuid,text,numeric,integer,text,text) from public,anon;
grant execute on function public.paytech_review_financial_request(uuid,text,numeric,integer,text,text) to authenticated;
create or replace function public.paytech_create_payroll_run(
 p_company_id uuid,p_pay_period text,p_items jsonb,p_gross_total numeric,p_net_total numeric,p_employer_cost_total numeric
) returns public.paytech_payroll_runs
language plpgsql security invoker set search_path=''
as $$
declare v_run public.paytech_payroll_runs; x record; v_loan numeric; v_advance numeric; v_reimburse numeric;
begin
 if auth.uid() is null or not private.paytech_can_edit(p_company_id) then raise exception 'Not authorised to create payroll for this company'; end if;
 if p_pay_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Invalid payroll period'; end if;
 if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 then raise exception 'Payroll must contain at least one employee'; end if;
 if exists(select 1 from public.paytech_payroll_runs where company_id=p_company_id and pay_period=p_pay_period and status<>'cancelled') then raise exception 'A payroll run already exists for this company and month'; end if;
 for x in select * from jsonb_to_recordset(p_items) as z(employee_id uuid,loan_deduction numeric,advance_deduction numeric,reimbursement_amount numeric) loop
   select coalesce(sum(r.due_amount),0) into v_loan from public.paytech_financial_repayments r join public.paytech_employee_financial_requests q on q.id=r.request_id where r.company_id=p_company_id and r.employee_id=x.employee_id and r.pay_period=p_pay_period and r.status='scheduled' and q.request_type='loan';
   select coalesce(sum(r.due_amount),0) into v_advance from public.paytech_financial_repayments r join public.paytech_employee_financial_requests q on q.id=r.request_id where r.company_id=p_company_id and r.employee_id=x.employee_id and r.pay_period=p_pay_period and r.status='scheduled' and q.request_type='salary_advance';
   select coalesce(sum(q.approved_amount),0) into v_reimburse from public.paytech_employee_financial_requests q where q.company_id=p_company_id and q.employee_id=x.employee_id and q.request_type='reimbursement' and q.status='approved';
   if round(coalesce(x.loan_deduction,0),2)<>round(v_loan,2) or round(coalesce(x.advance_deduction,0),2)<>round(v_advance,2) or round(coalesce(x.reimbursement_amount,0),2)<>round(v_reimburse,2) then raise exception 'Financial deductions or reimbursements changed for employee %. Refresh payroll and try again',x.employee_id; end if;
 end loop;
 insert into public.paytech_payroll_runs(company_id,pay_period,status,employee_count,gross_total,net_total,employer_cost_total,created_by)
 values(p_company_id,p_pay_period,'draft',jsonb_array_length(p_items),p_gross_total,p_net_total,p_employer_cost_total,auth.uid()) returning * into v_run;
 insert into public.paytech_payroll_items(run_id,employee_id,employee_name,employee_code,gross_pay,statutory_wages,employee_pf,employer_pf,employee_esi,employer_esi,professional_tax,income_tax_deduction,loan_deduction,advance_deduction,reimbursement_amount,total_deductions,net_pay,employer_cost,calculation)
 select v_run.id,z.employee_id,z.employee_name,z.employee_code,z.gross_pay,z.statutory_wages,z.employee_pf,z.employer_pf,z.employee_esi,z.employer_esi,z.professional_tax,coalesce(z.income_tax_deduction,0),coalesce(z.loan_deduction,0),coalesce(z.advance_deduction,0),coalesce(z.reimbursement_amount,0),z.total_deductions,z.net_pay,z.employer_cost,coalesce(z.calculation,'{}'::jsonb)
 from jsonb_to_recordset(p_items) as z(employee_id uuid,employee_name text,employee_code text,gross_pay numeric,statutory_wages numeric,employee_pf numeric,employer_pf numeric,employee_esi numeric,employer_esi numeric,professional_tax numeric,income_tax_deduction numeric,loan_deduction numeric,advance_deduction numeric,reimbursement_amount numeric,total_deductions numeric,net_pay numeric,employer_cost numeric,calculation jsonb);
 if (select count(*) from public.paytech_payroll_items where run_id=v_run.id) <> jsonb_array_length(p_items) then raise exception 'Not all payroll rows were persisted'; end if;
 update public.paytech_financial_repayments r set status='reserved',payroll_item_id=i.id from public.paytech_payroll_items i join public.paytech_financial_repayments r2 on r2.employee_id=i.employee_id and r2.company_id=p_company_id and r2.pay_period=p_pay_period and r2.status='scheduled' where i.run_id=v_run.id and r.id=r2.id;
 update public.paytech_employee_financial_requests q set status='in_payroll',payroll_item_id=i.id,updated_at=now() from public.paytech_payroll_items i where i.run_id=v_run.id and q.company_id=p_company_id and q.employee_id=i.employee_id and q.request_type='reimbursement' and q.status='approved';
 insert into public.paytech_audit_log(company_id,action,entity_type,entity_id,details) values(p_company_id,'financial_deductions_reserved','payroll_run',v_run.id,jsonb_build_object('pay_period',p_pay_period));
 return v_run;
end $$;
revoke all on function public.paytech_create_payroll_run(uuid,text,jsonb,numeric,numeric,numeric) from public,anon;
grant execute on function public.paytech_create_payroll_run(uuid,text,jsonb,numeric,numeric,numeric) to authenticated;
create or replace function public.paytech_release_financial_payroll_items()
returns trigger language plpgsql security invoker set search_path=''
as $$
begin
 if new.status='cancelled' and old.status is distinct from new.status then
   update public.paytech_financial_repayments set status='scheduled',payroll_item_id=null where status='reserved' and payroll_item_id in(select id from public.paytech_payroll_items where run_id=new.id);
   update public.paytech_employee_financial_requests set status='approved',payroll_item_id=null,updated_at=now() where status='in_payroll' and payroll_item_id in(select id from public.paytech_payroll_items where run_id=new.id);
 elsif new.status='paid' and old.status is distinct from new.status then
   update public.paytech_financial_repayments set status='deducted' where status='reserved' and payroll_item_id in(select id from public.paytech_payroll_items where run_id=new.id);
   update public.paytech_employee_financial_requests set status='settled',updated_at=now() where status='in_payroll' and payroll_item_id in(select id from public.paytech_payroll_items where run_id=new.id);
   update public.paytech_employee_financial_requests q set status='settled',updated_at=now()
   where q.request_type in ('loan','salary_advance') and q.status='approved'
   and not exists(select 1 from public.paytech_financial_repayments r where r.request_id=q.id and r.status in ('scheduled','reserved'));
 end if;
 return new;
end $$;
drop trigger if exists paytech_payroll_financial_release on public.paytech_payroll_runs;
create trigger paytech_payroll_financial_release after update of status on public.paytech_payroll_runs for each row execute function public.paytech_release_financial_payroll_items();
revoke all on function public.paytech_release_financial_payroll_items() from public,anon,authenticated;
