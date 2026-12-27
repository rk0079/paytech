-- PayTech payroll core. Apply after Supabase Auth is enabled.
create extension if not exists pgcrypto;
create schema if not exists private;

create table if not exists public.paytech_companies (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 name text not null check(length(trim(name)) between 1 and 160),
 state_code char(2) not null,
 pan text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.paytech_members (
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 role text not null check(role in ('company_admin','hr','payroll_manager','accountant','auditor','employee')),
 created_at timestamptz not null default now(),
 primary key(company_id,user_id)
);
create table if not exists public.paytech_employees (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_code text not null,
 full_name text not null,
 designation text not null default '',
 state_code char(2) not null,
 basic numeric(14,2) not null default 0 check(basic>=0),
 da numeric(14,2) not null default 0 check(da>=0),
 hra numeric(14,2) not null default 0 check(hra>=0),
 special_allowance numeric(14,2) not null default 0 check(special_allowance>=0),
 gross numeric(14,2) not null default 0 check(gross>=0),
 date_of_joining date not null,
 date_of_exit date,
 pf_member boolean not null default true,
 esi_covered boolean not null default true,
 active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(company_id,employee_code),
 check(date_of_exit is null or date_of_exit>=date_of_joining)
);
create index if not exists paytech_employees_company_idx on public.paytech_employees(company_id,active);
create table if not exists public.paytech_payroll_runs (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 pay_period char(7) not null check(pay_period ~ '^\\d{4}-(0[1-9]|1[0-2])$'),
 status text not null default 'draft' check(status in ('draft','review','approved','paid','cancelled')),
 employee_count integer not null default 0,
 gross_total numeric(16,2) not null default 0,
 net_total numeric(16,2) not null default 0,
 employer_cost_total numeric(16,2) not null default 0,
 created_by uuid not null default auth.uid() references auth.users(id),
 approved_by uuid references auth.users(id),
 approved_at timestamptz,
 paid_at timestamptz,
 created_at timestamptz not null default now(),
 unique(company_id,pay_period)
);
create table if not exists public.paytech_payroll_items (
 id uuid primary key default gen_random_uuid(),
 run_id uuid not null references public.paytech_payroll_runs(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id),
 employee_name text not null,
 employee_code text not null,
 gross_pay numeric(14,2) not null,
 statutory_wages numeric(14,2) not null,
 employee_pf numeric(14,2) not null default 0,
 employer_pf numeric(14,2) not null default 0,
 employee_esi numeric(14,2) not null default 0,
 employer_esi numeric(14,2) not null default 0,
 professional_tax numeric(14,2) not null default 0,
 total_deductions numeric(14,2) not null default 0,
 net_pay numeric(14,2) not null default 0,
 employer_cost numeric(14,2) not null default 0,
 calculation jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(),
 unique(run_id,employee_id)
);
create table if not exists public.paytech_statutory_rules (
 id uuid primary key default gen_random_uuid(),
 jurisdiction text not null check(jurisdiction in ('central','state','union_territory')),
 state_code char(2),
 rule_code text not null,
 rule_name text not null,
 effective_from date not null,
 effective_to date,
 notification_number text,
 source_url text not null,
 source_published_at date,
 applicability jsonb not null default '{}'::jsonb,
 parameters jsonb not null default '{}'::jsonb,
 verification_status text not null default 'needs_review' check(verification_status in ('verified','needs_review','superseded','draft')),
 verified_by uuid references auth.users(id),
 verified_at timestamptz,
 created_at timestamptz not null default now(),
 check((jurisdiction='central' and state_code is null) or (jurisdiction in ('state','union_territory') and state_code is not null)),
 check(effective_to is null or effective_to>=effective_from)
);
create index if not exists paytech_rules_lookup_idx on public.paytech_statutory_rules(jurisdiction,state_code,rule_code,effective_from desc);
create table if not exists public.paytech_compliance_tasks (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 rule_id uuid references public.paytech_statutory_rules(id),
 title text not null,
 due_date date not null,
 period_label text,
 status text not null default 'pending' check(status in ('pending','in_progress','filed','overdue','not_applicable')),
 filing_reference text,
 notes text,
 created_at timestamptz not null default now()
);
create table if not exists public.paytech_audit_log (
 id bigint generated always as identity primary key,
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 actor_id uuid not null default auth.uid() references auth.users(id),
 action text not null,
 entity_type text not null,
 entity_id uuid,
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);

create or replace function private.paytech_can_access(cid uuid) returns boolean
language sql stable security definer set search_path='' as $
 select auth.uid() is not null and (
   exists(select 1 from public.paytech_companies c where c.id=cid and c.owner_id=auth.uid())
   or exists(select 1 from public.paytech_members m where m.company_id=cid and m.user_id=auth.uid())
 )
$;
create or replace function private.paytech_can_edit(cid uuid) returns boolean
language sql stable security definer set search_path='' as $
 select auth.uid() is not null and (
   exists(select 1 from public.paytech_companies c where c.id=cid and c.owner_id=auth.uid())
   or exists(select 1 from public.paytech_members m where m.company_id=cid and m.user_id=auth.uid()
   and m.role in ('company_admin','hr','payroll_manager'))
 )
$;
revoke all on function private.paytech_can_access(uuid),private.paytech_can_edit(uuid) from public;
grant usage on schema private to authenticated;
grant execute on function private.paytech_can_access(uuid),private.paytech_can_edit(uuid) to authenticated;

alter table public.paytech_companies enable row level security;
alter table public.paytech_members enable row level security;
alter table public.paytech_employees enable row level security;
alter table public.paytech_payroll_runs enable row level security;
alter table public.paytech_payroll_items enable row level security;
alter table public.paytech_statutory_rules enable row level security;
alter table public.paytech_compliance_tasks enable row level security;
alter table public.paytech_audit_log enable row level security;

create policy "company access" on public.paytech_companies for select to authenticated using(private.paytech_can_access(id));
create policy "company create" on public.paytech_companies for insert to authenticated with check(owner_id=auth.uid());
create policy "company update" on public.paytech_companies for update to authenticated using(private.paytech_can_edit(id)) with check(public.paytech_can_edit(id));
create policy "member read" on public.paytech_members for select to authenticated using(user_id=auth.uid() or public.paytech_can_edit(company_id));
create policy "member manage" on public.paytech_members for all to authenticated using(exists(select 1 from public.paytech_companies c where c.id=company_id and c.owner_id=auth.uid())) with check(exists(select 1 from public.paytech_companies c where c.id=company_id and c.owner_id=auth.uid()));
create policy "employee read" on public.paytech_employees for select to authenticated using(public.paytech_can_access(company_id));
create policy "employee write" on public.paytech_employees for all to authenticated using(public.paytech_can_edit(company_id)) with check(public.paytech_can_edit(company_id));
create policy "payroll read" on public.paytech_payroll_runs for select to authenticated using(public.paytech_can_access(company_id));
create policy "payroll write" on public.paytech_payroll_runs for all to authenticated using(public.paytech_can_edit(company_id)) with check(public.paytech_can_edit(company_id));
create policy "payroll item read" on public.paytech_payroll_items for select to authenticated using(exists(select 1 from public.paytech_payroll_runs r where r.id=run_id and public.paytech_can_access(r.company_id)));
create policy "payroll item write" on public.paytech_payroll_items for all to authenticated using(exists(select 1 from public.paytech_payroll_runs r where r.id=run_id and public.paytech_can_edit(r.company_id) and r.status='draft')) with check(exists(select 1 from public.paytech_payroll_runs r where r.id=run_id and public.paytech_can_edit(r.company_id) and r.status='draft'));
create policy "rules read" on public.paytech_statutory_rules for select to authenticated using(true);
create policy "rules admin" on public.paytech_statutory_rules for all to authenticated using(auth.jwt()->'app_metadata'->>'paytech_role'='super-admin') with check(auth.jwt()->'app_metadata'->>'paytech_role'='super-admin');
create policy "tasks read" on public.paytech_compliance_tasks for select to authenticated using(public.paytech_can_access(company_id));
create policy "tasks manage" on public.paytech_compliance_tasks for all to authenticated using(public.paytech_can_edit(company_id)) with check(public.paytech_can_edit(company_id));
create policy "audit read" on public.paytech_audit_log for select to authenticated using(public.paytech_can_access(company_id));
create policy "audit write" on public.paytech_audit_log for insert to authenticated with check(public.paytech_can_edit(company_id) and actor_id=auth.uid());

grant select,insert,update on public.paytech_companies to authenticated;
grant select,insert,update,delete on public.paytech_members to authenticated;
grant select,insert,update,delete on public.paytech_employees to authenticated;
grant select,insert,update on public.paytech_payroll_runs to authenticated;
grant select,insert,update,delete on public.paytech_payroll_items to authenticated;
grant select on public.paytech_statutory_rules to authenticated;
grant all on public.paytech_statutory_rules to authenticated;
grant select,insert,update,delete on public.paytech_compliance_tasks to authenticated;
grant select,insert on public.paytech_audit_log to authenticated;

-- Seed only dated starter references. Unverified entries remain visibly non-certified.
insert into public.paytech_statutory_rules(jurisdiction,state_code,rule_code,rule_name,effective_from,source_url,source_published_at,parameters,verification_status)
values
('central',null,'LABOUR_CODES_COMMENCEMENT','Four Labour Codes commencement',date '2025-11-21','https://www.pib.gov.in/PressReleasePage.aspx?PRID=2223852',date '2026-02-05','{"commencement_date":"2025-11-21"}','verified'),
('central',null,'EPF_WAGE_CEILING','EPF mandatory coverage wage ceiling',date '2026-09-17','https://www.pib.gov.in/PressReleasePage.aspx?PRID=2311548',date '2026-09-17','{"wage_ceiling":25000,"employee_rate":0.12,"employer_rate":0.12,"note":"Verify operative EPFO notification and EPS ceiling separately before filing."}','needs_review'),
('central',null,'ESI_CONTRIBUTION','ESI contribution rates and coverage ceiling',date '2019-07-01','https://www.esic.gov.in/',date '2025-04-04','{"employee_rate":0.0075,"employer_rate":0.0325,"wage_ceiling":21000,"disabled_person_wage_ceiling":25000,"employee_share_daily_average_exemption":176}','needs_review'),
('state','GJ','GUJARAT_PT_SALARY','Gujarat professional tax for salary earners',date '2022-04-01','https://commercialtax.gujarat.gov.in/vatwebsite/download/schedule/Rate_of_Profession_Tax.pdf',date '2022-04-01','{"monthly_salary_threshold":12000,"monthly_tax_above_threshold":200}','verified'),
('state','GJ','GUJARAT_LWF','Gujarat Labour Welfare Fund contribution',date '2026-09-29','https://glwb.gujarat.gov.in/','2026-09-29','{"employee":6,"employer":12,"frequency":"half-yearly","verification_note":"Check operative Gazette, employee category exclusions and due dates before applying."}','needs_review')
on conflict do nothing;
