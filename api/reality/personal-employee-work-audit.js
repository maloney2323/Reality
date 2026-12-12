// Owner-clicked employee RESPONSIBILITY audit in the existing isolated Reality.
// Reuses live source Work Center, signed scheduled source qualification and the
// existing independent capability audit. Does not start or authorize work.
import {privateChatConfig,authenticatedChatSession,assertSameOrigin}
 from '../../src/reality-private-chat-auth-v0.1.js';
import {buildRealityWorkCatalog}
 from '../../src/reality-work-catalog-v0.1.js';
import {buildRealityWorkdayOpportunityBrief}
 from '../../src/reality-workday-opportunity-brief-v1.js';
import {buildRealityNamedEmployeeRoster}
 from '../../src/reality-employee-identity-roster-v1.js';
import {buildEmployeeResponsibilityAudit}
 from '../../src/reality-employee-responsibility-audit-v1.js';
import {discoverGovernedCapabilityAudit,saveGovernedCapabilityAudit}
 from '../../src/reality-customer-capability-discovery-audit-v1.js';
import {shiftDatabase,shiftRpc}
 from '../../src/reality-governed-shift-boundary-v1.js';
import {readOwnerTimeHorizonEvidence}
 from './personal-time-horizon.js';
import {Universe} from '../../src/reality-universe-interface-v1.js';
const {projectRealityEmployeeTimeInquiryContext}=Universe;
export const maxDuration=120;
const SCOPES=new Set(['ALL','Avery','Riley','Quinn','Taylor',
 'Casey','Morgan','Jordan','Sage']);
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
export default async function handler(req,res){
 res.setHeader('Cache-Control','private, no-store');
 try{
  if(req.method!=='POST')
   return res.status(405).setHeader('Allow','POST').json({
    ok:false,error:'EMPLOYEE_AUDIT_POST_ONLY'});
  if(process.env.VERCEL_ENV!=='preview')
   return res.status(403).json({ok:false,error:'EMPLOYEE_AUDIT_PREVIEW_ONLY'});
  if(!req.headers?.origin)
   return res.status(403).json({ok:false,error:'EMPLOYEE_AUDIT_SAME_ORIGIN_REQUIRED'});
  assertSameOrigin(req);
  if(!String(req.headers?.['content-type']||'').includes('application/json'))
   return res.status(415).json({ok:false,error:'EMPLOYEE_AUDIT_JSON_REQUIRED'});
  if(Object.keys(req.query||{}).length||
   !req.body||typeof req.body!=='object'||Array.isArray(req.body)||
   Object.keys(req.body).sort().join(',')!=='employee_name,intent'||
   req.body.intent!=='AUDIT_EMPLOYEE_WEEK'||
   !SCOPES.has(req.body.employee_name))
   return res.status(400).json({
    ok:false,error:'EMPLOYEE_AUDIT_FIXED_OWNER_ROLE_REQUIRED',
    installation_authorized:false,production_changed:false});
  privateChatConfig();
  const session=await authenticatedChatSession(req,res);
  if(!session||!UUID.test(session.user_id))
   return res.status(401).json({ok:false,error:'CHAT_SIGN_IN_REQUIRED'});
  const db=shiftDatabase(process.env);
  if(db.url!==session.config?.url||
   db.project!=='hvkfreoagbrphwghjajw'||
   db.project!==process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
   throw Error('EMPLOYEE_AUDIT_ISOLATED_OWNER_DATABASE_MISMATCH');
  // Fresh catalog includes bounded GitHub issues, PRs and current CI signals.
  const [catalog,snapshotResult,timeEvidence,discoveryEvidence]=await Promise.all([
   buildRealityWorkCatalog(),
   shiftRpc(db,'reality_read_next_week_source_snapshot_v1',{})
    .catch(()=>null),
   readOwnerTimeHorizonEvidence({ownerId:session.user_id,db})
    .catch(()=>null),
   shiftRpc(db,'reality_read_owner_employee_discovery_v1',{
    p_owner_id:session.user_id
   }).catch(()=>null)
  ]);
  if(!catalog||!['OBSERVED','PARTIAL'].includes(catalog.status))
   throw Error('EMPLOYEE_AUDIT_LIVE_PROVIDER_CATALOG_UNVERIFIED');
  const brief=buildRealityWorkdayOpportunityBrief(catalog);
  const roster=buildRealityNamedEmployeeRoster(brief);
  let savedAudit=null;
  let capabilityAuditStatus='NOT_APPLICABLE_TO_SELECTED_ROLE';
  const needsCapabilityAudit=['ALL','Riley','Quinn','Taylor'].includes(
   req.body.employee_name);
  if(needsCapabilityAudit){
   try{
    const providerAudit=await discoverGovernedCapabilityAudit();
    savedAudit=await saveGovernedCapabilityAudit({
     report:providerAudit,ownerId:session.user_id,db
    });
    capabilityAuditStatus='INDEPENDENT_CAPABILITY_AUDIT_DURABLY_RECORDED';
   }catch{
    capabilityAuditStatus='CAPABILITY_AUDIT_PROVIDER_OR_RECEIPT_UNVERIFIED';
   }
  }
  const audit=buildEmployeeResponsibilityAudit({
   roster,snapshot:snapshotResult,employee:req.body.employee_name,
   capabilityAudit:savedAudit
  });
  let employee_time_inquiry_context=null;
  if(timeEvidence&&discoveryEvidence){
   try{
    const context=projectRealityEmployeeTimeInquiryContext({
     ownerId:session.user_id,roster,time:timeEvidence,
     discovery:discoveryEvidence
    });
    employee_time_inquiry_context={
     ...context,
     roles:context.roles.filter(x=>req.body.employee_name==='ALL'||
      x.employee_name===req.body.employee_name)
    };
   }catch{
    // An unverified owner/source is not an inquiry, assignment or job.
   }
  }
  // Only the existing service-role owner ledger can report questions
  // actually generated and investigations durably recorded by Reality.
  let employee_inquiry_receipts=null;
  try{
   const read=await shiftRpc(db,'reality_read_owner_employee_time_inquiries_v1',{
    p_owner_id:session.user_id
   });
   const allowed=new Map(roster.proposed_employees.map(x=>[
    x.display_name,x
   ]));
   if(read?.status==='OWNER_EMPLOYEE_INQUIRIES_READ_ONLY'&&
      read.owner_scope_verified===true&&read.read_only===true&&
      read.execution_authorized===false&&
      read.installation_authorized===false&&
      read.production_changed===false&&
      read.new_original_jobs_created===0&&
      read.qualified_executable_jobs===0&&
      Array.isArray(read.items)&&read.items.length<=80&&
      read.count===read.items.length&&
      read.items.every(x=>allowed.has(x.employee)&&
       /^sha256:[a-f0-9]{64}$/.test(x.evidence_sha256||'')&&
       /^sha256:[a-f0-9]{64}$/.test(x.source_proof_sha256||'')&&
       typeof x.question==='string'&&x.question.length>=15&&
       typeof x.investigation==='string'&&x.investigation.length>=20&&
       typeof x.next_proof==='string'&&x.next_proof.length>=15&&
       x.qualified_executable_job===false&&
       x.execution_authorized===false)){
    employee_inquiry_receipts={
     ...read,items:read.items.filter(x=>
      req.body.employee_name==='ALL'||x.employee===req.body.employee_name)
    };
   }
  }catch{}
  let employee_capability_investigations=null;
  // Reuse the same durable role schedule as the Capabilities section.
  // No shadow assignment queue or newly granted job permission is created.
  try{
   const read=await shiftRpc(db,'reality_read_owner_capability_employee_schedule_v1',{
    p_owner_id:session.user_id
   });
   const roles=new Map(roster.proposed_employees.map(x=>[x.function_id,x]));
   if(read?.status==='OWNER_CAPABILITY_EMPLOYEE_SCHEDULE_READ_ONLY'&&
      read.owner_id===session.user_id&&read.owner_scope_verified===true&&
      read.read_only===true&&
      read.new_original_jobs_created===0&&
      read.execution_authorized_by_schedule===false&&
      read.installation_authorized===false&&read.production_changed===false&&
      Array.isArray(read.items)&&read.items.length<=50&&
      read.count===read.items.length){
    const accepted=read.items.filter(x=>
      x.phase==='INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF'&&
      x.source_feed_fingerprint_unchanged===true&&
      /^\w[^<>]{2,180}$/.test(x.capability_key||'')&&
      /^[a-f0-9]{64}$/.test(x.evidence_fingerprint||'')&&
      roles.get(x.function_id)?.display_name===x.employee&&
      roles.get(x.reviewer_function_id)?.display_name===x.reviewer&&
      x.function_id!==x.reviewer_function_id&&
      x.estimate_is_model_provisional_only===true&&
      Number.isSafeInteger(x.estimate_minutes_low)&&
      Number.isSafeInteger(x.estimate_minutes_high)&&
      x.estimate_minutes_low>=15&&
      x.estimate_minutes_high<=2880&&
      x.estimate_minutes_low<=x.estimate_minutes_high&&
      x.execution_authorized_by_schedule===false&&
      x.original_job_created_by_schedule===false&&
      x.installation_authorized===false);
    employee_capability_investigations={
     status:'VERIFIED_EXISTING_EMPLOYEE_CAPABILITY_INQUIRY_SCHEDULE',
     read_only:true,execution_authorized:false,
     original_jobs_created:0,installation_authorized:false,
     items:accepted.filter(x=>req.body.employee_name==='ALL'||
      x.employee===req.body.employee_name)
    };
   }
  }catch{}
  return res.status(200).json({
   ok:true,...audit,
   employee_capability_investigations,
   employee_inquiry_receipts,
   employee_time_inquiry_context,
   universe_admission_inventory:timeEvidence?.universe_admission_inventory||null,
   employee_time_inquiry_status:employee_time_inquiry_context?.status||
    'TIME_EVIDENCE_OR_DISCOVERY_NOT_VERIFIED',
   fresh_catalog_observed_at:catalog.observed_at,
   fresh_catalog_status:catalog.status,
   source_coverage:catalog.source_coverage,
   capability_audit_status:capabilityAuditStatus,
   owner_scope_verified:true,
   source_check_executed:true,
   // These switches must NEVER be derived from a GitHub issue title.
   original_job_executed:false,installation_authorized:false,
   shift_started:false,production_changed:false
  });
 }catch(error){
  const code=String(error?.message||'');
  console.warn('EMPLOYEE_RESPONSIBILITY_AUDIT_UNAVAILABLE',
   /^EMPLOYEE_RESPONSIBILITY_AUDIT_[A-Z0-9_]+$/.test(code)?
    code:'PROVIDER_OR_OWNER_SOURCE_UNAVAILABLE');
  return res.status(error?.status||503).json({
   ok:false,error:'EMPLOYEE_AUDIT_SOURCE_OR_OWNER_PROOF_UNAVAILABLE',
   original_job_executed:false,installation_authorized:false,
   production_changed:false
  });
 }
}
