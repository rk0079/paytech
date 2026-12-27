import {useEffect,useMemo,useState} from "react";
import {Check,Clock3,FileCheck,Gift,RefreshCw,ShieldCheck,UserRoundX,Wallet,X} from "lucide-react";
type Props={supabase:any;company:any;employees:any[]};
const money=(n:number)=>new Intl.NumberFormat("en-IN",{style:"currency",currency:"INR",maximumFractionDigits:0}).format(n||0);
const today=()=>new Date().toISOString().slice(0,10);
const num=(v:any)=>Math.max(0,Number(v||0));
const yearsAge=(start:string,end:string)=>{
 if(!start||!end||end<start)return {days:0,years:0,calendarYears:0,months:0,extraDays:0};
 const [sy,sm,sd]=start.split("-").map(Number),[ey,em,ed]=end.split("-").map(Number);
 let y=ey-sy,m=em-sm,d=ed-sd;
 if(d<0){m-=1;d+=new Date(Date.UTC(ey,em-1,0)).getUTCDate()}
 if(m<0){y-=1;m+=12}
 const days=Math.floor((Date.UTC(ey,em-1,ed)-Date.UTC(sy,sm-1,sd))/86400000)+1;
 return {days,years:y+(m>6||(m===6&&d>0)?1:0),calendarYears:y,months:m,extraDays:d};
};
const bonusAmount=(base:number,rate:number)=>Math.max(100,Math.round(base*rate/100*100)/100);
export default function SeparationManagement({supabase,company,employees}:Props){
 const [tab,setTab]=useState<"bonus"|"exit">("bonus");
 const [awards,setAwards]=useState<any[]>([]),[cases,setCases]=useState<any[]>([]),[settlements,setSettlements]=useState<any[]>([]);
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const active=useMemo(()=>employees.filter(e=>e.active),[employees]);
 const [bonus,setBonus]=useState<any>({employee_id:"",accounting_year:"2026-27",eligible_work_days:260,monthly_wages_for_eligibility:"",eligibility_wage_ceiling:"",eligibility_ceiling_source:"",calculation_wage_ceiling:"",minimum_wage_monthly:"",bonus_wage_base:"",bonus_rate:"8.33",allocable_surplus_reference:""});
 const [exit,setExit]=useState<any>({employee_id:"",separation_type:"resignation",initiated_on:today(),last_working_day:today(),reason:"",is_direct_fixed_term_employee:false,is_death_or_disablement:false,continuous_service_verified:false,continuous_service_notes:""});
 const [settle,setSettle]=useState<any>({salary_due:"0",leave_encashment:"0",bonus_due:"0",gratuity_monthly_wages:"",gratuity_cap:"",other_earnings:"0",notice_recovery:"0",loan_recovery:"0",advance_recovery:"0",tds_deduction:"0",other_deductions:"0"});
 const [paymentRefs,setPaymentRefs]=useState<Record<string,string>>({});
 async function load(){
  if(!company)return;
  const [a,c,s]=await Promise.all([
   supabase.from("paytech_employee_bonus_awards").select("*").eq("company_id",company.id).order("created_at",{ascending:false}),
   supabase.from("paytech_separation_cases").select("*").eq("company_id",company.id).order("created_at",{ascending:false}),
   supabase.from("paytech_final_settlements").select("*").eq("company_id",company.id).order("created_at",{ascending:false})
  ]);
  for(const r of [a,c,s])if(r.error)throw r.error;
  setAwards(a.data||[]);setCases(c.data||[]);setSettlements(s.data||[]);
 }
 useEffect(()=>{load().catch(e=>setError(e.message))},[company?.id]);
 const bonusEstimate=bonusAmount(num(bonus.bonus_wage_base),num(bonus.bonus_rate));
 const activeEmployee=employees.find(e=>e.id===exit.employee_id);
 const service=yearsAge(activeEmployee?.date_of_joining||"",exit.last_working_day);
 const deathException=exit.is_death_or_disablement||["death","disablement"].includes(exit.separation_type);
 const gratuityEligible=!!activeEmployee?.date_of_joining&&(deathException||(exit.is_direct_fixed_term_employee?service.calendarYears>=1:service.calendarYears>=5));
 const gratuityEstimate=gratuityEligible&&num(settle.gratuity_monthly_wages)>0&&num(settle.gratuity_cap)>0?Math.min(num(settle.gratuity_cap),Math.round((num(settle.gratuity_monthly_wages)/26)*15*service.years*100)/100):0;
 const gross=num(settle.salary_due)+num(settle.leave_encashment)+num(settle.bonus_due)+gratuityEstimate+num(settle.other_earnings);
 const deductions=num(settle.notice_recovery)+num(settle.loan_recovery)+num(settle.advance_recovery)+num(settle.tds_deduction)+num(settle.other_deductions);
 const net=gross-deductions;
 async function createBonus(e:React.FormEvent){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{
   if(!bonus.employee_id)throw new Error("Select an employee.");
   if(!/^\d{4}-\d{2}$/.test(bonus.accounting_year))throw new Error("Use an accounting year in YYYY-YY format.");
   const payload={company_id:company.id,employee_id:bonus.employee_id,accounting_year:bonus.accounting_year,eligible_work_days:Number(bonus.eligible_work_days),monthly_wages_for_eligibility:num(bonus.monthly_wages_for_eligibility),eligibility_wage_ceiling:num(bonus.eligibility_wage_ceiling),eligibility_ceiling_source:bonus.eligibility_ceiling_source.trim(),calculation_wage_ceiling:num(bonus.calculation_wage_ceiling),minimum_wage_monthly:num(bonus.minimum_wage_monthly),bonus_wage_base:num(bonus.bonus_wage_base),bonus_rate:Number(bonus.bonus_rate),bonus_amount:bonusEstimate,allocable_surplus_reference:bonus.allocable_surplus_reference.trim()||null,requested_by:(await supabase.auth.getUser()).data.user?.id,calculation_snapshot:{eligible_work_days:Number(bonus.eligible_work_days),monthly_wages_for_eligibility:num(bonus.monthly_wages_for_eligibility),eligibility_wage_ceiling:num(bonus.eligibility_wage_ceiling),eligibility_ceiling_source:bonus.eligibility_ceiling_source,calculation_wage_ceiling:num(bonus.calculation_wage_ceiling),minimum_wage_monthly:num(bonus.minimum_wage_monthly),bonus_wage_base:num(bonus.bonus_wage_base),bonus_rate:Number(bonus.bonus_rate),allocable_surplus_reference:bonus.allocable_surplus_reference}};
   if(payload.eligible_work_days<30)throw new Error("An employee must have at least 30 days worked in the accounting year for statutory bonus eligibility.");
   if(!payload.eligibility_ceiling_source||payload.eligibility_wage_ceiling<=0)throw new Error("Enter the applicable government notification source and wage eligibility ceiling.");
   if(payload.monthly_wages_for_eligibility>payload.eligibility_wage_ceiling)throw new Error("The employee's monthly eligibility wages exceed the configured ceiling.");
   if(payload.bonus_wage_base<=0||payload.calculation_wage_ceiling<=0)throw new Error("Enter the applicable bonus wage base and calculation ceiling.");
   if(payload.bonus_rate<8.33||payload.bonus_rate>20)throw new Error("Bonus rate must be between 8.33% and 20% for this statutory bonus calculation.");
   const {error}=await supabase.from("paytech_employee_bonus_awards").insert(payload);if(error)throw error;
   setNotice("Bonus award saved as a draft for HR review.");setBonus(v=>({...v,employee_id:"",monthly_wages_for_eligibility:"",eligibility_wage_ceiling:"",eligibility_ceiling_source:"",calculation_wage_ceiling:"",minimum_wage_monthly:"",bonus_wage_base:"",allocable_surplus_reference:""}));await load();
  }catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 async function reviewBonus(id:string,status:"approved"|"rejected"){
  setBusy(true);setError("");setNotice("");
  try{const {error}=await supabase.rpc("paytech_review_employee_bonus_award",{p_award_id:id,p_status:status,p_review_note:null});if(error)throw error;setNotice("Bonus award "+status+".");await load()}catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 async function markBonusPaid(id:string){
  const reference=window.prompt("Enter the bank/payment reference after the bonus has actually been paid.");if(reference===null)return;
  setBusy(true);setError("");setNotice("");
  try{const {error}=await supabase.rpc("paytech_mark_bonus_award_paid",{p_award_id:id,p_payment_reference:reference});if(error)throw error;setNotice("Bonus award marked paid. No transfer was initiated by PayTech.");await load()}catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 function changeSeparationType(value:string){setExit((v:any)=>({...v,separation_type:value,is_death_or_disablement:value==="death"||value==="disablement"}))}
 async function createSettlement(e:React.FormEvent){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{
   if(!activeEmployee)throw new Error("Select an active employee.");
   if(!activeEmployee.date_of_joining)throw new Error("Employee date of joining is required.");
   if(exit.last_working_day<activeEmployee.date_of_joining)throw new Error("Last working day cannot be before the joining date.");
   if(exit.initiated_on>exit.last_working_day&&!deathException)throw new Error("Initiation date cannot be after the last working day.");
   if(!Number.isFinite(net)||net<0)throw new Error("Total deductions cannot exceed the settlement earnings.");
   if(gratuityEligible&&(!exit.continuous_service_verified||num(settle.gratuity_monthly_wages)<=0||num(settle.gratuity_cap)<=0))throw new Error("For eligible gratuity, verify continuous service and enter the wage basis and applicable notified cap.");
   const user=(await supabase.auth.getUser()).data.user;
   const {data:caseRow,error:caseError}=await supabase.from("paytech_separation_cases").insert({company_id:company.id,employee_id:activeEmployee.id,separation_type:exit.separation_type,initiated_on:exit.initiated_on,last_working_day:exit.last_working_day,reason:exit.reason.trim()||null,is_direct_fixed_term_employee:exit.is_direct_fixed_term_employee,is_death_or_disablement:deathException,continuous_service_verified:exit.continuous_service_verified,continuous_service_notes:exit.continuous_service_notes.trim()||null,status:"draft",created_by:user?.id}).select().single();
   if(caseError)throw caseError;
   const amounts={salary_due:num(settle.salary_due),leave_encashment:num(settle.leave_encashment),bonus_due:num(settle.bonus_due),gratuity_monthly_wages:num(settle.gratuity_monthly_wages),gratuity_service_days:service.days,gratuity_service_years_credited:service.years,gratuity_cap:settle.gratuity_cap===""?null:num(settle.gratuity_cap),gratuity_amount:gratuityEstimate,other_earnings:num(settle.other_earnings),notice_recovery:num(settle.notice_recovery),loan_recovery:num(settle.loan_recovery),advance_recovery:num(settle.advance_recovery),tds_deduction:num(settle.tds_deduction),other_deductions:num(settle.other_deductions),gross_earnings:gross,total_deductions:deductions,net_payable:net};
   const {error:settlementError}=await supabase.from("paytech_final_settlements").insert({company_id:company.id,separation_case_id:caseRow.id,employee_id:activeEmployee.id,...amounts,created_by:user?.id,calculation_snapshot:{service,gratuity_eligible:gratuityEligible,gratuity_formula:"monthly gratuity wage / 26 x 15 x credited service years",wage_basis:num(settle.gratuity_monthly_wages),cap:settle.gratuity_cap===""?null:num(settle.gratuity_cap),earnings:{salary_due:amounts.salary_due,leave_encashment:amounts.leave_encashment,bonus_due:amounts.bonus_due,gratuity:gratuityEstimate,other_earnings:amounts.other_earnings},deductions:{notice_recovery:amounts.notice_recovery,loan_recovery:amounts.loan_recovery,advance_recovery:amounts.advance_recovery,tds:amounts.tds_deduction,other:amounts.other_deductions}}});
   if(settlementError)throw new Error("Separation case was saved, but its settlement could not be created: "+settlementError.message);
   await supabase.from("paytech_separation_cases").update({status:"settlement_pending"}).eq("id",caseRow.id);
   setNotice("Full-and-final draft created. It must be reviewed and approved before payment.");setExit({employee_id:"",separation_type:"resignation",initiated_on:today(),last_working_day:today(),reason:"",is_direct_fixed_term_employee:false,is_death_or_disablement:false,continuous_service_verified:false,continuous_service_notes:""});
   setSettle({salary_due:"0",leave_encashment:"0",bonus_due:"0",gratuity_monthly_wages:"",gratuity_cap:"",other_earnings:"0",notice_recovery:"0",loan_recovery:"0",advance_recovery:"0",tds_deduction:"0",other_deductions:"0"});
   await load();
  }catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 async function reviewSettlement(id:string,status:"approved"|"rejected"){
  setBusy(true);setError("");setNotice("");
  try{const {error}=await supabase.rpc("paytech_review_final_settlement",{p_settlement_id:id,p_status:status,p_review_note:null});if(error)throw error;setNotice("Final settlement "+status+".");await load()}catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 async function markSettlementPaid(id:string){
  if(!window.confirm("Confirm that this final settlement has actually been paid outside PayTech? This only records payment; it does not transfer funds."))return;
  const reference=window.prompt("Enter payment reference (optional) after confirming disbursement.");if(reference===null)return;
  setBusy(true);setError("");setNotice("");
  try{const {error}=await supabase.rpc("paytech_mark_final_settlement_paid",{p_settlement_id:id,p_payment_reference:reference});if(error)throw error;setNotice("Final settlement marked paid and employee marked separated. No bank transfer was initiated.");await load()}catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 const awardPending=awards.filter(x=>x.status==="draft").length;
 const settlementPending=settlements.filter(x=>x.status==="draft").length;
 if(!company)return <section className="panel">Select a company first.</section>;
 return <div>
  <div className="page-heading"><div><span className="eyebrow">EMPLOYEE COMPENSATION</span><h1>Bonus & exit settlements</h1><p>Review annual bonus, gratuity and full-and-final employee settlements.</p></div><button className="outline" onClick={()=>load()}><RefreshCw size={15}/> Refresh</button></div>
  {error&&<div className="alert error">{error}</div>}{notice&&<div className="alert success">{notice}</div>}
  <div className="stat-grid"><div className="stat-card"><span className="stat-label">Bonus drafts</span><strong>{awardPending}</strong><small>Awaiting HR review</small></div><div className="stat-card"><span className="stat-label">Bonus approved / paid</span><strong>{awards.filter(x=>["approved","paid"].includes(x.status)).length}</strong><small>Annual awards</small></div><div className="stat-card"><span className="stat-label">Exit settlements pending</span><strong>{settlementPending}</strong><small>Awaiting approval</small></div><div className="stat-card"><span className="stat-label">Settlements paid</span><strong>{settlements.filter(x=>x.status==="paid").length}</strong><small>Completed exit records</small></div></div>
  <div className="panel"><div className="heading-actions"><button className={tab==="bonus"?"primary":"outline"} onClick={()=>setTab("bonus")}><Gift size={15}/> Annual bonus</button><button className={tab==="exit"?"primary":"outline"} onClick={()=>setTab("exit")}><UserRoundX size={15}/> Gratuity & full-and-final</button></div></div>
  {tab==="bonus"&&<>
   <div className="alert info"><ShieldCheck size={16}/> Statutory bonus needs at least 30 days worked and an applicable wage ceiling. Enter the current appropriate-government notification and validated eligible wage base. The percentage depends on allocable surplus; PayTech does not calculate company allocable surplus.</div>
   <section className="panel"><h3>Create annual bonus award</h3><form onSubmit={createBonus}>
    <div className="form-grid"><label>Employee<select required value={bonus.employee_id} onChange={e=>setBonus({...bonus,employee_id:e.target.value})}><option value="">Select employee</option>{active.map(e=><option key={e.id} value={e.id}>{e.full_name} · {e.employee_code}</option>)}</select></label><label>Accounting year<input required value={bonus.accounting_year} onChange={e=>setBonus({...bonus,accounting_year:e.target.value})} placeholder="2026-27"/></label><label>Days worked in year<input required type="number" min="0" max="366" value={bonus.eligible_work_days} onChange={e=>setBonus({...bonus,eligible_work_days:Number(e.target.value)})}/></label><label>Monthly wages for eligibility (Rs)<input required type="number" min="0" step=".01" value={bonus.monthly_wages_for_eligibility} onChange={e=>setBonus({...bonus,monthly_wages_for_eligibility:e.target.value})}/></label><label>Eligibility wage ceiling (Rs/month)<input required type="number" min=".01" step=".01" value={bonus.eligibility_wage_ceiling} onChange={e=>setBonus({...bonus,eligibility_wage_ceiling:e.target.value})}/></label><label>Eligibility notification / source<input required value={bonus.eligibility_ceiling_source} onChange={e=>setBonus({...bonus,eligibility_ceiling_source:e.target.value})} placeholder="Notification reference and effective date"/></label><label>Calculation wage ceiling (Rs/month)<input required type="number" min=".01" step=".01" value={bonus.calculation_wage_ceiling} onChange={e=>setBonus({...bonus,calculation_wage_ceiling:e.target.value})}/></label><label>Applicable minimum wage (Rs/month)<input required type="number" min="0" step=".01" value={bonus.minimum_wage_monthly} onChange={e=>setBonus({...bonus,minimum_wage_monthly:e.target.value})}/></label><label>Annual bonus wage base (Rs)<input required type="number" min=".01" step=".01" value={bonus.bonus_wage_base} onChange={e=>setBonus({...bonus,bonus_wage_base:e.target.value})}/></label><label>Bonus rate (%)<input required type="number" min="8.33" max="20" step=".01" value={bonus.bonus_rate} onChange={e=>setBonus({...bonus,bonus_rate:e.target.value})}/></label></div>
    <label>Allocable surplus / approval reference<input value={bonus.allocable_surplus_reference} onChange={e=>setBonus({...bonus,allocable_surplus_reference:e.target.value})} placeholder="HR / finance calculation reference"/></label>
    <div className="rule-row"><div><b>Indicative award amount</b><small>Higher of Rs 100 or the annual wage base multiplied by the selected rate. Confirm the wage base and rate against the applicable rules and allocable surplus.</small></div><strong>{money(bonusEstimate)}</strong></div>
    <button className="primary" disabled={busy||!active.length}><Gift size={15}/> Save bonus draft</button>
   </form></section>
   <section className="panel table-panel"><div className="panel-head"><div><h3>Bonus awards</h3><p>{awards.length} award records</p></div></div><div className="table-wrap"><table><thead><tr><th>Employee</th><th>Year</th><th>Days</th><th>Rate</th><th>Amount</th><th>Status</th><th>Action</th></tr></thead><tbody>{awards.map(x=><tr key={x.id}><td>{employees.find(e=>e.id===x.employee_id)?.full_name||"Employee"}<small>{employees.find(e=>e.id===x.employee_id)?.employee_code||""}</small></td><td>{x.accounting_year}</td><td>{x.eligible_work_days}</td><td>{Number(x.bonus_rate).toFixed(2)}%</td><td>{money(x.bonus_amount)}</td><td><span className={"tag "+(["approved","paid"].includes(x.status)?"good":"warn")}>{x.status}</span></td><td>{x.status==="draft"&&<div className="heading-actions"><button className="subtle" disabled={busy} onClick={()=>reviewBonus(x.id,"rejected")}>Reject</button><button className="subtle" disabled={busy} onClick={()=>reviewBonus(x.id,"approved")}>Approve</button></div>}{x.status==="approved"&&<button className="subtle" disabled={busy} onClick={()=>markBonusPaid(x.id)}>Record payment</button>}</td></tr>)}</tbody></table>{!awards.length&&<div className="empty-inline">No bonus awards have been created.</div>}</div></section>
  </>}
  {tab==="exit"&&<>
   <div className="alert info"><ShieldCheck size={16}/> Gratuity is calculated using the Code on Social Security 15/26 monthly-rated formula and credited service years. HR must verify continuous service, the wage definition and current notified gratuity ceiling. Leave encashment, unpaid salary, notice recovery and other deductions are entered as reviewed amounts.</div>
   <section className="panel"><h3>Create separation & full-and-final draft</h3><form onSubmit={createSettlement}>
    <div className="form-grid"><label>Employee<select required value={exit.employee_id} onChange={e=>setExit({...exit,employee_id:e.target.value})}><option value="">Select active employee</option>{active.map(e=><option key={e.id} value={e.id}>{e.full_name} · {e.employee_code}</option>)}</select></label><label>Separation type<select value={exit.separation_type} onChange={e=>changeSeparationType(e.target.value)}><option value="resignation">Resignation</option><option value="retirement">Retirement</option><option value="superannuation">Superannuation</option><option value="termination">Termination</option><option value="contract_expiry">Contract expiry</option><option value="death">Death</option><option value="disablement">Disablement</option><option value="other">Other</option></select></label><label>Initiated on<input type="date" required value={exit.initiated_on} onChange={e=>setExit({...exit,initiated_on:e.target.value})}/></label><label>Last working day<input type="date" required value={exit.last_working_day} onChange={e=>setExit({...exit,last_working_day:e.target.value})}/></label></div>
    <label>Reason / notes<textarea rows={2} value={exit.reason} onChange={e=>setExit({...exit,reason:e.target.value})}/></label>
    <div className="check-row"><label className="inline-check"><input type="checkbox" checked={exit.is_direct_fixed_term_employee} onChange={e=>setExit({...exit,is_direct_fixed_term_employee:e.target.checked})}/> Directly engaged fixed-term employee</label><label className="inline-check"><input type="checkbox" checked={exit.is_death_or_disablement} onChange={e=>setExit({...exit,is_death_or_disablement:e.target.checked})}/> Death / disablement case</label><label className="inline-check"><input type="checkbox" checked={exit.continuous_service_verified} onChange={e=>setExit({...exit,continuous_service_verified:e.target.checked})}/> HR verified continuous service</label></div>
    <label>Continuous service verification note<input value={exit.continuous_service_notes} onChange={e=>setExit({...exit,continuous_service_notes:e.target.value})} placeholder="Evidence / service record reference"/></label>
    {activeEmployee&&<div className="rule-row"><div><b>Service from {activeEmployee.date_of_joining||"joining date unavailable"}</b><small>{service.calendarYears} years, {service.months} months and {service.extraDays} days completed; credited gratuity years include an additional year only where service exceeds six months.</small></div><strong>{service.years} credited years</strong></div>}
    <h3>Full-and-final earnings</h3><div className="form-grid"><label>Unpaid salary (Rs)<input type="number" min="0" step=".01" value={settle.salary_due} onChange={e=>setSettle({...settle,salary_due:e.target.value})}/></label><label>Leave encashment (Rs)<input type="number" min="0" step=".01" value={settle.leave_encashment} onChange={e=>setSettle({...settle,leave_encashment:e.target.value})}/></label><label>Other bonus due (Rs)<input type="number" min="0" step=".01" value={settle.bonus_due} onChange={e=>setSettle({...settle,bonus_due:e.target.value})}/></label><label>Other earnings (Rs)<input type="number" min="0" step=".01" value={settle.other_earnings} onChange={e=>setSettle({...settle,other_earnings:e.target.value})}/></label></div>
    <h3>Gratuity assessment</h3><div className="form-grid"><label>Last-drawn gratuity wages (Rs/month)<input type="number" min="0" step=".01" value={settle.gratuity_monthly_wages} onChange={e=>setSettle({...settle,gratuity_monthly_wages:e.target.value})}/></label><label>Applicable notified gratuity cap (Rs)<input type="number" min="0" step=".01" value={settle.gratuity_cap} onChange={e=>setSettle({...settle,gratuity_cap:e.target.value})}/></label></div>
    <div className="rule-row"><div><b>Gratuity eligibility</b><small>{!gratuityEligible?"Does not meet the configured service threshold. Check the applicable employment category and exception provisions.":!exit.continuous_service_verified?"Service appears to meet the threshold, but HR must verify continuity before approval.":"Service threshold met; confirm wage basis and notified cap."}</small></div><strong>{gratuityEligible?"Potentially eligible":"Not eligible"}</strong></div>
    <div className="rule-row"><div><b>Indicative gratuity</b><small>Monthly wage ÷ 26 × 15 × credited years, subject to the configured cap.</small></div><strong>{money(gratuityEstimate)}</strong></div>
    <h3>Recoveries and deductions</h3><div className="form-grid"><label>Notice recovery (Rs)<input type="number" min="0" step=".01" value={settle.notice_recovery} onChange={e=>setSettle({...settle,notice_recovery:e.target.value})}/></label><label>Outstanding loan recovery (Rs)<input type="number" min="0" step=".01" value={settle.loan_recovery} onChange={e=>setSettle({...settle,loan_recovery:e.target.value})}/></label><label>Salary advance recovery (Rs)<input type="number" min="0" step=".01" value={settle.advance_recovery} onChange={e=>setSettle({...settle,advance_recovery:e.target.value})}/></label><label>TDS / tax deduction (Rs)<input type="number" min="0" step=".01" value={settle.tds_deduction} onChange={e=>setSettle({...settle,tds_deduction:e.target.value})}/></label><label>Other deductions (Rs)<input type="number" min="0" step=".01" value={settle.other_deductions} onChange={e=>setSettle({...settle,other_deductions:e.target.value})}/></label></div>
    <div className="stat-grid compact"><div className="stat-card"><span className="stat-label">Gross earnings</span><strong>{money(gross)}</strong></div><div className="stat-card"><span className="stat-label">Total deductions</span><strong>{money(deductions)}</strong></div><div className="stat-card"><span className="stat-label">Net settlement</span><strong>{money(net)}</strong></div></div>
    <button className="primary" disabled={busy||!activeEmployee||net<0}><FileCheck size={15}/> Save settlement draft</button>
   </form></section>
   <section className="panel table-panel"><div className="panel-head"><div><h3>Separation cases & settlements</h3><p>{settlements.length} full-and-final records</p></div></div><div className="table-wrap"><table><thead><tr><th>Employee</th><th>Type</th><th>Last working day</th><th>Gross</th><th>Net payable</th><th>Status</th><th>Action</th></tr></thead><tbody>{settlements.map(s=>{const c=cases.find(x=>x.id===s.separation_case_id);return <tr key={s.id}><td>{employees.find(e=>e.id===s.employee_id)?.full_name||"Employee"}<small>{employees.find(e=>e.id===s.employee_id)?.employee_code||""}</small></td><td>{c?.separation_type||"—"}</td><td>{c?.last_working_day||"—"}</td><td>{money(s.gross_earnings)}</td><td>{money(s.net_payable)}</td><td><span className={"tag "+(s.status==="paid"?"good":"warn")}>{s.status}</span></td><td>{s.status==="draft"&&<div className="heading-actions"><button className="subtle" disabled={busy} onClick={()=>reviewSettlement(s.id,"rejected")}>Reject</button><button className="subtle" disabled={busy} onClick={()=>reviewSettlement(s.id,"approved")}>Approve</button></div>}{s.status==="approved"&&<button className="subtle" disabled={busy} onClick={()=>markSettlementPaid(s.id)}>Record payment</button>}{s.status==="paid"&&<small>{s.payment_reference||"Payment recorded"}</small>}</td></tr>})}</tbody></table>{!settlements.length&&<div className="empty-inline">No separation settlements have been created.</div>}</div></section>
  </>}
  <div className="panel"><p className="muted">PayTech records HR-entered figures and approvals. It does not infer state-specific bonus wage ceilings, allocable surplus, all gratuity wage components, final leave balances, income-tax treatment or actual bank transfers. Verify applicable notifications and supporting employee records before approval and payment.</p></div>
 </div>;
}
