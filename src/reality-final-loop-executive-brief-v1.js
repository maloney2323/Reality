// Reality executive operational readout of the EXISTING Final Loop Engine.
// This is a view for the owner and CEO-like prioritization, not a replacement
// for a separately installed CEO implementation or a second control plane.
// No model output, future prediction, or role recommendation can grant authority.
import {projectGuardedUniverseExperience} from './reality-final-loop-universe-feedback-v1.js';
import {summarizeVerifiedEffectExperience} from './reality-universe-cognition-v0.1.js';
export const REALITY_FINAL_LOOP_EXECUTIVE_BRIEF_VERSION=
 'reality-final-loop-executive-brief-v1';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const WORK=/^work:[a-f0-9]{32}$/;
const STATES=new Set(['ADVANCE','RECOVER','REFRESH','SUSPEND','SETTLE']);
const priority=Object.freeze({
 SUSPEND:0,REFRESH:1,RECOVER:2,SETTLE:3,ADVANCE:4
});
const wrap=(status,fields={})=>Object.freeze({
 schema:REALITY_FINAL_LOOP_EXECUTIVE_BRIEF_VERSION,
 status,...fields,
 read_only:true,model_prediction_is_not_authority:true,
 decision_support_only:true,execution_authorized:false,
 new_job_admitted:false,owner_approval_recorded:false,
 installer_authorized:false,original_job_completed:false,
 shift_completed:false,production_changed:false
});
export function projectRealityFinalLoopExecutiveBrief({
 timeHorizon,supervisor=null,sharedContinuityGuard=null,universeFeedback=null,customerMission=null
}={}){
 if(timeHorizon?.schema!=='reality-final-loop-time-horizon-v1'||
    timeHorizon.status!=='FINAL_LOOP_TIME_HORIZONS_PROJECTED_READ_ONLY'||
    timeHorizon.execution_authorized!==false||
    timeHorizon.installation_authorized!==false||
    timeHorizon.original_job_completed!==false||
    timeHorizon.shift_completed!==false||
    timeHorizon.future?.status!==
     'GOVERNED_PREPARATIONS_NOT_AUTHORIZED_EXECUTION'||
    !Array.isArray(timeHorizon.future.preparations)||
    !Array.isArray(timeHorizon.present?.obligations)||
    !UUID.test(timeHorizon.present.owner_id||'')||
    !UUID.test(timeHorizon.present.shift_id||''))
  return wrap('EXECUTIVE_FINAL_LOOP_EVIDENCE_NOT_CONNECTED');
 const p=timeHorizon.present;
 const mission=customerMission?.owner_id===p.owner_id&&
  customerMission.status==='OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY'&&
  customerMission.execution_authorized===false&&customerMission.goal_mutation_authorized===false&&
  customerMission.goal_outcome_verified===false&&customerMission.mission?.user_confirmed===true?
  customerMission.mission:null;

 if(sharedContinuityGuard!==null){
  const g=sharedContinuityGuard;
  if(g.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
     g.read_only!==true||g.execution_authorized!==false||
     g.transition_committed!==false||g.original_job_completed!==false||
     g.owner_id!==p.owner_id||g.shift_id!==p.shift_id||
     g.continuity_root_id!==p.continuity_root_id||
     g.continuity_head_sha256!==p.continuity_head_sha256||
     g.revision!==p.revision||
     !/^sha256:[a-f0-9]{64}$/.test(g.observation_sha256||'')||
     !Array.isArray(g.handoffs)||
     g.handoffs.length!==p.obligations.length||
     p.obligations.some(o=>g.handoffs.filter(h=>
       h.source_ref===o.source_ref&&
       h.original_work_id===o.original_work_id&&
       h.continuity_identity_verified===true&&
       h.execution_authorized===false).length!==1))
    return wrap('EXECUTIVE_SHARED_CONTINUITY_VERIFIER_DRIFT_FENCED');
 }

 const allowedSupervisor=supervisor===null||(
  supervisor.version==='reality-automatic-shift-supervisor-v1'&&
  supervisor.status==='AUTOMATIC_SOURCE_TRIAGE_RECONCILED_NO_NEW_AUTHORITY'&&
  supervisor.owner_id===p.owner_id&&supervisor.shift_id===p.shift_id&&
  supervisor.read_only===true&&
  supervisor.install_approval_authorized_by_triage===false&&
  supervisor.shift_completed_by_triage===false&&
  supervisor.production_changed===false&&
  Array.isArray(supervisor.jobs)&&supervisor.jobs.length<=4
 );
 if(!allowedSupervisor)
  return wrap('EXECUTIVE_SUPERVISOR_SCOPE_CONTRADICTS_FINAL_LOOP');
 const sources=new Set(),items=[],terminal=new Set();
 for(const item of p.obligations){
  if(!STATES.has(item?.decision)||
     typeof item?.source_ref!=='string'||sources.has(item.source_ref)||
     item.action_executed!==false||
     item.settlement_committed!==false||
     (item.native_next_governed_action!==null&&
      item.native_next_governed_action!==undefined&&
      !/^[A-Z][A-Z0-9_]{6,130}$/.test(item.native_next_governed_action))||
     typeof item?.next_governed_action!=='string'||
     item.next_governed_action.length>140)
   return wrap('EXECUTIVE_FINAL_LOOP_OBLIGATION_UNVERIFIED');
  sources.add(item.source_ref);
  // A source-only observation cannot be recast as an executable original.
  if(item.original_work_id!==null&&!WORK.test(item.original_work_id))
   return wrap('EXECUTIVE_ORIGINAL_IDENTITY_UNVERIFIED');
  if(supervisor!==null&&!supervisor.jobs.some(s=>
    s.source_ref===item.source_ref&&
    (s.original_work_id||null)===(item.original_work_id||null)&&
    s.creates_job===false&&s.approved_installation===false))
   return wrap('EXECUTIVE_SUPERVISOR_SOURCE_MISMATCH');
  const proof=sharedContinuityGuard?.handoffs.find(h=>h.source_ref===item.source_ref&&h.original_work_id===item.original_work_id);
  if(proof?.universe_return_verified===true){
   if(item.original_work_id===null||proof.independent_original_outcome_verified!==true||proof.qualifier_digest_verified!==true)
    return wrap('EXECUTIVE_SHARED_CONTINUITY_VERIFIER_DRIFT_FENCED');
   terminal.add(item.source_ref);
  }
  const review=item.required_capability_review;
  if((item.next_governed_action==='QUALIFY_MISSING_CAPABILITY_WITH_EXISTING_GOVERNED_ENGINE'||
      item.reason==='CAPACITY_GAP_INDEPENDENTLY_PROVEN'||review!==undefined||item.implementation_absence_proven!==undefined||
      item.capability_development_authorized!==undefined)&&
     (review!=='REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD'||item.decision!=='RECOVER'||
      item.original_work_id===null||item.next_governed_action!=='QUALIFY_MISSING_CAPABILITY_WITH_EXISTING_GOVERNED_ENGINE'||
      item.reason!=='CAPACITY_GAP_INDEPENDENTLY_PROVEN'||
      item.implementation_absence_proven!==false||item.capability_development_authorized!==false))
   return wrap('EXECUTIVE_FINAL_LOOP_OBLIGATION_UNVERIFIED');
  items.push(Object.freeze({
   source_ref:item.source_ref,original_work_id:item.original_work_id,
   source_phase:item.source_phase??null,
   native_next_governed_action:item.native_next_governed_action??null,
   native_next_action_is_diagnostic_only:true,
   priority_band:priority[item.decision],
   engine_decision:item.decision,
   settlement_disposition:item.settlement_disposition??null,
   qualification_disposition:item.qualification_verdict?.disposition??null,
   dispatch_claim_required:true,
   original_admission_pending:item.source_admission_verified===false,
   required_next_evidence_action:item.next_governed_action,
   ...(review?{required_capability_review:'REUSE_CONNECT_ACTIVATE_OR_REPAIR_BEFORE_BUILD',
    implementation_absence_proven:false,capability_development_authorized:false}:{}),
   independent_original_acceptance_pending:
    item.source_admission_verified===false||
    p.status==='CURRENT_VERIFIED_SHIFT_ACCEPTANCE_PENDING',
   status:'RECOMMENDED_ATTENTION_NOT_AUTHORIZED_EXECUTION',
   approval_granted:false,execution_authorized:false
  }));
 }
 if(timeHorizon.future.preparations.length!==items.length)
  return wrap('EXECUTIVE_FUTURE_SCOPE_CONTRADICTS_PRESENT');
 const futureSources=new Set();
 for(const future of timeHorizon.future.preparations){
  if(futureSources.has(future?.source_ref)||future?.automatically_executable!==false||
     future?.expected_outcome_verified!==false||
     !items.some(x=>x.source_ref===future.source_ref&&
      x.original_work_id===future.original_work_id&&
      x.engine_decision===future.basis_decision&&
      x.required_next_evidence_action===future.proposed_next_action&&
      x.required_capability_review===future.required_capability_review&&
      x.implementation_absence_proven===future.implementation_absence_proven&&
      x.capability_development_authorized===future.capability_development_authorized))
   return wrap('EXECUTIVE_PREDICTION_CANNOT_AUTHORIZE_NEW_WORK');
  futureSources.add(future.source_ref);
 }
 const actionable=items.filter(item=>!terminal.has(item.source_ref));
 actionable.sort((a,b)=>a.priority_band-b.priority_band||
  a.source_ref.localeCompare(b.source_ref));
 const primary=actionable[0]||null;
 // Keep urgent recovery attention separate from evidence of eligibility for
 // an atomic claim. Do not turn executive ranking into a scheduler or claim.
 const candidates=sharedContinuityGuard===null?[]:actionable.filter(x=>
  x.engine_decision==='ADVANCE'&&x.qualification_disposition==='ELIGIBLE_FOR_ATOMIC_CLAIM'&&
  x.settlement_disposition===null&&!x.original_admission_pending&&
  !x.independent_original_acceptance_pending&&sharedContinuityGuard.handoffs.some(h=>
   h.source_ref===x.source_ref&&h.original_work_id===x.original_work_id&&
   h.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&
   h.independent_original_outcome_verified===false&&h.execution_authorized===false));
 const experience=projectGuardedUniverseExperience({ownerId:p.owner_id,feedback:universeFeedback,guard:sharedContinuityGuard});
 const past=timeHorizon.past;
 return wrap('EXECUTIVE_SIGNED_SHIFT_PRIORITIES_READY',{
  owner_id:p.owner_id,shift_id:p.shift_id,
  continuity_root_id:p.continuity_root_id,continuity_head_sha256:p.continuity_head_sha256,
  continuity_revision:p.revision,
  priority_count:actionable.length,
  priority_items:Object.freeze(actionable),
  verified_terminal_excluded_count:terminal.size,
  primary_attention:primary,
  atomic_claim_candidates:Object.freeze(candidates),
  dependency_and_current_authority_recheck_required:true,
  candidates_are_not_dispatch_authority:true,
  universe_verified_experience:experience,
  customer_mission:mission,
  mission_alignment_status:mission?'REQUIRES_SOURCE_BOUND_INDEPENDENT_GOAL_OUTCOME_COMPARISON':'NO_CONFIRMED_MISSION_EVIDENCE_AVAILABLE',
  mission_outcome_verified:false,
  mission_can_change_dispatch_authority:false,
  past_independent_receipt_count:
   past?.status==='INDEPENDENT_PAST_VERIFIED'?
    past.independently_verified_full_loop_receipts:null,
  historical_receipt_proof_available:
   past?.status==='INDEPENDENT_PAST_VERIFIED',
  future_preparation_count:timeHorizon.future.preparations.length,
  actionable_future_preparation_count:actionable.length,
  priority_native_diagnostic:primary?.native_next_governed_action||null,
  priority_native_diagnostic_authorizes_nothing:true,
  existing_supervisor_cross_checked:supervisor!==null,
  shared_continuity_guard_crosschecked:sharedContinuityGuard!==null,
  next_executive_message:primary===null?
   'No independently eligible active original in this readback.':
   primary.original_admission_pending?
    'Source needs independent original-job admission before any customer-goal acceptance or execution.':
   primary.independent_original_acceptance_pending?
    'Original customer-goal acceptance needs independent verification before execution.':
   primary.engine_decision==='SUSPEND'?
    'One original remains suspended. Reconcile its independent blocker before authorizing effects.':
   primary.engine_decision==='REFRESH'?
    'Source or proof is stale. Reobserve this original before any governed transition.':
   primary.engine_decision==='RECOVER'?
    'An independently attested recovery candidate needs exact governed scope.':
   primary.engine_decision==='SETTLE'?
    'An independently verified settlement request still needs durable atomic readback.':
   'One exact original is eligible for a separately authorized governed continuation.'
 });
}

export function projectExecutiveDeadlineOversight({readback,timeHorizon,ownerId,shiftId}={}){
 const p=timeHorizon?.present;
 const base={read_only:true,execution_authorized:false,retry_authorized:false};
 const empty=(status)=>Object.freeze({status,coverage_complete:false,expectations:Object.freeze([]),...base});
 if(!UUID.test(ownerId??'')||!UUID.test(shiftId??'')||p?.owner_id!==ownerId||p?.shift_id!==shiftId||
    !Array.isArray(p?.obligations)||readback?.owner_id!==ownerId||readback?.shift_id!==shiftId||
    readback.status!=='PPF_EXPECTATION_DEADLINES_READ_ONLY'||readback.read_only!==true||
    readback.execution_authorized!==false||!Array.isArray(readback.expectations)||readback.expectations.length>16)
  return empty('EXECUTIVE_DEADLINE_EVIDENCE_UNAVAILABLE');
 const rows=[];
 let complete=readback.coverage_complete===true;
 const businessKind='OWNER_CONFIRMED_BUSINESS_DEADLINE';
 for(const w of readback.expectations){
  const business=w?.checkpoint_kind===businessKind;
  const verified=w?.status==='INDEPENDENT_OUTCOME_VERIFIED';
  const expectedStatus=business?
   (w.checkpoint_due?'DEADLINE_DUE_OUTCOME_UNVERIFIED':'BUSINESS_DEADLINE_NOT_DUE'):
   (w?.checkpoint_due?'CHECKPOINT_DUE_OUTCOME_UNVERIFIED':'CHECKPOINT_NOT_DUE');
  if(!w||w.execution_authorized!==false||w.retry_authorized!==false||w.non_occurrence_verified!==false||
     (!verified&&w.status!=='INDEPENDENT_VERIFIER_UNAVAILABLE'&&w.status!==expectedStatus)||
     !Number.isFinite(Date.parse(w.due_at))||typeof w.checkpoint_due!=='boolean'||
     !Number.isSafeInteger(w.continuity_revision)||w.continuity_revision<1||
     !/^sha256:[a-f0-9]{64}$/.test(w.continuity_head_sha256||'')||w.continuity_root_id!==p.continuity_root_id||
     (w.receipt_sha256!==null&&!/^sha256:[a-f0-9]{64}$/.test(w.receipt_sha256||'')))
   return empty('EXECUTIVE_DEADLINE_EVIDENCE_UNAVAILABLE');
  if(!p.obligations.some(o=>o.original_work_id===w.original_work_id&&o.source_ref===w.source_ref)){complete=false;continue;}
  const times=['actual_event_at','provider_observed_at','independent_verification_recorded_at',
   'understanding_asserted_at','checkpoint_observed_at'];
  if(times.some(key=>w[key]!=null&&(typeof w[key]!=='string'||!Number.isFinite(Date.parse(w[key]))))||
     (business?(
      w.business_deadline_status!==businessKind||w.expected_business_completion_at!==w.due_at||
      typeof w.due_at!=='string'||!UUID.test(w.expectation_id??'')||
      !/^sha256:[a-f0-9]{64}$/.test(w.expectation_receipt_sha256??'')||
      (!verified&&times.slice(0,4).some(key=>w[key]!=null))||
      (w.receipt_sha256===null?(w.recorded_observation_status!=null||w.checkpoint_observed_at!=null):
       (!['INDEPENDENT_VERIFIER_UNAVAILABLE','INDEPENDENT_OUTCOME_VERIFIED','DEADLINE_DUE_OUTCOME_UNVERIFIED'].includes(w.recorded_observation_status)||w.checkpoint_observed_at==null))
     ):(
     (w.checkpoint_kind!=null&&w.checkpoint_kind!=='SIGNED_ATTEMPT_LEASE_CHECKPOINT')||
     w.expected_business_completion_at!=null||
     (w.business_deadline_status!=null&&w.business_deadline_status!=='BUSINESS_DEADLINE_UNESTABLISHED'))))
   return empty('EXECUTIVE_DEADLINE_EVIDENCE_UNAVAILABLE');
  const chronology=Object.freeze(Object.fromEntries(times.map(key=>[key,w[key]??null])));
  const current=w.continuity_revision===p.revision&&w.continuity_head_sha256===p.continuity_head_sha256;
  if(business){
   if(!current){complete=false;continue;}
   // Provider observation and verification do not establish when the effect occurred.
   const timing=chronology.actual_event_at===null?'UNKNOWN':
    Date.parse(chronology.actual_event_at)<=Date.parse(w.due_at)?'ON_TIME':'LATE';
   rows.push(Object.freeze({original_work_id:w.original_work_id,source_ref:w.source_ref,
    checkpoint_kind:businessKind,checkpoint_at:w.due_at,checkpoint_due:w.checkpoint_due,
    expectation_id:w.expectation_id,expectation_receipt_sha256:w.expectation_receipt_sha256,
    expected_business_completion_at:w.due_at,business_deadline_status:businessKind,
    completion_timing:timing,status:w.status,chronology,observation_receipt_sha256:w.receipt_sha256,
    recorded_observation_status:w.recorded_observation_status??null,expectation_basis_current:true,
    requires_current_evidence_recheck:!verified&&(w.checkpoint_due||w.status==='INDEPENDENT_VERIFIER_UNAVAILABLE'),
    non_occurrence_verified:false,...base}));
   continue;
  }
  rows.push(Object.freeze({original_work_id:w.original_work_id,source_ref:w.source_ref,checkpoint_at:w.due_at,
   checkpoint_kind:'SIGNED_ATTEMPT_LEASE_CHECKPOINT',expected_business_completion_at:null,
   business_deadline_status:'BUSINESS_DEADLINE_UNESTABLISHED',chronology,
   status:w.status,checkpoint_due:w.checkpoint_due,observation_receipt_sha256:w.receipt_sha256,
   expectation_basis_current:current,requires_current_evidence_recheck:!current&&w.status!=='INDEPENDENT_OUTCOME_VERIFIED',
   non_occurrence_verified:false,...base}));
 }
 return Object.freeze({status:'EXECUTIVE_DEADLINE_OVERSIGHT_READ_ONLY',coverage_complete:complete,
  expectations:Object.freeze(rows),...base});
}

// Preserve what was knowable at the original checkpoint separately from
// the current verifier state. Only the exact current business expectation
// can contribute a prior observation; a worker lease is not a deadline.
function priorBusinessCheckpoint(x){
 const observed=x.chronology?.checkpoint_observed_at;
 const expected=x.expected_business_completion_at;
 if(x.checkpoint_kind!=='OWNER_CONFIRMED_BUSINESS_DEADLINE'||x.expectation_basis_current!==true||
    !/^sha256:[a-f0-9]{64}$/.test(x.observation_receipt_sha256??'')||
    !['INDEPENDENT_VERIFIER_UNAVAILABLE','DEADLINE_DUE_OUTCOME_UNVERIFIED','INDEPENDENT_OUTCOME_VERIFIED'].includes(x.recorded_observation_status)||
    typeof observed!=='string'||typeof expected!=='string'||
    !Number.isFinite(Date.parse(observed))||!Number.isFinite(Date.parse(expected))||
    Date.parse(observed)<Date.parse(expected))return null;
 return Object.freeze({status:x.recorded_observation_status,observed_at:observed});
}

// Contextual attention only. The existing canonical ordering, queue, signed
// claims, and verifier results are deliberately not modified by this review.
export async function assessExecutiveAttention({
 executive, timeHorizon, review
}={}){
 const p=timeHorizon?.present;
 const rows=executive?.priority_items;
 const mission=executive?.customer_mission;
 if(typeof review!=='function'||executive?.status!=='EXECUTIVE_SIGNED_SHIFT_PRIORITIES_READY'||
    executive.decision_support_only!==true||executive.execution_authorized!==false||
    executive.shared_continuity_guard_crosschecked!==true||
    executive.owner_id!==p?.owner_id||executive.shift_id!==p?.shift_id||
    !UUID.test(p.continuity_root_id||'')||executive.continuity_root_id!==p.continuity_root_id||
    executive.continuity_head_sha256!==p.continuity_head_sha256||executive.continuity_revision!==p.revision||
    !/^sha256:[a-f0-9]{64}$/.test(p.continuity_head_sha256||'')||
    !Number.isSafeInteger(p.revision)||p.revision<1||
    mission?.user_confirmed!==true||typeof mission.title!=='string'||
    !mission.title.trim()||mission.title.length>700||
    !Number.isSafeInteger(mission.goal_revision)||mission.goal_revision<1||
    !Array.isArray(rows)||rows.length<1||rows.length>4||
    !Array.isArray(p.obligations)||!Array.isArray(timeHorizon.future?.preparations)) return null;
 // Pass only a bounded decision context. No raw provider payloads, grant
 // material, owner identifiers, private links or receipt identifiers.
 const deadlines=executive.deadline_oversight;
 const deadlineReadValid=deadlines?.status==='EXECUTIVE_DEADLINE_OVERSIGHT_READ_ONLY'&&
  Array.isArray(deadlines.expectations);
 const deadlineCoverage=deadlineReadValid?(deadlines.coverage_complete===true?'COMPLETE':'PARTIAL'):
  (deadlines?'UNAVAILABLE':'NOT_REQUESTED');
 const seenSources=new Set();
 const choices=rows.map((row,i)=>{
  if(seenSources.has(row.source_ref))return null;
  seenSources.add(row.source_ref);
  const o=p.obligations.find(x=>x.source_ref===row.source_ref&&x.original_work_id===row.original_work_id);
  const f=timeHorizon.future.preparations.find(x=>x.source_ref===row.source_ref&&x.original_work_id===row.original_work_id);
  if(!o||!f||row.execution_authorized!==false||row.approval_granted!==false||
     f.automatically_executable!==false||f.expected_outcome_verified!==false||
     f.proposed_next_action!==row.required_next_evidence_action||
     o.decision!==row.engine_decision||
     (o.settlement_disposition??null)!==(f.settlement_disposition??null)||
     (o.settlement_disposition??null)!==(row.settlement_disposition??null)||
     (o.qualification_verdict?.disposition??null)!==(f.qualification_disposition??null)||
     (o.qualification_verdict?.disposition??null)!==(row.qualification_disposition??null))return null;
  const checkpoints=deadlineReadValid?
   deadlines.expectations.filter(x=>x.original_work_id===row.original_work_id&&x.source_ref===row.source_ref):null;
  return Object.freeze({id:'w'+(i+1),current_state:o.decision,
   ...(checkpoints!==null?{expectation_checkpoints:checkpoints.map(x=>Object.freeze({status:x.status,
    checkpoint_kind:x.checkpoint_kind,expected_business_completion_at:x.expected_business_completion_at,
    completion_timing:x.completion_timing??'UNKNOWN',requires_current_evidence_recheck:x.requires_current_evidence_recheck,
    checkpoint_due:x.checkpoint_due,expectation_basis_current:x.expectation_basis_current,
    ...(x.checkpoint_kind==='OWNER_CONFIRMED_BUSINESS_DEADLINE'?
     {prior_observation:priorBusinessCheckpoint(x)}:{}),
    non_occurrence_verified:false}))}:{}),
   // Carry established distinctions that influence priority, without
   // converting qualification or an unresolved effect into permission.
   original_admission:p.status==='CURRENT_SHIFT_HAS_NO_ADMITTED_ORIGINAL_DECISIONS'||o.source_admission_verified===false?
    'NOT_ADMITTED':o.source_admission_verified===true?'ADMITTED':'UNESTABLISHED',
   effect_verification:o.settlement_disposition??null,
   qualification:o.qualification_verdict?.disposition??null,
   reason:o.reason??null,required_evidence_action:row.required_next_evidence_action,
   independent_acceptance_pending:row.independent_original_acceptance_pending});
 });
 if(choices.some(x=>x===null))return null;
 // Do not spend a model call on routine single-item readback. A current
 // business expectation that needs reconsideration is not routine.
 if(choices.length===1&&!choices[0].expectation_checkpoints?.some(x=>
    x.checkpoint_kind==='OWNER_CONFIRMED_BUSINESS_DEADLINE'&&x.expectation_basis_current===true&&
    x.requires_current_evidence_recheck===true))return null;
 const past=executive.universe_verified_experience;
 const guardedHistory=past?.status==='GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY'&&
  Array.isArray(past.verified_experiences)&&past.verified_experiences.length<=8&&
  past.execution_authorized===false?past.verified_experiences:null;
 const effects=guardedHistory?.map(summarizeVerifiedEffectExperience).filter(Boolean)
  .sort((a,b)=>Date.parse(b.known_at)-Date.parse(a.known_at)).slice(0,4)??null;
 const context=Object.freeze({objective:mission.title,
  past:Object.freeze({independent_shift_settlements:guardedHistory?.length??null,
   verified_operational_comparisons:effects===null?null:Object.freeze(effects)}),
  present:Object.freeze({choices:Object.freeze(choices),deadline_evidence_coverage:deadlineCoverage,
   staffing_and_cost_evidence:'UNAVAILABLE_IN_THIS_VIEW'}),
  future:Object.freeze({independent_outcome_required:true,projections_are_not_outcomes:true})});
 try{
  const r=await review(context);
  if(!r||Object.keys(r).sort().join()!=='choice,reason'||
     typeof r.reason!=='string'||!r.reason.trim()||r.reason.length>=280) return null;
  const i=choices.findIndex(c=>c.id===r.choice);
  if(i<0&&r.choice!=='defer')return null;
  const selected=rows[i]??null;
  return Object.freeze({
   status:selected?'EXECUTIVE_ATTENTION_SUGGESTED_PROVISIONALLY':'EXECUTIVE_ATTENTION_DEFERRED',
   continuity_head_sha256:p.continuity_head_sha256,continuity_revision:p.revision,
   mission_revision:mission.goal_revision,
   source_ref:selected?.source_ref??null,original_work_id:selected?.original_work_id??null,
   // Resolve the action locally, never from the model's response.
   next_evidence_action:selected?.required_next_evidence_action??null,
   reason:r.reason.trim(),read_only:true,independent_verification:false,
   execution_authorized:false,original_job_completed:false
  });
 }catch{return null;}
}

// Advice is a snapshot, not an authorization. Never use an LLM to decide
// whether a different mission was actually confirmed by the owner.
export async function checkExecutiveAdviceBasis({executive,guard,reread}={}){
 const result=status=>Object.freeze({status,advice_current:status==='ADVICE_BASIS_RECHECKED',
  read_only:true,execution_authorized:false,goal_mutation_authorized:false});
 const unknown=()=>result('ADVICE_BASIS_UNAVAILABLE');
 let timer;
 try{
  const fresh=await Promise.race([reread(),new Promise(resolve=>{timer=setTimeout(resolve,1500)})]);
  const evidence=fresh?.missionEvidence;
  const before=executive.customer_mission,after=evidence?.mission;
  if(evidence?.status!=='OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY'||evidence.owner_id!==executive.owner_id||
     evidence.execution_authorized!==false||evidence.goal_mutation_authorized!==false||
     evidence.goal_outcome_verified!==false||![before,after].every(m=>m?.user_confirmed===true&&
      Number.isSafeInteger(m.goal_revision)&&m.goal_revision>0&&
      ['title','source_ref','goal_id','goal_transition_receipt_id'].every(k=>typeof m[k]==='string'&&m[k].trim())))
   return unknown();
  if(after.goal_revision<before.goal_revision)return unknown();
  const newReceipt=after.goal_transition_receipt_id!==before.goal_transition_receipt_id;
  if(newReceipt&&after.goal_revision>before.goal_revision)return result('OWNER_MISSION_REVISED');
  if(newReceipt||after.goal_id!==before.goal_id||after.title!==before.title||after.source_ref!==before.source_ref)
   return result('MISSION_RECORD_CONFLICT');
  if(after.goal_revision!==before.goal_revision)return result('MISSION_HISTORY_CHANGED');
  const current=fresh.guard;
  if(![guard,current].every(g=>g?.status==='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'&&
    g.owner_id===executive.owner_id&&g.shift_id===executive.shift_id&&
    /^sha256:[0-9a-f]{64}$/.test(g.observation_sha256??'')))return unknown();
  if(current.observation_sha256!==guard.observation_sha256||current.revision!==executive.continuity_revision||
     current.continuity_root_id!==executive.continuity_root_id||
     current.continuity_head_sha256!==executive.continuity_head_sha256)return result('WORK_EVIDENCE_CHANGED');
  // Compare only canonical projections, not raw provider objects.
  if(executive.deadline_oversight||fresh.deadlines){
   if(![executive.deadline_oversight,fresh.deadlines].every(d=>d?.status==='EXECUTIVE_DEADLINE_OVERSIGHT_READ_ONLY'))
    return unknown();
   if(JSON.stringify(executive.deadline_oversight)!==JSON.stringify(fresh.deadlines))return result('DEADLINE_EVIDENCE_CHANGED');
  }
  return result('ADVICE_BASIS_RECHECKED');
 }catch{return unknown()}finally{clearTimeout(timer)}
}

// Reconsider once when only deadline evidence changes during the review.
// A changed goal/Continuity record needs a fresh owner view, not a patch.
export async function reviewCurrentExecutiveAttention({executive,timeHorizon,guard,review,reread}={}){
 const assess=(e,h)=>assessExecutiveAttention({executive:e,timeHorizon:h,review});
 const advice=await assess(executive,timeHorizon);
 if(!advice)return null;
 let fresh;
 const basis=await checkExecutiveAdviceBasis({executive,guard,reread:async()=>{fresh=await reread();return fresh;}});
 if(basis.status!=='DEADLINE_EVIDENCE_CHANGED')
  return Object.freeze({basis,advice:basis.advice_current?advice:null});
 const deadlines=fresh.deadlines;
 const updated=Object.freeze({...executive,deadline_oversight:deadlines});
 const horizon=Object.freeze({...timeHorizon,deadline_oversight:deadlines});
 const next=await assess(updated,horizon);
 if(!next)return Object.freeze({basis,advice:null});
 const last=await checkExecutiveAdviceBasis({executive:updated,guard,reread});
 if(!last.advice_current)return Object.freeze({basis:last,advice:null});
 return Object.freeze({basis:last,advice:next,deadlines,reconsidered:true});
}
