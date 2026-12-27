-- PayTech Phase 1: organisation, establishment and employee master expansion
alter table public.paytech_companies
  add column if not exists legal_name text,
  add column if not exists trade_name text,
  add column if not exists tan text,
  add column if not exists gstin text,
  add column if not exists lin text,
  add column if not exists epfo_establishment_code text,
  add column if not exists esic_employer_code text,
  add column if not exists professional_tax_registration text,
  add column if not exists labour_license_details jsonb not null default '{}'::jsonb,
  add column if not exists factory_license_details jsonb not null default '{}'::jsonb,
  add column if not exists shops_establishment_details jsonb not null default '{}'::jsonb,
  add column if not exists registered_address jsonb not null default '{}'::jsonb,
  add column if not exists financial_year_start_month integer not null default 4 check(financial_year_start_month between 1 and 12),
  add column if not exists payroll_settings jsonb not null default '{}'::jsonb,
  add column if not exists statutory_settings jsonb not null default '{}'::jsonb;

alter table public.paytech_establishments
  add column if not exists branch_code text,
  add column if not exists address_line text,
  add column if not exists city text,
  add column if not exists district text,
  add column if not exists postal_code text,
  add column if not exists work_location_name text,
  add column if not exists pt_registration text,
  add column if not exists lwf_applicable boolean not null default false,
  add column if not exists shops_registration_number text,
  add column if not exists factory_license_number text,
  add column if not exists settings jsonb not null default '{}'::jsonb;

create unique index if not exists paytech_establishments_branch_code_uq
  on public.paytech_establishments(company_id, branch_code) where branch_code is not null;

create table if not exists public.paytech_departments (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 department_code text,
 department_name text not null,
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 unique(company_id, department_name)
);
alter table public.paytech_departments enable row level security;
drop policy if exists "department access" on public.paytech_departments;
create policy "department access" on public.paytech_departments for select to authenticated
 using (private.paytech_can_access(company_id));
drop policy if exists "department manage" on public.paytech_departments;
create policy "department manage" on public.paytech_departments for all to authenticated
 using (private.paytech_can_edit(company_id))
 with check (private.paytech_can_edit(company_id));
grant select, insert, update, delete on public.paytech_departments to authenticated;

alter table public.paytech_employees
  add column if not exists department_id uuid references public.paytech_departments(id),
  add column if not exists branch_name text,
  add column if not exists work_location text,
  add column if not exists employment_type text,
  add column if not exists employment_status text not null default 'permanent',
  add column if not exists date_of_leaving date,
  add column if not exists address jsonb not null default '{}'::jsonb,
  add column if not exists nominee_details jsonb not null default '[]'::jsonb,
  add column if not exists previous_employment jsonb not null default '[]'::jsonb,
  add column if not exists bank_account_last4 char(4),
  add column if not exists bank_account_ciphertext text,
  add column if not exists ifsc_code text,
  add column if not exists aadhaar_ciphertext text,
  add column if not exists pt_applicable boolean not null default false,
  add column if not exists lwf_applicable boolean not null default false,
  add column if not exists ctc_annual numeric(16,2),
  add column if not exists salary_structure jsonb not null default '{}'::jsonb,
  add column if not exists employee_metadata jsonb not null default '{}'::jsonb;

do $$ begin
 if not exists(select 1 from pg_constraint where conname='paytech_employee_employment_status_check') then
  alter table public.paytech_employees add constraint paytech_employee_employment_status_check
  check(employment_status in ('permanent','contractual','temporary','trainee','intern','consultant'));
 end if;
 if not exists(select 1 from pg_constraint where conname='paytech_employee_leaving_date_check') then
  alter table public.paytech_employees add constraint paytech_employee_leaving_date_check
  check(date_of_leaving is null or date_of_leaving >= date_of_joining);
 end if;
end $$;
create index if not exists paytech_employees_establishment_idx on public.paytech_employees(company_id,establishment_id,active);
create index if not exists paytech_employees_department_idx on public.paytech_employees(company_id,department_id);

create table if not exists public.paytech_employee_history (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 event_type text not null check(event_type in ('joining','transfer','promotion','salary_revision','status_change','exit','correction')),
 effective_date date not null,
 previous_values jsonb not null default '{}'::jsonb,
 new_values jsonb not null default '{}'::jsonb,
 reason text,
 actor_id uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now()
);
alter table public.paytech_employee_history enable row level security;
drop policy if exists "employee history access" on public.paytech_employee_history;
create policy "employee history access" on public.paytech_employee_history for select to authenticated
 using (private.paytech_can_access(company_id));
drop policy if exists "employee history manage" on public.paytech_employee_history;
create policy "employee history manage" on public.paytech_employee_history for all to authenticated
 using (private.paytech_can_edit(company_id))
 with check (private.paytech_can_edit(company_id));
grant select, insert, update, delete on public.paytech_employee_history to authenticated;

comment on column public.paytech_employees.aadhaar_ciphertext is 'Store only application-encrypted Aadhaar ciphertext; never store plaintext Aadhaar.';
comment on column public.paytech_employees.bank_account_ciphertext is 'Store only application-encrypted bank account ciphertext; never store plaintext account numbers.';
