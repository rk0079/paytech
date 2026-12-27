# PayTech — Indian Payroll & Compliance ERP

Responsive multi-company payroll workspace built with React, Vite, TypeScript and Supabase.

## Current implementation
- Supabase email/password authentication.
- Multiple company workspaces, state selection and employee master records.
- Monthly payroll draft generation, employee-level calculations, review and approval.
- Statutory starter calculator for EPF, ESI and Gujarat professional tax.
- Effective-dated statutory rule registry with source URLs, applicability metadata and verification status.
- Company-isolated database access through PostgreSQL row-level security.
- Responsive desktop and mobile application.

## Run locally
```bash
npm install
cp .env.example .env.local
npm run dev
```
Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY`. Never expose a Supabase service-role key in Vite.

## Database
Apply `supabase/migrations/202612280001_payroll_core.sql` to the Supabase project before using the payroll screens. Enable Supabase Auth email/password. The migration creates isolated company, employee, payroll, statutory-rule, compliance-task and audit tables.

## Statutory configuration — important
This application is a payroll software foundation, not a legal opinion or a government filing portal. The seeded rules are limited starter references:
- Four Labour Codes commencement date: 21 November 2025 (PIB).
- EPF wage ceiling starter value ₹25,000 from 17 September 2026 (PIB release); verify the operative EPFO notification and pension wage ceiling before filing.
- ESI rates 0.75% employee / 3.25% employer and wage ceiling ₹21,000 (₹25,000 for eligible persons with disability); verify employee coverage, wage definition and contribution-period continuation.
- Gujarat professional tax: salary/wage earners above ₹12,000 monthly are listed at ₹200/month in the official Gujarat rate schedule.
- Gujarat LWF is seeded as **needs review**; confirm the current Gazette, employee exclusions, due dates and establishment applicability.

Minimum wages, overtime, leave, bonus, gratuity, maternity benefits, TDS, state-specific PT/LWF and establishment-specific obligations are not yet comprehensively implemented for every Indian state/UT. A state rule must not be treated as compliant until its current Gazette/department notification, effective dates, establishment scope, skill/zone/category and source evidence are verified and approved by an authorised reviewer.

## Production readiness
Before live payroll: apply and test the migration, configure Auth redirect URLs and SMTP, create company registration profiles, verify each employee's PF/ESI history, configure state/industry minimum wage tables and establishment applicability, validate all calculations with a qualified payroll professional, add maker-checker controls, backup/restore, MFA, document security, payslip and statutory return formats, payment integrations and audit review. Do not use synthetic or sample values as actual statutory advice.
