-- PayTech EPFO / ESIC statutory subsystem
-- Idempotent schema applied to project qqvqgrqugfmaufakypfz.
create table if not exists public.paytech_establishments (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_name text not null, establishment_type text not null default 'factory', state_code char(2) not null,
 address jsonb not null default '{}'::jsonb, epfo_establishment_code text, epfo_extension_code text,
 esic_employer_code text, pan text, lin text, coverage_from date, is_epf_covered boolean not null default false,
 is_esi_covered boolean not null default false, employee_threshold integer,
 status text not null default 'active' check(status in ('active','inactive','pending_verification')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(company_id,epfo_establishment_code), unique(company_id,esic_employer_code)
);
alter table public.paytech_employees add column if not exists establishment_id uuid references public.paytech_establishments(id);
alter table public.paytech_employees add column if not exists uan text;
alter table public.paytech_employees add column if not exists esic_ip_number text;
alter table public.paytech_employees add column if not exists date_of_birth date;
alter table public.paytech_employees add column if not exists gender text;
alter table public.paytech_employees add column if not exists father_or_spouse_name text;
alter table public.paytech_employees add column if not exists mobile text;
alter table public.paytech_employees add column if not exists email text;
alter table public.paytech_employees add column if not exists aadhaar_last4 char(4);
alter table public.paytech_employees add column if not exists pan_number text;
alter table public.paytech_employees add column if not exists pf_applicable boolean not null default false;
alter table public.paytech_employees add column if not exists esi_applicable boolean not null default false;
alter table public.paytech_employees add column if not exists international_worker boolean not null default false;
alter table public.paytech_employees add column if not exists employee_category text;
alter table public.paytech_employees add column if not exists date_of_birth_verified boolean not null default false;
create table if not exists public.paytech_statutory_periods (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid not null references public.paytech_establishments(id) on delete cascade,
 period_type text not null check(period_type in ('monthly','half_yearly','annual','financial_year')), period_key text not null,
 period_start date not null, period_end date not null, financial_year text, payroll_run_id uuid references public.paytech_payroll_runs(id),
 locked_at timestamptz, locked_by uuid references auth.users(id), created_at timestamptz not null default now(),
 unique(establishment_id,period_type,period_key), check(period_end>=period_start)
);
create table if not exists public.paytech_employee_statutory_profiles (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid references public.paytech_establishments(id), employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 uan text, ip_number text, pf_membership_date date, eps_member boolean, international_worker boolean not null default false,
 excluded_employee_reason text, esi_insurance_start_date date, esi_contribution_period_start date, esi_contribution_period_end date,
 family_details jsonb not null default '[]'::jsonb, nomination_details jsonb not null default '{}'::jsonb,
 bank_details jsonb not null default '{}'::jsonb, identity_details jsonb not null default '{}'::jsonb,
 declarations jsonb not null default '{}'::jsonb, effective_from date not null default current_date, effective_to date,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check(effective_to is null or effective_to>=effective_from)
);
create index if not exists paytech_employee_statutory_lookup on public.paytech_employee_statutory_profiles(company_id,employee_id,effective_from desc);
create table if not exists public.paytech_statutory_form_catalog (
 id uuid primary key default gen_random_uuid(), scheme text not null check(scheme in ('EPFO','ESIC')), form_code text not null,
 form_name text not null, form_scope text not null check(form_scope in ('employee','employer','claim','return','register','historical')),
 lifecycle_status text not null check(lifecycle_status in ('current','conditional','historical','replaced','portal_workflow','under_verification')),
 applicability jsonb not null default '{}'::jsonb, official_source_url text, effective_from date, effective_to date,
 output_formats text[] not null default array['pdf'], portal_upload_supported boolean not null default false, notes text,
 verified_at timestamptz, created_at timestamptz not null default now(), unique(scheme,form_code,effective_from)
);
create table if not exists public.paytech_statutory_filings (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid not null references public.paytech_establishments(id), scheme text not null check(scheme in ('EPFO','ESIC')),
 filing_type text not null, period_id uuid references public.paytech_statutory_periods(id), payroll_run_id uuid references public.paytech_payroll_runs(id),
 status text not null default 'draft' check(status in ('draft','validation_failed','ready_for_export','exported','submitted_by_user','government_acknowledged','rejected','cancelled')),
 file_format text, file_name text, storage_path text, checksum text, generated_at timestamptz, generated_by uuid references auth.users(id),
 submitted_at timestamptz, government_reference text, government_status text, imported_record jsonb not null default '{}'::jsonb,
 notes text, created_at timestamptz not null default now()
);
create index if not exists paytech_filings_period_idx on public.paytech_statutory_filings(company_id,scheme,created_at desc);
create table if not exists public.paytech_statutory_challans (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid not null references public.paytech_establishments(id), scheme text not null check(scheme in ('EPFO','ESIC')),
 filing_id uuid references public.paytech_statutory_filings(id), period_id uuid references public.paytech_statutory_periods(id),
 payroll_period char(7), contribution_period text, challan_number text, trrn text, employer_code text,
 total_employees integer not null default 0, wages_total numeric(16,2) not null default 0,
 employee_contribution numeric(16,2) not null default 0, employer_contribution numeric(16,2) not null default 0,
 eps_contribution numeric(16,2) not null default 0, edli_contribution numeric(16,2) not null default 0,
 admin_charges numeric(16,2) not null default 0, total_payable numeric(16,2) not null default 0,
 payment_status text not null default 'preparation' check(payment_status in ('preparation','exported','portal_generated','pending_payment','paid','part_paid','failed','reconciled')),
 challan_generated_at timestamptz, payment_date date, government_receipt_number text, receipt_storage_path text,
 imported_from_government boolean not null default false, verified_by uuid references auth.users(id), verified_at timestamptz,
 created_at timestamptz not null default now(), unique(establishment_id,scheme,payroll_period,trrn)
);
create index if not exists paytech_challans_company_idx on public.paytech_statutory_challans(company_id,scheme,payroll_period desc);
create table if not exists public.paytech_statutory_contribution_lines (
 id uuid primary key default gen_random_uuid(), challan_id uuid not null references public.paytech_statutory_challans(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id), employee_code text not null, employee_name text not null,
 uan text, ip_number text, wages numeric(14,2) not null default 0, employee_share numeric(14,2) not null default 0,
 employer_share numeric(14,2) not null default 0, eps_share numeric(14,2) not null default 0,
 edli_share numeric(14,2) not null default 0, admin_share numeric(14,2) not null default 0,
 calculation_snapshot jsonb not null default '{}'::jsonb, validation_status text not null default 'pending'
 check(validation_status in ('valid','warning','error','pending')), created_at timestamptz not null default now(), unique(challan_id,employee_id)
);
create table if not exists public.paytech_statutory_validation_issues (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid references public.paytech_establishments(id), scheme text not null check(scheme in ('EPFO','ESIC','BOTH')),
 payroll_run_id uuid references public.paytech_payroll_runs(id), employee_id uuid references public.paytech_employees(id),
 challan_id uuid references public.paytech_statutory_challans(id) on delete cascade,
 severity text not null check(severity in ('green','yellow','red')), issue_code text not null, message text not null,
 resolution_hint text, resolved_at timestamptz, resolved_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists public.paytech_statutory_documents (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid references public.paytech_establishments(id), employee_id uuid references public.paytech_employees(id),
 scheme text check(scheme in ('EPFO','ESIC','BOTH')), form_code text, document_type text not null,
 financial_year text, period_key text, version integer not null default 1,
 status text not null default 'draft' check(status in ('draft','generated','signed','submitted','superseded')),
 storage_path text not null, mime_type text, checksum text, generated_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists public.paytech_statutory_audit_events (
 id bigint generated always as identity primary key, company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid references public.paytech_establishments(id), actor_id uuid default auth.uid() references auth.users(id),
 scheme text, event_type text not null, entity_type text not null, entity_id uuid, before_data jsonb, after_data jsonb,
 created_at timestamptz not null default now()
);
create table if not exists public.paytech_statutory_portal_imports (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid not null references public.paytech_establishments(id), scheme text not null check(scheme in ('EPFO','ESIC')),
 import_type text not null check(import_type in ('challan','payment_receipt','acknowledgement','employee_mapping','rejection','other')),
 source_file_path text, imported_payload jsonb not null default '{}'::jsonb, government_reference text,
 imported_by uuid references auth.users(id), verified boolean not null default false, verified_by uuid references auth.users(id),
 verified_at timestamptz, created_at timestamptz not null default now()
);
do $$ declare t text; begin
 foreach t in array array['paytech_establishments','paytech_statutory_periods','paytech_employee_statutory_profiles','paytech_statutory_form_catalog','paytech_statutory_filings','paytech_statutory_challans','paytech_statutory_contribution_lines','paytech_statutory_validation_issues','paytech_statutory_documents','paytech_statutory_audit_events','paytech_statutory_portal_imports'] loop
 execute format('alter table public.%I enable row level security',t); execute format('grant select,insert,update,delete on public.%I to authenticated',t); end loop; end $$;
create policy "establishment access" on public.paytech_establishments for select to authenticated using(private.paytech_can_access(company_id));
create policy "establishment manage" on public.paytech_establishments for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "statutory period access" on public.paytech_statutory_periods for select to authenticated using(private.paytech_can_access(company_id));
create policy "statutory period manage" on public.paytech_statutory_periods for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "employee statutory profile access" on public.paytech_employee_statutory_profiles for select to authenticated using(private.paytech_can_access(company_id));
create policy "employee statutory profile manage" on public.paytech_employee_statutory_profiles for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "form catalog authenticated read" on public.paytech_statutory_form_catalog for select to authenticated using(true);
create policy "filings access" on public.paytech_statutory_filings for select to authenticated using(private.paytech_can_access(company_id));
create policy "filings manage" on public.paytech_statutory_filings for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "challans access" on public.paytech_statutory_challans for select to authenticated using(private.paytech_can_access(company_id));
create policy "challans manage" on public.paytech_statutory_challans for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "contribution lines access" on public.paytech_statutory_contribution_lines for select to authenticated using(exists(select 1 from public.paytech_statutory_challans c where c.id=challan_id and private.paytech_can_access(c.company_id)));
create policy "contribution lines manage" on public.paytech_statutory_contribution_lines for all to authenticated using(exists(select 1 from public.paytech_statutory_challans c where c.id=challan_id and private.paytech_can_edit(c.company_id))) with check(exists(select 1 from public.paytech_statutory_challans c where c.id=challan_id and private.paytech_can_edit(c.company_id)));
create policy "validation issues access" on public.paytech_statutory_validation_issues for select to authenticated using(private.paytech_can_access(company_id));
create policy "validation issues manage" on public.paytech_statutory_validation_issues for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "statutory docs access" on public.paytech_statutory_documents for select to authenticated using(private.paytech_can_access(company_id));
create policy "statutory docs manage" on public.paytech_statutory_documents for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
create policy "statutory audit access" on public.paytech_statutory_audit_events for select to authenticated using(private.paytech_can_access(company_id));
create policy "statutory audit insert" on public.paytech_statutory_audit_events for insert to authenticated with check(private.paytech_can_edit(company_id) and actor_id=auth.uid());
create policy "portal imports access" on public.paytech_statutory_portal_imports for select to authenticated using(private.paytech_can_access(company_id));
create policy "portal imports manage" on public.paytech_statutory_portal_imports for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('paytech-statutory-documents','paytech-statutory-documents',false,20971520,array['application/pdf','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/vnd.ms-excel','text/csv','text/plain','application/octet-stream']) on conflict(id) do nothing;
create policy "PayTech statutory documents read" on storage.objects for select to authenticated using(bucket_id='paytech-statutory-documents' and private.paytech_can_access(((storage.foldername(name))[1])::uuid));
create policy "PayTech statutory documents upload" on storage.objects for insert to authenticated with check(bucket_id='paytech-statutory-documents' and private.paytech_can_edit(((storage.foldername(name))[1])::uuid));
create policy "PayTech statutory documents update" on storage.objects for update to authenticated using(bucket_id='paytech-statutory-documents' and private.paytech_can_edit(((storage.foldername(name))[1])::uuid)) with check(bucket_id='paytech-statutory-documents' and private.paytech_can_edit(((storage.foldername(name))[1])::uuid));
create policy "PayTech statutory documents delete" on storage.objects for delete to authenticated using(bucket_id='paytech-statutory-documents' and private.paytech_can_edit(((storage.foldername(name))[1])::uuid));
