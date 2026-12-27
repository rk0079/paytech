alter table public.paytech_employees add column if not exists salary_structure_id uuid references public.paytech_salary_structures(id) on delete set null;
create index if not exists paytech_employees_salary_structure_idx on public.paytech_employees(company_id,salary_structure_id);
