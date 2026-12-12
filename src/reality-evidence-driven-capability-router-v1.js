// Reality's job-agnostic transition router.
// The ledger chooses the next required capability. Code registers *types* of
// safe executors, never PR numbers, customers, issue IDs or guessed outcomes.
// A registry slot does not grant authority: the selected executor must still
// independently claim and verify its exact signed service-role warrant.
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
const SHA=/^sha256:[a-f0-9]{64}$/;
const URL=/^https:\/\/[a-z0-9.-]+(?:\/[a-zA-Z0-9._~!$&'()*+,;=:@%/?#-]*)?$/i;
const stop=code=>{throw Error('GOVERNED_CAPABILITY_ROUTER_'+code)};
const bounded=(status,other={})=>Object.freeze({
 status,...other,executor_invoked:false,receipt_verified:false,
 external_effect_performed:false,repair_executed:false,
 installation_authorized:false,original_job_completed:false,
 production_changed:false,new_shift_started:false
});
const safeRef=v=>typeof v==='string'&&v.length<=500&&URL.test(v)&&
 !v.includes('@')&&!v.includes('..')&&!v.includes('#')&&
 !v.includes('?');
const rightOwner=(h,ownerId,shiftId)=>h&&
 h.status==='SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY'&&
 h.owner_id===ownerId&&h.shift_id===shiftId&&
 h.read_only===true&&h.installation_authorized===false&&
 h.original_job_completed===false&&h.production_changed===false&&
 h.new_shift_started===false&&
 Array.isArray(h.maintenance_handoffs)&&h.maintenance_handoffs.length<=8&&
 Number.isSafeInteger(h.original_claim_count)&&
 Number.isSafeInteger(h.original_independent_final_receipt_count);

// A registered slot, a connected handler and a proven implementation are
// different observations. Only a matching current signed architecture census
// may establish registration elsewhere in this release. Absence from a lane
// or bounded registry does NOT establish a missing implementation.
function qualifyActionAvailability({action,registered,architecture,ownerId,shiftId,workerRunId,releaseSha}){
 const scope=architecture?.signed_registration_scope;
 const witness=architecture?.status==='ARCHITECTURAL_SELF_KNOWLEDGE_READ_ONLY'&&
  architecture.read_only===true&&architecture.execution_authorized===false&&
  architecture.installation_authorized===false&&architecture.production_changed===false&&
  UUID.test(workerRunId||'')&&/^[a-f0-9]{40}$/.test(releaseSha||'')&&
  scope?.owner_id===ownerId&&scope?.shift_id===shiftId&&scope.worker_run_id===workerRunId&&
  scope.release_sha===releaseSha&&architecture.source_census?.release_sha===releaseSha&&
  SHA.test(scope.release_receipt_sha256||'')&&Number.isSafeInteger(scope.observed_at_ms)&&
  Date.now()-scope.observed_at_ms<=60000&&scope.observed_at_ms<=Date.now()+1000&&
  Array.isArray(architecture.signed_registered_action_keys)&&
  architecture.signed_registered_action_keys.length<=32&&
  architecture.signed_registered_action_keys.every(k=>KEY.test(k));
 const available=registered.has(action);
 const presentElsewhere=witness&&architecture.signed_registered_action_keys.includes(action);
 return Object.freeze({
  status:available?'LANE_HANDLER_REGISTERED_CURRENT_CLAIM_REQUIRED':
   presentElsewhere?'CURRENT_RELEASE_REGISTRATION_OBSERVED_CONNECTION_RECHECK_REQUIRED':
    'IMPLEMENTATION_AND_CONNECTION_UNKNOWN',
  next_qualification_action:available?'RECHECK_CURRENT_AUTHORITY_AND_EXACT_REGISTERED_HANDLER':
   presentElsewhere?'RECHECK_EXISTING_REGISTERED_CAPABILITY_CONNECTION_AND_ACTIVATION':
    'INSPECT_EXISTING_IMPLEMENTATION_AND_REGISTRATION_BEFORE_CAPABILITY_DEVELOPMENT',
  implementation_absence_proven:false,
  development_authorized:false,execution_authorized:false
 });
}

// This is a single common obligation evaluator for an arbitrary collection of
// verified work. It reads the DB's next-action receipt rather than assigning a
// procedural chain based on an issue number, source domain or work title.
export function planGovernedCapabilitiesFromOwnerReceipts({
 health,ownerId,shiftId,registeredActionKeys=[],architecture=null,workerRunId=null,releaseSha=null
}={}){
 if(!UUID.test(ownerId||'')||!UUID.test(shiftId||'')||
    !rightOwner(health,ownerId,shiftId)||
    !Array.isArray(registeredActionKeys)||registeredActionKeys.length>32||
    registeredActionKeys.some(x=>!KEY.test(x)))
  stop('SIGNED_OWNER_WORK_LEDGER_REQUIRED');
 const registered=new Set(registeredActionKeys);
 const pending=[];
 function add({sourceRef,action,authority,proof,origin}){
  if(!safeRef(sourceRef)||!KEY.test(action||'')||
     !['APPROVED_EXACT_SOURCE_SCOPE','SIGNED_EXISTING_WARRANT',
       'NO_ADDITIONAL_AUTHORITY'].includes(authority)||
     !['SOURCE_RECHECKED','MISSING_INDEPENDENT_FROZEN_PROOF',
       'INDEPENDENT_REPAIR_VERIFIED','OWNER_AUTHORITY_PENDING',
       'MISSING_ORIGINAL_JOB'].includes(proof))return;
  // No duplicate action for the same exact source; only truthful pending
  // obligation. Do not auto-run approved-scope work through a maintenance
  // warrant adapter.
  if(pending.some(p=>p.source_ref===sourceRef&&p.next_action===action))return;
  const ownerRequired=proof==='OWNER_AUTHORITY_PENDING';
  const availability=qualifyActionAvailability({action,registered,architecture,ownerId,shiftId,workerRunId,releaseSha});
  pending.push(Object.freeze({
   source_ref:sourceRef,capability_key:action,next_action:action,
   authority_basis:authority,evidence_state:proof,origin,
   execution_route:ownerRequired?'OWNER_CLICK_REQUIRED':
    registered.has(action)?'REGISTERED_CAPABILITY_AVAILABLE':
     'REGISTERED_CAPABILITY_MISSING',
   next_actor:ownerRequired?'OWNER':'REALITY',
   capability_qualification:availability,
   next_qualification_action:ownerRequired?'PREPARE_OR_PRESENT_EXACT_BOUNDED_AUTHORITY_PROPOSAL':availability.next_qualification_action,
   installation_authorized:false,original_job_completed:false,
   production_changed:false,new_shift_started:false
  }));
 }
 const scope=health.repair_scope;
 if(scope&&safeRef(scope.source_ref)&&
   ['PREPARED','APPROVED','SOURCE_RECHECKED'].includes(scope.state)&&
   KEY.test(scope.next_action||'')){
  const approved=scope.state!=='PREPARED'&&
   scope.work_scope_approved===true&&
   SHA.test(scope.owner_approval_receipt||'');
  const safePhase=scope.state==='PREPARED'?true:approved;
  if(safePhase&&scope.independent_frozen_ci_after_approval_verified===false){
   add({sourceRef:scope.source_ref,action:scope.next_action,
    authority:approved?'APPROVED_EXACT_SOURCE_SCOPE':'NO_ADDITIONAL_AUTHORITY',
    proof:scope.state==='PREPARED'?'OWNER_AUTHORITY_PENDING':
     scope.state==='APPROVED'?'SOURCE_RECHECKED':
     'MISSING_INDEPENDENT_FROZEN_PROOF',
    origin:'EXACT_OWNER_SCOPE_LEDGER'});
  }
 }
 for(const m of health.maintenance_handoffs){
  if(!safeRef(m?.source_ref)||!KEY.test(m?.next_action||''))continue;
  if(m.status==='REPAIR_INDEPENDENTLY_VERIFIED_PREVIEW_ONLY'&&
     typeof m.independent_install_verified_at==='string'){
   // Post-install original settlement is *not* executable without a
   // separately admitted original work identity and its own final warrant.
   if(health.original_claim_count===0)continue;
   add({sourceRef:m.source_ref,action:m.next_action,
    authority:'NO_ADDITIONAL_AUTHORITY',
    proof:'INDEPENDENT_REPAIR_VERIFIED',origin:'SIGNED_MAINTENANCE_LEDGER'});
  }else if(m.status===
    'REPAIR_NEEDS_CASE_SPECIFIC_FROZEN_CI_OR_SOURCE_REQUALIFICATION'){
   add({sourceRef:m.source_ref,action:m.next_action,
    authority:'SIGNED_EXISTING_WARRANT',
    proof:'MISSING_INDEPENDENT_FROZEN_PROOF',
    origin:'SIGNED_MAINTENANCE_LEDGER'});
  }
 }
 return bounded('GOVERNED_SOURCE_RECEIPT_CAPABILITY_PLAN',{
  owner_id:ownerId,shift_id:shiftId,
  registered_capability_count:registered.size,
  candidate_count:pending.length,
  executable_registered_count:pending.filter(x=>
   x.execution_route==='REGISTERED_CAPABILITY_AVAILABLE').length,
  missing_capability_count:pending.filter(x=>
   x.execution_route==='REGISTERED_CAPABILITY_MISSING').length,
  owner_decision_count:pending.filter(x=>
   x.execution_route==='OWNER_CLICK_REQUIRED').length,
  source_actions:Object.freeze(pending),read_only:true
 });
}

// The *only* dispatch point. The caller supplies a trusted registered
// capability handler. No dynamic imports, eval, arbitrary endpoint or
// model-generated handler. A receipt with missing authority cannot execute.
// The handler must independently verify its own DB warrant on this wake.
export async function invokeOneRegisteredSignedCapability({
 wake,graph,action,authorityBasis,handler,env=process.env
}={}){
 if(env.VERCEL_ENV!=='preview'||!UUID.test(graph?.owner_id||'')||
    !UUID.test(graph?.shift_id||'')||
    graph.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
    graph.installation_authorized!==false||
    graph.production_changed!==false||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    wake.shift_id!==graph.shift_id||
    !KEY.test(action||'')||
    authorityBasis!=='SIGNED_EXISTING_WARRANT')
  return bounded('REGISTERED_CAPABILITY_SIGNED_AUTHORITY_NOT_VERIFIED',{
   requested_capability:KEY.test(action||'')?action:null
  });
 if(typeof handler!=='function')
  return bounded('REGISTERED_CAPABILITY_EXECUTOR_NOT_CONNECTED',{
   requested_capability:action,
   next_actor:'REALITY',
   next_action:'REGISTER_AND_INDEPENDENTLY_TEST_CAPABILITY_ADAPTER'
  });
 let result;
 try{result=await handler();}catch{
  return bounded('REGISTERED_CAPABILITY_HANDLER_FAILED_SOURCE_RECHECK_REQUIRED',{
   requested_capability:action,next_actor:'REALITY',
   next_action:'INVESTIGATE_REGISTERED_CAPABILITY_PROVIDER_FAILURE'
  });
 }
 if(!result||typeof result!=='object'||typeof result.status!=='string'||
    result.installation_authorized!==false||
    result.original_job_completed!==false||
    result.production_changed!==false||
    result.repair_executed!==false||
    result.new_shift_started===true)
  return bounded('REGISTERED_CAPABILITY_EXECUTION_RECEIPT_UNVERIFIED',{
   requested_capability:action,next_actor:'REALITY',
   next_action:'INDEPENDENTLY_RECONCILE_REGISTERED_EXECUTOR_OUTCOME'
  });
 // Preserve the native registered executor's real result and verification
 // flags; a dispatch receipt is never a frozen-CI verdict or final job.
 return Object.freeze({...result,
  router_status:'REGISTERED_CAPABILITY_HANDLER_INVOKED',
  registered_capability:action,governed_shift_id:graph.shift_id,
  original_job_completed:false,installation_authorized:false,
  production_changed:false,new_shift_started:false
 });
}


// Bridge the EXISTING Continuity categorizer into the EXISTING registered
// capability router. This only selects an evidence-bound next route; it
// cannot grant authority, claim an executor effect, or settle an original.
// Registered action types are supplied by the installed signed worker.
export function planCategorizedContinuityRecovery({
 classification,ownerId,shiftId,registeredActionKeys=[],architecture=null,workerRunId=null,releaseSha=null
}={}){
 const base=Object.freeze({
  schema:'reality-categorized-continuity-registered-action-route-v1',
  owner_id:UUID.test(ownerId||'')?ownerId:null,
  shift_id:UUID.test(shiftId||'')?shiftId:null,
  read_only:true,registered_action_selection_only:true,
  action_dispatched:false,executor_invoked:false,
  repair_executed:false,independent_repair_verified:false,
  owner_approval_granted:false,installation_authorized:false,
  original_job_completed:false,production_changed:false,
  new_shift_started:false
 });
 const result=(status,items=[])=>Object.freeze({
  ...base,status,items:Object.freeze(items),count:items.length,
  ready_for_registered_handler_count:items.filter(x=>
   x.route==='REGISTERED_HANDLER_REQUIRES_SIGNED_CLAIM').length,
  missing_registered_handler_count:items.filter(x=>
   x.route==='REGISTERED_HANDLER_MISSING').length,
  provider_authority_proof_count:items.filter(x=>
   x.route==='INDEPENDENT_PROVIDER_AUTHORITY_PROOF_REQUIRED').length
 });
 if(!UUID.test(ownerId||'')||!UUID.test(shiftId||'')||
  !Array.isArray(registeredActionKeys)||registeredActionKeys.length>32||
  registeredActionKeys.some(x=>!KEY.test(x))||
  classification?.schema!=='reality-governed-continuity-recovery-handoff-v1'||
  classification.status!=='GOVERNED_RECOVERY_DURABLE_HANDOFFS_CLASSIFIED'||
  classification.owner_id!==ownerId||classification.shift_id!==shiftId||
  classification.read_only!==true||
  classification.classification_only!==true||
  classification.action_dispatched!==false||
  classification.original_job_completed!==false||
  classification.installation_authorized!==false||
  classification.production_changed!==false||
  !Array.isArray(classification.items)||
  classification.count!==classification.items.length||
  classification.items.length>8)
  return result('CONTINUITY_REGISTERED_ROUTE_INDEPENDENT_READBACK_REQUIRED');
 const registered=new Set(registeredActionKeys);
 const items=[],seen=new Set();
 for(const i of classification.items){
  if(!UUID.test(i?.incident_id||'')||i.shift_id!==shiftId||
   seen.has(i.incident_id)||
   !KEY.test(i.kind||'')||
   !KEY.test(i.incident_phase||'')||
   i.original_job_completed!==false||
   i.execution_permitted_by_classification!==false||
   i.owner_approval_granted_by_classification!==false||
   i.repair_verified_by_classification!==false)
   return result('CONTINUITY_REGISTERED_ROUTE_INCIDENT_UNVERIFIED');
  seen.add(i.incident_id);
  let route='WAIT_FOR_NEW_INDEPENDENT_EVIDENCE';
  let next='REQUIRE_INDEPENDENT_DIAGNOSIS_AND_ACTION_PROOF';
  let capabilityQualification=null;
  if(i.continuity_state==='DIAGNOSIS_RECORDED_CORRECTIVE_ACTION_UNVERIFIED'&&
   SHA.test(i.investigation_receipt_sha256||'')&&
   i.governed_action_receipt_sha256==null&&
   KEY.test(i.proposed_action||'')&&KEY.test(i.blocker_class||'')){
   if(i.blocker_class==='MISSING_OWNER_AUTHORITY'||
      i.proposed_action==='REQUEST_EXACT_OWNER_APPROVAL'){
    route='INDEPENDENT_PROVIDER_AUTHORITY_PROOF_REQUIRED';
    next='VERIFY_EXACT_PROVIDER_SCOPE_THEN_REQUEST_OWNER_AUTHORITY';
   }else{
    capabilityQualification=qualifyActionAvailability({action:i.proposed_action,registered,architecture,ownerId,shiftId,workerRunId,releaseSha});
    if(registered.has(i.proposed_action)){
     route='REGISTERED_HANDLER_REQUIRES_SIGNED_CLAIM';
     next='RECHECK_OWNER_SHIFT_WARRANT_AND_CLAIM_EXACT_INCIDENT';
    }else{
     route='REGISTERED_HANDLER_MISSING';
     next=capabilityQualification.next_qualification_action;
    }
   }
  }else if(i.continuity_state===
    'GOVERNED_ACTION_RECORDED_INDEPENDENT_REVIEW_PENDING'&&
    SHA.test(i.governed_action_receipt_sha256||'')){
   route='DISTINCT_INDEPENDENT_REVIEW_REQUIRED';
   next='VERIFY_REGISTERED_ACTION_EFFECT_WITH_DIFFERENT_SIGNED_WORKER';
  }else if(i.continuity_state===
    'GOVERNED_ACTION_INDEPENDENTLY_REVIEWED_ORIGINAL_UNSETTLED'&&
    SHA.test(i.independent_action_review_receipt_sha256||'')){
   route='EXACT_ORIGINAL_REENTRY_GATE_REQUIRED';
   next='RECHECK_ORIGINAL_JOB_WARRANT_AND_INDEPENDENT_ACCEPTANCE';
  }else if(i.continuity_state===
   'INCIDENT_RECOVERY_RECEIPTED_ORIGINAL_SETTLEMENT_UNVERIFIED'&&
   SHA.test(i.incident_recovery_receipt_sha256||'')){
   route='ORIGINAL_SETTLEMENT_PROOF_REQUIRED';
   next='VERIFY_ORIGINAL_INDEPENDENT_FINAL_RECEIPT_AND_UNIVERSE_RETURN';
  }
  items.push(Object.freeze({
   incident_id:i.incident_id,shift_id:shiftId,
   incident_kind:i.kind,blocker_class:i.blocker_class,
   proposed_action:KEY.test(i.proposed_action||'')?i.proposed_action:null,
   investigation_receipt_sha256:SHA.test(
    i.investigation_receipt_sha256||'')?i.investigation_receipt_sha256:null,
   route,next_governed_action:next,
   capability_qualification:capabilityQualification,
   handler_registered:route==='REGISTERED_HANDLER_REQUIRES_SIGNED_CLAIM',
   execution_authorized:false,action_executed:false,
   independent_repair_verified:false,original_job_completed:false
  }));
 }
 return result('CONTINUITY_REGISTERED_ACTION_ROUTES_CLASSIFIED',items);
}


// Select a registered capability from the independently categorized, claimed
// event, not a worker's procedural order. Selection is not execution authority;
// the existing canonical claim/transport and verifier still own every effect.
// The first migrated lane is the exact accepted read-only review. Other
// event kinds remain on their existing paths until independently qualified.
export function selectRegisteredSignedEventCapability({
 trigger,delivery,wake,graph,release,workerRunId,registeredActionKeys=[],env=process.env,
 parentContinuation=null,claimedParentStage=null,continuity=null,sourceAdmissionClaim=null
}={}){
 // Source admission is selected by the same installed registry. Its durable
 // one-use claim is distinct from ordinary original-bound continuation.
 if(delivery?.kind==='SOURCE_ADMISSION'||sourceAdmissionClaim!==null){
  const c=sourceAdmissionClaim,p=trigger,key=p?.required_registered_capability;
  if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
   env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED!=='true'||key!=='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'||
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||!Array.isArray(registeredActionKeys)||!registeredActionKeys.includes(key)||
   p.status!=='FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL'||p.original_work_id!==null||p.dispatch_permitted!==false||
   p.execution_authorized_by_trigger!==false||p.original_job_completed!==false||p.production_changed!==false||
   delivery?.kind!=='SOURCE_ADMISSION'||!UUID.test(delivery.event_id||'')||p.source_plan_id!==delivery.event_id||
   c?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||c.capability_key!==key||c.original_work_id!==null||
   c.event_id!==delivery.event_id||c.source_plan_id!==p.source_plan_id||c.worker_run_id!==workerRunId||
   c.release_sha!==delivery.release_sha||c.execution_authorized!==false||c.original_job_completed!==false||c.production_changed!==false||
   !UUID.test(c.release_claim_id||'')||!UUID.test(workerRunId||'')||
   ['owner_id','shift_id','plan_fingerprint','source_ref','source_head_sha','source_proof_sha256','source_manifest_sha256','source_plan_digest_sha256',
    'continuity_root_id','continuity_head_sha256','continuity_revision'].some(k=>c[k]!==p[k])||
   graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==delivery.owner_id||graph.shift_id!==delivery.shift_id||
   graph.owner_id!==p.owner_id||graph.shift_id!==p.shift_id||graph.plan_fingerprint!==delivery.plan_fingerprint||
   graph.plan_fingerprint!==p.plan_fingerprint||graph.installation_authorized!==false||graph.production_changed!==false||
   wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==graph.shift_id||
   release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
   release.shift_id!==graph.shift_id||release.release_sha!==delivery.release_sha||release.release_claim_id!==c.release_claim_id||
   release.original_job_completed!==false||release.release_activated!==false)return null;
  return key;
 }
 // A parent stage is another exact proof-carrying continuation of the
 // existing registered review capability. No fallthrough on stale proof.
 if(claimedParentStage!==null||parentContinuation!==null){
  const p=parentContinuation,g=continuity?.shared_continuity_guard;
  const key='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
  if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
    env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED!=='true'||env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||
    !Array.isArray(registeredActionKeys)||!registeredActionKeys.includes(key)||
    !['INTEGRATE_PREPARE','PUBLISH','VERIFY','RETURN'].includes(claimedParentStage)||
    p?.status!=='EXACT_PARENT_CONTINUATION_VERIFIED'||p.stage!==claimedParentStage||
    p.new_authority_granted!==false||p.original_job_completed!==false||p.production_changed!==false||
    delivery?.kind!=='RESUME'||!UUID.test(delivery.event_id||'')||p.event_id!==delivery.event_id||
    p.owner_id!==delivery.owner_id||p.shift_id!==delivery.shift_id||p.worker_run_id!==workerRunId||
    p.release_sha!==delivery.release_sha||release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||
    release.worker_run_id!==workerRunId||release.shift_id!==delivery.shift_id||
    release.release_sha!==delivery.release_sha||release.release_claim_id!==p.release_claim_id||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==p.shift_id||
    graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==p.owner_id||graph.shift_id!==p.shift_id||
    graph.plan_fingerprint!==delivery.plan_fingerprint||graph.installation_authorized!==false||graph.production_changed!==false||
    g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
    g.owner_id!==p.owner_id||g.shift_id!==p.shift_id||g.execution_authorized!==false||g.original_job_completed!==false||
    g.continuity_root_id!==p.continuity_root_id||g.continuity_head_sha256!==p.continuity_head_sha256||g.revision!==p.continuity_revision||
    !Array.isArray(graph.jobs)||graph.jobs.filter(j=>j.original_work_id===p.original_work_id&&j.source_ref===p.source_ref&&
      j.original_kind==='REAL_PR_REVIEW_ORIGINAL'&&j.independent_source_proof_verified===true&&
      (p.stage==='RETURN'?['BLOCKED','SETTLED'].includes(j.phase):j.phase==='BLOCKED')).length!==1)return null;
  return key;
 }
 const key=trigger?.next_action, h=trigger?.canonical_claim_handoff;
 if(env.VERCEL_ENV!=='preview'||
    env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
    env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED!=='true'||
    trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXACT_REVIEW_CLAIM_ROUTE_READY'||
    trigger.review_claim_route_ready!==true||trigger.dispatch_permitted!==false||
    trigger.execution_authorized_by_trigger!==false||trigger.canonical_claim_required!==true||
    trigger.new_attempt_authorized!==false||trigger.previous_attempt_budget_preserved!==true||
    trigger.original_job_completed!==false||trigger.production_changed!==false||
    !KEY.test(key||'')||key!==env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY||
    !Array.isArray(registeredActionKeys)||!registeredActionKeys.includes(key)||
    delivery?.kind!=='RESUME'||!UUID.test(delivery.event_id||'')||
    trigger.event_id!==delivery.event_id||trigger.owner_id!==delivery.owner_id||
    trigger.shift_id!==delivery.shift_id||
    graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==delivery.owner_id||
    graph.shift_id!==delivery.shift_id||graph.installation_authorized!==false||
    graph.production_changed!==false||graph.plan_fingerprint!==delivery.plan_fingerprint||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==graph.shift_id||
    !UUID.test(workerRunId||'')||release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||
    release.worker_run_id!==workerRunId||release.shift_id!==graph.shift_id||
    release.release_sha!==delivery.release_sha||
    h?.schema!=='reality-canonical-approved-review-scope-v1'||
    h.owner_id!==graph.owner_id||h.shift_id!==graph.shift_id||
    h.parent_original_work_id!==trigger.original_work_id||h.source_ref!==trigger.source_ref||
    h.continuity_root_id!==trigger.continuity_root_id||
    h.continuity_head_sha256!==trigger.continuity_head_sha256||h.revision!==trigger.continuity_revision||
    h.effect_type!=='READ_ONLY_INTERNAL_PR_REVIEW'||h.canonical_claim_required!==true||
    h.read_only!==true||h.execution_authorized!==false||h.original_job_completed!==false||
    h.production_changed!==false)
  return null;
 return key;
}

// Keep bounded, source-independent diagnostics when a later worker projection
// fails. Never publish prompts, model content, provider error text or secrets.
export function boundedRegisteredCapabilityCheckpoint(action,result){
 const code=v=>typeof v==='string'&&/^[A-Z0-9_]{3,100}$/.test(v)?v:null;
 if(!KEY.test(action||'')||!code(result?.status)||
    result.original_job_completed!==false||result.production_changed!==false)return null;
 return Object.freeze({capability_key:action,status:code(result.status),
  provider_failure_reason:code(result.provider_failure_reason),
  continuity_blocker_code:code(result.continuity_blocker_code),
  isolated_authority_read_attempts:[0,1,2].includes(result.isolated_authority_read_attempts)?
   result.isolated_authority_read_attempts:null,
  original_job_completed:false,production_changed:false});
}


// The durable canonical event claim selects one evidence-only capability.
// These are installed capability types, not a hard-coded sequence of jobs.
// An ordinary claim selects none; conflicting evidence modes fail closed.
const evidenceModes=Object.freeze({
 source_check_only:Object.freeze({
  key:'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',
  releaseStage:'CURRENT_SOURCE_CHECK_RELEASE_ATTESTATION',
  publicationStage:'CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION',
  errorPrefix:'CURRENT_SOURCE_VERIFICATION',
  fenceError:'CURRENT_SOURCE_VERIFICATION_RUNTIME_FENCE_REJECTED',
  witnessError:'CURRENT_SOURCE_VERIFICATION_RELEASE_WITNESS_UNVERIFIED',
  attestationError:'CURRENT_SOURCE_VERIFICATION_ATTESTATION_UNVERIFIED'
 }),
 builder_failure_triage_only:Object.freeze({
  key:'TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY',
  releaseStage:'BUILDER_FAILURE_TRIAGE_RELEASE_ATTESTATION',
  publicationStage:'BUILDER_FAILURE_TRIAGE_RESPONSE_PUBLICATION',
  errorPrefix:'BUILDER_FAILURE_TRIAGE',
  fenceError:'BUILDER_FAILURE_TRIAGE_RUNTIME_FENCE_REJECTED',
  witnessError:'BUILDER_FAILURE_TRIAGE_WITNESS_UNVERIFIED',
  attestationError:'BUILDER_FAILURE_TRIAGE_ATTESTATION_UNVERIFIED'
 }),
 diagnostic_test_preparation_only:Object.freeze({
  key:'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC',
  releaseStage:'DIAGNOSTIC_TEST_PREPARATION_RELEASE_ATTESTATION',
  publicationStage:'DIAGNOSTIC_TEST_PREPARATION_RESPONSE_PUBLICATION',
  errorPrefix:'DIAGNOSTIC_TEST_PREPARATION',
  fenceError:'DIAGNOSTIC_TEST_PREPARATION_RUNTIME_FENCE_REJECTED',
  witnessError:'DIAGNOSTIC_TEST_PREPARATION_WITNESS_UNVERIFIED',
  attestationError:'DIAGNOSTIC_TEST_PREPARATION_COMPLETION_ATTESTATION_UNVERIFIED'
 }),
 diagnostic_only:Object.freeze({
  key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  releaseStage:'DIAGNOSTIC_INVESTIGATION_RELEASE_ATTESTATION',
  publicationStage:'DIAGNOSTIC_INVESTIGATION_RESPONSE_PUBLICATION',
  errorPrefix:'DIAGNOSTIC_INVESTIGATION',
  fenceError:'DIAGNOSTIC_INVESTIGATION_RUNTIME_FENCE_REJECTED',
  witnessError:'DIAGNOSTIC_INVESTIGATION_WITNESS_UNVERIFIED',
  attestationError:'DIAGNOSTIC_INVESTIGATION_COMPLETION_ATTESTATION_UNVERIFIED'
 }),
 ledger_return_only:Object.freeze({
  key:'RETURN_VERIFIED_INVOCATION_OBSERVATIONS_NO_REPLAY',
  releaseStage:'LEDGER_RETURN_RELEASE_ATTESTATION',
  publicationStage:'LEDGER_RETURN_RESPONSE_PUBLICATION',
  errorPrefix:'LEDGER_RETURN',
  fenceError:'LEDGER_RETURN_RUNTIME_FENCE_REJECTED',
  witnessError:'LEDGER_RETURN_RELEASE_WITNESS_UNVERIFIED',
  attestationError:'LEDGER_RETURN_ATTESTATION_UNVERIFIED'
 }),
 terminal_technical_evidence_only:Object.freeze({
  key:'READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY',
  releaseStage:'TERMINAL_TECHNICAL_EVIDENCE_RELEASE_ATTESTATION',
  publicationStage:'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION',
  errorPrefix:'TERMINAL_TECHNICAL',
  fenceError:'TERMINAL_TECHNICAL_EVIDENCE_RUNTIME_FENCE_REJECTED',
  witnessError:'TERMINAL_TECHNICAL_EVIDENCE_WITNESS_UNVERIFIED',
  attestationError:'TERMINAL_TECHNICAL_COMPLETION_ATTESTATION_UNVERIFIED'
 }),
 independent_review_only:Object.freeze({
  key:'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
  releaseStage:'INDEPENDENT_INVESTIGATION_REVIEW_RELEASE_ATTESTATION',
  publicationStage:'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION',
  errorPrefix:'INDEPENDENT_INVESTIGATION_REVIEW',
  fenceError:'INDEPENDENT_INVESTIGATION_REVIEW_RUNTIME_FENCE_REJECTED',
  witnessError:'INDEPENDENT_INVESTIGATION_REVIEW_RELEASE_WITNESS_UNVERIFIED',
  attestationError:'INDEPENDENT_INVESTIGATION_REVIEW_ATTESTATION_UNVERIFIED'
 }),
 investigation_only:Object.freeze({
  key:'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY',
  releaseStage:'VERIFIED_SUSPENSION_INVESTIGATION_RELEASE_ATTESTATION',
  publicationStage:'SUSPENSION_INVESTIGATION_RESPONSE_PUBLICATION',
  errorPrefix:'SUSPENSION_INVESTIGATION',
  fenceError:'SUSPENSION_INVESTIGATION_RUNTIME_FENCE_REJECTED',
  witnessError:'SUSPENSION_INVESTIGATION_RELEASE_WITNESS_UNVERIFIED',
  attestationError:'SUSPENSION_INVESTIGATION_ATTESTATION_UNVERIFIED'
 })
});
// Result contracts describe existing capability outputs, not a job sequence.
const verifiedEvidenceOutcomeByCapability=Object.freeze({
 TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY:Object.freeze(['SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED']),
 QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC:Object.freeze(['DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN']),
 REQUALIFY_EXISTING_CONTINUITY_SOURCE:Object.freeze(['DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED']),
 RETURN_VERIFIED_INVOCATION_OBSERVATIONS_NO_REPLAY:Object.freeze(['LEDGER_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN']),
 READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY:Object.freeze(['TERMINAL_TECHNICAL_EVIDENCE_RETURNED_ORIGINAL_OPEN']),
 INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY:Object.freeze([
  'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN',
  'SIGNED_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_ORIGINAL_OPEN',
  'PROVIDER_COMMITTED_SETTLEMENT_QUALIFICATION_REQUIRED',
  'PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED',
  'PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK']),
 INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY:Object.freeze(['SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK'])
});
export function hasVerifiedEvidenceCapabilityOutcome(capability,status,{claimedReceipt,review,sourceReceipt}={}){
 if(capability==='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'){
  const d=claimedReceipt?.source_check_scope;
  return d?.source_check_only===true&&status==='EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN'&&
   sourceReceipt?.status===status&&sourceReceipt.receipt_independently_reread===true&&sourceReceipt.canonical_source_receipt_recorded===true&&
   sourceReceipt.event_id===d.event_id&&sourceReceipt.worker_run_id===d.worker_run_id&&sourceReceipt.shift_id===d.shift_id&&
   sourceReceipt.owner_id===d.owner_id&&sourceReceipt.original_work_id===d.original_work_id&&sourceReceipt.source_ref===d.source_ref&&
   sourceReceipt.historical_review_receipt_sha256===d.historical_review_receipt_sha256&&SHA.test(sourceReceipt.receipt_sha256||'')&&
   ['execution_authorized','replay_authorized','installation_authorized','original_job_completed','production_changed',
    'current_execution_target_qualified','investigation_authorized'].every(k=>sourceReceipt[k]===false);
 }
 const pinned=claimedReceipt?.pinned_builder_review_only===true;
 if(pinned||status==='PINNED_HISTORICAL_SOURCE_REOBSERVED'){
  return pinned&&capability==='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'&&
   status==='PINNED_HISTORICAL_SOURCE_REOBSERVED'&&
   claimedReceipt.status==='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'&&
   claimedReceipt.independent_review_only===true&&claimedReceipt.maintenance_diagnostic_review===true&&
   claimedReceipt.execution_authorized===false&&claimedReceipt.production_changed===false&&
   review?.status===status&&review.independent_review_receipt_recorded===true&&
   review.historical_source_verified===true&&review.current_execution_target_qualified===false&&
   UUID.test(claimedReceipt.event_id||'')&&UUID.test(claimedReceipt.worker_run_id||'')&&
   /^sha256:[a-f0-9]{64}$/.test(claimedReceipt.investigation_receipt_sha256||'')&&
   review.review_event_id===claimedReceipt.event_id&&review.review_worker_run_id===claimedReceipt.worker_run_id&&
   review.owner_id===claimedReceipt.owner_id&&review.shift_id===claimedReceipt.shift_id&&
   review.original_work_id===claimedReceipt.original_work_id&&review.source_ref===claimedReceipt.source_ref&&
   review.investigation_receipt_sha256===claimedReceipt.investigation_receipt_sha256&&
   /^sha256:[a-f0-9]{64}$/.test(review.independent_review_receipt_sha256||'')&&
   ['execution_authorized','replay_authorized','installation_authorized','original_job_completed','production_changed']
    .every(k=>review[k]===false);
 }
 return typeof capability==='string'&&typeof status==='string'&&
  Object.hasOwn(verifiedEvidenceOutcomeByCapability,capability)&&
  verifiedEvidenceOutcomeByCapability[capability].includes(status);
}
export function selectClaimedEvidenceCapability({receipt,delivery,workerRunId}={}){
 if(receipt?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||
    !UUID.test(workerRunId||'')||!UUID.test(delivery?.event_id||'')||
    !UUID.test(delivery?.shift_id||'')||
    receipt.event_id!==delivery.event_id||receipt.shift_id!==delivery.shift_id||
    receipt.worker_run_id!==workerRunId||receipt.execution_authorized!==false||
    receipt.original_job_completed!==false||receipt.production_changed!==false)
  throw Error('CANONICAL_GOVERNED_WAKE_NOT_DURABLY_CLAIMED');
 const modes=Object.keys(evidenceModes).filter(k=>receipt[k]===true);
 if(modes.length>1)throw Error('GOVERNED_WAKE_CONFLICTING_EVIDENCE_LANES');
 if(modes.length===0){
  if(delivery.kind==='DIAGNOSTIC')throw Error('DIAGNOSTIC_EVENT_CLAIM_MISSING');
  return null;
 }
 const mode=evidenceModes[modes[0]];
 if(modes[0]==='source_check_only'){
  const d=receipt.source_check_scope;
  if(delivery.kind!=='DIAGNOSTIC'||receipt.owner_id!==delivery.owner_id||
   d?.source_check_only!==true||d.event_id!==delivery.event_id||d.shift_id!==delivery.shift_id||
   d.owner_id!==delivery.owner_id||d.worker_run_id!==workerRunId||
   d.investigation_authorized!==false||d.execution_authorized!==false||d.replay_authorized!==false)
   throw Error(mode.fenceError);
 }else if(modes[0]==='builder_failure_triage_only'){
  const d=receipt.builder_failure_triage_scope;
  if(delivery.kind!=='DIAGNOSTIC'||receipt.owner_id!==delivery.owner_id||
   d?.schema!=='reality-saved-signed-builder-failure-for-triage-v1'||d.owner_id!==delivery.owner_id||
   d.shift_id!==delivery.shift_id||d.event_id!==delivery.event_id||d.triage_worker_run_id!==workerRunId||
   d.triage_worker_release_sha!==delivery.release_sha||!UUID.test(d.builder_incident_id||'')||
   !UUID.test(d.maintenance_id||'')||!UUID.test(d.failed_worker_run_id||'')||d.failed_worker_run_id===workerRunId||
   !/^sha256:[a-f0-9]{64}$/.test(d.failure_receipt_sha256||'')||!safeRef(d.source_ref)||
   d.read_only!==true||d.investigation_only!==true||
   ['execution_authorized','replay_authorized','source_read_authorized','installation_authorized',
    'production_changed','original_job_completed'].some(k=>d[k]!==false))throw Error(mode.fenceError);
 }else if(modes[0]==='diagnostic_only'){
  if(delivery.kind!=='DIAGNOSTIC'||receipt.owner_id!==delivery.owner_id||
   !UUID.test(receipt.diagnostic_incident_id||'')||!/^sha256:[a-f0-9]{64}$/.test(receipt.diagnostic_evidence_sha256||'')||
   !/^work:[a-f0-9]{32}$/.test(receipt.original_work_id||'')||typeof receipt.source_ref!=='string'||
   receipt.replay_authorized!==false||receipt.installation_authorized!==false||receipt.parent_continuation_stage!=null)
   throw Error(mode.fenceError);
 }else if(modes[0]==='diagnostic_test_preparation_only'){
  const d=receipt.diagnostic_test_scope;
  if(delivery.kind!=='DIAGNOSTIC'||receipt.owner_id!==delivery.owner_id||d?.owner_id!==delivery.owner_id||
   d.shift_id!==delivery.shift_id||d.original_work_id!==receipt.original_work_id||d.source_ref!==receipt.source_ref||
   d.schema!=='reality-qualified-diagnostic-test-scope-v1'||d.status!=='EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'||
   d.next_action!==mode.key||!UUID.test(d.maintenance_id||'')||!UUID.test(d.review_worker_run_id||'')||
   d.review_worker_run_id===workerRunId||!SHA.test(d.review_receipt_sha256||'')||!SHA.test(d.grant_receipt_sha256||'')||
   !/^work:[a-f0-9]{32}$/.test(d.original_work_id||'')||!safeRef(d.source_ref)||
   d.test_preparation_authorized!==true||d.local_read_only_test_authorized!==true||d.read_only!==true||
   ['ci_provider_dispatch_authorized','external_publication_authorized','execution_authorized','installation_authorized',
    'business_execution_authorized','original_job_completed','production_changed','replay_authorized','root_cause_verified','frozen_red_verified'].some(k=>d[k]!==false)||
   receipt.replay_authorized!==false||receipt.installation_authorized!==false||receipt.parent_continuation_stage!=null)
   throw Error(mode.fenceError);
 }else if(modes[0]==='independent_review_only'&&receipt.maintenance_diagnostic_review===true){
  if(delivery.kind!=='DIAGNOSTIC'||receipt.owner_id!==delivery.owner_id||
   !SHA.test(receipt.investigation_receipt_sha256||'')||
   !/^work:[a-f0-9]{32}$/.test(receipt.original_work_id||'')||!safeRef(receipt.source_ref)||
   receipt.replay_authorized!==false||receipt.installation_authorized!==false||receipt.parent_continuation_stage!=null)
   throw Error(mode.fenceError);
 }else if(delivery.kind!=='RESUME'||receipt.maintenance_diagnostic_review===true)throw Error(mode.fenceError);
 return mode;
}


// Scope the legacy engineering fan-out to its own work. An independently
// identified exact review event needs review qualification/dispatch, not
// unrelated corrective drafts, CI canaries, installation or settlement.
// This is a scheduling decision ONLY: it grants no action, retry or approval.
// All other event kinds retain the installed engineering path until their
// own durable capability selection is independently established.
export function selectEngineeringDispatchScope({
 trigger,continuity,delivery,wake,canonicalEventRuntime,strictContinuityCycle
}={}){
 const legacy='EXISTING_SIGNED_SHIFT_ENGINEERING';
 const guard=continuity?.shared_continuity_guard;
 const events=continuity?.event_resume_shadow?.ready_event_refs;
 if(canonicalEventRuntime!==true||strictContinuityCycle!==true||
    delivery?.kind!=='RESUME'||!UUID.test(delivery.event_id||'')||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    wake.shift_id!==delivery.shift_id||
    trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_BLOCKED'||
    trigger.reason!=='CURRENT_CATEGORIZED_REVIEW_SCOPE_REQUIRED'||
    trigger.dispatch_permitted!==false||
    trigger.execution_authorized_by_trigger!==false||
    trigger.original_job_completed!==false||
    continuity?.owner_id!==delivery.owner_id||continuity.shift_id!==delivery.shift_id||
    guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
    guard.execution_authorized!==false||guard.original_job_completed!==false||
    !Array.isArray(events))return legacy;
 const matches=events.filter(e=>e?.event_id===delivery.event_id);
 if(matches.length!==1)return legacy;
 const event=matches[0];
 if(event.event_kind!=='QUALIFIER_PROOF_CHANGED'||
    event.next_qualified_action!=='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'||
    event.continuity_revision!==guard.revision||
    event.continuity_head_sha256!==guard.continuity_head_sha256||
    event.executor_invoked!==false||event.execution_authorized!==false)
  return legacy;
 return 'EXACT_CLAIMED_REVIEW_CAPABILITY_ONLY';
}


// Common selection rule for independently qualified proof-change events.
// Capability names are data from Continuity, not a predetermined workflow.
// Callers still validate the current signed event, revision, and runtime;
// the selected adapter must enforce its own consequence-specific proof/claim.
export function resolveQualifiedCapabilityKey({
 event,handoff,qualifications,registeredActionKeys=[]
}={}){
 const key=event?.next_qualified_action;
 if(event?.event_kind!=='QUALIFIER_PROOF_CHANGED'||
    !KEY.test(key||'')||!UUID.test(event.event_id||'')||
    !/^work:[a-f0-9]{32}$/.test(event.original_work_id||'')||
    !safeRef(event.source_ref)||!SHA.test(event.source_receipt_sha256||'')||
    event.executor_invoked!==false||event.execution_authorized!==false||
    handoff?.continuity_identity_verified!==true||handoff.qualifier_digest_verified!==true||
    handoff.source_ref!==event.source_ref||handoff.original_work_id!==event.original_work_id||
    handoff.qualifier_receipt_sha256!==event.source_receipt_sha256||
    (handoff.next_qualified_action!==undefined&&handoff.next_qualified_action!==key)||
    handoff.execution_authorized!==false||handoff.original_job_completed!==false||
    !Array.isArray(qualifications)||qualifications.length!==1||
    qualifications[0]?.source_ref!==event.source_ref||
    qualifications[0].original_work_id!==event.original_work_id||
    qualifications[0].qualifier_receipt_sha256!==event.source_receipt_sha256||
    qualifications[0].next_qualified_action!==key)
  return null;
 return selectRegisteredCapabilityKey({key,registeredActionKeys});
}


// Common registry lookup for all verified selector inputs. The registry
// contains installed capability TYPES; this function never grants authority.
export function selectRegisteredCapabilityKey({key,registeredActionKeys=[]}={}){
 if(!KEY.test(key||'')||!Array.isArray(registeredActionKeys)||
    registeredActionKeys.length>32||registeredActionKeys.some(k=>!KEY.test(k||''))||
    new Set(registeredActionKeys).size!==registeredActionKeys.length)return null;
 return registeredActionKeys.includes(key)?key:null;
}


// Existing service-only CI candidate selectors provide the current work,
// not an instruction to run a procedural engineering chain. Both protocol
// versions are one installed capability; the exact attempt is data.
export function selectCorrectiveCiCapability({wake,candidate,registeredActionKeys=[]}={}){
 const key=selectRegisteredCapabilityKey({key:'RUN_INDEPENDENT_CORRECTIVE_CI',registeredActionKeys});
 const version=candidate?.status==='EXACT_SAME_SHIFT_CORRECTIVE_DRAFT_READY_FOR_CI'?1:
  candidate?.status==='SAME_ORIGINAL_RECOVERY_CANDIDATE_READY_FOR_CI'?2:null;
 if(!key||!version||wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    !UUID.test(wake.shift_id||'')||wake.shift_id!==candidate.shift_id||
    wake.installation_authorized!==false||wake.production_changed!==false||
    !UUID.test(candidate.owner_id||'')||
    !/^work:[a-f0-9]{32}$/.test(candidate.original_work_id||'')||
    !/^[a-f0-9]{40}$/.test(candidate.source_commit_sha||'')||
    !SHA.test(candidate.proposed_sha256||'')||
    !/^resp_[A-Za-z0-9_-]{4,160}$/.test(candidate.model_response_id||'')||
    candidate.installation_authorized!==false||candidate.original_job_completed!==false||
    candidate.production_changed!==false||
    (version===2&&(!UUID.test(candidate.attempt_id||'')||
      !Number.isSafeInteger(candidate.attempt_number)||candidate.attempt_number<2||
      candidate.attempt_number>8)))return null;
 return Object.freeze({key,version,expectedScope:Object.freeze({
  owner_id:candidate.owner_id,shift_id:candidate.shift_id,
  original_work_id:candidate.original_work_id,source_commit_sha:candidate.source_commit_sha,
  proposed_sha256:candidate.proposed_sha256,model_response_id:candidate.model_response_id,
  ...(version===2?{attempt_id:candidate.attempt_id,attempt_number:candidate.attempt_number}:{})
 })});
}

// Source-backed investigator context, not a capability claim. A historical
// release witness is usable only for the same owner, shift and running release.
// A missing witness does not prove that a capability is absent or authorize it.
export function buildObservedRecoveryContext({
 ownerId,shiftId,incidentId,runningReleaseSha,releaseReadback,actionReadback,now=Date.now()
}={}){
 const absent=Object.freeze({status:'CURRENT_RELEASE_CAPABILITY_WITNESS_UNAVAILABLE',
  observed_capability_keys:[],execution_authorized:false});
 const noHistory=Object.freeze({status:'CURRENT_INCIDENT_ACTION_HISTORY_UNAVAILABLE',
  actions:[],execution_authorized:false});
 const valid=UUID.test(ownerId||'')&&UUID.test(shiftId||'')&&UUID.test(incidentId||'')&&Number.isFinite(now);
 let release=absent,history=noHistory;
 if(valid&&/^[a-f0-9]{40}$/.test(runningReleaseSha||'')&&
  releaseReadback?.status==='SIGNED_RELEASE_COMPLETED_WORKER_WAKES_READ_ONLY'&&
  releaseReadback.shift_id===shiftId&&releaseReadback.read_only===true&&
  releaseReadback.release_activated===false&&releaseReadback.original_job_completed===false&&
  Array.isArray(releaseReadback.wakes)&&releaseReadback.wakes.length<=10){
  const matches=releaseReadback.wakes.filter(w=>{
   const recorded=Date.parse(w?.recorded_at),finished=Date.parse(w?.finished_at);
   return w?.owner_id===ownerId&&w.shift_id===shiftId&&w.running_release_sha===runningReleaseSha&&
    w.operating_lane==='NORMAL_SIGNED_SHIFT'&&UUID.test(w.worker_run_id||'')&&
    UUID.test(w.release_claim_id||'')&&SHA.test(w.release_receipt_sha256||'')&&
    Number.isFinite(recorded)&&Number.isFinite(finished)&&recorded<=finished&&finished<=now&&
    now-recorded<=30*60*1000&&Array.isArray(w.registered_capabilities)&&w.registered_capabilities.length<=32&&
    w.registered_capabilities.every(k=>KEY.test(k))&&
    new Set(w.registered_capabilities).size===w.registered_capabilities.length;
  }).sort((a,b)=>Date.parse(b.recorded_at)-Date.parse(a.recorded_at));
  if(matches.length){
   const w=matches[0];
   release=Object.freeze({status:'SAME_RELEASE_COMPLETED_WORKER_CAPABILITIES_OBSERVED',
    worker_run_id:w.worker_run_id,release_sha:w.running_release_sha,
    release_receipt_sha256:w.release_receipt_sha256,observed_at:w.recorded_at,
    observed_capability_keys:[...w.registered_capabilities],
    current_claim_required:true,execution_authorized:false});
  }
 }
 if(valid&&actionReadback?.status==='OWNER_SIGNED_SHIFT_RECOVERY_ACTIONS_READ_ONLY'&&
  actionReadback.owner_id===ownerId&&actionReadback.owner_scope_verified===true&&
  actionReadback.read_only===true&&actionReadback.execution_authorized===false&&
  actionReadback.owner_approval_granted===false&&actionReadback.installation_authorized===false&&
  actionReadback.production_changed===false&&Array.isArray(actionReadback.items)&&
  actionReadback.items.length<=8&&actionReadback.count===actionReadback.items.length){
  const actions=actionReadback.items.filter(a=>a?.incident_id===incidentId&&a.shift_id===shiftId&&
    a.read_only===true&&a.original_job_completed===false&&a.owner_approval_granted_by_read===false&&
    a.installation_authorized===false&&a.production_changed===false&&
    KEY.test(a.governed_action||'')&&SHA.test(a.action_receipt_sha256||'')&&
    UUID.test(a.action_worker_run_id||'')&&Number.isFinite(Date.parse(a.action_recorded_at))&&
    Date.parse(a.action_recorded_at)<=now).map(a=>({
    action:a.governed_action,action_receipt_sha256:a.action_receipt_sha256,
    action_worker_run_id:a.action_worker_run_id,recorded_at:a.action_recorded_at,
    independent_review_receipt_sha256:a.action_independently_rechecked===true&&
     UUID.test(a.independent_review_worker_run_id||'')&&a.independent_review_worker_run_id!==a.action_worker_run_id&&
     SHA.test(a.independent_review_receipt_sha256||'')?a.independent_review_receipt_sha256:null,
    independent_review_status:KEY.test(a.independent_review_status||'')?a.independent_review_status:null
   }));
  history=Object.freeze({status:'CURRENT_INCIDENT_RECOVERY_HISTORY_OBSERVED',actions,
   bounded_recent_owner_history:true,execution_authorized:false});
 }
 return Object.freeze({schema:'reality-observed-recovery-context-v1',release,history,
  read_only:true,execution_authorized:false,new_attempt_authorized:false,
  original_job_completed:false,production_changed:false});
}


// Decision-only contract for the generalized Universe admission handoff.
// All inputs must come from a future authenticated canonical DB readback, not
// an LLM, client, or UI. This function validates consistency, not signatures.
// It never admits, claims, grants authority, consumes budget, or calls a
// provider. The existing transactional admission gate must recheck all
// evidence, scope, revocation, head and budget under lock before a write.
export function planUniverseOriginalAdmission({readback,signedSourceAdmission=null,registeredActionKeys=[],nowMs}={}){
 const out=(status,other={})=>bounded(status,{...other,read_only:true,
  original_job_admitted:false,execution_authorized:false,warrant_granted:false});
 // Existing one-use source admission uses its native, independently bound
 // event/lease/authority contract. Do not turn it into a fictional generic
 // business warrant or budget. Both contracts require the native atomic gate.
 if(signedSourceAdmission!==null){
  const s=signedSourceAdmission;
  if(readback!=null||s?.delivery?.kind!=='SOURCE_ADMISSION'||
     !Array.isArray(registeredActionKeys)||registeredActionKeys.length>32||
     registeredActionKeys.some(k=>!KEY.test(k||''))||
     new Set(registeredActionKeys).size!==registeredActionKeys.length)
   return out('UNIVERSE_ADMISSION_READBACK_REQUIRED',{decisions:[]});
  const key=selectRegisteredSignedEventCapability({...s,registeredActionKeys});
  if(!key)return out('UNIVERSE_ADMISSION_READBACK_REQUIRED',{decisions:[]});
  return out('UNIVERSE_ADMISSION_DECISIONS_READ_ONLY',{
   owner_id:s.graph.owner_id,shift_id:s.graph.shift_id,
   decisions:Object.freeze([Object.freeze({
    source_event_id:s.delivery.event_id,capability_key:key,
    proof_basis:'EXACT_SIGNED_NATIVE_ADMISSION_CLAIM',
    decision:'CANDIDATE_REQUIRES_ATOMIC_ADMISSION_RECHECK',
    next_action:'RECHECK_EXISTING_CANONICAL_ADMISSION_GATE',
    original_job_admitted:false,execution_authorized:false})])});
 }
 const hash=x=>SHA.test(x||'');
 const identity=x=>UUID.test(x||'');
 const validInt=x=>Number.isSafeInteger(x)&&x>=0;
 const validTime=x=>Number.isSafeInteger(x)&&x>0;
 const r=readback;
 if(!r||r.status!=='CANONICAL_UNIVERSE_ADMISSION_READBACK'||
    !identity(r.owner_id)||!identity(r.shift_id)||!identity(r.continuity_root_id)||
    !hash(r.continuity_head_sha256)||!validInt(r.continuity_revision)||
    !validTime(nowMs)||!validTime(r.observed_at_ms)||r.observed_at_ms>nowMs||
    nowMs-r.observed_at_ms>60_000||
    !Array.isArray(r.obligations)||r.obligations.length>500||
    !Array.isArray(registeredActionKeys)||registeredActionKeys.length>32||
    registeredActionKeys.some(k=>!KEY.test(k))||
    new Set(registeredActionKeys).size!==registeredActionKeys.length)
  return out('UNIVERSE_ADMISSION_READBACK_REQUIRED',{decisions:[]});
 const actions=new Set(registeredActionKeys);
 const seen=new Map();
 for(const c of r.obligations){
  if(c&&identity(c.source_event_id))
   seen.set(c.source_event_id,(seen.get(c.source_event_id)||0)+1);
 }
 const decisions=r.obligations.map(c=>{
  const d=(decision,next_action=null)=>Object.freeze({
   source_event_id:identity(c?.source_event_id)?c.source_event_id:null,
   ...(decision==='CANDIDATE_REQUIRES_ATOMIC_ADMISSION_RECHECK'?{capability_key:c.capability_key,
    proof_basis:'CANONICAL_SOURCE_WARRANT_AND_BUDGET_READBACK'}:{}),
   decision,next_action,original_job_admitted:false,execution_authorized:false});
  if(!c||c.owner_id!==r.owner_id||c.shift_id!==r.shift_id||
     c.continuity_root_id!==r.continuity_root_id||
     c.continuity_head_sha256!==r.continuity_head_sha256||
     c.continuity_revision!==r.continuity_revision||
     !identity(c.source_event_id)||seen.get(c.source_event_id)!==1||
     !isUniverseAdmissionSourceRef(c.source_ref)||!hash(c.source_epoch_sha256)||
     !hash(c.objective_sha256)||!hash(c.scope_sha256)||
     !hash(c.qualification_receipt_sha256))
   return d('SOURCE_OR_CONTINUITY_BINDING_UNVERIFIED');
  if(c.original_state==='INDEPENDENTLY_SETTLED')
   return d('SETTLED_NO_REPLAY');
  if(c.original_state==='ALREADY_ADMITTED')
   return d('EXISTING_ORIGINAL_RECONCILE_NO_NEW_ADMISSION');
  if(c.original_state!=='NOT_ADMITTED')
   return d('ORIGINAL_STATE_RECHECK_REQUIRED');
  if(c.source_epoch_sha256!==c.current_source_epoch_sha256)
   return d('SOURCE_CHANGED_REQUALIFY');
  if(c.qualification_state!=='INDEPENDENTLY_QUALIFIED')
   return d('INDEPENDENT_QUALIFICATION_REQUIRED');
  if(!KEY.test(c.capability_key||'')||!hash(c.capability_qualification_sha256)||
     !actions.has(c.capability_key))
   return d('QUALIFIED_REGISTERED_CAPABILITY_REQUIRED');
  const w=c.warrant;
  if(!w||w.state!=='ACTIVE'||!identity(w.warrant_id)||
     !hash(w.policy_or_approval_sha256)||w.owner_id!==r.owner_id||
     w.shift_id!==r.shift_id||w.source_event_id!==c.source_event_id||
     w.objective_sha256!==c.objective_sha256||w.scope_sha256!==c.scope_sha256||
     w.source_epoch_sha256!==c.source_epoch_sha256||
     w.continuity_root_id!==r.continuity_root_id||
     w.continuity_head_sha256!==r.continuity_head_sha256||
     w.continuity_revision!==r.continuity_revision||
     w.capability_key!==c.capability_key||
     !validTime(w.starts_at_ms)||!validTime(w.expires_at_ms)||
     w.starts_at_ms>nowMs||w.expires_at_ms<=nowMs||
     w.expires_at_ms-w.starts_at_ms>8*60*60*1000)
   return d('EXACT_BOUNDED_WARRANT_REQUIRED','PREPARE_SCOPED_WARRANT_PROPOSAL');
  if(!validInt(c.required_budget_units)||c.required_budget_units===0||
     !validInt(w.remaining_budget_units)||
     typeof c.budget_unit!=='string'||!c.budget_unit||
     c.budget_unit!==w.budget_unit||
     c.required_budget_units>w.remaining_budget_units)
   return d('BUDGET_RECHECK_REQUIRED');
  return d('CANDIDATE_REQUIRES_ATOMIC_ADMISSION_RECHECK',
   'RECHECK_EXISTING_CANONICAL_ADMISSION_GATE');
 });
 return out('UNIVERSE_ADMISSION_DECISIONS_READ_ONLY',{
  owner_id:r.owner_id,shift_id:r.shift_id,decisions:Object.freeze(decisions)});
}

// Admission source identity is not a callable endpoint. Connector and saved
// Chat references must be canonical IDs; never accept a provider URL to invoke.
export function isUniverseAdmissionSourceRef(value){
 return typeof value==='string'&&(safeRef(value)||
  /^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value)||
  /^supabase:reality_chat_messages:[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value));
}
export function validateUniverseAdmissionInventory(r,{ownerId=null,workerRunId=null}={}){
 if(!r||r.status!=='OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY'||
    !UUID.test(r.owner_id||'')||(ownerId!==null&&r.owner_id!==ownerId)||
    (workerRunId!==null&&r.worker_run_id!==workerRunId)||
    (r.shift_id!==null&&!UUID.test(r.shift_id||''))||
    r.read_only!==true||r.original_job_admitted!==false||
    r.owner_approval_granted!==false||r.warrant_granted!==false||
    r.execution_authorized!==false||r.installation_authorized!==false||
    r.production_changed!==false||r.budget_reservation_verified!==false||
    r.canonical_admission_contract_complete!==false||
    !Number.isSafeInteger(r.observed_at_ms)||!Array.isArray(r.items)||r.items.length>60||
    !['route_count','unlinked_nonterminal_count','current_independent_source_review_count',
      'exact_business_warrant_gap_count','linked_independent_settlement_count','active_shift_count']
      .every(k=>Number.isSafeInteger(r[k])&&r[k]>=0)||
    r.items.some(i=>!i||typeof i.intake_family!=='string'||typeof i.intake_key!=='string'||
      !KEY.test(i.next_admission_gate||'')||i.execution_authorized!==false||
      i.approval_ready!==false))
  throw Error('UNIVERSE_ADMISSION_INVENTORY_UNVERIFIED');
 return r;
}


// Shared projection for both governed and ordinary conversational cognition.
// The inventory is not a verified outcome, a job or an authorization.
export function projectUniverseAdmissionObservations(inventory,ownerId){
 let r;try{r=validateUniverseAdmissionInventory(inventory,{ownerId});}
 catch{return [];}
 if(!UUID.test(ownerId||'')||Date.now()-r.observed_at_ms>60_000||
    r.observed_at_ms>Date.now()+1000)return [];
 const item=Object.freeze({
  entry_id:'reality:universe:admission:'+ownerId,
  event_kind:'owner_universe_admission_inventory_observed',
  source_kind:'CANONICAL_OWNER_ADMISSION_INVENTORY_READBACK',
  source_ref:'reality:qualification:owner:'+ownerId,
  epistemic_status:'OBSERVED_READBACK_NOT_EXECUTION_PROOF',
  summary:r.unlinked_nonterminal_count+' nonterminal qualification records lack a linked original; '+
   r.current_independent_source_review_count+' have independently reviewed current source evidence; '+
   r.exact_business_warrant_gap_count+' records have an identified exact business warrant gap. Counts are records, not distinct jobs. '+
   'Bounded budget and canonical admission are not yet established by this read. No approval, job admission, execution or settlement inferred.',
  execution_authorized:false,installation_authorized:false,production_changed:false,
  original_job_completed:false
 });
 return [item];
}
