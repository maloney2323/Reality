import {resolvePrivateConversationDatabase} from '../../src/reality-private-chat-store-v0.1.js';
// One owner-scoped Past / Present / Future projection of Reality's EXISTING
// durable ledgers. This read cannot approve, create, dispatch or settle work.
import {privateChatConfig,authenticatedChatSession}
 from '../../src/reality-private-chat-auth-v0.1.js';
import {shiftRpc,assertShiftReadback}
 from '../../src/reality-governed-shift-boundary-v1.js';
import {Universe} from '../../src/reality-universe-interface-v1.js';
const {projectOwnerFinalLoopTimeReadback,projectFinalLoopOwnerReviewedRecoveryGuidance,
 projectFinalLoopOperationalIntelligence,
 validateUniverseAdmissionInventory}=Universe;
import {inspectFinalLoopGovernedEngineering}
 from '../../src/reality-final-loop-governed-engineering-v1.js';
import {isCanonicalConnectorSourceRef as isConnectorSource}
 from '../../src/reality-final-loop-canonical-handoff-v1.js';
import {finalLoopReturnConflict,validProviderTerminalHandoff} from '../../src/reality-final-loop-signed-worker-bridge-v1.js';
import {reviewCurrentExecutiveAttention,projectExecutiveDeadlineOversight} from '../../src/reality-final-loop-executive-brief-v1.js';
import {reviewExecutiveAttention} from '../../src/reality-model-gateway-v0.1.js';
import {projectOwnerUniverseTimeObservations}
 from '../../src/reality-ppf-deadline-delivery-adapter-v1.js';
export const maxDuration=18;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const SHA=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const evidenceFields=(object,keys)=>Object.freeze(Object.fromEntries(keys.map(key=>[key,object[key]])));
function checkedOwnerProviderReturn(g,scope,sourceProof){
 if(!isConnectorSource(g.source_ref)||!SHA.test(sourceProof||'')||
    !SHA.test(g.qualifier_receipt_sha256||'')||
    !validProviderTerminalHandoff({scope,shiftId:scope.shift_id,
     job:{original_kind:'REAL_REGISTERED_BUSINESS_ORIGINAL',original_work_id:g.original_work_id,
      source_ref:g.source_ref,source_proof_sha256:sourceProof},handoff:g}))return null;
 const p=g.provider_terminal_receipt;
 return Object.freeze({...evidenceFields(p,['status','receipt_sha256','read_only','execution_authorized',
  'original_job_completed','independent_original_outcome_verified','universe_return_verified','production_changed']),
  ...(p.receipt.ppf_effect_comparison?{ppf_effect_comparison:evidenceFields(p.receipt.ppf_effect_comparison,[
   'status','expectation_ref','decision_evidence_ref','expected_state','observed_state','expected_effect_count',
   'observed_effect_count','not_a_model_forecast','causal_influence_verified','execution_authorized'])}:{}),
  receipt:evidenceFields(p.receipt,['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
   'source_proof_sha256','receipt_id','universe_event_id','goal_event_id','acceptance_contract_sha256',
   'independent_verifier_worker_run_id','publisher_worker_run_id','verified_effect_count','acceptance_kind',
   'execution_authorized','production_changed'])});
}
const EMPLOYEES=new Set(['Avery','Riley','Quinn','Taylor','Casey',
 'Morgan','Jordan','Sage']);
const ACTIVE=new Set(['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK']);
const shiftStillActive=(s,now)=>ACTIVE.has(s.status)&&
 (s.planned_end_at==='infinity'||
  (Number.isFinite(Date.parse(s.planned_end_at||''))&&
   Date.parse(s.planned_end_at)>now));
const goodDate=value=>typeof value==='string'&&
 Number.isFinite(Date.parse(value));
// Carry only checked receipt fields, never a worker payload. Universe still
// reconciles these with the independent parent outcome and persisted delta.
function ownerReturnEvidence(g){
 const t=g.verified_terminal_return_application,l=g.verified_learning_application;
 if(t==null&&l==null)return {};
 const project=(x,keys)=>Object.freeze(Object.fromEntries([
  'status','owner_id','shift_id','continuity_root_id','continuity_head_sha256',
  'continuity_revision','original_work_id','source_ref','parent_settlement_receipt_id',
  'qualification_receipt_sha256','next_action','read_only','execution_authorized',...keys
 ].map(key=>[key,x[key]])));
 return {
  qualifier_receipt_sha256:g.qualifier_receipt_sha256,
  ...(t?{verified_terminal_return_application:project(t,[
   'universe_return_event_id','replay_authorized','production_changed'])}:{}),
  ...(l?{verified_learning_application:project(l,[
   'return_event_id','source_outcome_event_id','learning_delta_hash',
   'policy_mutation_authorized','capability_improvement_measured'])}:{})
 };
}
function pastReceiptProjection(value){
 if(value?.status!=='INDEPENDENT_FINAL_RECEIPT_READBACK'||
  value.does_not_authorize_actions!==true||
  !Array.isArray(value.receipts)||value.receipts.length>30||
  value.receipts.some(r=>
   r.status!=='FULL_LOOP_INDEPENDENTLY_VERIFIED'||
   !WORK.test(r.original_work_id||'')||
   !goodDate(r.verified_at)||
   !/^[a-f0-9]{64}$/.test(r.artifact_sha256||'')||
   !SHA.test(r.verifier_artifact_digest||'')||
   !UUID.test(r.settlement_event_id||'')||
   r.production_changed!==false||
   !Number.isSafeInteger(r.provider_run_id)||r.provider_run_id<1))
  return null;
 const latest=value.receipts.reduce((n,r)=>
  !n||Date.parse(r.verified_at)>Date.parse(n)?r.verified_at:n,null);
 return {status:'INDEPENDENT_HISTORY_VERIFIED',
  verified_final_loop_receipts:value.receipts.length,
  most_recent_verified_at:latest,
  receipt_scope:'INDEPENDENT_SETTLED_FULL_LOOP_ONLY',
  owner_can_review_at:'/value#results'};
}
function presentShiftProjection(value,now){
 let read;
 try{read=assertShiftReadback(value)}catch{return null}
 const active=read.shifts.filter(s=>shiftStillActive(s,now));
 return {status:'OWNER_SHIFT_HISTORY_READBACK_VERIFIED',
  active_shift_count:active.length,
  active_shift_status:active[0]?.status||null,
  latest_shift_status:read.shifts[0]?.status||null,
  last_five_shift_count:read.shifts.length,
  shift_history_is_not_active_execution:true,
  owner_can_review_at:'/shifts'};
}
function futureDiscoveryProjection(value,now){
 if(value?.status!=='OWNER_EMPLOYEE_DISCOVERY_SOURCE_INVENTORY'||
  !UUID.test(value.owner_id||'')||
  value.qualified_jobs!==0||value.shift_authorized!==false||
  value.installation_authorized!==false||value.production_changed!==false||
  !goodDate(value.checked_at)||
  !Array.isArray(value.roles)||value.roles.length!==8||
  new Set(value.roles.map(x=>x.employee)).size!==8||
  !value.roles.every(x=>EMPLOYEES.has(x.employee)&&
   ['CURRENT_PROOF_REQUIRED','HISTORICAL_SOURCES_REQUIRE_REFRESH',
    'NO_CONNECTED_ROLE_SOURCE_EVIDENCE'].includes(x.coverage_state)&&
   ['candidate_source_count','historical_source_count','settled_source_count']
    .every(k=>Number.isSafeInteger(x[k])&&x[k]>=0&&x[k]<=150)&&
   x.qualified_jobs===0&&x.execution_authorized===false)||
  !Array.isArray(value.items)||value.items.length>150||
  value.source_count!==value.items.length||
  !value.items.every(x=>
   EMPLOYEES.has(x.employee)&&
   ['GITHUB_ISSUE','GITHUB_PULL_REQUEST','MARKET_ASSESSMENT',
    'CAPABILITY_AUDIT','ROI_EVIDENCE_GAP'].includes(x.source_family)&&
   ['NEEDS_CURRENT_VALIDATION','HISTORICAL_REVALIDATION_REQUIRED',
    'SETTLED_NO_REPLAY'].includes(x.disposition)&&
   SHA.test(x.evidence_sha256||'')&&
   x.qualified_job===false&&x.execution_authorized===false))
  return null;
 const count=status=>value.items.filter(x=>x.disposition===status).length;
 const candidate=count('NEEDS_CURRENT_VALIDATION'),
  historical=count('HISTORICAL_REVALIDATION_REQUIRED'),
  settled=count('SETTLED_NO_REPLAY');
 if(candidate!==value.roles.reduce((sum,r)=>sum+r.candidate_source_count,0)||
  historical!==value.roles.reduce((sum,r)=>sum+r.historical_source_count,0)||
  settled!==value.roles.reduce((sum,r)=>sum+r.settled_source_count,0)||
  candidate+historical+settled!==value.items.length)
  return null;
 const elapsed=now-Date.parse(value.checked_at);
 return {status:'OWNER_DISCOVERY_OBSERVATIONS_VERIFIED',
  source_checked_at:value.checked_at,
  snapshot_stale:elapsed>12*60*60*1000||elapsed<(-5*60*1000),
  review_observations_needing_current_proof:candidate,
  historical_observations_needing_refresh:historical,
  settled_observations_not_to_replay:settled,
  employee_roles_with_source_lenses:
   value.roles.filter(r=>r.candidate_source_count+
    r.historical_source_count>0).length,
  employee_roles_total:8,qualified_executable_jobs:0,
  observations_are_not_authorized_work:true,
  owner_can_review_at:'/employees'};
}

// Shared owner-scoped readback for Home and employee inquiry context.
// This reads existing ledgers; it cannot qualify, approve, create or dispatch work.
export async function readOwnerTimeHorizonEvidence({
 ownerId,db,call=shiftRpc,now=Date.now(),env=process.env,onCore=null,executiveReview=null
}={}){
 if(!UUID.test(ownerId||'')||!db||!Number.isFinite(now))
  throw Error('REALITY_TIME_OWNER_READ_INPUT_UNVERIFIED');
  const checks=await Promise.allSettled([
   call(db,'reality_read_owner_final_receipts_v1',
    {p_owner_id:ownerId}),
   call(db,'reality_read_owner_employee_shifts_v1',
    {p_owner_id:ownerId}),
   call(db,'reality_read_owner_employee_discovery_v1',
    {p_owner_id:ownerId}),
   env.VERCEL_ENV==='preview'&&env.REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED==='true'?
    call(db,'reality_read_owner_universe_admission_inventory_v1',{p_owner_id:ownerId},{timeoutMs:3500}):null,
   Universe.readOwnerCustomerMission({ownerId,db,env}),
   readChatOwnerUniverseTimeObservations({ownerId,db,env,call,now})
  ]);
  const timeObservations=checks[5]?.status==='fulfilled'?checks[5].value:null;
  const customerMission=checks[4].status==='fulfilled'?checks[4].value:null;
  const past=checks[0].status==='fulfilled'?
   pastReceiptProjection(checks[0].value):null;
  const present=checks[1].status==='fulfilled'?
   presentShiftProjection(checks[1].value,now):null;
  const potential=checks[2].status==='fulfilled'&&
   checks[2].value?.owner_id===ownerId?
   futureDiscoveryProjection(checks[2].value,now):null;
  let universeAdmissionInventory=null;
  if(checks[3]?.status==='fulfilled'&&checks[3].value){
   try{universeAdmissionInventory=validateUniverseAdmissionInventory(checks[3].value,{ownerId});}
   catch{/* Missing or invalid evidence is not a zero backlog. */}
  }
  // Make the three independent temporal sources available before any
  // optional downstream Final Loop/CEO read. This is the same projection,
  // not a separate store or alternate source of truth.
  if(typeof onCore==='function')onCore(Object.freeze({
   ok:true,status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_id:ownerId,
   owner_scope_verified:true,read_only:true,checked_at:new Date(now).toISOString(),
   past:past||{status:'PAST_RECEIPTS_NOT_VERIFIED'},
   present:present||{status:'PRESENT_SHIFT_NOT_VERIFIED'},
   future:potential||{status:'FUTURE_DISCOVERY_NOT_VERIFIED'},
   universe_admission_inventory:universeAdmissionInventory,
   customer_mission:customerMission,
   universe_time_observations:timeObservations,
   detail_status:'OPTIONAL_FINAL_LOOP_DETAILS_NOT_YET_AVAILABLE',
   approved_new_work_by_read:false,shift_started_by_read:false,
   deployment_changed_by_read:false,billing_changed_by_read:false,
   new_jobs_created_by_read:0,verified_cash_savings_usd:null
  }));
  // Existing owner-visible Past / Present / Future remains sourced from
  // the original three readbacks. This optional FOURTH read is a strict
  // same-owner, same-active-shift Final Loop proof projection, not a new
  // customer job, active worker or CEO agent. It cannot change card counts.
  let finalLoopOwner={
   status:'FINAL_LOOP_OWNER_TIME_VIEW_NOT_ENABLED',
   read_only:true,owner_scope_verified:false,
   executive:null,time_horizon:null,
   original_job_completed:false,external_execution_authorized:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_OWNER_TIME_VIEW_ENABLED==='true'){
   try{
    const shifts=checks[1].status==='fulfilled'?
     assertShiftReadback(checks[1].value).shifts:[];
    const active=shifts.filter(s=>shiftStillActive(s,now));
    if(active.length!==1){
     finalLoopOwner={
      status:active.length===0?
       'FINAL_LOOP_NO_ACTIVE_SIGNED_OWNER_SHIFT':
       'FINAL_LOOP_MULTIPLE_ACTIVE_SHIFT_SCOPE_UNVERIFIED',
      read_only:true,owner_scope_verified:false,
      executive:null,time_horizon:null,
      original_job_completed:false,external_execution_authorized:false
     };
    }else{
     const proof=await call(db,
      'reality_read_current_final_loop_proof_envelope_v1',
      {p_shift_id:active[0].shift_id},{timeoutMs:6000});
     finalLoopOwner=projectOwnerFinalLoopTimeReadback({
      ownerId,shiftId:active[0].shift_id,
      expectedPlanFingerprint:active[0].plan_fingerprint,
      proof,independentHistory:past,now,customerMission
     });
    }
   }catch{
    finalLoopOwner={
     status:'FINAL_LOOP_CANONICAL_PROOF_READER_NOT_INSTALLED_OR_UNAVAILABLE',
     read_only:true,owner_scope_verified:false,
     executive:null,time_horizon:null,
     original_job_completed:false,external_execution_authorized:false
    };
   }
  }
  // Optional same-owner, same-frozen-shift source-plan readback.
  // Proposed eight-file scopes remain Present evidence obligations, NEVER
  // accepted originals, approved Future work or independently settled Past.
  let finalLoopSourcePlans={
   status:'FINAL_LOOP_SOURCE_PLAN_OWNER_VIEW_NOT_ENABLED',
   read_only:true,owner_scope_verified:false,
   plans:[],execution_authorized:false,child_originals_admitted:0,
   original_job_completed:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_OWNER_TIME_VIEW_ENABLED==='true'&&
     env.REALITY_FINAL_LOOP_PR_SOURCE_PLAN_OWNER_VIEW_ENABLED==='true'&&
     finalLoopOwner?.status==='FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'&&
     finalLoopOwner.owner_scope_verified===true){
   try{
    const p=await call(db,'reality_read_final_loop_pr_source_plans_v1',{
     p_shift_id:finalLoopOwner.shift_id
    },{timeoutMs:6000});
    const expected=finalLoopOwner.time_horizon?.present?.obligations||[];
    if(p?.schema==='reality-final-loop-pr-source-plans-readback-v1'&&
       p.status==='FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE'&&
       p.owner_id===ownerId&&
       p.shift_id===finalLoopOwner.shift_id&&
       p.plan_fingerprint===finalLoopOwner.time_horizon?.present?.plan_fingerprint&&
       p.read_only===true&&p.execution_authorized===false&&
       p.original_job_completed===false&&
       p.child_originals_admitted===0&&
       Array.isArray(p.plans)&&p.plans.length<=32&&
       p.plans.every(x=>
        expected.some(j=>j.source_ref===x.source_ref&&
         (j.original_work_id??null)===(x.parent_original_work_id??null))&&
        x.state==='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION'&&
        x.independent_source_review_verified===false&&
        x.owner_acceptance_verified===false&&
        x.child_originals_admitted===0&&
        /^sha256:[a-f0-9]{64}$/.test(x.source_manifest_sha256||'')&&
        /^[a-f0-9]{40}$/.test(x.source_head_sha||'')&&
        Number.isSafeInteger(x.file_count)&&x.file_count>=9&&x.file_count<=500&&
        Number.isSafeInteger(x.proposed_scope_count)&&
        x.proposed_scope_count>=2&&x.proposed_scope_count<=63)){
     finalLoopSourcePlans={
      status:'FINAL_LOOP_SAME_OWNER_PENDING_SOURCE_PLANS_VERIFIED_READ_ONLY',
      owner_id:ownerId,shift_id:p.shift_id,
      read_only:true,owner_scope_verified:true,
      plans:p.plans,
      execution_authorized:false,child_originals_admitted:0,
      original_job_completed:false
     };
    }
   }catch{
    finalLoopSourcePlans={
     status:'FINAL_LOOP_SOURCE_PLAN_PROOF_READER_NOT_INSTALLED',
     read_only:true,owner_scope_verified:false,
     plans:[],execution_authorized:false,child_originals_admitted:0,
     original_job_completed:false
    };
   }
  }
  // Read the SAME signed shift's verified recovery and owner-packet evidence
  // into Past/Present/Future and CEO guidance. Do not change canonical
  // completion or authorization, and never self-certify this as settlement.
  let finalLoopRecoveryGuidance={
   status:'FINAL_LOOP_OWNER_RECOVERY_GUIDANCE_NOT_ENABLED',
   read_only:true,original_job_completed:false,authority_granted:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_OWNER_TIME_VIEW_ENABLED==='true'&&
     env.REALITY_FINAL_LOOP_PR_SOURCE_PLAN_OWNER_VIEW_ENABLED==='true'&&
     env.REALITY_FINAL_LOOP_RECOVERY_OWNER_GUIDANCE_ENABLED==='true'&&
     finalLoopOwner.status==='FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'&&
     finalLoopSourcePlans.status===
      'FINAL_LOOP_SAME_OWNER_PENDING_SOURCE_PLANS_VERIFIED_READ_ONLY'){
   try{
    const [preflight,recoveryActions,ownerPackets]=await Promise.all([
     call(db,'reality_read_final_loop_child_approval_preflight_v1',{
      p_shift_id:finalLoopOwner.shift_id},{timeoutMs:6000}),
     call(db,'reality_read_owner_signed_shift_recovery_actions_v1',{
      p_owner_id:ownerId},{timeoutMs:6000}),
     call(db,'reality_read_owner_final_loop_child_approvals_v1',{
      p_owner_id:ownerId,p_shift_id:finalLoopOwner.shift_id
     },{timeoutMs:6000})
    ]);
    finalLoopRecoveryGuidance=projectFinalLoopOwnerReviewedRecoveryGuidance({
     ownerView:finalLoopOwner,sourcePlans:finalLoopSourcePlans,
     preflight,recoveryActions,ownerPackets
    });
    if(finalLoopRecoveryGuidance.status===
       'FINAL_LOOP_OWNER_CANONICAL_RECOVERY_GUIDANCE_READY')
     finalLoopOwner=Object.freeze({...finalLoopOwner,
      recovery_guidance:finalLoopRecoveryGuidance});
   }catch{
    finalLoopRecoveryGuidance={
     status:'FINAL_LOOP_OWNER_RECOVERY_GUIDANCE_INDEPENDENT_READBACK_FAILED',
     read_only:true,original_job_completed:false,authority_granted:false
    };
   }
  }
  // Separately verified native+Universe parent settlement becomes Past
  // evidence. Pending parent delivery remains Present, never invented Past.
  let finalLoopParentOutcomes={
   status:'FINAL_LOOP_PARENT_OUTCOME_OWNER_VIEW_NOT_ENABLED',
   owner_scope_verified:false,read_only:true,outcomes:[],
   parent_delivery_count:null,verified_parent_count:null,
   unfinished_parent_count:null,execution_authorized:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_PARENT_OUTCOME_OWNER_VIEW_ENABLED==='true'&&
     checks[1].status==='fulfilled'){
   try{
    const shifts=assertShiftReadback(checks[1].value).shifts;
    const active=shifts.filter(v=>shiftStillActive(v,now));
    if(active.length===1){
     const r=await call(db,
      'reality_read_owner_final_loop_parent_outcomes_v1',{
       p_owner_id:ownerId,p_shift_id:active[0].shift_id
      },{timeoutMs:6000});
     const items=r?.outcomes;
     const valid=r?.status==='FINAL_LOOP_OWNER_PARENT_OUTCOMES_READ_ONLY'&&
      r.owner_id===ownerId&&r.shift_id===active[0].shift_id&&
      r.owner_scope_verified===true&&r.read_only===true&&
      r.execution_authorized===false&&r.shift_completed_by_read===false&&
      Array.isArray(items)&&items.length<=16&&
      Number.isSafeInteger(r.parent_delivery_count)&&
      r.parent_delivery_count===items.length&&
      Number.isSafeInteger(r.verified_parent_count)&&
      Number.isSafeInteger(r.unfinished_parent_count)&&
      r.verified_parent_count+r.unfinished_parent_count===items.length&&
      r.verified_parent_count===
       items.filter(x=>x.original_job_completed===true).length&&
      items.every(x=>
       WORK.test(x.original_work_id||'')&&
       (isConnectorSource(x.source_ref)?
        x.original_job_completed===true&&SHA.test(x.source_proof_sha256||'')&&
        SHA.test(x.provider_settlement_sha256||''):
        /^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(x.source_ref||'')&&
        SHA.test(x.source_manifest_sha256||''))&&
       typeof x.independent_universe_verified==='boolean'&&
       x.independent_universe_verified===x.original_job_completed&&
       (x.original_job_completed?
        x.status==='INDEPENDENTLY_SETTLED_UNIVERSE_PAST'&&
        (isConnectorSource(x.source_ref)?x.verified_provider_comment_url==null:
         /^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*#issuecomment-[1-9]\d*$/.test(
          x.verified_provider_comment_url||''))&&
        UUID.test(x.verified_universe_outcome_event_id||'')&&
        UUID.test(x.parent_settlement_receipt_id||''):
        x.status==='PARENT_DELIVERY_UNFINISHED_PRESENT'&&
        x.verified_provider_comment_url==null&&
        x.verified_universe_outcome_event_id==null));
     if(valid)finalLoopParentOutcomes={
      status:'FINAL_LOOP_SAME_OWNER_PARENT_OUTCOMES_INDEPENDENTLY_READ',
      owner_id:ownerId,shift_id:r.shift_id,
      owner_scope_verified:true,read_only:true,
      outcomes:items,parent_delivery_count:r.parent_delivery_count,
      verified_parent_count:r.verified_parent_count,
      unfinished_parent_count:r.unfinished_parent_count,
      execution_authorized:false
     };
    }
   }catch{
    finalLoopParentOutcomes={
     status:'FINAL_LOOP_PARENT_OUTCOME_PROOF_NOT_INSTALLED_OR_UNAVAILABLE',
     owner_scope_verified:false,read_only:true,outcomes:[],
     parent_delivery_count:null,verified_parent_count:null,
     unfinished_parent_count:null,execution_authorized:false
    };
   }
  }

  // Owner Chat, Past/Present/Future, and Universe share the SAME service-only
  // Continuity/verifier guard as the signed worker. This is a read-only
  // projection of existing canonical evidence, not another ledger or proof.
  let finalLoopSharedContinuityGuard={
   status:'FINAL_LOOP_SHARED_CONTINUITY_OWNER_GUARD_NOT_ENABLED',
   read_only:true,execution_authorized:false,
   original_job_completed:false
  };
  const readExecutiveGuard=async(timeoutMs=6000)=>{
   try{
    const raw=await call(db,
     'reality_read_final_loop_shared_continuity_guard_v1',{
      p_shift_id:finalLoopOwner.shift_id
     },{timeoutMs});
    const current=finalLoopOwner.time_horizon?.present;
    if(raw?.schema==='reality-shared-cross-layer-continuity-handoff-v1'&&
       raw.status==='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'&&
       raw.owner_id===ownerId&&raw.shift_id===finalLoopOwner.shift_id&&
       raw.continuity_root_id===current?.continuity_root_id&&
       raw.continuity_head_sha256===current?.continuity_head_sha256&&
       raw.frozen_shift_scope_sha256===current?.frozen_shift_scope_sha256&&
       raw.revision===current?.revision&&
       SHA.test(raw.handoff_observation_sha256||'')&&
       raw.first_signal_anchor_verified===true&&
       raw.worldline_parent_links_verified===true&&
       raw.shift_scope_authority_event_present===true&&
       Number.isSafeInteger(raw.verified_evidence_event_count)&&
       raw.verified_evidence_event_count>=1&&

       raw.read_only===true&&raw.no_new_executable_authority===true&&
       raw.execution_authorized===false&&raw.transition_committed===false&&
       raw.original_job_completed===false&&raw.installation_authorized===false&&
       raw.production_changed===false&&raw.unverified_handoffs===0&&
       Array.isArray(raw.obligations)&&
       Array.isArray(current?.obligations)&&
       raw.obligations.length===current.obligations.length&&
       current.obligations.every(o=>raw.obligations.filter(g=>
         g.source_ref===o.source_ref&&
         g.original_work_id===o.original_work_id&&
         g.continuity_identity_verified===true&&
         g.execution_permitted_by_handoff===false&&
         g.source_proof_verified===true&&
         ((g.verified_terminal_return_application==null&&g.verified_learning_application==null)||
          (raw.executor_invoked===false&&WORK.test(g.original_work_id||'')&&
           typeof g.qualifier_receipt_sha256==='string'&&SHA.test(g.qualifier_receipt_sha256)&&
           !finalLoopReturnConflict({scope:current,shiftId:finalLoopOwner.shift_id,job:o,handoff:g})))&&
         (g.original_work_id===null||
          (g.qualifier_digest_verified===true&&
           g.original_work_universe_event_verified===true))
       ).length===1)){
      return Object.freeze({
       status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
       owner_id:ownerId,shift_id:finalLoopOwner.shift_id,
       continuity_root_id:raw.continuity_root_id,
       continuity_head_sha256:raw.continuity_head_sha256,
       revision:raw.revision,
       observation_sha256:raw.handoff_observation_sha256,
       shift_signal_anchor:raw.shift_signal_anchor?evidenceFields(raw.shift_signal_anchor,[
        'event_id','worldline_id','content_sha256','lineage_sha256','packet_id']):null,
       handoffs:Object.freeze(raw.obligations.map(g=>{
        const matched=finalLoopParentOutcomes.outcomes.filter(x=>
         x.source_ref===g.source_ref&&x.original_work_id===g.original_work_id);
        const provider=raw.executor_invoked===false&&matched.length===1?
         checkedOwnerProviderReturn(g,current,matched[0].source_proof_sha256):null;
        return Object.freeze({
        source_ref:g.source_ref,original_work_id:g.original_work_id,
        continuity_identity_verified:true,
        qualifier_digest_verified:g.qualifier_digest_verified===true,
        independent_original_outcome_verified:
         g.independent_original_outcome_verified===true,
        universe_return_verified:g.universe_return_verified===true,
        ...ownerReturnEvidence(g),
        ...(g.original_signal_anchor?{
         source_proof_sha256:provider?.receipt.source_proof_sha256??g.original_signal_anchor.source_proof_sha256,
         original_signal_anchor:evidenceFields(g.original_signal_anchor,['event_id','content_sha256',
          'lineage_sha256','assertion_time','source_proof_sha256','goal_event_id','acceptance_contract_sha256'])
        }:{}),
        ...(provider?{provider_terminal_receipt:provider}:{}),
        execution_authorized:false,original_job_completed:false
       })})),
       read_only:true,execution_authorized:false,
       transition_committed:false,original_job_completed:false
      });
     }else{
      return {
       status:'FINAL_LOOP_SHARED_CONTINUITY_OWNER_SCOPE_OR_PROOF_UNVERIFIED',
       read_only:true,execution_authorized:false,original_job_completed:false
      };
     }
   }catch{
    return {
     status:'FINAL_LOOP_SHARED_CONTINUITY_OWNER_READBACK_UNAVAILABLE',
     read_only:true,execution_authorized:false,original_job_completed:false
    };
   }
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED==='true'&&
     finalLoopOwner?.status==='FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'&&
     finalLoopOwner.owner_scope_verified===true){
   finalLoopSharedContinuityGuard=await readExecutiveGuard();
  }

  // A provider outcome is not owner-visible Past unless both independent
  // readers agree on the same original and receipt in the current guard.
  if(finalLoopParentOutcomes.outcomes.some(x=>{
   if(!isConnectorSource(x.source_ref))return false;
   const entry=finalLoopSharedContinuityGuard.handoffs?.find(h=>
    h.source_ref===x.source_ref&&h.original_work_id===x.original_work_id);
   const proof=entry?.provider_terminal_receipt;
   return !proof||proof.receipt_sha256!==x.provider_settlement_sha256||
    proof.receipt.receipt_id!==x.parent_settlement_receipt_id||
    proof.receipt.universe_event_id!==x.verified_universe_outcome_event_id;
  })){
   finalLoopParentOutcomes={status:'FINAL_LOOP_OWNER_PROVIDER_RETURN_NOT_RECONCILED',
    owner_scope_verified:false,read_only:true,outcomes:[],parent_delivery_count:null,
    verified_parent_count:null,unfinished_parent_count:null,execution_authorized:false};
  }

  // One owner/shift/root-bound Universe feedback projection over the
  // INDEPENDENT native+Universe settlement reader and canonical Continuity.
  // The same result can inform CEO and Chat, but grants no new authority.
  let finalLoopUniverseFeedback={
   status:'FINAL_LOOP_UNIVERSE_FEEDBACK_NOT_ENABLED',
   read_only:true,universe_readback_verified:false,
   execution_authorized:false,original_job_completed:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED==='true'&&
     finalLoopOwner.status===
      'FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'&&
     finalLoopParentOutcomes.status===
      'FINAL_LOOP_SAME_OWNER_PARENT_OUTCOMES_INDEPENDENTLY_READ'&&
     (env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED!=='true'||
      finalLoopSharedContinuityGuard.status===
       'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY')){
   const operationalIntelligence=projectFinalLoopOperationalIntelligence({
    canonicalView:finalLoopOwner,parentOutcomes:finalLoopParentOutcomes,
    recoveryGuidance:finalLoopRecoveryGuidance,customerMission,
    sharedContinuityGuard:finalLoopSharedContinuityGuard.status===
     'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'?
      finalLoopSharedContinuityGuard:null
   });
   finalLoopUniverseFeedback=operationalIntelligence.feedback;
   if(finalLoopUniverseFeedback.status===
      'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY')
    finalLoopOwner=Object.freeze({...finalLoopOwner,
     executive:operationalIntelligence.executive??finalLoopOwner.executive,
     universe_feedback:finalLoopUniverseFeedback});
  }

  // Same original-work service-role maintenance reader already installed
  // in Reality. No new database table, work queue, model, or authority.
  // The original stays open if the business warrant or frozen RED is missing.
  let finalLoopGovernedEngineering={
   status:'ENGINEERING_OWNER_EVIDENCE_VIEW_NOT_ENABLED',
   read_only:true,original_job_completed:false,
   engineering_handler_dispatch_authorized:false
  };
  if(env.VERCEL_ENV==='preview'&&
     env.REALITY_FINAL_LOOP_GOVERNED_ENGINEERING_VIEW_ENABLED==='true'&&
     finalLoopOwner.status===
      'FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'){
   try{
    const gate=await call(db,
     'reality_read_same_original_postmaintenance_gate_v1',{
      p_shift_id:finalLoopOwner.shift_id
     },{timeoutMs:6000});
    finalLoopGovernedEngineering=inspectFinalLoopGovernedEngineering({
     canonicalView:finalLoopOwner,maintenanceGate:gate
    });
    if(['ENGINEERING_EXACT_BUSINESS_ORIGINAL_WARRANT_REQUIRED',
        'ENGINEERING_INDEPENDENT_FROZEN_RED_STILL_REQUIRED',
        'ENGINEERING_CASE_CI_VERIFIED_ORIGINAL_STILL_OPEN'].includes(
       finalLoopGovernedEngineering.status))
     finalLoopOwner=Object.freeze({...finalLoopOwner,
      governed_engineering:finalLoopGovernedEngineering});
   }catch{
    finalLoopGovernedEngineering={
     status:'ENGINEERING_OWNER_ORIGINAL_MAINTENANCE_RPC_UNAVAILABLE',
     read_only:true,original_job_completed:false,
     engineering_handler_dispatch_authorized:false
    };
   }
  }

  // Read-only early CEO oversight. A due check or unavailable verifier
  // never means the expected effect did not happen.
  if(env.VERCEL_ENV==='preview'&&env.REALITY_PPF_DEADLINE_OBSERVATIONS_ENABLED==='true'&&
     finalLoopOwner?.status==='FINAL_LOOP_OWNER_TIME_AND_EXECUTIVE_EVIDENCE_READY'&&
     finalLoopOwner.owner_scope_verified===true){
   const deadlineRead=await call(db,'reality_read_owner_ppf_expectation_deadlines_v1',{
    p_owner_id:ownerId,p_shift_id:finalLoopOwner.shift_id
   },{timeoutMs:1200}).catch(()=>null);
   const deadlineOversight=projectExecutiveDeadlineOversight({readback:deadlineRead,
    timeHorizon:finalLoopOwner.time_horizon,ownerId,shiftId:finalLoopOwner.shift_id});
   finalLoopOwner=Object.freeze({...finalLoopOwner,
    time_horizon:Object.freeze({...finalLoopOwner.time_horizon,deadline_oversight:deadlineOversight}),
    executive:Object.freeze({...finalLoopOwner.executive,deadline_oversight:deadlineOversight})});
  }

  // The authenticated owner endpoint can request contextual attention advice.
  // Do not call it in the Chat temporal budget or signed execution path.
  if(env.VERCEL_ENV==='preview'&&typeof executiveReview==='function'&&
     finalLoopUniverseFeedback.status==='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'&&
     finalLoopUniverseFeedback.shared_continuity_guard_crosschecked===true){
   const result=await reviewCurrentExecutiveAttention({executive:finalLoopOwner.executive,
    timeHorizon:finalLoopOwner.time_horizon,guard:finalLoopSharedContinuityGuard,
    review:executiveReview,reread:async()=>{
     const [missionEvidence,guard,deadlineRead]=await Promise.all([
      Universe.readOwnerCustomerMission({ownerId,db,env}),readExecutiveGuard(1200),
      finalLoopOwner.executive.deadline_oversight?
       call(db,'reality_read_owner_ppf_expectation_deadlines_v1',{
        p_owner_id:ownerId,p_shift_id:finalLoopOwner.shift_id
       },{timeoutMs:1200}):null
     ]);
     return {missionEvidence,guard,deadlines:finalLoopOwner.executive.deadline_oversight?
      projectExecutiveDeadlineOversight({readback:deadlineRead,timeHorizon:finalLoopOwner.time_horizon,
       ownerId,shiftId:finalLoopOwner.shift_id}):null};
    }});
   if(result)finalLoopOwner=Object.freeze({...finalLoopOwner,executive_advice_basis:result.basis,
    ...(result.deadlines?{
     executive:Object.freeze({...finalLoopOwner.executive,deadline_oversight:result.deadlines}),
     time_horizon:Object.freeze({...finalLoopOwner.time_horizon,deadline_oversight:result.deadlines}),
     executive_attention_reconsidered:true
    }:{}),
    ...(result.advice?{executive_attention:result.advice}:{})});
  }

  // Each horizon can fail independently; never represent missing evidence as
  // zero jobs, zero receipts, a completed task, or a fresh plan.
  return Object.freeze({
   ok:true,status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_id:ownerId,
   owner_scope_verified:true,read_only:true,
   checked_at:new Date(now).toISOString(),
   past:past||{status:'PAST_RECEIPTS_NOT_VERIFIED'},
   present:present||{status:'PRESENT_SHIFT_NOT_VERIFIED'},
   future:potential||{status:'FUTURE_DISCOVERY_NOT_VERIFIED'},
   universe_admission_inventory:universeAdmissionInventory,
   customer_mission:customerMission,
   universe_time_observations:timeObservations,
   final_loop_owner:finalLoopOwner,
   final_loop_source_plans:finalLoopSourcePlans,
   final_loop_parent_outcomes:finalLoopParentOutcomes,
   final_loop_universe_feedback:finalLoopUniverseFeedback,
   final_loop_shared_continuity_guard:finalLoopSharedContinuityGuard,
   final_loop_recovery_guidance:finalLoopRecoveryGuidance,
   final_loop_governed_engineering:finalLoopGovernedEngineering,
   approved_new_work_by_read:false,shift_started_by_read:false,
   deployment_changed_by_read:false,billing_changed_by_read:false,
   new_jobs_created_by_read:0,verified_cash_savings_usd:null
  });
}
// Chat has one bounded deadline, including all downstream reads. Retain
// the core projection if optional proof enrichment does not finish in time.
// The same underlying read calls are shared; no duplicate dashboard fetch.
// The owner time view and the saved Chat inquiry use the same Ledger reader.
export async function readChatOwnerUniverseTimeObservations({
 ownerId,db,env=process.env,call=shiftRpc,now=Date.now(),timeoutMs=2500
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||!db.project||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||!UUID.test(ownerId||''))return null;
 const value=await call(db,'reality_read_owner_universe_time_observations_v1',
  {p_owner_id:ownerId},{timeoutMs});
 return projectOwnerUniverseTimeObservations(value,{ownerId,now});
}

// Exact preview-only read behind the authenticated saved-turn advisory.
export async function readSavedRequestUniverseAdvisories({
 ownerId,sourceId,db,env=process.env,call=shiftRpc,timeoutMs=2200
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||!db.project||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    !UUID.test(ownerId||'')||!UUID.test(sourceId||''))return null;
 const v=await call(db,'reality_read_saved_request_universe_advisories_v1',
  {p_owner:ownerId,p_source:sourceId},{timeoutMs});
 return v?.status==='EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES'&&v.owner_id===ownerId&&v.source_id===sourceId&&
  v.read_only===true&&v.execution_authorized===false&&Array.isArray(v.advisories)&&v.advisories.length<=2?v:null;
}

export async function readChatOwnerTimeHorizonEvidence({
 ownerId,db,call=shiftRpc,now=Date.now(),env=process.env,budgetMs=4400
}={}){
 if(!Number.isInteger(budgetMs)||budgetMs<10||budgetMs>4500)
  throw Error('CHAT_TEMPORAL_BUDGET_INVALID');
 const deadline=Date.now()+budgetMs;
 const baseRpc=new Set(['reality_read_owner_final_receipts_v1',
  'reality_read_owner_employee_shifts_v1','reality_read_owner_employee_discovery_v1',
  'reality_read_owner_universe_admission_inventory_v1']);
 let core=null,timer;
 const boundedCall=async(database,rpc,args,options={})=>{
  const left=deadline-Date.now()-25;
  if(left<1)throw Error('CHAT_TEMPORAL_DETAIL_BUDGET_EXHAUSTED');
  return call(database,rpc,args,{...options,
   timeoutMs:Math.max(1,Math.min(left,options.timeoutMs||8000,
    baseRpc.has(rpc)?Math.max(1,Math.floor(budgetMs*0.55)):4500))});
 };
 try{
  return await Promise.race([
   readOwnerTimeHorizonEvidence({ownerId,db,call:boundedCall,now,env,
    onCore:value=>{core=value}}).catch(()=>core),
   new Promise(resolve=>{timer=setTimeout(()=>resolve(core),budgetMs)})
  ]);
 }finally{clearTimeout(timer)}
}
export default async function handler(req,res){
 res.setHeader('Cache-Control','private, no-store');
 res.setHeader('X-Content-Type-Options','nosniff');
 if(req.method!=='GET')return res.status(405).setHeader('Allow','GET')
  .json({ok:false,error:'REALITY_TIME_READ_ONLY'});
 if(Object.keys(req.query||{}).length)
  return res.status(400).json({ok:false,error:'REALITY_TIME_QUERY_SCOPE_DENIED'});
 try{
  const requestStartedAt=Date.now();
  privateChatConfig();
  const session=await authenticatedChatSession(req,res);
  if(!session||!UUID.test(session.user_id))
   return res.status(401).json({ok:false,error:'REALITY_TIME_SIGN_IN_REQUIRED'});
  const db=resolvePrivateConversationDatabase(session);
  if(!db||db.url!==session.config?.url)
   return res.status(403).json({ok:false,error:'REALITY_TIME_PROJECT_MISMATCH'});
  const data=await readOwnerTimeHorizonEvidence({
   ownerId:session.user_id,db,
   executiveReview:context=>{
    const timeoutMs=Math.min(2200,requestStartedAt+15500-Date.now());
    return timeoutMs>300?reviewExecutiveAttention({context,timeoutMs}):null;
   }
  });
  return res.status(200).json(data);
 }catch(e){
  console.warn('REALITY_TIME_OWNER_READBACK_UNAVAILABLE');
  return res.status(503).json({
   ok:false,error:'REALITY_TIME_OWNER_READBACK_UNAVAILABLE',
   owner_scope_verified:false,approved_new_work_by_read:false
  });
 }
}
