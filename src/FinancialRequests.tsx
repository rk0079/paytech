import {useEffect,useMemo,useState} from "react";
import {Check,Clock3,Plus,RefreshCw,Wallet,X} from "lucide-react";
type Props={supabase:any;company:any;employees:any[]};
const money=(n:number)=>new Intl.NumberFormat("en-IN",{style:"currency",currency:"INR",maximumFractionDigits:0}).format(n||0);
const thisMonth=()=>new Date().toISOString().slice(0,7);
export default function FinancialRequests({supabase,company,employees}:Props){
 const [rows,setRows]=useState<any[]>([]),[repayments,setRepayments]=useState<any[]>([]);
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [form,setForm]=useState({employee_id:"",request_type:"salary_advance",title:"",reason:"",requested_amount:"",installments:"3",first_deduction_period:thisMonth()});
 const [review,setReview]=useState<Record<string,{amount:string;installments:string;first_period:string;note:string}>>({});
 const active=useMemo(()=>employees.filter(e=>e.active),[employees]);
 async function load(){
  if(!company)return;
  const [r,p]=await Promise.all([
   supabase.from("paytech_employee_financial_requests").select("*").eq("company_id",company.id).order("created_at",{ascending:false}),
   supabase.from("paytech_financial_repayments").select("*").eq("company_id",company.id).order("pay_period",{ascending:true})
  ]);
  if(r.error)throw r.error;if(p.error)throw p.error;
  setRows(r.data||[]);setRepayments(p.data||[]);
  setReview(old=>{const next={...old};(r.data||[]).filter((x:any)=>x.status==="pending").forEach((x:any)=>{if(!next[x.id])next[x.id]={amount:String(x.requested_amount),installments:"3",first_period:thisMonth(),note:""}});return next});
 }
 useEffect(()=>{load().catch(e=>setError(e.message))},[company?.id]);
 async function submit(e:React.FormEvent){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{
   const amount=Number(form.requested_amount);
   if(!form.employee_id)throw new Error("Select an employee.");
   if(!Number.isFinite(amount)||amount<=0)throw new Error("Enter a positive amount.");
   if(!form.title.trim())throw new Error("Enter a request title.");
   if(form.request_type!=="reimbursement"&&(!/^\d{4}-(0[1-9]|1[0-2])$/.test(form.first_deduction_period)||Number(form.installments)<1))throw new Error("Enter a valid first deduction month and instalment count.");
   const user=(await supabase.auth.getUser()).data.user;
   const payload={company_id:company.id,employee_id:form.employee_id,request_type:form.request_type,title:form.title.trim(),reason:form.reason.trim()||null,requested_amount:amount,requested_by:user?.id};
   const {error}=await supabase.from("paytech_employee_financial_requests").insert(payload);if(error)throw error;
   setNotice("Request recorded and awaiting approval.");setForm(v=>({...v,title:"",reason:"",requested_amount:""}));await load();
  }catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 async function decide(id:string,status:"approved"|"rejected"){
  setBusy(true);setError("");setNotice("");
  try{
   const v=review[id];if(!v)throw new Error("Review details are missing.");
   const {error}=await supabase.rpc("paytech_review_financial_request",{p_request_id:id,p_status:status,p_approved_amount:status==="approved"?Number(v.amount):null,p_installments:status==="approved"?Number(v.installments):null,p_first_deduction_period:status==="approved"?v.first_period:null,p_review_note:v.note||null});
   if(error)throw error;
   setNotice(status==="approved"?"Request approved. Repayments are scheduled in the selected pay periods.":"Request rejected.");await load();
  }catch(e:any){setError(e.message)}finally{setBusy(false)}
 }
 const pending=rows.filter(x=>x.status==="pending").length;
 const outstanding=repayments.filter(x=>["scheduled","reserved"].includes(x.status)).reduce((s,x)=>s+Number(x.due_amount),0);
 const upcoming=repayments.filter(x=>x.pay_period===thisMonth()&&x.status==="scheduled").reduce((s,x)=>s+Number(x.due_amount),0);
 if(!company)return <section className="panel">Select a company first.</section>;
 return <div>
  <div className="page-heading"><div><span className="eyebrow">EMPLOYEE FINANCE</span><h1>Loans, advances & claims</h1><p>Record employee requests, approve repayment terms and track reimbursement settlement.</p></div><button className="outline" onClick={()=>load()}><RefreshCw size={15}/> Refresh</button></div>
  {error&&<div className="alert error">{error}</div>}{notice&&<div className="alert success">{notice}</div>}
  <div className="stat-grid"><div className="stat-card"><span className="stat-label">Pending review</span><strong>{pending}</strong><small>Requests awaiting HR decision</small></div><div className="stat-card"><span className="stat-label">Outstanding repayments</span><strong>{money(outstanding)}</strong><small>Scheduled and reserved</small></div><div className="stat-card"><span className="stat-label">Due this month</span><strong>{money(upcoming)}</strong><small>Not yet reserved in payroll</small></div><div className="stat-card"><span className="stat-label">Approved reimbursements</span><strong>{money(rows.filter(x=>x.request_type==="reimbursement"&&x.status==="approved").reduce((s,x)=>s+Number(x.approved_amount||0),0))}</strong><small>Waiting for payroll inclusion</small></div></div>
  <div className="dashboard-grid">
   <section className="panel"><h3>Record employee request</h3><form onSubmit={submit}>
    <label>Employee<select required value={form.employee_id} onChange={e=>setForm({...form,employee_id:e.target.value})}><option value="">Select employee</option>{active.map(x=><option key={x.id} value={x.id}>{x.full_name} · {x.employee_code}</option>)}</select></label>
    <label>Request type<select value={form.request_type} onChange={e=>setForm({...form,request_type:e.target.value})}><option value="salary_advance">Salary advance</option><option value="loan">Employee loan</option><option value="reimbursement">Expense reimbursement</option></select></label>
    <label>Title<input required maxLength={120} value={form.title} onChange={e=>setForm({...form,title:e.target.value})} placeholder="e.g. Travel expense - client visit"/></label>
    <label>Requested amount (Rs)<input required type="number" min="1" step=".01" value={form.requested_amount} onChange={e=>setForm({...form,requested_amount:e.target.value})}/></label>
    <label>Reason / details<textarea rows={3} value={form.reason} onChange={e=>setForm({...form,reason:e.target.value})} placeholder="Add supporting context or reference details"/></label>
    <button className="primary" disabled={busy||!active.length}><Plus size={15}/> Submit for review</button>
    <p className="muted">Repayment terms for loans and advances are set by HR during review. This workspace does not transfer funds or verify receipts.</p>
   </form></section>
   <section className="panel"><div className="panel-head"><div><h3>Repayment schedule</h3><p>Installments linked to approved loans and advances</p></div><Wallet size={18}/></div>
    <div className="table-wrap"><table><thead><tr><th>Period</th><th>Employee</th><th>Due</th><th>Status</th></tr></thead><tbody>{repayments.slice(0,12).map(x=><tr key={x.id}><td>{x.pay_period}</td><td>{employees.find(e=>e.id===x.employee_id)?.full_name||"Employee"}</td><td>{money(x.due_amount)}</td><td><span className={"tag "+(x.status==="deducted"?"good":"warn")}>{x.status}</span></td></tr>)}</tbody></table>{!repayments.length&&<div className="empty-inline">No repayment schedules yet.</div>}</div>
   </section>
  </div>
  <section className="panel table-panel"><div className="panel-head"><div><h3>All financial requests</h3><p>{rows.length} total requests across loans, advances and reimbursements</p></div></div>
   <div className="table-wrap"><table><thead><tr><th>Employee</th><th>Type</th><th>Request</th><th>Requested</th><th>Approved</th><th>Status</th></tr></thead><tbody>{rows.map(x=><tr key={x.id}><td><b>{employees.find(e=>e.id===x.employee_id)?.full_name||"Employee"}</b><small>{employees.find(e=>e.id===x.employee_id)?.employee_code||""}</small></td><td>{x.request_type.replace("_"," ")}</td><td>{x.title}<small>{x.reason||""}</small></td><td>{money(x.requested_amount)}</td><td>{x.approved_amount==null?"—":money(x.approved_amount)}</td><td><span className={"tag "+(["settled","approved"].includes(x.status)?"good":"warn")}>{x.status.replace("_"," ")}</span></td></tr>)}</tbody></table>{!rows.length&&<div className="empty-inline">No financial requests recorded.</div>}</div>
  </section>
  {rows.filter(x=>x.status==="pending").map(x=>{const v=review[x.id]||{amount:String(x.requested_amount),installments:"3",first_period:thisMonth(),note:""};return <section className="panel" key={x.id}><div className="panel-head"><div><h3>Review: {x.title}</h3><p>{employees.find(e=>e.id===x.employee_id)?.full_name||"Employee"} · {x.request_type.replace("_"," ")} · requested {money(x.requested_amount)}</p></div><span className="tag warn">Awaiting decision</span></div>
   <div className="form-grid"><label>Approved amount (Rs)<input type="number" min=".01" max={x.requested_amount} step=".01" value={v.amount} onChange={e=>setReview(o=>({...o,[x.id]:{...v,amount:e.target.value}}))}/></label>{x.request_type!=="reimbursement"&&<><label>Repayment instalments<input type="number" min="1" max="120" step="1" value={v.installments} onChange={e=>setReview(o=>({...o,[x.id]:{...v,installments:e.target.value}}))}/></label><label>First deduction month<input type="month" value={v.first_period} onChange={e=>setReview(o=>({...o,[x.id]:{...v,first_period:e.target.value}}))}/></label></>}</div>
   <label>Review note<input value={v.note} onChange={e=>setReview(o=>({...o,[x.id]:{...v,note:e.target.value}}))} placeholder="Optional approval or rejection note"/></label>
   <div className="heading-actions"><button className="outline" disabled={busy} onClick={()=>decide(x.id,"rejected")}><X size={15}/> Reject</button><button className="primary" disabled={busy} onClick={()=>decide(x.id,"approved")}><Check size={15}/> Approve request</button></div>
  </section>})}
 </div>;
}
