import {MAINTENANCE_TARGET_REVIEW_RELEASE,exactMaintenanceTargetReviewerDirection}
 from './reality-exact-maintenance-target-review-direction-v1.js';
// Signed worker capability delivery is a separate evidence gate from
// classification, approval, executor claims, verification and settlement.
// An installed preview cannot be called "activated" until the *scheduled*
// worker independently attests to the same release and approved capability.
// This module neither changes aliases, invokes tools, nor grants authority.
const SHA=/^[a-f0-9]{40}$/;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const HASH=/^sha256:[a-f0-9]{64}$/;
const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
const REF=/^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/;
const safe=(status,detail={})=>Object.freeze({
 schema:'reality-signed-worker-capability-delivery-v1',
 status,...detail,
 read_only:true,approval_granted_by_evaluator:false,
 activation_authorized_by_evaluator:false,
 executor_invoked:false,external_effect_performed:false,
 repair_executed:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,
 new_shift_started:false
});

// Distinguish the isolated-runtime proof from a separately isolated
// qualification of an exact canonical benchmark runtime. Never treat them
// as interchangeable, and never permit child execution in the shared lane.
export function validSourceAdmissionScope(s){
 return s?.capability_key==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'&&s.original_work_id===null&&
  ((!Object.hasOwn(s,'additional_source_authority')&&!Object.hasOwn(s,'additional_source_authority_minutes'))||
   (s.additional_source_authority==='EXACT_SOURCE_ADMISSION_ONLY'&&s.additional_source_authority_minutes===480))&&
  UUID.test(s.source_plan_id||'')&&SHA.test(s.source_head_sha||'')&&
  HASH.test(s.source_proof_sha256||'')&&HASH.test(s.source_manifest_sha256||'')&&HASH.test(s.source_plan_digest_sha256||'')&&
  /^https:\/\/github[.]com\/maloney2323\/Reality\/pull\/[1-9][0-9]*$/.test(s.source_ref||'');
}
export const EXACT_BUSINESS_EFFECT_RELEASE='PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH';
export function validExactBusinessEffectReleaseScope(s){
 return s?.capability_key===EXACT_BUSINESS_EFFECT_RELEASE&&s.business_effect_preflight_only===true&&
  s.independent_business_effect_delivery_ci_verified===true&&
  UUID.test(s.business_effect_packet_id||'')&&UUID.test(s.business_effect_event_id||'')&&s.business_effect_event_id!==s.shift_id&&
  HASH.test(s.business_effect_approval_receipt_sha256||'')&&/^[a-f0-9]{64}$/.test(s.source_epoch_fingerprint||'')&&
  Number.isSafeInteger(s.business_effect_delivery_ci_run_id)&&s.business_effect_delivery_ci_run_id>0&&
  s.business_effect_delivery_ci_run_id!==s.gateway_ci_run_id&&
  s.diagnostic_only!==true&&!Object.hasOwn(s,'additional_source_authority')&&
  s.child_execution_enabled===false&&s.parent_delivery_enabled===false&&s.production_changed===false;
}
export const EXACT_SCHEDULED_EVIDENCE_RELEASE='EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY';
export function validExactScheduledEvidenceReleasePins(p){
 return !!p&&UUID.test(p.scheduled_evidence_job_id||'')&&UUID.test(p.scheduled_evidence_event_id||'')&&
  UUID.test(p.scheduled_evidence_inquiry_claim_id||'')&&typeof p.scheduled_evidence_work_key==='string'&&
  p.scheduled_evidence_work_key.length>=1&&p.scheduled_evidence_work_key.length<=200&&
  HASH.test(p.scheduled_evidence_qualification_receipt_sha256||'')&&HASH.test(p.scheduled_evidence_source_epoch_sha256||'');
}
export function validExactScheduledEvidenceReleaseScope(s){
 return s?.capability_key===EXACT_SCHEDULED_EVIDENCE_RELEASE&&validExactScheduledEvidenceReleasePins(s)&&
  s.scheduled_evidence_event_id!==s.shift_id&&s.scheduled_evidence_read_only===true&&
  s.independent_scheduled_evidence_delivery_ci_verified===true&&
  Number.isSafeInteger(s.scheduled_evidence_delivery_ci_run_id)&&s.scheduled_evidence_delivery_ci_run_id>0&&
  s.scheduled_evidence_delivery_ci_run_id!==s.gateway_ci_run_id&&
  !Object.hasOwn(s,'additional_source_authority')&&!Object.hasOwn(s,'additional_source_authority_minutes')&&
  s.diagnostic_only!==true&&s.child_execution_enabled===false&&s.parent_delivery_enabled===false&&s.production_changed===false;
}
export const SAVED_CHAT_CI_RELEASE='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI';
export function qualifiedWorkerRuntime(candidate,env){
 if(candidate?.environment==='ISOLATED_PREVIEW')
  return ![SAVED_CHAT_CI_RELEASE,EXACT_BUSINESS_EFFECT_RELEASE,EXACT_SCHEDULED_EVIDENCE_RELEASE].includes(candidate.capability_key)&&candidate.isolated_database_independently_verified===true;
 if(candidate?.environment!=='CANONICAL_BENCHMARK_PREVIEW'||candidate.isolated_database_independently_verified!==false||
  (env&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'))return false;
 const s=candidate.runtime_scope;
 return !!s&&s.target_environment===candidate.environment&&s.shift_id===candidate.shift_id&&UUID.test(s.owner_id||'')&&
  s.release_sha===candidate.sha&&s.release_ref===candidate.branch&&s.capability_key===candidate.capability_key&&
  s.scheduled_alias===candidate.scheduled_alias&&/^[a-z0-9]{20}$/.test(s.runtime_database_project_ref||'')&&
  /^[a-z0-9]{20}$/.test(s.qualification_database_project_ref||'')&&s.runtime_database_project_ref!==s.qualification_database_project_ref&&
  (!env||(s.runtime_database_project_ref===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&s.qualification_database_project_ref===env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF))&&
  s.runtime_same_shift_verified===true&&s.independent_qualification_branch_verified===true&&s.independent_gateway_ci_verified===true&&
  s.child_execution_enabled===false&&s.parent_delivery_enabled===false&&s.production_changed===false&&
  HASH.test(s.provider_release_proof_sha256||'')&&HASH.test(s.independent_isolation_proof_sha256||'')&&
  HASH.test(s.plan_fingerprint||'')&&HASH.test(s.continuity_head_sha256||'')&&
  UUID.test(s.continuity_root_id||'')&&Number.isSafeInteger(s.continuity_revision)&&s.continuity_revision>0&&
  Number.isSafeInteger(s.cron_job_id)&&s.cron_job_id>0&&Number.isSafeInteger(s.gateway_ci_run_id)&&s.gateway_ci_run_id>0&&
  (s.capability_key==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'?(validSourceAdmissionScope(s)&&s.independent_admission_ci_verified===true&&
   Number.isSafeInteger(s.admission_ci_run_id)&&s.admission_ci_run_id>0&&s.admission_ci_run_id!==s.gateway_ci_run_id):(HASH.test(s.qualifier_receipt_sha256||'')&&/^work:[a-f0-9]{32}$/.test(s.original_work_id||'')))&&(s.capability_key===SAVED_CHAT_CI_RELEASE?
   /^supabase:reality_chat_messages:[a-f0-9-]{36}$/.test(s.source_ref||''):
   /^https:\/\/github[.]com\/maloney2323\/Reality\/(issues|pull)\/[1-9][0-9]*$/.test(s.source_ref||''))&&
  ['REQUALIFY_EXISTING_CONTINUITY_SOURCE','PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY',MAINTENANCE_TARGET_REVIEW_RELEASE,SAVED_CHAT_CI_RELEASE,EXACT_BUSINESS_EFFECT_RELEASE,EXACT_SCHEDULED_EVIDENCE_RELEASE].includes(s.capability_key)&&
  (s.capability_key!==EXACT_BUSINESS_EFFECT_RELEASE||validExactBusinessEffectReleaseScope(s))&&
  (s.capability_key!==EXACT_SCHEDULED_EVIDENCE_RELEASE||validExactScheduledEvidenceReleaseScope(s))&&
  (s.capability_key!==SAVED_CHAT_CI_RELEASE||(s.diagnostic_only!==true&&s.chat_goal_qualification_only===true&&
   s.candidate_ci_only===true&&s.installation_authorized===false&&s.external_publication_authorized===false&&
   s.replay_authorized===false&&/^[a-f0-9]{64}$/.test(s.message_sha256||'')&&
   SHA.test(s.saved_chat_artifact_commit_sha||'')&&HASH.test(s.saved_chat_candidate_sha256||'')&&
   UUID.test(s.saved_chat_request_id||'')&&UUID.test(s.saved_chat_conversation_id||'')&&
   UUID.test(s.saved_chat_publisher_worker_run_id||'')&&UUID.test(s.saved_chat_publish_event_id||'')&&
   /^dpl_[A-Za-z0-9_-]{8,75}$/.test(s.target_deployment_id||'')&&
   HASH.test(s.saved_chat_qualification_set_sha256||'')&&Number.isSafeInteger(s.saved_chat_continuity_ci_run_id)&&
   s.saved_chat_continuity_ci_run_id>0&&s.saved_chat_continuity_ci_run_id!==s.gateway_ci_run_id))&&
  (s.capability_key!==MAINTENANCE_TARGET_REVIEW_RELEASE||(!!exactMaintenanceTargetReviewerDirection(s)&&
   s.maintenance_id===s.exact_target_review_artifact.maintenance_id&&s.independent_target_review_continuity_ci_verified===true&&
   Number.isSafeInteger(s.target_review_continuity_ci_run_id)&&s.target_review_continuity_ci_run_id>0&&
   s.target_review_continuity_ci_run_id!==s.gateway_ci_run_id))&&
  (s.capability_key!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||(
   s.isolated_frozen_ci_only===true&&s.external_publication_authorized===false&&s.installation_authorized===false&&
   HASH.test(s.prepared_ci_runner_proof_sha256||'')&&HASH.test(s.approved_runnable_artifact_sha256||'')&&
   /^sbx_[A-Za-z0-9_-]{8,110}$/.test(s.prepared_ci_sandbox_session_id||'')&&
   /^[a-f0-9]{40}$/.test(s.approved_runnable_commit_sha||'')))&&
  (s.diagnostic_only!==true||(s.capability_key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&
   UUID.test(s.diagnostic_incident_id||'')&&HASH.test(s.diagnostic_evidence_sha256||'')&&
   s.independent_diagnostic_ci_verified===true&&Number.isSafeInteger(s.diagnostic_ci_run_id)&&
   s.diagnostic_ci_run_id>0&&s.diagnostic_ci_run_id!==s.gateway_ci_run_id))&&
  (s.capability_key!=='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'||(
   /^dpl_[A-Za-z0-9_-]{8,75}$/.test(s.isolated_deployment_id||'')&&s.isolated_deployment_id!==s.target_deployment_id&&
   /^[-a-z0-9]+\.vercel\.app$/.test(s.isolated_transport_host||'')&&HASH.test(s.independent_transport_proof_sha256||'')&&
   ['FUNCTIONS_DEPLOYED','MIGRATIONS_PASSED','MIGRATIONS_FAILED'].includes(s.provider_migration_status)&&
   s.exact_runtime_database_contract_verified===true&&
   (!env||(s.isolated_deployment_id===env.REALITY_FINAL_LOOP_REVIEW_ISOLATED_DEPLOYMENT_ID&&s.isolated_transport_host===env.REALITY_FINAL_LOOP_REVIEW_ISOLATED_HOST))));
}
// Compare the JSON evidence returned across the database boundary by value,
// without accepting missing fields, extra fields, coercions, or reordered arrays.
function sameReleaseEvidence(left,right){
 if(left===null||right===null||typeof left!=='object'||typeof right!=='object')
  return left===right&&left!==undefined;
 if(Array.isArray(left)||Array.isArray(right))
  return Array.isArray(left)&&Array.isArray(right)&&left.length===right.length&&
   left.every((value,index)=>Object.hasOwn(left,index)&&Object.hasOwn(right,index)&&sameReleaseEvidence(value,right[index]));
 const keys=Object.keys(left);
 return keys.length===Object.keys(right).length&&
  keys.every(key=>Object.hasOwn(right,key)&&sameReleaseEvidence(left[key],right[key]));
}
export function matchesWorkerReleaseAuthority(candidate,authority){
 if(authority?.target_environment!==candidate?.environment)return false;
 if(candidate.environment==='ISOLATED_PREVIEW')return true;
 const s=candidate.runtime_scope,a=authority.runtime_scope;
 return candidate.environment==='CANONICAL_BENCHMARK_PREVIEW'&&!!s&&!!a&&
  !Array.isArray(s)&&!Array.isArray(a)&&sameReleaseEvidence(s,a);
}

// This is emitted from the *actual signed worker execution process*.
// The attestation is runtime identity, NOT a Vercel alias or CI verdict.
// Missing or unverified system env fails closed (never fabricate a commit).
export function attestSignedWorkerLoadedCapabilities({
 wake,graph,env=process.env,registeredActionKeys=[]
}={}){
 const keys=Array.isArray(registeredActionKeys)?
  [...new Set(registeredActionKeys)]:[];
 if(wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
  graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||
  !UUID.test(wake.shift_id||'')||
  !UUID.test(graph.shift_id||'')||
  !UUID.test(graph.owner_id||'')||
  wake.shift_id!==graph.shift_id||
  graph.installation_authorized!==false||
  graph.production_changed!==false||
  !Array.isArray(registeredActionKeys)||registeredActionKeys.length>32||
  keys.some(x=>!KEY.test(x)))
  return safe('SIGNED_WORKER_CAPABILITY_SCOPE_UNVERIFIED');
 const releaseSha=String(env.VERCEL_GIT_COMMIT_SHA||'');
 const branch=String(env.VERCEL_GIT_COMMIT_REF||'');
 if(env.VERCEL_ENV!=='preview'||!SHA.test(releaseSha)||
  !REF.test(branch)||branch.includes('..')||branch.includes('//'))
  return safe('SIGNED_WORKER_RUNNING_RELEASE_UNVERIFIED',{
   owner_id:graph.owner_id,shift_id:graph.shift_id
  });
 return safe('SIGNED_WORKER_RELEASE_AND_REGISTERED_ACTIONS_OBSERVED',{
  owner_id:graph.owner_id,shift_id:graph.shift_id,
  running_release_sha:releaseSha,running_release_ref:branch,
  registered_capability_keys:Object.freeze(keys),
  registered_capability_count:keys.length,
  // Still requires independent alias binding and exact owner release approval.
  scheduled_worker_alias_verified:false,
  candidate_release_activated:false,
  model_tool_permission_granted:false
 });
}

// An independent release reviewer may evaluate a qualified candidate against
// provider CI, owner approval, current Vercel alias and the signed worker's
// own release receipt. No provider write or authorization is performed here.
export function assessSignedWorkerCapabilityActivation({
 attestation,candidate,ci,approval,alias,targetActionKey
}={}){
 const base={
  schema:'reality-governed-capability-activation-review-v1',
  read_only:true,release_change_performed:false,alias_repointed:false,
  capability_usable_by_llm:false,execution_authorized:false,
  owner_approval_granted:false,repair_executed:false,
  original_job_completed:false,production_changed:false
 };
 const ret=(status,nextAction,details={})=>Object.freeze({
  ...base,status,next_governed_action:nextAction,...details
 });
 if(attestation?.schema!=='reality-signed-worker-capability-delivery-v1'||
  attestation.status!=='SIGNED_WORKER_RELEASE_AND_REGISTERED_ACTIONS_OBSERVED'||
  !UUID.test(attestation.owner_id||'')||
  !UUID.test(attestation.shift_id||'')||
  !SHA.test(attestation.running_release_sha||'')||
  !REF.test(attestation.running_release_ref||'')||
  !Array.isArray(attestation.registered_capability_keys)||
  attestation.registered_capability_keys.some(x=>!KEY.test(x))||
  attestation.read_only!==true||
  attestation.original_job_completed!==false||
  attestation.production_changed!==false||
  attestation.candidate_release_activated!==false||
  !KEY.test(targetActionKey||''))
  return ret('SIGNED_WORKER_RUNTIME_ATTESTATION_MISSING',
   'GET_SIGNED_CURRENT_WORKER_RELEASE_AND_REGISTRY');
 if(!candidate||!SHA.test(candidate.sha||'')||
  !REF.test(candidate.branch||'')||
  candidate.preview_only!==true||
  candidate.provider_deployment_ready!==true||
  !qualifiedWorkerRuntime(candidate)||
  candidate.operating_lane!=='NORMAL_SIGNED_SHIFT'||
  candidate.source_staging_only!==false||
  candidate.owner_packet_handler_registered!==true||
  !UUID.test(candidate.shift_id||'')||
  candidate.shift_id!==attestation.shift_id||
  !KEY.test(candidate.capability_key||'')||
  candidate.capability_key!==targetActionKey||
  candidate.production_changed!==false)
  return ret('QUALIFIED_CAPABILITY_PREVIEW_EVIDENCE_MISSING',
   'INDEPENDENTLY_QUALIFY_PINNED_PREVIEW_RELEASE');
 if(ci?.status!=='INDEPENDENT_FROZEN_CI_PASSED'||
  ci.release_sha!==candidate.sha||
  ci.independently_verified!==true||
  ci.test_source_pinned!==true||
  !Number.isSafeInteger(ci.run_id)||ci.run_id<=0)
  return ret('CANDIDATE_RELEASE_INDEPENDENT_CI_UNVERIFIED',
   'RUN_INDEPENDENT_PINNED_CAPABILITY_ACCEPTANCE');
 if(approval?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||
  approval.owner_id!==attestation.owner_id||
  approval.shift_id!==attestation.shift_id||
  approval.release_sha!==candidate.sha||
  approval.capability_key!==targetActionKey||
  !matchesWorkerReleaseAuthority(candidate,approval)||
  !HASH.test(approval.receipt_sha256||'')||
  !Number.isFinite(Date.parse(approval.approved_at||''))||
  approval.production_change_permitted!==false)
  return ret('QUALIFIED_RELEASE_REQUIRES_EXACT_OWNER_ACTIVATION_AUTHORITY',
   'PRESENT_EXACT_CAPABILITY_RELEASE_AND_SCOPE_FOR_OWNER_APPROVAL',{
    qualified_release_sha:candidate.sha,
    target_capability:targetActionKey
   });
 if(!alias||alias.independently_observed!==true||
  alias.provider!=='VERCEL'||
  !SHA.test(alias.resolved_release_sha||'')||
  !REF.test(alias.resolved_branch||'')||
  alias.preview_only!==true||
  alias.project_verified!==true)
  return ret('SCHEDULED_WORKER_PROVIDER_ALIAS_UNVERIFIED',
   'INDEPENDENTLY_READ_SCHEDULED_WORKER_ALIAS_RELEASE');
 if(alias.resolved_release_sha!==candidate.sha||
  alias.resolved_branch!==candidate.branch)
  return ret('APPROVED_CAPABILITY_NOT_DELIVERED_TO_SCHEDULED_WORKER',
   'GOVERNED_EXACT_PREVIEW_RELEASE_ACTIVATION_REQUIRED',{
    approved_release_sha:candidate.sha,
    observed_scheduled_release_sha:alias.resolved_release_sha,
    alias_change_authorized_by_evaluator:false
   });
 if(attestation.running_release_sha!==candidate.sha||
  attestation.running_release_ref!==candidate.branch)
  return ret('SCHEDULED_WORKER_NOT_YET_ATTESTED_APPROVED_RELEASE',
   'OBSERVE_NEXT_ACTUAL_SIGNED_WORKER_WAKE',{
    approved_release_sha:candidate.sha,
    observed_worker_release_sha:attestation.running_release_sha
   });
 if(!attestation.registered_capability_keys.includes(targetActionKey))
  return ret('APPROVED_RELEASE_LOADED_HANDLER_NOT_REGISTERED',
   'REGISTER_AND_INDEPENDENTLY_TEST_EXACT_CAPABILITY_ADAPTER',{
    approved_release_sha:candidate.sha,target_capability:targetActionKey
   });
 return ret('APPROVED_CAPABILITY_LOADED_AWAITING_SIGNED_EXECUTOR_CLAIM',
  'CLAIM_EXACT_GOVERNED_ACTION_AND_INDEPENDENTLY_VERIFY_OUTCOME',{
   observed_worker_release_sha:attestation.running_release_sha,
   verified_capability_key:targetActionKey,
   release_identity_matches:true,
   // This attests presence, not permission to invoke the LLM or the handler.
   capability_usable_by_llm:false
  });
}


// Independent service-only install adapter for the next signed worker release.
// The caller MUST provide trusted implementations of claimApprovedRelease,
// observeAlias, and assignAlias; no LLM-generated callback or dynamic endpoint
// may be registered here. A one-use service claim, pinned CI and known old
// alias are prerequisites to a single provider assignment.
// This function does not grant a job warrant or certify the resumed original.
export async function deliverOnceApprovedSignedWorkerCapability({
 env=process.env,ownerId,shiftId,targetReleaseSha,targetReleaseRef,
 capabilityKey,scheduledAlias,releaseCandidate,ci,
 claimApprovedRelease,observeAlias,assignAlias
}={}){
 const base=(status,detail={})=>Object.freeze({
  schema:'reality-signed-worker-delivery-executor-v1',
  status,...detail,
  original_job_completed:false,production_changed:false,
  model_tool_permission_granted:false,new_shift_started:false,
  signed_worker_new_release_observed:false,
  independent_original_settlement_verified:false
 });
 if(env.VERCEL_ENV!=='preview'||
  env.REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED!=='true'||
  !UUID.test(ownerId||'')||!UUID.test(shiftId||'')||
  !SHA.test(targetReleaseSha||'')||!REF.test(targetReleaseRef||'')||
  !KEY.test(capabilityKey||'')||
  typeof scheduledAlias!=='string'||
  !/^[a-z0-9-]{6,145}\.vercel\.app$/.test(scheduledAlias)||
  typeof claimApprovedRelease!=='function'||
  typeof observeAlias!=='function'||
  typeof assignAlias!=='function')
  return base('SIGNED_CAPABILITY_DELIVERY_SERVICE_BOUNDARY_UNVERIFIED',{
   provider_assignment_attempted:false
  });
 if(releaseCandidate?.sha!==targetReleaseSha||
  releaseCandidate.branch!==targetReleaseRef||
  releaseCandidate.shift_id!==shiftId||
  releaseCandidate.capability_key!==capabilityKey||
  releaseCandidate.preview_only!==true||
  releaseCandidate.provider_deployment_ready!==true||
  !qualifiedWorkerRuntime(releaseCandidate,env)||
  releaseCandidate.production_changed!==false||
  // A READY staging-only preview would replace normal shift processing with
  // a restricted diagnostic lane. Never point the existing cron at it.
  releaseCandidate.operating_lane!=='NORMAL_SIGNED_SHIFT'||
  releaseCandidate.source_staging_only!==false||
  releaseCandidate.owner_packet_handler_registered!==true||
  ci?.status!=='INDEPENDENT_FROZEN_CI_PASSED'||
  ci.release_sha!==targetReleaseSha||
  ci.independently_verified!==true||
  ci.test_source_pinned!==true||
  !Number.isSafeInteger(ci.run_id)||ci.run_id<=0)
  return base('SIGNED_CAPABILITY_DELIVERY_PINNED_CI_OR_RELEASE_UNVERIFIED',{
   provider_assignment_attempted:false
  });
 // A provider-created READY preview is not the scheduled alias.
 let oldAlias;
 try{oldAlias=await observeAlias(scheduledAlias)}
 catch{return base('SIGNED_CAPABILITY_DELIVERY_PROVIDER_READ_UNAVAILABLE',{
  provider_assignment_attempted:false
 })}
 if(oldAlias?.provider!=='VERCEL'||
  oldAlias.independently_observed!==true||
  oldAlias.preview_only!==true||
  oldAlias.project_verified!==true||
  !SHA.test(oldAlias.resolved_release_sha||'')||
  !REF.test(oldAlias.resolved_branch||''))
  return base('SIGNED_CAPABILITY_DELIVERY_OLD_ALIAS_UNVERIFIED',{
   provider_assignment_attempted:false
  });
 const sameTarget=oldAlias.resolved_release_sha===targetReleaseSha&&oldAlias.resolved_branch===targetReleaseRef;
 const chatVerifier=capabilityKey===SAVED_CHAT_CI_RELEASE;
 // The publication belongs to the same deployed code. Only the exact
 // owner's verifier claim is new; never repoint an alias for this action.
 if(chatVerifier&&(!sameTarget||oldAlias.alias!==scheduledAlias||releaseCandidate.runtime_scope?.owner_id!==ownerId||
   oldAlias.deployment_id!==releaseCandidate.runtime_scope?.target_deployment_id||
   releaseCandidate.runtime_scope.saved_chat_continuity_ci_run_id===ci.run_id))
  return base('SIGNED_SAVED_CHAT_CI_ALIAS_OR_INDEPENDENT_PROOF_UNVERIFIED',{provider_assignment_attempted:false});
 if(sameTarget&&!chatVerifier)
  return base('SIGNED_CAPABILITY_DELIVERY_ALIAS_ALREADY_TARGET_NO_REPLAY',{
   provider_assignment_attempted:false,
   next_governed_action:'OBSERVE_ACTUAL_SIGNED_WORKER_WAKE_ON_SAME_SHIFT'
  });
 // This must be a database-backed atomic one-use installer authorization,
 // not a classifier/PR/CI model claim. The exact old alias commit acts as
 // an optimistic-concurrency fence. A failed claim NEVER calls Vercel.
 let claim;
 try{claim=await claimApprovedRelease({
  owner_id:ownerId,shift_id:shiftId,
  release_sha:targetReleaseSha,release_ref:targetReleaseRef,
  capability_key:capabilityKey,scheduled_alias:scheduledAlias,
  previous_release_sha:oldAlias.resolved_release_sha,
  previous_release_ref:oldAlias.resolved_branch,
  independent_ci_run_id:ci.run_id,
  ...(releaseCandidate.environment==='CANONICAL_BENCHMARK_PREVIEW'?{runtime_scope:releaseCandidate.runtime_scope}:{})
 })}catch{return base('SIGNED_CAPABILITY_DELIVERY_OWNER_CLAIM_UNAVAILABLE',{
  provider_assignment_attempted:false
 })}
 if(claim?.status!=='EXACT_SIGNED_CAPABILITY_DELIVERY_CLAIMED'||
  claim.owner_id!==ownerId||claim.shift_id!==shiftId||
  claim.release_sha!==targetReleaseSha||
  claim.release_ref!==targetReleaseRef||
  claim.capability_key!==capabilityKey||
  claim.scheduled_alias!==scheduledAlias||
  claim.previous_release_sha!==oldAlias.resolved_release_sha||
  claim.previous_release_ref!==oldAlias.resolved_branch||
  claim.independent_ci_run_id!==ci.run_id||
  !matchesWorkerReleaseAuthority(releaseCandidate,claim)||
  claim.one_use_service_claim!==true||
  claim.owner_approved_exact_release!==true||
  !UUID.test(claim.claim_id||'')||
  !HASH.test(claim.approval_receipt_sha256||'')||
  claim.production_change_permitted!==false)
  return base('SIGNED_CAPABILITY_DELIVERY_EXACT_OWNER_AUTHORITY_MISSING',{
   provider_assignment_attempted:false,
   next_governed_action:'PRESENT_PINNED_RELEASE_IN_REALITY_CHAT_FOR_EXACT_APPROVAL'
  });
 // A final independent alias re-read prevents an obsolete approved claim
 // from overwriting a new worker release if another actor raced us.
 let before;
 try{before=await observeAlias(scheduledAlias)}
 catch{return base('SIGNED_CAPABILITY_DELIVERY_PREWRITE_ALIAS_UNVERIFIED',{
  provider_assignment_attempted:false
 })}
 if(before?.independently_observed!==true||
  before.provider!=='VERCEL'||
  before.resolved_release_sha!==oldAlias.resolved_release_sha||
  before.resolved_branch!==oldAlias.resolved_branch)
  return base('SIGNED_CAPABILITY_DELIVERY_OLD_ALIAS_DRIFT_NO_WRITE',{
   provider_assignment_attempted:false
  });
 if(chatVerifier){
  if(before.alias!==scheduledAlias||before.deployment_id!==oldAlias.deployment_id||
    before.preview_only!==true||before.project_verified!==true)
   return base('SIGNED_CAPABILITY_DELIVERY_OLD_ALIAS_DRIFT_NO_WRITE',{provider_assignment_attempted:false});
  return base('SIGNED_CAPABILITY_DELIVERY_ALIAS_VERIFIED_AWAITING_WORKER_WAKE',{
   provider_assignment_attempted:false,claim_id:claim.claim_id,signed_worker_wake_required:true
  });
 }
 // The existing one-use claim is durable before provider mutation. If the
 // acknowledgement is lost, read the actual provider state immediately.
 // An unchanged alias is NOT proof the timed-out write never executed;
 // a target observation is NOT attribution, runtime health or settlement.
 // Do not issue a second POST under any reconciliation outcome.
 const reconcileUncertainAssignment=async(observed,readbackAlreadyAttempted=false)=>{
  if(!readbackAlreadyAttempted){try{observed=await observeAlias(scheduledAlias)}catch{}}
  const verified=observed?.provider==='VERCEL'&&
   observed.independently_observed===true&&observed.preview_only===true&&
   observed.project_verified===true&&SHA.test(observed.resolved_release_sha||'')&&
   REF.test(observed.resolved_branch||'');
  const targetDeployment=releaseCandidate.runtime_scope?.target_deployment_id;
  const targetObserved=verified&&observed.resolved_release_sha===targetReleaseSha&&
   observed.resolved_branch===targetReleaseRef&&
   (!targetDeployment||observed.deployment_id===targetDeployment);
  const previousObserved=verified&&observed.resolved_release_sha===oldAlias.resolved_release_sha&&
   observed.resolved_branch===oldAlias.resolved_branch;
  return Object.freeze({
   claim_id:claim.claim_id,
   modification_surface:'PREVIEW_RELEASE_ALIAS',
   reversibility:'COMPENSATING_PROVIDER_WRITE_REQUIRED',
   provider_readback:targetObserved?'TARGET_OBSERVED':
    previousObserved?'PREVIOUS_OBSERVED':verified?'OTHER_OBSERVED':'UNVERIFIED',
   external_effect_state:'INDETERMINATE',
   reconciliation_required:true,replay_permitted:false,
   runtime_health_verified:false,deficiency_resolved:false
  });
 };
 let attempt;
 try{
  attempt=await assignAlias({
   alias:scheduledAlias,release_sha:targetReleaseSha,
   release_ref:targetReleaseRef,
   owner_id:ownerId,shift_id:shiftId,
   capability_key:capabilityKey,claim_id:claim.claim_id
  })
 }catch{
  // Never replay a potentially successful write. Independent GET only.
  return base('SIGNED_CAPABILITY_DELIVERY_PROVIDER_EFFECT_UNKNOWN_NO_REPLAY',{
   provider_assignment_attempted:true,
   provider_reconciliation:await reconcileUncertainAssignment(),
   next_governed_action:'RECONCILE_EXACT_RELEASE_DELIVERY_WITHOUT_REPLAY'
  });
 }
 // Do not equate HTTP 200 or alias API ack with actual worker activation.
 if(attempt?.provider!=='VERCEL'||attempt.alias!==scheduledAlias||
  attempt.release_sha!==targetReleaseSha||
  attempt.claim_id!==claim.claim_id)
  return base('SIGNED_CAPABILITY_DELIVERY_PROVIDER_RESULT_UNVERIFIED_NO_REPLAY',{
   provider_assignment_attempted:true,
   provider_reconciliation:await reconcileUncertainAssignment(),
   next_governed_action:'RECONCILE_EXACT_RELEASE_DELIVERY_WITHOUT_REPLAY'
  });
 let after;
 try{after=await observeAlias(scheduledAlias)}
 catch{return base('SIGNED_CAPABILITY_DELIVERY_POSTWRITE_READ_UNAVAILABLE_NO_REPLAY',{
  provider_assignment_attempted:true,
  provider_reconciliation:await reconcileUncertainAssignment(undefined,true),
  next_governed_action:'RECONCILE_EXACT_RELEASE_DELIVERY_WITHOUT_REPLAY'
 })}
 if(after?.provider!=='VERCEL'||after.independently_observed!==true||
  after.preview_only!==true||after.project_verified!==true||
  after.resolved_release_sha!==targetReleaseSha||
  after.resolved_branch!==targetReleaseRef)
  return base('SIGNED_CAPABILITY_DELIVERY_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY',{
   provider_assignment_attempted:true,
   provider_reconciliation:await reconcileUncertainAssignment(after,true),
   next_governed_action:'RECONCILE_PROVIDER_ALIAS_EFFECT_WITHOUT_REPLAY'
  });
 return base('SIGNED_CAPABILITY_DELIVERY_ALIAS_VERIFIED_AWAITING_WORKER_WAKE',{
  provider_assignment_attempted:true,
  independent_alias_verified:true,
  approved_release_sha:targetReleaseSha,
  claim_id:claim.claim_id,
  next_governed_action:'OBSERVE_SAME_SIGNED_SHIFT_RELEASE_AND_HANDLER'
 });
}
