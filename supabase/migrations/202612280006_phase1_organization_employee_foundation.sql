-- PayTech Phase 1: organization, establishment and employee master foundations
alter table public.paytech_companies
  add column if not exists legal_name text,
  add column if not exists tan text,
  add column if not exists gstin text,
  add column if not exists lin_number text,
  add column if not exists epfo_establishment_code text,
  add column if not exists esic_employer_code text,
  add column if not exists professional_tax_registration text,
  add column if not exists labour_license_number text,
  add column if not exists factory_license_number text,
  add column if not exists shops_establishment_number text,
  add column if not exists financial_year_start_month integer not null default 4 check (financial_year_start_month between 1 and 12),
  add column if not exists address jsonb not null default '{}'::jsonb,
  add column if not exists payroll_settings jsonb not null default '{}'::jsonb;

alter table public.paytech_establishments
  add column if not exists branch_code text,
  add column if not exists gstin text,
  add column if not exists professional_tax_registration text,
  add column if not exists shops_establishment_number text,
  add column if not exists factory_license_number text,
  add column if not exists labour_license_number text,
  add column if not exists address_line1 text,
  add column if not exists address_line2 text,
  add column if not exists city text,
  add column if not exists district text,
  add column if not exists postal_code text,
  add column if not exists contact_email text,
  add column if not exists contact_phone text;

create unique index if not exists paytech_establishments_branch_code_uq
  on public.paytech_establishments(company_id, branch_code)
  where branch_code is not null;

alter table public.paytech_employees
  add column if not exists middle_name text,
  add column if not exists last_name text,
  add column if not exists address jsonb not null default '{}'::jsonb,
  add column if not exists department text,
  add column if not exists employment_type text,
  add column if not exists work_location text,
  add column if not exists mobile_verified boolean not null default false,
  add column if not exists email_verified boolean not null default false,
  add column if not exists pan_verified boolean not null default false,
  add column if not exists pt_applicable boolean not null default false,
  add column if not exists lwf_applicable boolean not null default false,
  add column if not exists ctc_annual numeric(16,2),
  add column if not exists bank_details_encrypted bytea,
  add column if not exists nominee_details jsonb not null default '[]'::jsonb,
  add column if not exists previous_employment jsonb not null default '[]'::jsonb,
  add column if not exists employment_history jsonb not null default '[]'::jsonb;

create table if not exists public.paytech_salary_structures (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 structure_name text not null,
 currency char(3) not null default 'INR',
 pay_frequency text not null default 'monthly' check(pay_frequency in ('monthly','weekly','fortnightly','daily')),
 effective_from date not null,
 effective_to date,
 components jsonb not null default '[]'::jsonb,
 is_active boolean not null default true,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 check(effective_to is null or effective_to>=effective_from)
);
create index if not exists paytech_salary_structures_company_idx on public.paytech_salary_structures(company_id,is_active,effective_from desc);

create table if not exists public.paytech_employee_documents (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 document_type text not null,
 document_name text not null,
 storage_path text not null,
 mime_type text,
 file_size bigint,
 uploaded_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);

create table if not exists public.paytech_departments (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 department_name text not null,
 department_code text,
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 unique(company_id,department_name),
 unique(company_id,department_code)
);

alter table public.paytech_salary_structures enable row level security;
alter table public.paytech_employee_documents enable row level security;
alter table public.paytech_departments enable row level security;

drop policy if exists "paytech_salary_structures_access" on public.paytech_salary_structures;
create policy "paytech_salary_structures_access" on public.paytech_salary_structures
 for select to authenticated using (private.paytech_can_access(company_id));
drop policy if exists "paytech_salary_structures_edit" on public.paytech_salary_structures;
create policy "paytech_salary_structures_edit" on public.paytech_salary_structures
 for all to authenticated using (private.paytech_can_edit(company_id))
 with check (private.paytech_can_edit(company_id));

drop policy if exists "paytech_employee_documents_access" on public.paytech_employee_documents;
create policy "paytech_employee_documents_access" on public.paytech_employee_documents
 for select to authenticated using (private.paytech_can_access(company_id));
drop policy if exists "paytech_employee_documents_edit" on public.paytech_employee_documents;
create policy "paytech_employee_documents_edit" on public.paytech_employee_documents
 for all to authenticated using (private.paytech_can_edit(company_id))
 with check (private.paytech_can_edit(company_id));

drop policy if exists "paytech_departments_access" on public.paytech_departments;
create policy "paytech_departments_access" on public.paytech_departments
 for select to authenticated using (private.paytech_can_access(company_id));
drop policy if exists "paytech_departments_edit" on public.paytech_departments;
create policy "paytech_departments_edit" on public.paytech_departments
 for all to authenticated using (private.paytech_can_edit(company_id))
 with check (private.paytech_can_edit(company_id));

grant select, insert, update, delete on public.paytech_salary_structures,
 public.paytech_employee_documents, public.paytech_departments to authenticated;
