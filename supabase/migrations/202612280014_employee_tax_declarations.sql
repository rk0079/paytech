create table if not exists public.paytech_tax_declarations (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 tax_year text not null,
 tax_regime text not null default 'new' check(tax_regime in ('new','old')),
 previous_employer_income numeric(14,2) not null default 0 check(previous_employer_income>=0),
 other_income numeric(14,2) not null default 0 check(other_income>=0),
 previous_employer_tds numeric(14,2) not null default 0 check(previous_employer_tds>=0),
 rent_paid_annual numeric(14,2) not null default 0 check(rent_paid_annual>=0),
 section_80c numeric(14,2) not null default 0 check(section_80c>=0),
 section_80d numeric(14,2) not null default 0 check(section_80d>=0),
 home_loan_interest numeric(14,2) not null default 0 check(home_loan_interest>=0),
 other_exemptions jsonb not null default '{}'::jsonb,
 proof_status text not null default 'pending' check(proof_status in ('pending','submitted','verified','rejected')),
 declared_by uuid references auth.users(id),
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(company_id,employee_id,tax_year)
);
create index if not exists paytech_tax_declarations_employee_idx on public.paytech_tax_declarations(company_id,employee_id,tax_year);
alter table public.paytech_tax_declarations enable row level security;
drop policy if exists paytech_tax_declarations_access on public.paytech_tax_declarations;
create policy paytech_tax_declarations_access on public.paytech_tax_declarations for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_tax_declarations_insert on public.paytech_tax_declarations;
create policy paytech_tax_declarations_insert on public.paytech_tax_declarations for insert to authenticated with check(private.paytech_can_edit(company_id));
drop policy if exists paytech_tax_declarations_update on public.paytech_tax_declarations;
create policy paytech_tax_declarations_update on public.paytech_tax_declarations for update to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
alter table public.paytech_payroll_items add column if not exists income_tax_deduction numeric(14,2) not null default 0 check(income_tax_deduction>=0);
