create table if not exists public.paytech_leave_requests (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.paytech_companies(id) on delete cascade,
 employee_id uuid not null references public.paytech_employees(id) on delete cascade,
 leave_type_id uuid not null references public.paytech_leave_types(id) on delete restrict,
 from_date date not null, to_date date not null, days numeric(6,2) not null check(days>0),
 reason text, status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
 reviewer_id uuid references auth.users(id), reviewed_at timestamptz, review_note text,
 created_by uuid references auth.users(id), created_at timestamptz not null default now(),
 check(to_date>=from_date)
);
alter table public.paytech_leave_requests enable row level security;
drop policy if exists paytech_leave_requests_access on public.paytech_leave_requests;
create policy paytech_leave_requests_access on public.paytech_leave_requests for select to authenticated using(private.paytech_can_access(company_id));
drop policy if exists paytech_leave_requests_edit on public.paytech_leave_requests;
create policy paytech_leave_requests_edit on public.paytech_leave_requests for all to authenticated using(private.paytech_can_edit(company_id)) with check(private.paytech_can_edit(company_id));
grant select,insert,update,delete on public.paytech_leave_requests to authenticated;
create index if not exists paytech_leave_requests_company_dates_idx on public.paytech_leave_requests(company_id,from_date,to_date,status);
