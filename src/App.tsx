import { useEffect, useMemo, useState } from "react";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import { Calculator, Activity, ArrowDownToLine, ArrowLeft, ArrowRight, BadgeIndianRupee, Banknote, Bell, Building2, CalendarDays, Check, ChevronDown, CircleHelp, ClipboardCheck, FileText, Fingerprint, Gauge, Gift, LayoutDashboard, LogOut, Menu, Plus, Search, Settings, ShieldCheck, Users, Wallet, X } from "lucide-react";
import { calculatePayroll, defaultStatutoryConfig } from "./payroll-engine";
import StatutoryCompliance from "./StatutoryCompliance";
import OrganizationManagement from "./OrganizationManagement";
import EmployeeManagement from "./EmployeeManagement";
import AttendanceManagement from "./AttendanceManagement";
import LeaveManagement from "./LeaveManagement";
import SalaryStructures from "./SalaryStructures";
import TaxManagement from "./TaxManagement";
import FinancialRequests from "./FinancialRequests";
import SeparationManagement from "./SeparationManagement";

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;
const supabase: SupabaseClient | null = url && key ? createClient(url, key) : null;
type Company = { id: string; name: string; state_code: string; pan?: string; created_at?: string };
type Employee = { id: string; company_id: string; employee_code: string; full_name: string; designation: string; state_code: string; basic: number; da: number; hra: number; special_allowance: number; gross: number; date_of_joining: string; pf_member: boolean; esi_covered: boolean; active: boolean };
type Page = "overview" | "employees" | "attendance" | "leave" | "salary" | "tax" | "finance" | "separation" | "payroll" | "compliance" | "reports" | "settings";
const money = (v: number) => new Intl.NumberFormat("en-IN", { style: "currency", currency: "INR", maximumFractionDigits: 0 }).format(v || 0);
const nav: { id: Page; label: string; icon: typeof Gauge }[] = [
  { id: "overview", label: "Overview", icon: LayoutDashboard }, { id: "employees", label: "Employees", icon: Users }, { id: "attendance", label: "Attendance", icon: CalendarDays }, { id: "leave", label: "Leave", icon: ClipboardCheck }, { id: "salary", label: "Salary structures", icon: BadgeIndianRupee }, { id: "tax", label: "Income tax & TDS", icon: Calculator },
  { id: "payroll", label: "Payroll", icon: Wallet }, { id: "finance", label: "Loans & claims", icon: Banknote }, { id: "separation", label: "Bonus & exits", icon: Gift }, { id: "compliance", label: "Compliance", icon: ShieldCheck },
  { id: "reports", label: "Reports", icon: FileText }, { id: "settings", label: "Settings", icon: Settings }
];
export default function App() {
  const [session, setSession] = useState<any>(null), [page, setPage] = useState<Page>("overview"), [company, setCompany] = useState<Company | null>(null);
  const [companies, setCompanies] = useState<Company[]>([]), [employees, setEmployees] = useState<Employee[]>([]);
  const [runs, setRuns] = useState<any[]>([]), [rules, setRules] = useState<any[]>([]), [loading, setLoading] = useState(true), [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState(""), [error, setError] = useState(""), [search, setSearch] = useState("");
  const [showCompany, setShowCompany] = useState(false), [showEmployee, setShowEmployee] = useState(false), [mobile, setMobile] = useState(false);
  const [authEmail, setAuthEmail] = useState(""), [authPassword, setAuthPassword] = useState(""), [authMode, setAuthMode] = useState<"in"|"up">("in");
  const [companyForm, setCompanyForm] = useState({ name: "", state_code: "GJ", pan: "" });
  const [employeeForm, setEmployeeForm] = useState({ employee_code: "", full_name: "", designation: "", state_code: "GJ", basic: 15000, da: 0, hra: 5000, special_allowance: 5000, gross: 25000, date_of_joining: new Date().toISOString().slice(0,10), pf_member: true, esi_covered: false });
  const [month, setMonth] = useState(new Date().toISOString().slice(0,7));
  const [selectedRun, setSelectedRun] = useState<any>(null);
  const [emailBusy, setEmailBusy] = useState(false);
  const refresh = async (uid?: string) => {
    if (!supabase || !uid) return;
    const [co, em, pr, ru] = await Promise.all([
      supabase.from("paytech_companies").select("*").order("created_at"),
      supabase.from("paytech_employees").select("*").order("full_name"),
      supabase.from("paytech_payroll_runs").select("*").order("created_at", { ascending: false }),
      supabase.from("paytech_statutory_rules").select("*").order("effective_from", { ascending: false })
    ]);
    if (co.error) throw co.error; if (em.error) throw em.error; if (pr.error) throw pr.error; if (ru.error) throw ru.error;
    setCompanies(co.data || []); setEmployees(em.data || []); setRuns(pr.data || []); setRules(ru.data || []);
    const current = (co.data || []).find(x => x.id === company?.id) || (co.data || [])[0] || null; setCompany(current);
  };
  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    supabase.auth.getSession().then(({ data }) => { setSession(data.session); if (data.session) refresh(data.session.user.id).catch(e=>setError(e.message)).finally(()=>setLoading(false)); else setLoading(false); });
    const { data: listener } = supabase.auth.onAuthStateChange((_event, next) => { setSession(next); if (next) refresh(next.user.id).catch(e=>setError(e.message)); else { setCompanies([]); setEmployees([]); setRuns([]); setCompany(null); } });
    return () => listener.subscription.unsubscribe();
  }, []);
  useEffect(() => { if (company) localStorage.setItem("paytech-company", company.id); }, [company]);
  const staff = useMemo(() => employees.filter(e => e.company_id === company?.id), [employees, company]);
  const active = staff.filter(e => e.active);
  const employeeStates=[...new Set(staff.map(e=>e.state_code))];
  const unresolvedRules = rules.filter(r => r.verification_status !== "verified" && (r.jurisdiction === "central" || employeeStates.includes(r.state_code)));
  const missingStateRuleProfiles=employeeStates.filter(state=>!rules.some(r=>r.jurisdiction==="state"&&r.state_code===state&&r.verification_status==="verified"));
  const filtered = staff.filter(e => (e.full_name+" "+e.employee_code+" "+e.designation).toLowerCase().includes(search.toLowerCase()));
  const latest = runs.find(r => r.company_id === company?.id);
  const fmt = (v: number) => money(v);
  async function signIn(e: React.FormEvent) {
    e.preventDefault(); if (!supabase) return;
    setBusy(true); setError("");
    try { const r = authMode === "in" ? await supabase.auth.signInWithPassword({ email: authEmail, password: authPassword }) : await supabase.auth.signUp({ email: authEmail, password: authPassword }); if (r.error) throw r.error; setNotice(authMode === "in" ? "Signed in." : "Account created. Check your email if verification is enabled."); }
    catch (e:any) { setError(e.message); } finally { setBusy(false); }
  }
  async function addCompany(e: React.FormEvent) {
    e.preventDefault();
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { data: authData, error: authError } = await supabase.auth.getUser();
      if (authError) throw authError;
      const user = authData.user;
      if (!user?.id) throw new Error("Your login session is not valid. Please sign out and sign in again.");

      const payload = {
        name: companyForm.name.trim(),
        state_code: companyForm.state_code,
        pan: companyForm.pan.trim() || null,
        owner_id: user.id,
      };

      // Separate INSERT from SELECT to isolate which RLS policy rejects the request.
      const { error: insertError } = await supabase.from("paytech_companies").insert(payload);
      if (insertError) throw new Error("Company INSERT rejected for authenticated user " + user.id + ": " + insertError.message);

      const { data: rows, error: readError } = await supabase
        .from("paytech_companies").select("*").eq("owner_id", user.id)
        .order("created_at", { ascending: false });
      if (readError) throw new Error("Company was inserted, but SELECT failed: " + readError.message);
      const created = rows?.[0];
      if (!created) throw new Error("INSERT succeeded, but the company is not visible under the current SELECT policy.");
      setCompanies(rows || []);
      setCompany(created);
      setShowCompany(false);
      setCompanyForm({ name: "", state_code: "GJ", pan: "" });
      setNotice("Company workspace created.");
    } catch (e: any) {
      setError(e.message || "Unable to create company.");
    } finally {
      setBusy(false);
    }
  }
  async function addEmployee(e: React.FormEvent) {
    e.preventDefault(); if (!supabase || !company) return; setBusy(true); setError("");
    try { const payload = {...employeeForm, state_code:company.state_code, company_id:company.id, gross:Number(employeeForm.basic)+Number(employeeForm.da)+Number(employeeForm.hra)+Number(employeeForm.special_allowance)}; const {data,error}=await supabase.from("paytech_employees").insert(payload).select().single(); if(error)throw error; setEmployees(v=>[...v,data]); setShowEmployee(false); setNotice("Employee added successfully."); }
    catch(e:any){setError(e.message)} finally{setBusy(false)}
  }
  async function runPayroll() {
    if (!supabase || !company || !active.length) return; setBusy(true); setError("");
    try {
      const duplicate = runs.find(r=>r.company_id===company.id && r.pay_period===month && r.status!=="cancelled");
      if(duplicate) throw new Error("A payroll run already exists for this company and month.");
      const periodStart = month + "-01";
      const periodEnd = new Date(Number(month.slice(0,4)), Number(month.slice(5,7)), 0).toISOString().slice(0,10);
      const {data: attendancePeriods,error:periodError}=await supabase.from("paytech_attendance_periods").select("id").eq("company_id",company.id).eq("period_month",periodStart).in("status",["approved","locked"]);
      if(periodError) throw periodError;
      if(!attendancePeriods?.length) throw new Error("Payroll blocked: create and approve the attendance period for "+month+" before generating payroll.");
      const {data:attendanceRows,error:attendanceError}=await supabase.from("paytech_attendance_entries").select("employee_id,attendance_code,attendance_date").eq("company_id",company.id).in("period_id",attendancePeriods.map((p:any)=>p.id)).gte("attendance_date",periodStart).lte("attendance_date",periodEnd);
      if(attendanceError)throw attendanceError;
      const attendanceByEmployee = new Map<string,{payable:number;unpaid:number;dates:Set<string>}>();
      for(const row of attendanceRows||[]){
        const v=attendanceByEmployee.get(row.employee_id)||{payable:0,unpaid:0,dates:new Set<string>()};
        if(v.dates.has(row.attendance_date))throw new Error("Duplicate attendance entry for "+row.employee_id+" on "+row.attendance_date+". Correct the attendance register before payroll.");
        v.dates.add(row.attendance_date);
        if(row.attendance_code==="A"||row.attendance_code==="LOP") v.unpaid+=1;
        else if(row.attendance_code==="HD") v.payable+=.5;
        else v.payable+=1;
        attendanceByEmployee.set(row.employee_id,v);
      }
      const incomplete:string[]=[];
      for(const e of active){
        const joined=e.date_of_joining||periodStart;
        if(joined>periodEnd)continue;
        const first=joined>periodStart?joined:periodStart;
        const expected=Math.floor((new Date(periodEnd+"T00:00:00").getTime()-new Date(first+"T00:00:00").getTime())/86400000)+1;
        const actual=attendanceByEmployee.get(e.id)?.dates.size||0;
        if(actual!==expected)incomplete.push(e.full_name+" ("+actual+"/"+expected+" days)");
      }
      if(incomplete.length)throw new Error("Payroll blocked: attendance is incomplete for "+incomplete.slice(0,8).join(", ")+(incomplete.length>8?" and "+(incomplete.length-8)+" more":"")+". Complete each employee's daily register, including weekly offs and holidays, then approve the month.");
      const taxYear = Number(month.slice(5,7)) >= 4 ? month.slice(0,4)+"-"+String(Number(month.slice(0,4))+1).slice(-2) : String(Number(month.slice(0,4))-1)+"-"+month.slice(0,4).slice(-2);
      const {data:taxDeclarations,error:taxError}=await supabase.from("paytech_tax_declarations").select("employee_id,approved_monthly_tds,tax_review_status").eq("company_id",company.id).eq("tax_year",taxYear).in("employee_id",active.map(e=>e.id));
      if(taxError)throw taxError;
      const taxByEmployee=new Map((taxDeclarations||[]).map((d:any)=>[d.employee_id,d]));
      const {data:dueRepayments,error:repaymentError}=await supabase.from("paytech_financial_repayments").select("employee_id,request_id,due_amount").eq("company_id",company.id).eq("pay_period",month).eq("status","scheduled");
      if(repaymentError)throw repaymentError;
      const requestIds=[...new Set((dueRepayments||[]).map((r:any)=>r.request_id))];
      const {data:financialRequests,error:financialError}=requestIds.length?await supabase.from("paytech_employee_financial_requests").select("id,request_type").in("id",requestIds):{data:[],error:null};
      if(financialError)throw financialError;
      const requestTypes=new Map((financialRequests||[]).map((r:any)=>[r.id,r.request_type]));
      const deductionsByEmployee=new Map<string,{loan:number;advance:number}>();
      for(const r of dueRepayments||[]){const v=deductionsByEmployee.get(r.employee_id)||{loan:0,advance:0};const type=requestTypes.get(r.request_id);if(type==="loan")v.loan+=Number(r.due_amount);if(type==="salary_advance")v.advance+=Number(r.due_amount);deductionsByEmployee.set(r.employee_id,v);}
      const {data:approvedReimbursements,error:reimbursementError}=await supabase.from("paytech_employee_financial_requests").select("employee_id,approved_amount").eq("company_id",company.id).eq("request_type","reimbursement").eq("status","approved");
      if(reimbursementError)throw reimbursementError;
      const reimbursementByEmployee=new Map<string,number>();
      for(const r of approvedReimbursements||[])reimbursementByEmployee.set(r.employee_id,(reimbursementByEmployee.get(r.employee_id)||0)+Number(r.approved_amount||0));
      const lines = active.map(e => { const attendance=attendanceByEmployee.get(e.id); if(!attendance) return null; const tax:any=taxByEmployee.get(e.id); const incomeTax=tax?.tax_review_status==="reviewed"?Number(tax.approved_monthly_tds||0):0; const fin=deductionsByEmployee.get(e.id)||{loan:0,advance:0}; const loanDeduction=fin.loan,advanceDeduction=fin.advance,reimbursementAmount=reimbursementByEmployee.get(e.id)||0; const c=calculatePayroll({basic:e.basic,da:e.da,hra:e.hra,specialAllowance:e.special_allowance,gross:e.gross,pfExistingMember:e.pf_member,isEsiEligible:true,esiCoverageContinues:e.esi_covered,...(attendance&&attendance.payable+attendance.unpaid>0?{payableDays:attendance.payable,unpaidDays:attendance.unpaid}:{})},defaultStatutoryConfig,e.state_code); if(incomeTax+loanDeduction+advanceDeduction>c.netPay)throw new Error("Deductions exceed net salary for "+e.full_name+". Review TDS and repayment amounts before payroll."); return { employee_id:e.id,employee_name:e.full_name,employee_code:e.employee_code,gross_pay:c.grossPay,statutory_wages:c.statutoryWages,employee_pf:c.pf.employee,employer_pf:c.pf.employer,employee_esi:c.esi.employee,employer_esi:c.esi.employer,professional_tax:c.professionalTax,income_tax_deduction:incomeTax,loan_deduction:loanDeduction,advance_deduction:advanceDeduction,reimbursement_amount:reimbursementAmount,total_deductions:c.totalDeductions+incomeTax+loanDeduction+advanceDeduction,net_pay:c.netPay-incomeTax-loanDeduction-advanceDeduction+reimbursementAmount,employer_cost:c.employerCost+reimbursementAmount,calculation:{...c,incomeTaxDeduction:incomeTax,loanDeduction,advanceDeduction,reimbursementAmount,attendance:attendance||null,earnings:{basic:e.basic,da:e.da,hra:e.hra,specialAllowance:e.special_allowance,otherAllowances:Number(e.gross)-Number(e.basic)-Number(e.da)-Number(e.hra)-Number(e.special_allowance)}} }; });
      const payrollLines=lines.filter((l:any)=>l!==null) as any[]; if(!payrollLines.length)throw new Error("No employees are eligible for this payroll period.");
      const totals=payrollLines.reduce((a,l)=>({gross:a.gross+l.gross_pay,net:a.net+l.net_pay,cost:a.cost+l.employer_cost}),{gross:0,net:0,cost:0});
      const {data:run,error:runError}=await supabase.rpc("paytech_create_payroll_run",{p_company_id:company.id,p_pay_period:month,p_items:payrollLines,p_gross_total:totals.gross,p_net_total:totals.net,p_employer_cost_total:totals.cost}); if(runError)throw runError;
      setRuns(v=>[run,...v]);const {data:items,error:itemError}=await supabase.from("paytech_payroll_items").select("*").eq("run_id",run.id);if(itemError)throw itemError;setSelectedRun({...run,items:items||[]});setNotice("Draft payroll generated atomically. Review values before approval."); await refresh(session.user.id);
    } catch(e:any){setError(e.message)} finally{setBusy(false)}
  }
  async function approveRun(run:any) {
    if(!supabase || !run || run.status!=="draft") return; setBusy(true);setError("");
    try { const uid=(await supabase.auth.getUser()).data.user?.id;const {data,error}=await supabase.from("paytech_payroll_runs").update({status:"approved",approved_by:uid,approved_at:new Date().toISOString()}).eq("id",run.id).eq("status","draft").select().single();if(error)throw error;if(!data)throw new Error("Payroll status changed; refresh and review again.");await supabase.from("paytech_audit_log").insert({company_id:run.company_id,action:"payroll_approved",entity_type:"payroll_run",entity_id:run.id,details:{pay_period:run.pay_period}});setNotice("Payroll approved. Payment and statutory remittance remain separate actions.");await refresh(session.user.id);const {data:items}=await supabase.from("paytech_payroll_items").select("*").eq("run_id",run.id);setSelectedRun({...data,items:items||[]});}
    catch(e:any){setError(e.message)}finally{setBusy(false)}
  }
  async function markRunPaid(run:any) {
    if(!supabase || !run || run.status!=="approved") return;
    if(!window.confirm("Confirm that payroll was actually disbursed outside PayTech? This records status only and does not transfer money.")) return;
    setBusy(true);setError("");
    try { const {data,error}=await supabase.from("paytech_payroll_runs").update({status:"paid",paid_at:new Date().toISOString()}).eq("id",run.id).eq("status","approved").select().single();if(error)throw error;if(!data)throw new Error("Payroll status changed; refresh and review again.");await supabase.from("paytech_audit_log").insert({company_id:run.company_id,action:"payroll_marked_paid",entity_type:"payroll_run",entity_id:run.id,details:{pay_period:run.pay_period,net_total:run.net_total}});setNotice("Payroll marked paid. No bank transfer was initiated.");await refresh(session.user.id);const {data:items}=await supabase.from("paytech_payroll_items").select("*").eq("run_id",run.id);setSelectedRun({...data,items:items||[]});}
    catch(e:any){setError(e.message)}finally{setBusy(false)}
  }
  function printPayslip(run:any,item:any) {
    const earnings=item.calculation?.earnings||{};
    const esc=(v:any)=>String(v??"").replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;").replaceAll('"',"&quot;");
    const rows=[["Basic",earnings.basic||0],["DA",earnings.da||0],["HRA",earnings.hra||0],["Special allowance",earnings.specialAllowance||0],["Other allowances",earnings.otherAllowances||0]];
    const earningsHtml=rows.map(([n,v])=>"<tr><td>"+esc(n)+"</td><td class='num'>"+money(Number(v))+"</td></tr>").join("");
    const reimbursementHtml="<tr><td>Approved expense reimbursements</td><td class='num'>"+money(Number(item.reimbursement_amount||0))+"</td></tr>";
    const deductions=[["Employee PF",item.employee_pf],["Employee ESI",item.employee_esi],["Professional tax",item.professional_tax],["Income tax (TDS)",item.income_tax_deduction],["Loan repayment",item.loan_deduction],["Salary advance recovery",item.advance_deduction]].map(([n,v])=>"<tr><td>"+esc(n)+"</td><td class='num'>"+money(Number(v))+"</td></tr>").join("");
    const w=window.open("","_blank","width=850,height=900");if(!w){setError("Allow pop-ups to print payslips.");return}
    w.document.write("<!doctype html><html><head><title>PayTech Payslip</title><style>body{font:14px Arial,sans-serif;color:#182235;padding:36px;max-width:760px;margin:auto}h1{font-size:24px;margin:0}h2{font-size:16px;margin:28px 0 8px}.muted{color:#667085}.meta{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin:24px 0}.meta div{padding:12px;background:#f5f7fa;border-radius:8px}table{width:100%;border-collapse:collapse}td,th{padding:10px;border-bottom:1px solid #e5e9ef;text-align:left}.num{text-align:right}.net{margin-top:22px;padding:18px;background:#edf7f3;border-radius:8px;font-size:20px;font-weight:bold;display:flex;justify-content:space-between}.foot{margin-top:40px;color:#667085;font-size:11px}@media print{body{padding:0}}</style></head><body><h1>"+esc(company?.name||"Company")+"</h1><p class='muted'>Salary slip · "+esc(run.pay_period)+"</p><div class='meta'><div><b>Employee</b><br>"+esc(item.employee_name)+"</div><div><b>Employee ID</b><br>"+esc(item.employee_code)+"</div><div><b>Pay period</b><br>"+esc(run.pay_period)+"</div><div><b>Pay status</b><br>"+esc(run.status)+"</div></div><h2>Earnings</h2><table>"+earningsHtml+"<tr><th>Gross pay</th><th class='num'>"+money(item.gross_pay)+"</th></tr></table><h2>Reimbursements</h2><table>"+reimbursementHtml+"</table><h2>Deductions</h2><table>"+deductions+"<tr><th>Total deductions</th><th class='num'>"+money(item.total_deductions)+"</th></tr></table><div class='net'><span>Net salary</span><span>"+money(item.net_pay)+"</span></div><p class='foot'>Generated by PayTech. This payslip is a payroll record and does not itself confirm bank credit. Please contact HR for corrections.</p><script>window.onload=()=>window.print()</script></body></html>");
    w.document.close();
  }
  function exportPayrollRegister(run:any) {
    const items=run.items||[];if(!items.length){setError("No payroll line items are loaded for this run.");return}
    const cols=["employee_code","employee_name","gross_pay","statutory_wages","employee_pf","employer_pf","employee_esi","employer_esi","professional_tax","income_tax_deduction","loan_deduction","advance_deduction","reimbursement_amount","total_deductions","net_pay","employer_cost"];
    const quote=(v:any)=>'"'+String(v??"").replaceAll('"','""')+'"';
    const body=[cols.join(","),...items.map((x:any)=>cols.map(k=>quote(x[k])).join(","))].join("\r\n");
    const blob=new Blob(["\uFEFF"+body],{type:"text/csv;charset=utf-8"});const u=URL.createObjectURL(blob);const a=document.createElement("a");a.href=u;a.download="PayTech_Payroll_Register_"+run.pay_period+".csv";a.click();URL.revokeObjectURL(u);
  }
  const totalGross=active.reduce((s,e)=>s+e.gross,0);
  if (loading) return <div className="loading"><div className="brand-mark">P</div><span>Preparing your workspace…</span></div>;
  if (!session) return <main className="auth-page"><div className="auth-art"><div className="brand"><div className="brand-mark">P</div><span>paytech</span></div><div><span className="eyebrow">PEOPLE · PAYROLL · COMPLIANCE</span><h1>Payroll, without the chaos.</h1><p>One clear workspace for every company, every employee and every pay cycle.</p><div className="auth-stat"><strong>India-ready</strong><span>Built for statutory payroll workflows</span></div></div><span className="muted">A calmer way to run your people operations.</span></div><form className="auth-card" onSubmit={signIn}><span className="eyebrow">WELCOME TO PAYTECH</span><h2>{authMode==="in"?"Sign in to your account":"Create your account"}</h2><p>Access your companies, payroll runs and compliance workspace.</p><label>Email address<input type="email" value={authEmail} onChange={e=>setAuthEmail(e.target.value)} required placeholder="you@company.com"/></label><label>Password<input type="password" minLength={8} value={authPassword} onChange={e=>setAuthPassword(e.target.value)} required placeholder="At least 8 characters"/></label>{error&&<div className="alert error">{error}</div>}<button className="primary wide" disabled={busy}>{busy?"Please wait…":authMode==="in"?"Sign in":"Create account"}</button><button type="button" className="text-button" onClick={()=>setAuthMode(authMode==="in"?"up":"in")}>{authMode==="in"?"New to PayTech? Create an account":"Already registered? Sign in"}</button><small>By continuing, you agree to use this system in accordance with your organisation’s policies.</small></form></main>;
  if (!supabase) return <div className="config-page"><div className="brand-mark">P</div><h1>Connect your PayTech workspace</h1><p>Set <code>VITE_SUPABASE_URL</code> and <code>VITE_SUPABASE_PUBLISHABLE_KEY</code> in your Vercel project environment variables, then redeploy.</p></div>;
  return <div className="app-shell"><aside className={mobile?"sidebar open":"sidebar"}><div className="brand"><div className="brand-mark">P</div><span>paytech</span></div><div className="workspace-label">WORKSPACE</div><button className="company-switch" onClick={()=>setShowCompany(true)}><span className="company-icon"><Building2 size={17}/></span><span><b>{company?.name||"Select a company"}</b><small>{company?.state_code||"Create your first company"}</small></span><ChevronDown size={15}/></button><nav>{nav.map(n=><button key={n.id} className={page===n.id?"nav-item active":"nav-item"} onClick={()=>{setPage(n.id);setMobile(false)}}><n.icon size={18}/>{n.label}{n.id==="compliance"&&<span className="nav-dot"/>}</button>)}</nav><div className="sidebar-bottom"><div className="help-card"><CircleHelp size={18}/><b>Need a hand?</b><small>Explore the compliance guide and rule sources.</small></div><button className="nav-item" onClick={()=>supabase.auth.signOut()}><LogOut size={18}/>Sign out</button></div></aside><main className="main"><header className="topbar"><button className="icon-button mobile-menu" onClick={()=>setMobile(!mobile)}><Menu/></button><div className="crumb">Workspace <span>/</span> {nav.find(n=>n.id===page)?.label}</div><div className="top-actions"><span className="period-pill"><CalendarDays size={15}/>{new Date().toLocaleDateString("en-IN",{month:"long",year:"numeric"})}</span><button className="icon-button"><Bell size={18}/></button><div className="avatar">{session.user.email?.slice(0,1).toUpperCase()}</div></div></header><div className="content">{error&&<div className="alert error">{error}<button onClick={()=>setError("")}><X size={15}/></button></div>}{notice&&<div className="alert success">{notice}<button onClick={()=>setNotice("")}><X size={15}/></button></div>}
  {page==="overview"&&<><div className="page-heading"><div><span className="eyebrow">YOUR PEOPLE, AT A GLANCE</span><h1>Good {new Date().getHours()<12?"morning":new Date().getHours()<17?"afternoon":"evening"}.</h1><p>Here’s what’s happening across {company?.name||"your workspace"}.</p></div><button className="primary" onClick={()=>setShowCompany(true)}><Plus size={17}/> Add company</button></div>{!company?<div className="empty-state"><Building2 size={30}/><h3>Your workspace starts here</h3><p>Create your first company to add employees and run payroll.</p><button className="primary" onClick={()=>setShowCompany(true)}>Create company</button></div>:<><div className="stat-grid"><Stat icon={Users} label="Active employees" value={String(active.length)} note="Across this company"/><Stat icon={Banknote} label="Monthly gross" value={fmt(totalGross)} note="Current employee salary master"/><Stat icon={Wallet} label="Latest payroll" value={latest?fmt(latest.net_total):"Not run"} note={latest?latest.pay_period:"No payroll generated yet"}/><Stat icon={ShieldCheck} label="Compliance status" value="Needs review" note="Verify rules before approval"/></div><div className="dashboard-grid"><section className="panel"><div className="panel-head"><div><h3>Payroll overview</h3><p>Monthly processing at a glance</p></div><button className="subtle" onClick={()=>setPage("payroll")}>Open payroll <ArrowRight size={15}/></button></div><div className="payroll-visual"><div className="donut"><div><b>{active.length}</b><small>Employees</small></div></div><div className="legend"><div><i className="dot indigo"/><span>Active workforce</span><b>{active.length}</b></div><div><i className="dot mint"/><span>Monthly gross</span><b>{fmt(totalGross)}</b></div><div><i className="dot amber"/><span>Latest payroll</span><b>{latest?.status||"Pending"}</b></div></div></div></section><section className="panel"><div className="panel-head"><div><h3>Compliance snapshot</h3><p>Statutory setup to verify</p></div><ShieldCheck size={20}/></div><div className="check-row"><span className="check-icon"><Check size={15}/></span><div><b>Company jurisdiction</b><small>{company.state_code} · State profile selected</small></div><span className="tag good">Set</span></div><div className="check-row"><span className="check-icon pending"><Activity size={15}/></span><div><b>Effective-dated rules</b><small>Review source and applicability</small></div><span className="tag warn">Review</span></div><div className="check-row"><span className="check-icon pending"><ClipboardCheck size={15}/></span><div><b>Establishment registrations</b><small>PF, ESI, PT and LWF identifiers</small></div><span className="tag warn">Pending</span></div><button className="outline wide" onClick={()=>setPage("compliance")}>Review compliance setup</button></section></div><section className="panel table-panel"><div className="panel-head"><div><h3>Recent employees</h3><p>Your latest employee records</p></div><button className="subtle" onClick={()=>setPage("employees")}>View all <ArrowRight size={15}/></button></div><EmployeeTable employees={active.slice(0,5)}/></section></>}</>}
  {page==="employees"&&<EmployeeManagement supabase={supabase} company={company} employees={staff} onChanged={()=>refresh(session.user.id)}/> }
  {page==="attendance"&&<AttendanceManagement supabase={supabase} company={company} employees={staff}/> }\n  {page==="leave"&&<LeaveManagement supabase={supabase} company={company} employees={staff}/> }\n  {page==="salary"&&<SalaryStructures supabase={supabase} company={company} employees={staff} onChanged={()=>refresh(session.user.id)}/> }\n  {page==="tax"&&<TaxManagement supabase={supabase} company={company} employees={staff}/> }
  {page==="finance"&&<FinancialRequests supabase={supabase} company={company} employees={staff}/> }\n  {page==="separation"&&<SeparationManagement supabase={supabase} company={company} employees={staff} onChanged={()=>refresh(session.user.id)}/> }\n  {page==="payroll"&&<><div className="page-heading"><div><span className="eyebrow">PAY CYCLE MANAGEMENT</span><h1>Payroll</h1><p>Calculate salary, review deductions and approve a monthly run.</p></div><div className="heading-actions"><input type="month" value={month} onChange={e=>setMonth(e.target.value)}/><button className="primary" disabled={!company||!active.length||busy} onClick={runPayroll}><Activity size={16}/>{busy?"Calculating…":"Generate payroll"}</button></div></div><div className="alert info"><ShieldCheck size={17}/><span>Draft calculations use the configured central rates and Gujarat professional tax starter profile. Reviewed employee TDS declarations for the applicable tax year are included in net pay; unreviewed or missing declarations are not deducted. Confirm coverage, wage definitions, minimum wages and state notifications before approval.</span></div>{missingStateRuleProfiles.length>0&&<div className="alert error">Payroll approval blocked: verified state rule profiles are missing for {missingStateRuleProfiles.join(", ")}. Complete the statutory rule library for every employee work state first.</div>}{unresolvedRules.length>0&&<div className="alert error">Payroll approval blocked: {unresolvedRules.length} applicable statutory rule(s) still require verification.</div>}<section className="panel table-panel"><div className="panel-head"><div><h3>Payroll history</h3><p>Drafts, approvals and completed periods</p></div></div><div className="table-wrap"><table><thead><tr><th>Pay period</th><th>Employees</th><th>Gross</th><th>Net pay</th><th>Employer cost</th><th>Status</th><th/></tr></thead><tbody>{runs.filter(r=>r.company_id===company?.id).map(r=><tr key={r.id}><td><b>{r.pay_period}</b></td><td>{r.employee_count}</td><td>{fmt(r.gross_total)}</td><td>{fmt(r.net_total)}</td><td>{fmt(r.employer_cost_total)}</td><td><span className={"tag "+(r.status==="approved"?"good":"warn")}>{r.status}</span></td><td><button className="subtle" onClick={async()=>{const {data,error}=await supabase.from("paytech_payroll_items").select("*").eq("run_id",r.id);if(error)setError(error.message);else setSelectedRun({...r,items:data})}}>Review</button></td></tr>)}</tbody></table>{!runs.some(r=>r.company_id===company?.id)&&<div className="empty-inline">No payroll runs yet. Generate your first draft for the selected month.</div>}</div></section></>}
  {page==="compliance"&&<StatutoryCompliance supabase={supabase} company={company} employees={employees} runs={runs} onEmployeeAssigned={(id,establishmentId)=>setEmployees(v=>v.map(e=>e.id===id?{...e,establishment_id:establishmentId}:e))}/>}
  {page==="reports"&&<><div className="page-heading"><div><span className="eyebrow">BUSINESS INTELLIGENCE</span><h1>Reports</h1><p>Payroll summaries and statutory exposure.</p></div><button className="outline" onClick={()=>window.print()}><ArrowDownToLine size={16}/> Print summary</button></div><div className="stat-grid"><Stat icon={Users} label="Active employees" value={String(active.length)} note="Selected company"/><Stat icon={Banknote} label="Monthly gross" value={fmt(totalGross)} note="Current master data"/><Stat icon={Wallet} label="Net payroll" value={latest?fmt(latest.net_total):"—"} note="Latest generated period"/><Stat icon={Building2} label="Employer cost" value={latest?fmt(latest.employer_cost_total):"—"} note="Latest generated period"/></div><section className="panel"><h3>Report exports</h3><p className="muted">Detailed registers, bank advice, PF/ESI challan files and Form outputs are not enabled until the statutory configuration and export formats are validated.</p></section></>}
  {page==="settings"&&<><div className="page-heading"><div><span className="eyebrow">WORKSPACE CONFIGURATION</span><h1>Settings</h1><p>Manage companies and establishment details.</p></div><button className="primary" onClick={()=>setShowCompany(true)}><Plus size={16}/> Add company</button></div><section className="panel"><h3>Companies</h3>{companies.map(c=><div className="check-row" key={c.id}><span className="company-icon"><Building2 size={18}/></span><div><b>{c.name}</b><small>{c.state_code} · {c.pan||"PAN not added"}</small></div><button className="subtle" onClick={()=>setCompany(c)}>Switch</button></div>)}</section><OrganizationManagement supabase={supabase} company={company}/><section className="panel"><h3>Statutory rule governance</h3><p className="muted">Rule sets must include jurisdiction, source URL, notification number, effective date, expiry date, applicability conditions, maker-checker approval and version history.</p></section></>}
  </div></main>
  {showCompany&&<Modal title="Add a company" close={()=>setShowCompany(false)}><form onSubmit={addCompany}><label>Legal / trade name<input required value={companyForm.name} onChange={e=>setCompanyForm({...companyForm,name:e.target.value})}/></label><label>State of establishment<select value={companyForm.state_code} onChange={e=>setCompanyForm({...companyForm,state_code:e.target.value})}>{["AN","AP","AR","AS","BR","CH","CT","DD","DL","DN","GA","GJ","HP","HR","JH","JK","KA","KL","LA","LD","MH","ML","MN","MP","MZ","NL","OD","PB","PY","RJ","SK","TN","TS","TR","UP","UK","WB"].map(s=><option key={s} value={s}>{s}</option>)}</select></label><label>PAN (optional)<input maxLength={10} value={companyForm.pan} onChange={e=>setCompanyForm({...companyForm,pan:e.target.value.toUpperCase()})}/></label><button className="primary wide" disabled={busy}>{busy?"Saving…":"Create company"}</button></form></Modal>}
  {showEmployee&&<Modal title="Add employee" close={()=>setShowEmployee(false)}><form onSubmit={addEmployee}><div className="form-grid"><label>Employee ID<input required value={employeeForm.employee_code} onChange={e=>setEmployeeForm({...employeeForm,employee_code:e.target.value})}/></label><label>Full name<input required value={employeeForm.full_name} onChange={e=>setEmployeeForm({...employeeForm,full_name:e.target.value})}/></label><label>Designation<input value={employeeForm.designation} onChange={e=>setEmployeeForm({...employeeForm,designation:e.target.value})}/></label><label>Joining date<input type="date" required value={employeeForm.date_of_joining} onChange={e=>setEmployeeForm({...employeeForm,date_of_joining:e.target.value})}/></label><label>Basic salary<input type="number" min="0" value={employeeForm.basic} onChange={e=>setEmployeeForm({...employeeForm,basic:+e.target.value,gross:+e.target.value+employeeForm.da+employeeForm.hra+employeeForm.special_allowance})}/></label><label>DA<input type="number" min="0" value={employeeForm.da} onChange={e=>setEmployeeForm({...employeeForm,da:+e.target.value})}/></label><label>HRA<input type="number" min="0" value={employeeForm.hra} onChange={e=>setEmployeeForm({...employeeForm,hra:+e.target.value})}/></label><label>Special allowance<input type="number" min="0" value={employeeForm.special_allowance} onChange={e=>setEmployeeForm({...employeeForm,special_allowance:+e.target.value})}/></label></div><div className="check-row"><label className="inline-check"><input type="checkbox" checked={employeeForm.pf_member} onChange={e=>setEmployeeForm({...employeeForm,pf_member:e.target.checked})}/> Existing EPF member</label><label className="inline-check"><input type="checkbox" checked={employeeForm.esi_covered} onChange={e=>setEmployeeForm({...employeeForm,esi_covered:e.target.checked})}/> ESI already covered in this contribution period</label></div><button className="primary wide" disabled={busy}>{busy?"Saving…":"Save employee"}</button></form></Modal>}
  {selectedRun&&<Modal title={"Payroll review · "+selectedRun.pay_period} close={()=>setSelectedRun(null)} wide><div className="stat-grid compact"><Stat label="Gross pay" value={fmt(selectedRun.gross_total)}/><Stat label="Net pay" value={fmt(selectedRun.net_total)}/><Stat label="Employer cost" value={fmt(selectedRun.employer_cost_total)}/></div><div className="table-wrap"><table><thead><tr><th>Employee</th><th>Gross</th><th>PF</th><th>ESI</th><th>PT</th><th>TDS</th><th>Loan</th><th>Advance</th><th>Reimb.</th><th>Net</th><th>Payslip</th></tr></thead><tbody>{(selectedRun.items||[]).map((i:any)=><tr key={i.id}><td>{i.employee_name}<small>{i.employee_code}</small></td><td>{fmt(i.gross_pay)}</td><td>{fmt(i.employee_pf)}</td><td>{fmt(i.employee_esi)}</td><td>{fmt(i.professional_tax)}</td><td>{fmt(i.income_tax_deduction||0)}</td><td>{fmt(i.loan_deduction||0)}</td><td>{fmt(i.advance_deduction||0)}</td><td>{fmt(i.reimbursement_amount||0)}</td><td><b>{fmt(i.net_pay)}</b></td><td><button className="subtle" onClick={()=>printPayslip(selectedRun,i)}>Print</button></td></tr>)}</tbody></table></div><div className="heading-actions" style={{marginTop:16}}><button className="outline" onClick={()=>exportPayrollRegister(selectedRun)}><ArrowDownToLine size={15}/> Export payroll register CSV</button>{selectedRun.status==="draft"&&<button className="primary" onClick={()=>approveRun(selectedRun)} disabled={busy||unresolvedRules.length>0||missingStateRuleProfiles.length>0}><Check size={16}/> {unresolvedRules.length||missingStateRuleProfiles.length?"Approval blocked · verify statutory rules":"Approve payroll draft"}</button>}{selectedRun.status==="approved"&&<button className="primary" onClick={()=>markRunPaid(selectedRun)} disabled={busy}>Mark as paid</button>}</div></Modal>}
  </div>;
}
function Stat({icon:Icon,label,value,note}:{icon?:any;label:string;value:string;note?:string}){return <div className="stat-card">{Icon&&<span className="stat-icon"><Icon size={18}/></span>}<span className="stat-label">{label}</span><strong>{value}</strong>{note&&<small>{note}</small>}</div>}
function Rule({title,value,detail}:{title:string;value:string;detail:string}){return <div className="rule-row"><div><b>{title}</b><small>{detail}</small></div><strong>{value}</strong></div>}
function EmployeeTable({employees}:{employees:Employee[]}){return <div className="table-wrap"><table><thead><tr><th>Employee</th><th>Designation</th><th>State</th><th>Monthly gross</th><th>PF</th><th>ESI</th><th>Status</th></tr></thead><tbody>{employees.map(e=><tr key={e.id}><td><div className="person"><span>{e.full_name.slice(0,1).toUpperCase()}</span><div><b>{e.full_name}</b><small>{e.employee_code}</small></div></div></td><td>{e.designation||"—"}</td><td>{e.state_code}</td><td>{money(e.gross)}</td><td>{e.pf_member?"Yes":"No"}</td><td>{e.esi_covered?"Yes":"No"}</td><td><span className="tag good">Active</span></td></tr>)}</tbody></table>{!employees.length&&<div className="empty-inline">No employee records yet.</div>}</div>}
function Modal({title,close,children,wide}:{title:string;close:()=>void;children:React.ReactNode;wide?:boolean}){return <div className="modal-backdrop" onMouseDown={e=>{if(e.target===e.currentTarget)close()}}><section className={"modal "+(wide?"modal-wide":"")}><div className="modal-head"><h2>{title}</h2><button className="icon-button" onClick={close}><X/></button></div>{children}</section></div>}