create table if not exists public.paytech_attendance_periods (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 establishment_id uuid references public.paytech_establishments(id) on delete set null,
 period_month date not null, status text not null default 'draft' check(status in ('draft','submitted','approved','locked')),
 working_days numeric(5,2) not null default 0, created_by uuid references auth.users(id), approved_by uuid references auth.users(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(company_id,establishment_id,period_month)
);
create table if not exists public.paytech_attendance_entries (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 period_id uuid not null references public.paytech_attendance_periods(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 attendance_date date not null, attendance_code text not null check(attendance_code in ('P','A','WO','PL','CL','SL','EL','NH','FH','HD','CO','LOP')),
 hours_worked numeric(5,2) not null default 0 check(hours_worked>=0 and hours_worked<=24),
 overtime_hours numeric(5,2) not null default 0 check(overtime_hours>=0 and overtime_hours<=24),
 late_minutes integer not null default 0 check(late_minutes>=0), early_going_minutes integer not null default 0 check(early_going_minutes>=0),
 source text not null default 'manual' check(source in ('manual','csv','excel','biometric','copied')),
 remarks text, created_by uuid references auth.users(id), created_at timestamptz not null default now(),
 unique(employee_id,attendance_date)
);
create table if not exists public.paytech_leave_types (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 leave_code text not null, leave_name text not null, annual_entitlement numeric(6,2) not null default 0,
 carry_forward_limit numeric(6,2) not null default 0, is_paid boolean not null default true,
 created_at timestamptz not null default now(), unique(company_id,leave_code)
);
create table if not exists public.paytech_leave_balances (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 leave_type_id uuid not null references public.paytech_leave_types(id) on delete cascade,
 financial_year text not null, opening_balance numeric(7,2) not null default 0,
 accrued numeric(7,2) not null default 0, availed numeric(7,2) not null default 0,
 closing_balance numeric(7,2) generated always as (opening_balance+accrued-availed) stored,
 unique(employee_id,leave_type_id,financial_year)
);
create table if not exists public.paytech_attendance_imports (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 period_id uuid references public.paytech_attendance_periods(id) on delete set null,
 file_name text not null, total_rows integer not null default 0, valid_rows integer not null default 0,
 error_rows integer not null default 0, status text not null default 'preview' check(status in ('preview','imported','rejected')),
 error_report jsonb not null default '[]'::jsonb, uploaded_by uuid references auth.users(id), created_at timestamptz not null default now()
);
do $$ declare t text; begin
 foreach t in array array['paytech_attendance_periods','paytech_attendance_entries','paytech_leave_types','paytech_leave_balances','paytech_attendance_imports'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('drop policy if exists %I on public.%I',t||'_access',t);
 execute format('create policy %I on public.%I for select to authenticated using (private.paytech_can_access(company_id))',t||'_access',t);
 execute format('drop policy if exists %I on public.%I',t||'_edit',t);
 execute format('create policy %I on public.%I for all to authenticated using (private.paytech_can_edit(company_id)) with check (private.paytech_can_edit(company_id))',t||'_edit',t);
 end loop;
end $$;
grant select,insert,update,delete on public.paytech_attendance_periods,public.paytech_attendance_entries,public.paytech_leave_types,public.paytech_leave_balances,public.paytech_attendance_imports to authenticated;
create index if not exists paytech_attendance_entries_period_idx on public.paytech_attendance_entries(period_id,attendance_date);
create index if not exists paytech_attendance_entries_employee_idx on public.paytech_attendance_entries(employee_id,attendance_date);
