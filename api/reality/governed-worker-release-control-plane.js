// Independent authenticated release control plane. Never scheduled inside
// the employee worker and never exposed to underlying LLM tool invocation.
// Read-only inspection is separate from a one-use explicitly owner-approved
// release switch. This endpoint cannot touch cron or mint owner authority.
import crypto from 'node:crypto';
import {returnConfirmedEvidenceRead} from '../../src/reality-governed-auto-trigger-v1.0.js';
import {authenticatedChatSession,assertSameOrigin} from '../../src/reality-private-chat-auth-v0.1.js';
import {shiftDatabase,shiftRpc} from '../../src/reality-governed-shift-boundary-v1.js';
import {createTrustedSignedWorkerReleaseControlPlaneAdapters,releaseFailureReceipt}
 from '../../src/reality-governed-signed-worker-control-plane-adapters-v1.js';
import {qualifyCurrentIsolatedSignedWorkerRelease,projectIsolatedCheckpointApprovalEligibility}
 from '../../src/reality-governed-release-independent-qualification-v1.js';
import {triggerOneGovernedSignedWorkerReleaseSwitch}
 from '../../src/reality-governed-signed-worker-release-switch-trigger-v1.js';
export const maxDuration=60;
const HASH=/^sha256:[a-f0-9]{64}$/;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/;
const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
export function authorizedReleaseOperator(authorization,secret){
 if(typeof authorization!=='string'||typeof secret!=='string'||
  !/^[a-f0-9]{64}$/.test(secret)||!authorization.startsWith('Bearer '))
  return false;
 const candidate=authorization.slice(7);
 return /^[a-f0-9]{64}$/.test(candidate)&&
  crypto.timingSafeEqual(Buffer.from(candidate),Buffer.from(secret));
}
const result=(res,code,status,extra={})=>res.status(code).json({
 status,...extra,production_changed:false,original_job_completed:false,
 owner_approval_granted_by_controller:false,new_shift_started:false
});
// Return an exact, reviewable authority gap from already-qualified evidence.
 // The escalation is advisory: neither a model nor a service operator can
 // convert it into an owner grant. Do not confuse a provider identity digest
 // with an independently hashed artifact or a Continuity root with an Origin ID.
export function describeQualifiedReleaseAuthorityGap({qualification,packet,direction}={}){
 const c=qualification?.candidate,s=c?.runtime_scope,ci=qualification?.ci;
 if(qualification?.status!=='QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY'||
  qualification.read_only!==true||qualification.production_changed!==false||
  c?.preview_only!==true||c?.production_changed!==false||
  s?.target_environment!=='CANONICAL_BENCHMARK_PREVIEW'||
  !UUID.test(s.owner_id||'')||!UUID.test(s.shift_id||'')||
  !SHA.test(c.sha||'')||s.release_sha!==c.sha||s.shift_id!==c.shift_id||
  s.capability_key!==c.capability_key||s.scheduled_alias!==c.scheduled_alias||
  s.child_execution_enabled!==false||s.parent_delivery_enabled!==false||
  s.production_changed!==false||
  ci?.status!=='INDEPENDENT_FROZEN_CI_PASSED'||ci.release_sha!==c.sha||
  ci.independently_verified!==true||ci.test_source_pinned!==true||
  !Number.isSafeInteger(ci.run_id)||ci.run_id<1||
  !HASH.test(qualification.provider_release_proof_sha256||'')||
  !HASH.test(qualification.independent_isolation_proof_sha256||'')||
  packet?.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||
  packet.owner_id!==s.owner_id||packet.shift_id!==s.shift_id||
  packet.release_sha!==c.sha||packet.capability_key!==c.capability_key||
  !UUID.test(packet.request_id||'')||!HASH.test(packet.proposal_fingerprint||'')||
  packet.owner_approval_granted!==false||packet.release_changed!==false)return null;
 const diagnostic=s.diagnostic_only===true&&c.capability_key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
 const origin=direction?.origin_packet_id??null;
 return Object.freeze({
  status:'QUALIFIED_RELEASE_AUTHORITY_GAP',
  source_ref:s.source_ref,original_work_id:s.original_work_id??null,
  origin_packet_id:origin,origin_identity_verified:false,
  continuity_root_id:s.continuity_root_id,continuity_revision:s.continuity_revision,
  boundary:diagnostic?'BENCHMARK_ACTIVATION_DELEGATION_NOT_ESTABLISHED':'ADDITIONAL_OPERATIONAL_AUTHORITY_REQUIRED',
  qualification_evidence:Object.freeze({release_sha:c.sha,independent_ci_run_id:ci.run_id,
   qualifier_receipt_sha256:s.qualifier_receipt_sha256??null,
   provider_release_proof_sha256:qualification.provider_release_proof_sha256,
   independent_isolation_proof_sha256:qualification.independent_isolation_proof_sha256}),
  exact_existing_packet:Object.freeze({request_id:packet.request_id,proposal_fingerprint:packet.proposal_fingerprint}),
  requested_warrant_delta:Object.freeze({target_environment:'CANONICAL_BENCHMARK_PREVIEW',
   shift_id:s.shift_id,owner_id:s.owner_id,source_ref:s.source_ref,
   capability_key:c.capability_key,release_sha:c.sha,scheduled_alias:c.scheduled_alias,
   diagnostic_only:diagnostic,one_use:true,activation_window_seconds:60,
   artifact_sha256_required:true,rollback_rights_required:true,
   additional_authority_requires_authenticated_owner:true,
   production_permitted:false,child_execution_permitted:false,parent_delivery_permitted:false}),
  owner_approval_granted:false,activation_authorized:false,release_switch_attempted:false,
  continuity_persisted:false,original_job_completed:false,production_changed:false
 });
}
// Separate authenticated-owner channel. Never accept owner identity, target,
 // provider credential or authority from a browser or the model.
export function validOwnerReleaseIntent(req){
 const b=req.body;
 if(req.method!=='POST'||Object.keys(req.query||{}).length||
  typeof req.headers?.host!=='string'||req.headers.origin!=='https://'+req.headers.host||
  !/^application\/json(?:;|$)/i.test(req.headers['content-type']||'')||
  (req.headers['sec-fetch-site']&&req.headers['sec-fetch-site']!=='same-origin')||
  !b||Object.getPrototypeOf(b)!==Object.prototype)return false;
 const keys=Object.keys(b).sort().join(',');
 return (keys==='intent'&&['OWNER_PREPARE_EXACT_RELEASE','OWNER_REVOKE_ISOLATED_MAINTENANCE_TESTS'].includes(b.intent))||
  (keys==='intent,recovery_receipt_sha256,request_id'&&b.intent==='OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION'&&UUID.test(b.request_id||'')&&HASH.test(b.recovery_receipt_sha256||''))||
  (keys==='intent,proposal_fingerprint,request_id'&&['OWNER_APPROVE_EXACT_RELEASE','OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE','OWNER_DELEGATE_DIAGNOSTIC_BENCHMARK_ACTIVATION','OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS'].includes(b.intent)&&
   UUID.test(b.request_id||'')&&HASH.test(b.proposal_fingerprint||''));
}
export function ownerReleaseScopeMatches(session,db,env){
 return env.VERCEL_ENV==='preview'&&
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&
  env.REALITY_RELEASE_CHAT_OWNER_ENABLED==='true'&&
  UUID.test(session?.user_id||'')&&session.user_id===env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID&&
  UUID.test(env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||'')&&db?.strictSecrets===true&&
  db.project===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&
  db.project===env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF&&
  db.project===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF&&
  db.url===session.config?.url;
}
// The saved Chat follow-up is a read-only decision, not a release approval.
export async function inspectMaintenanceFollowUpInController({
 session,db,decision,env=process.env,fetchImpl=fetch,
 createAdapters=createTrustedSignedWorkerReleaseControlPlaneAdapters,
 qualify=qualifyCurrentIsolatedSignedWorkerRelease
}={}){
 const outcome=(status,extra={})=>Object.freeze({status,...extra,read_only:true,
  controller_handoff_confirmed:false,release_switch_attempted:false,dispatch_attempted:false,
  owner_approval_granted:false,execution_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false});
 if(decision?.status!=='EXACT_MAINTENANCE_DECISION_READ_ONLY'||decision.execution_authorized!==false||
  decision.controller_handoff_confirmed!==false||!UUID.test(decision.shift_id||'')||
  !UUID.test(decision.incident_id||''))return outcome('EXACT_MAINTENANCE_DECISION_REQUIRED');
 if(decision.recovery_decision!=='CHECK_EXACT_RECOVERY_DECISION')
  return outcome('MAINTENANCE_DECISION_REQUIRES_RECONCILIATION_OR_EVIDENCE');
 // The isolated branch may inspect archived evidence without entering
 // the canonical release or authority contract below. No prepare, switch,
 // dispatch, worker invocation or owner approval runs from this branch.
 if(env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='ISOLATED_PREVIEW'){
  const {Universe}=await import('../../src/reality-universe-interface-v1.js');
  const history=await Universe.readIsolatedHistoricalCheckpoint({session,db,decision,env,fetchImpl});
  if(!history)return outcome('ISOLATED_HISTORICAL_CHECKPOINT_UNVERIFIED_NO_ACTIVATION');
  // Preserve independent provider/CI qualification as a second read, not a
  // property inferred from a checkpoint or supplied by an owner request.
  let eligibility=null;
  if(env.REALITY_ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED==='true'){
   try{
    const qualification=await qualify({env,dbProject:db.project,db,fetchImpl});
    eligibility=projectIsolatedCheckpointApprovalEligibility({env,db,session,history,qualification});
   }catch{/* retain the read-only history without positive eligibility */}
  }
  return outcome(eligibility?.status??'ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_NO_ACTIVATION',{
   historical_checkpoint:history,
   ...(eligibility?{isolated_approval_eligibility:eligibility}:{})
  });
 }
 if(!ownerReleaseScopeMatches(session,db,env))
  return outcome('PREVIEW_RELEASE_CONTROLLER_SCOPE_NOT_ENABLED');
 if(decision.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID)
  return outcome('EXACT_CONTROLLER_SHIFT_MISMATCH');
 try{
  const adapter=createAdapters({env,db,fetchImpl,inspectionOnly:true});
  if(adapter.ready!==true||adapter.read_only!==true)return outcome('RELEASE_INSPECTION_ADAPTERS_NOT_READY');
  const direction=await adapter.readDirection({ownerId:session.user_id,shiftId:decision.shift_id});
  if(direction?.read_only!==true||direction.owner_id!==session.user_id||
   direction.shift_id!==decision.shift_id||direction.production_changed!==false||
   direction.release_activated!==false||direction.owner_approval_granted!==false||
   direction.original_job_completed!==false||direction.provider_assignment_attempted!==false||
   direction.diagnostic_incident_id!==decision.incident_id||
   !/^work:[a-f0-9]{32}$/.test(direction.original_work_id||'')||
   !HASH.test(direction.continuity_head_sha256||''))
   return outcome('EXACT_CONTROLLER_INCIDENT_DIRECTION_UNVERIFIED');
  const proof=await qualify({env,dbProject:db.project,db,fetchImpl,direction});
  const scope=proof?.candidate?.runtime_scope;
  if(proof?.status!=='QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY'||
   proof.read_only!==true||proof.production_changed!==false||
   scope?.owner_id!==session.user_id||scope.shift_id!==decision.shift_id||
   scope.original_work_id!==direction.original_work_id||
   scope.source_ref!==direction.source_ref||scope.diagnostic_incident_id!==decision.incident_id||
   scope.continuity_head_sha256!==direction.continuity_head_sha256||
   !SHA.test(proof.candidate.sha||''))
   return outcome('EXACT_CONTROLLER_RELEASE_NOT_QUALIFIED');
  return outcome('EXACT_MAINTENANCE_RELEASE_QUALIFIED_NO_PREPARATION',{
   shift_id:decision.shift_id,incident_id:decision.incident_id,
   original_work_id:direction.original_work_id,release_sha:proof.candidate.sha});
 }catch{return outcome('EXACT_CONTROLLER_READBACK_UNAVAILABLE');}
}
async function delegateDiagnosticActivation(session,packet){
 const response=await fetch(session.config.url+'/rest/v1/rpc/reality_owner_delegate_benchmark_activation_v1',{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000),
  headers:{apikey:session.config.key,Authorization:'Bearer '+session.access_token,'Content-Type':'application/json',Accept:'application/json'},
  body:JSON.stringify({p_shift_id:packet.shift_id,p_request_id:packet.request_id,
   p_proposal_fingerprint:packet.proposal_fingerprint,p_intent:'AUTHORIZE_DIAGNOSTIC_BENCHMARK_ACTIVATION_UNTIL_WARRANT_COMPLETE'})
 });
 if(!response.ok)throw Error('OWNER_BENCHMARK_DELEGATION_RESPONSE_UNVERIFIED');
 return response.json();
}
async function updateIsolatedTestDelegation(session,shiftId,packet,revoke=false){
 const response=await fetch(session.config.url+'/rest/v1/rpc/reality_owner_delegate_isolated_maintenance_tests_v1',{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000),
  headers:{apikey:session.config.key,Authorization:'Bearer '+session.access_token,
   'Content-Type':'application/json',Accept:'application/json'},
  body:JSON.stringify({p_shift_id:shiftId,p_request_id:packet?.request_id??null,
   p_proposal_fingerprint:packet?.proposal_fingerprint??null,
   p_intent:revoke?'REVOKE_ISOLATED_MAINTENANCE_TESTS':'AUTHORIZE_ISOLATED_MAINTENANCE_TESTS_4H_4'})
 });
 if(!response.ok)throw Error('OWNER_ISOLATED_TEST_DELEGATION_RESPONSE_UNVERIFIED');
 return response.json();
}
async function approveOwnerPacket(session,packet,additionalSourceAdmission=false){
 // Existing SECURITY DEFINER RPC requires the authenticated user's JWT
 // and locks the exact unexpired packet. No service-role approval.
 const response=await fetch(session.config.url+'/rest/v1/rpc/reality_owner_approve_governed_signed_worker_release_v1',{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000),
  headers:{apikey:session.config.key,Authorization:'Bearer '+session.access_token,
   'Content-Type':'application/json',Accept:'application/json'},
  body:JSON.stringify({p_request_id:packet.request_id,p_proposal_fingerprint:packet.proposal_fingerprint,
   ...(additionalSourceAdmission?{p_authority_intent:'APPROVE_EXACT_SOURCE_ADMISSION_RELEASE'}:{})})
 });
 if(!response.ok)throw Error('OWNER_RELEASE_APPROVAL_RESPONSE_UNVERIFIED');
 return response.json();
}
// The target SHA and branch remain pinned; the independent provider read
// verifies the exact preview deployment before any durable proposal or switch.
// Canonical source admission uses the same self-binding as review transport,
// avoiding a deployment ID that cannot exist until after the build.
export function resolveCanonicalReleaseDeployment(env){
 const cap=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY;
 const selfBound=cap==='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'||
  (['ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','REQUALIFY_EXISTING_CONTINUITY_SOURCE'].includes(cap)&&
   env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&env.VERCEL_ENV==='preview');
 if(!selfBound)return env;
 const discovery=cap==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&
  env.REALITY_RELEASE_GITHUB_CI_READ_MODE==='EXISTING_GOVERNED_BROKER'&&
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&env.VERCEL_ENV==='preview';
 // The registered branch remains the scope boundary. The immutable running
 // commit is independently checked against the provider deployment and CI.
 return {...env,REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:env.VERCEL_DEPLOYMENT_ID,
  ...(discovery?{REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:
   env.VERCEL_GIT_COMMIT_REF===env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF&&SHA.test(env.VERCEL_GIT_COMMIT_SHA||'')?
    env.VERCEL_GIT_COMMIT_SHA:undefined}:{})};
}
// This transport is limited to the exact existing benchmark delegation.
// It does not authenticate ordinary operators or broaden owner approval.
export function validBenchmarkReleaseTransport(req,env){
 const b=req.body;
 return env.VERCEL_ENV==='preview'&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&
  !Object.keys(req.query||{}).length&&b&&typeof b==='object'&&!Array.isArray(b)&&Object.getPrototypeOf(b)===Object.prototype&&
  Object.keys(b).sort().join(',')==='intent,issued_at,proposal_fingerprint,request_id,signature'&&
  (b.intent==='PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST'?
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY':
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&
   ['SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR','OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT'].includes(b.intent))&&
  UUID.test(b.request_id||'')&&HASH.test(b.proposal_fingerprint||'')&&
  Number.isSafeInteger(b.issued_at)&&Math.abs(Math.floor(Date.now()/1000)-b.issued_at)<=120&&
  /^[a-f0-9]{64}$/.test(b.signature||'');
}
// This is a handoff observation, never a release approval or a historical outcome.
export function buildPresentWorkerObservation({transport,packet,alias,observedAt,now=Date.now()}={}){
 const s=packet?.runtime_scope;
 const gap=transport?.claimed_activation_recovery_receipt_sha256;
 if(transport?.status!=='EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED'||
    transport.intent!=='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR'||transport.preparation_only!==true||
    transport.execution_authorized!==false||transport.production_changed!==false||
    !UUID.test(transport.request_id||'')||!HASH.test(transport.proposal_fingerprint||'')||!HASH.test(gap||'')||
    packet?.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||
    packet.owner_approval_granted!==false||packet.release_changed!==false||packet.original_job_completed!==false||
    !UUID.test(packet.request_id||'')||!HASH.test(packet.proposal_fingerprint||'')||
    packet.request_id===transport.request_id||packet.owner_id!==transport.owner_id||packet.shift_id!==transport.shift_id||
    packet.release_sha!==transport.target_commit||packet.release_ref!==transport.target_release_ref||
    packet.capability_key!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
    !s||s.target_environment!=='CANONICAL_BENCHMARK_PREVIEW'||s.diagnostic_only!==true||
    s.diagnostic_test_preparation_v1!==true||s.production_changed!==false||s.child_execution_enabled!==false||s.parent_delivery_enabled!==false||
    s.owner_id!==packet.owner_id||s.shift_id!==packet.shift_id||s.scheduled_alias!==packet.scheduled_alias||
    s.target_deployment_id!==transport.target_deployment||s.original_work_id!==transport.original_work_id||
    s.source_ref!==transport.source_ref||s.diagnostic_review_receipt_sha256!==transport.diagnostic_review_receipt_sha256||
    !HASH.test(s.diagnostic_review_receipt_sha256||'')||!HASH.test(s.continuity_head_sha256||'')||
    !/^work:[a-f0-9]{32}$/.test(s.original_work_id||'')||!UUID.test(s.continuity_root_id||'')||
    !Number.isSafeInteger(s.continuity_revision)||s.continuity_revision<1||
    alias?.provider!=='VERCEL'||alias.independently_observed!==true||alias.project_verified!==true||alias.preview_only!==true||
    alias.alias!==packet.scheduled_alias||!/^dpl_[A-Za-z0-9_-]{8,75}$/.test(alias.deployment_id||'')||
    alias.deployment_id!==s.rollback_previous_deployment_id||alias.deployment_id===s.target_deployment_id||
    !SHA.test(alias.resolved_release_sha||'')||alias.resolved_release_sha!==s.rollback_previous_release_sha||
    alias.resolved_branch!==s.rollback_previous_release_ref||alias.resolved_release_sha===packet.release_sha||
    !Number.isSafeInteger(observedAt)||!Number.isSafeInteger(now)||observedAt>now||now-observedAt>30000)
  return null;
 const evidence={
  schema:'reality-benchmark-current-worker-provider-observation-v1',
  status:'CURRENT_PREVIOUS_WORKER_INDEPENDENTLY_OBSERVED',
  provider:'VERCEL',owner_id:packet.owner_id,shift_id:packet.shift_id,
  prepared_request_id:packet.request_id,prepared_proposal_fingerprint:packet.proposal_fingerprint,
  source_preparation_request_id:transport.request_id,source_preparation_fingerprint:transport.proposal_fingerprint,
  claimed_activation_recovery_receipt_sha256:gap,
  original_work_id:s.original_work_id,source_ref:s.source_ref,continuity_root_id:s.continuity_root_id,
  continuity_head_sha256:s.continuity_head_sha256,continuity_revision:s.continuity_revision,
  scheduled_alias:alias.alias,observed_deployment_id:alias.deployment_id,
  observed_release_sha:alias.resolved_release_sha,observed_release_ref:alias.resolved_branch,
  observed_at:new Date(observedAt).toISOString(),
  historical_activation_outcome_verified:false,activation_authorized:false,execution_authorized:false,
  replay_authorized:false,production_changed:false
 };
 return Object.freeze(evidence);
}
// This transport prepares only the exact independently qualified successor.
export function matchesExactSuccessorGapPreparation(transport,scope){
 return transport?.preparation_kind==='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION'&&
  transport.preparation_only===true&&transport.execution_authorized===false&&transport.production_changed===false&&
  HASH.test(transport.successor_gap_receipt_sha256||'')&&UUID.test(transport.diagnostic_incident_id||'')&&
  HASH.test(transport.diagnostic_evidence_sha256||'')&&UUID.test(transport.continuity_root_id||'')&&
  HASH.test(transport.continuity_head_sha256||'')&&HASH.test(transport.qualifier_receipt_sha256||'')&&
  Number.isSafeInteger(transport.continuity_revision)&&transport.continuity_revision>0&&
  scope?.diagnostic_only===true&&scope.diagnostic_review_continuation_v1===true&&
  scope.diagnostic_test_preparation_v1!==true&&scope.builder_failure_triage_v1!==true&&
  scope.child_execution_enabled===false&&scope.parent_delivery_enabled===false&&scope.production_changed===false&&
  ['owner_id','shift_id','original_work_id','source_ref','diagnostic_incident_id','diagnostic_evidence_sha256',
   'continuity_root_id','continuity_head_sha256','continuity_revision','qualifier_receipt_sha256']
   .every(key=>scope[key]===transport[key]);
}
// Bind the authenticated preparation transport to the same pinned diagnosis
// independently qualified for the release. Neither side can choose another.
export function matchesPinnedDiagnosticReviewPreparation(transport,scope){
 const pinned=scope?.pinned_builder_triage_event_id;
 const digest=scope?.pinned_builder_investigation_receipt_sha256;
 if((pinned??null)!==(transport?.pinned_builder_triage_event_id??null)||
  (digest??null)!==(transport?.pinned_builder_investigation_receipt_sha256??null))return false;
 if(pinned==null&&digest==null)return true;
 return UUID.test(pinned||'')&&HASH.test(digest||'')&&transport.investigation_receipt_sha256===digest&&
  scope.diagnostic_evidence_sha256===digest&&scope.diagnostic_only===true&&
  scope.diagnostic_review_continuation_v1===true&&scope.diagnostic_test_preparation_v1!==true&&
  scope.builder_failure_triage_v1!==true;
}
export default async function handler(req,res){
 res.setHeader('Cache-Control','private,no-store');
 res.setHeader('X-Content-Type-Options','nosniff');
 if(req.method!=='POST')
  return res.status(405).setHeader('Allow','POST').json({
   status:'GOVERNED_RELEASE_CONTROL_POST_ONLY'});
 const env=resolveCanonicalReleaseDeployment(process.env);
 const ownerChannel=['OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION','OWNER_PREPARE_EXACT_RELEASE','OWNER_APPROVE_EXACT_RELEASE','OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE','OWNER_DELEGATE_DIAGNOSTIC_BENCHMARK_ACTIVATION','OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS','OWNER_REVOKE_ISOLATED_MAINTENANCE_TESTS'].includes(req.body?.intent);
 const ownerDelegate=req.body?.intent==='OWNER_DELEGATE_DIAGNOSTIC_BENCHMARK_ACTIVATION';
 const sourceAdmissionApproval=req.body?.intent==='OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE';
 const ownerApprove=ownerChannel&&(req.body.intent==='OWNER_APPROVE_EXACT_RELEASE'||sourceAdmissionApproval||ownerDelegate);
 const benchmarkTransport=validBenchmarkReleaseTransport(req,env);
 if(env.VERCEL_ENV!=='preview'||(!ownerChannel&&!benchmarkTransport&&
   !authorizedReleaseOperator(req.headers?.authorization,env.REALITY_RELEASE_CONTROL_OPERATOR_TOKEN)))
  return result(res,403,'GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED');
 if(ownerChannel&&!validOwnerReleaseIntent(req))
  return result(res,403,'GOVERNED_RELEASE_CHAT_EXACT_OWNER_ACTION_REQUIRED');
 if(!ownerChannel&&!benchmarkTransport&&(Object.keys(req.query||{}).length||
  !req.body||typeof req.body!=='object'||
  Array.isArray(req.body)||Object.getPrototypeOf(req.body)!==Object.prototype||
  Object.keys(req.body).join(',')!=='intent'||
  !['INSPECT','PREPARE_EXACT_RELEASE','SWITCH_EXACT_APPROVED_RELEASE'].includes(req.body.intent)))
  return result(res,400,'GOVERNED_RELEASE_CONTROL_INTENT_INVALID');
 let adapters=null;
 try{
  let session=null;
  if(ownerChannel){
   assertSameOrigin(req);
   if(env.REALITY_RELEASE_CHAT_OWNER_ENABLED!=='true')return result(res,403,'GOVERNED_RELEASE_CHAT_NOT_ENABLED');
   session=await authenticatedChatSession(req,res,{env});
   if(!session)return result(res,401,'GOVERNED_RELEASE_CHAT_SIGN_IN_REQUIRED');
  }
  const inquiryEvidenceOnly=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='EMPLOYEE_INQUIRY_EVIDENCE_ONLY';
  if(inquiryEvidenceOnly&&req.body.intent!=='INSPECT')
   return result(res,409,'EXACT_EMPLOYEE_INQUIRY_RELEASE_INSPECT_ONLY',{
    read_only:true,execution_authorized:false,release_switch_attempted:false,dispatch_attempted:false
   });
  const db=shiftDatabase(env);
  if(ownerChannel&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='ISOLATED_PREVIEW')
   return await isolatedCheckpointOwnerPacket(req,res,{env,db,session});
  if(ownerChannel&&!ownerReleaseScopeMatches(session,db,env))
   return result(res,403,'GOVERNED_RELEASE_CHAT_OWNER_SCOPE_DENIED');
  if(ownerChannel&&req.body.intent==='OWNER_REVOKE_ISOLATED_MAINTENANCE_TESTS'){
   const grant=await updateIsolatedTestDelegation(session,env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,null,true);
   return result(res,grant?.status==='OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_REVOKED'?200:409,
    grant?.status==='OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_REVOKED'?grant.status:'OWNER_ISOLATED_TEST_REVOCATION_UNVERIFIED',
    {release_switch_attempted:false,dispatch_attempted:false});
  }
  if(ownerChannel&&req.body.intent==='OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS'&&
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY')
   return result(res,409,'ISOLATED_TEST_EXACT_QUALIFIED_PACKET_REQUIRED',{release_switch_attempted:false});
  if(ownerChannel&&['OWNER_PREPARE_EXACT_RELEASE','OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION'].includes(req.body.intent)&&
   (req.body.intent==='OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION'||
    env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY')){
   const explicit=req.body.intent==='OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION';
   let observed=null;
   try{
    const reply=await fetch(session.config.url+'/rest/v1/rpc/reality_chat_fresh_preparation_authority_v1',{
     method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000),
     headers:{apikey:session.config.key,Authorization:'Bearer '+session.access_token,'Content-Type':'application/json',Accept:'application/json'},
     body:JSON.stringify({p_shift_id:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
      ...(explicit?{p_request_id:req.body.request_id,p_recovery_receipt_sha256:req.body.recovery_receipt_sha256}:{})})
    });
    if(reply.ok)observed=await reply.json();
    else if(explicit)return result(res,409,'RECOVERY_PREPARATION_AUTHORIZATION_NOT_VERIFIED',{release_switch_attempted:false});
   }catch{
    if(explicit)return result(res,503,'RECOVERY_PREPARATION_AUTHORIZATION_READBACK_UNAVAILABLE',{release_switch_attempted:false});
   }
   if(observed?.shift_id===env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID&&
      ['EXACT_RECOVERY_PREPARATION_AUTHORIZATION_REQUIRED','EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED'].includes(observed.status)&&
      observed.release_switch_attempted===false&&observed.execution_authorized===false&&observed.installation_authorized===false){
    if(!explicit||(observed.request_id===req.body.request_id&&observed.recovery_receipt_sha256===req.body.recovery_receipt_sha256&&
       observed.status==='EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED'&&HASH.test(observed.authorization_receipt_sha256||'')))
      return result(res,200,observed.status,{...observed});
   }
   if(explicit)return result(res,409,'RECOVERY_PREPARATION_AUTHORIZATION_NOT_VERIFIED',{release_switch_attempted:false});
  }
  adapters=createTrustedSignedWorkerReleaseControlPlaneAdapters({
   env,db,fetchImpl:fetch,inspectionOnly:req.body.intent==='INSPECT'
  });
  if(adapters.ready!==true)
   return result(res,503,'RELEASE_CONTROL_TRUSTED_ADAPTERS_NOT_READY');
  const transportAuth=benchmarkTransport?await adapters.authenticateBenchmarkTransport(req.body):null;
  if(benchmarkTransport&&!transportAuth)
   return result(res,403,'GOVERNED_RELEASE_CONTROL_OPERATOR_AUTH_REQUIRED');
  if(inquiryEvidenceOnly){
   const direction=await adapters.readDirection({ownerId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID,
    shiftId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID});
   const proof=await qualifyCurrentIsolatedSignedWorkerRelease({env,dbProject:db.project,db,fetchImpl:fetch,direction});
   return result(res,proof.status==='EXACT_EMPLOYEE_INQUIRY_RELEASE_EVIDENCE_READ_ONLY'?200:409,
    proof.status,{...proof,release_switch_attempted:false,dispatch_attempted:false});
  }
  if(req.body.intent==='INSPECT'&&db.project===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF){
   const direction=await adapters.readDirection({ownerId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID,
    shiftId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID});
   return result(res,200,direction.status,{direction,read_only:true,release_switch_attempted:false});
  }

  // This signed branch must exit before qualification, packet preparation,
  // owner approval, DB release claim, or the provider alias write.
  if(transportAuth?.intent==='OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT'){
   if(transportAuth.read_only!==true||transportAuth.execution_authorized!==false||
      transportAuth.scheduled_alias!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
      transportAuth.target_release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
      !HASH.test(transportAuth.recovery_qualification_sha256||''))
    return result(res,409,'BENCHMARK_ACTIVATION_TIMEOUT_OBSERVATION_SCOPE_UNVERIFIED',{release_switch_attempted:false});
   const observed=await adapters.observeAlias(transportAuth.scheduled_alias);
   if(observed?.provider!=='VERCEL'||observed.independently_observed!==true||
      observed.project_verified!==true||observed.preview_only!==true||
      observed.alias!==transportAuth.scheduled_alias||
      !/^dpl_[A-Za-z0-9_-]{8,75}$/.test(observed.deployment_id||'')||
      !SHA.test(observed.resolved_release_sha||''))
    return result(res,409,'BENCHMARK_ACTIVATION_TIMEOUT_ALIAS_NOT_VERIFIED',{release_switch_attempted:false});
   return result(res,200,'BENCHMARK_ACTIVATION_TIMEOUT_CURRENT_ALIAS_OBSERVED',{
    request_id:transportAuth.request_id,shift_id:transportAuth.shift_id,
    recovery_qualification_sha256:transportAuth.recovery_qualification_sha256,
    alias:observed.alias,deployment_id:observed.deployment_id,release_sha:observed.resolved_release_sha,
    historical_provider_effect_verified:false,read_only:true,release_switch_attempted:false
   });
  }
  const schedule=await adapters.readSchedule();
  const currentAlias=await adapters.observeAlias(schedule.host);
  const currentAliasObservedAt=Date.now();
  const current={
   job_id:schedule.job_id,scheduled_host:schedule.host,
   cron_active:schedule.active,
   running_alias_release_sha:currentAlias.resolved_release_sha,
   branch_automanaged:schedule.branch_automanaged,
   dedicated_stable_release_alias:schedule.dedicated_stable_release_alias
  };
  if(req.body.intent==='INSPECT')
   return result(res,200,
    schedule.dedicated_stable_release_alias===true?
     'GOVERNED_RELEASE_SCHEDULE_AND_ALIAS_INDEPENDENTLY_READ':
     'GOVERNED_RELEASE_STABLE_ALIAS_MIGRATION_REQUIRED',{
      current,read_only:true,release_switch_attempted:false,
      next_governed_action:schedule.dedicated_stable_release_alias===true?
       'QUALIFY_ISOLATED_RELEASE_AND_EXACT_OWNER_APPROVAL':
       'MIGRATE_CRON_TO_DEDICATED_STABLE_ALIAS_WITH_FENCED_OWNER_AUTHORITY'
     });
  // A branch-managed alias can be reassigned automatically by Vercel.
  // No capability installation while the old cron binding remains.
  if(schedule.dedicated_stable_release_alias!==true||
    schedule.branch_automanaged!==false)
   return result(res,409,
    'GOVERNED_RELEASE_STABLE_ALIAS_MIGRATION_REQUIRED',{
     current,release_switch_attempted:false
    });
  const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
  const direction=canonical?await adapters.readDirection({ownerId:env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,
    shiftId:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID}):null;
  const correctivePreparation=transportAuth?.intent==='PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST';
  // Only a preparation route may stage private bytes. The automatic route
  // must match the exact closed attempt before it is allowed to touch a VM.
  if(canonical&&env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'&&
     (correctivePreparation||(!transportAuth&&['OWNER_PREPARE_EXACT_RELEASE','PREPARE_EXACT_RELEASE'].includes(req.body.intent)))){
   if(direction?.prepared_frozen_ci_admission?.verified_assertion_return!=null&&direction?.private_corrective_retest==null)
    return result(res,409,'EXACT_SAVED_CORRECTIVE_ATTEMPT_NOT_READY_NO_REPLAY',{release_switch_attempted:false});
   const {stageExactPreparedCiArtifact,exactPrivateCorrectiveRetestIdentity}=await import('../../src/reality-foundational-vercel-sandbox-adapter-v1.0.js');
   if(correctivePreparation){
    const h=direction?.prepared_frozen_ci_admission,r=direction?.private_corrective_retest;
    if(!h||!r||['owner_id','shift_id','original_work_id','source_ref'].some(k=>direction[k]!==transportAuth[k])||
     ['maintenance_id','preparation_receipt_sha256','frozen_test_source_sha256'].some(k=>h[k]!==transportAuth[k])||
     r.attempt_id!==transportAuth.retest_attempt_id||r.retest_scope_sha256!==transportAuth.retest_scope_sha256||
     exactPrivateCorrectiveRetestIdentity({...h,...r,owner_id:direction.owner_id,shift_id:direction.shift_id,original_work_id:direction.original_work_id})!==transportAuth.retest_identity_sha256)
     return result(res,409,'EXACT_CORRECTIVE_PREPARATION_LINEAGE_MISMATCH_NO_REPLAY',{release_switch_attempted:false});
   }
   const staged=await stageExactPreparedCiArtifact({db,direction,env,fetchImpl:fetch});
   if(!['EXACT_PREPARED_CI_PRIVATE_STAGE_WRITTEN_AWAITING_INDEPENDENT_VERIFICATION',
    'EXACT_PREPARED_CI_EXISTING_PRIVATE_STAGE_REQUIRES_INDEPENDENT_READ',
    'EXACT_PRIVATE_CORRECTIVE_RETEST_STAGED_AWAITING_INDEPENDENT_VERIFICATION',
    'EXACT_PRIVATE_CORRECTIVE_RETEST_EXISTING_STAGE_REQUIRES_INDEPENDENT_READ'].includes(staged.status))
    return result(res,409,staged.status,{release_switch_attempted:false});
  }
  const proof=await qualifyCurrentIsolatedSignedWorkerRelease({
   env,dbProject:db.project,db,fetchImpl:fetch,direction
  });
  if(proof.status!==(canonical?'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY':
    'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY')){
   // Only the existing authorized preparation channel can record evidence.
   // An approval or switch request cannot use this branch to change authority.
   let checkpointReceipt=null;
   if(canonical&&proof.connection_recovery_checkpoint&&
    ['OWNER_PREPARE_EXACT_RELEASE','PREPARE_EXACT_RELEASE'].includes(req.body.intent)){
    try{checkpointReceipt=await adapters.persistProviderCheckpoint(proof.connection_recovery_checkpoint)}
    catch{checkpointReceipt={status:'PROVIDER_CHECKPOINT_OUTCOME_UNVERIFIED_RECONCILE_NO_REPLAY',resume_permitted:false};}
   }
   return result(res,409,'GOVERNED_RELEASE_INDEPENDENT_QUALIFICATION_BLOCKED',{
    qualification_status:proof.status,
    provider_failure:proof.provider_failure??null,
    connection_recovery_checkpoint:proof.connection_recovery_checkpoint??null,
    connection_checkpoint_receipt:checkpointReceipt,
    next_governed_action:checkpointReceipt?.recovery_progress?.next_governed_action??proof.provider_failure?.next_governed_action??'RECONCILE_EXISTING_QUALIFICATION_REQUIREMENT',
    release_switch_attempted:false
   });
  }
  if(!UUID.test(env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||'')||
   !UUID.test(env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||'')||
   !SHA.test(env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||'')||
   !KEY.test(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY||''))
   return result(res,503,'GOVERNED_RELEASE_PINNED_OWNER_OR_CAPABILITY_MISSING');
  if(transportAuth?.intent==='RECOVER_REJECTED_DIAGNOSTIC_RELEASE'){
   const reconciled=await adapters.reconcileRejectedBenchmarkTransport(transportAuth,proof,schedule);
   if(reconciled?.status!=='PRE_EFFECT_REJECTION_INDEPENDENTLY_RECONCILED'||
      reconciled.old_request_replay_permitted!==false||reconciled.production_changed!==false)
    return result(res,409,'REJECTED_RELEASE_RECONCILIATION_UNVERIFIED',{release_switch_attempted:false});
   const successor=await adapters.prepareExactRelease({qualification:proof,schedule,currentAlias});
   return result(res,successor?.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'?200:409,
    successor?.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'?'REJECTED_RELEASE_RECONCILED_FRESH_QUALIFIED_PACKET_PREPARED':'REJECTED_RELEASE_RECONCILED_FRESH_PREPARATION_UNVERIFIED',
    {reconciliation:reconciled,release_preparation:successor,release_switch_attempted:false});
  }
  // Discovery of a new preview is strictly preparation-only. The independently
  // qualified immutable packet is consumed by the existing standing-grant
  // trigger, never by this request or a branch alias.
  if(transportAuth?.intent==='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR'){
   const scope=proof.candidate?.runtime_scope;
   const triage=transportAuth.preparation_kind==='SIGNED_BUILDER_FAILURE_TRIAGE';
   const sourceCheck=transportAuth.preparation_kind==='EXACT_CURRENT_SOURCE_CHECK_PREPARATION';
   if(transportAuth.preparation_only!==true||scope?.diagnostic_only!==true||!scope.activation_artifact||
      !matchesPinnedDiagnosticReviewPreparation(transportAuth,scope)||
      (triage?(scope.builder_failure_triage_v1!==true||
       scope.builder_failure_incident_id!==transportAuth.diagnostic_incident_id||
       scope.builder_failure_receipt_sha256!==transportAuth.builder_failure_receipt_sha256||
       !HASH.test(scope.builder_failure_triage_proof_sha256||'')):
       sourceCheck?(scope.current_source_verification_only_v1!==true||scope.diagnostic_review_continuation_v1===true||
        ['qualifier_receipt_sha256','historical_review_receipt_sha256','target_current_source_head_sha','target_source_proof_sha256']
         .some(k=>scope[k]!==transportAuth[k])):
       scope.current_source_verification_only_v1===true||scope.builder_failure_triage_v1===true||scope.diagnostic_review_continuation_v1!==true)||
      (transportAuth.preparation_kind==='EXACT_SIGNED_SUCCESSOR_GAP_PREPARATION'&&
       !matchesExactSuccessorGapPreparation(transportAuth,scope))||
      (scope.diagnostic_review_receipt_sha256??null)!==(transportAuth.diagnostic_review_receipt_sha256??null)||
      (scope.diagnostic_test_preparation_v1===true)!==Boolean(transportAuth.diagnostic_review_receipt_sha256)||
      (['INTERRUPTED_DIAGNOSTIC_SUCCESSOR','FAILED_DIAGNOSTIC_INVESTIGATION_RETRY','SIGNED_BUILDER_FAILURE_TRIAGE'].includes(transportAuth.preparation_kind)&&
       (scope.diagnostic_incident_id!==transportAuth.diagnostic_incident_id||scope.diagnostic_evidence_sha256!==transportAuth.diagnostic_evidence_sha256))||
      (transportAuth.preparation_kind==='FAILED_DIAGNOSTIC_INVESTIGATION_RETRY'&&
       (!/^sha256:[a-f0-9]{64}$/.test(transportAuth.retry_receipt_sha256||'')||scope.diagnostic_test_preparation_v1===true))||
      scope.original_work_id!==transportAuth.original_work_id||scope.source_ref!==transportAuth.source_ref||
      scope.release_ref!==transportAuth.target_release_ref||scope.release_sha!==transportAuth.target_commit||
      scope.target_deployment_id!==transportAuth.target_deployment)
    return result(res,409,'BENCHMARK_DIAGNOSTIC_REVIEW_PREPARATION_SCOPE_UNVERIFIED',{release_switch_attempted:false});
   const packet=await adapters.prepareExactRelease({qualification:proof,schedule,currentAlias});
   const observation=buildPresentWorkerObservation({transport:transportAuth,packet,
    alias:currentAlias,observedAt:currentAliasObservedAt});
   return result(res,packet?.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'?200:409,
    packet?.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'?'DIAGNOSTIC_REVIEW_SUCCESSOR_PACKET_PREPARED':'DIAGNOSTIC_REVIEW_SUCCESSOR_PREPARATION_UNVERIFIED',
    {release_preparation:packet,...(observation?{current_worker_observation:observation}:{}),release_switch_attempted:false});
  }
  if(transportAuth&&(proof.candidate?.runtime_scope?.original_work_id!==transportAuth.original_work_id||
     proof.candidate?.runtime_scope?.source_ref!==transportAuth.source_ref))
   return result(res,409,'BENCHMARK_RELEASE_TRANSPORT_SCOPE_CHANGED',{release_switch_attempted:false});
  // The test approval key is the exact qualified packet, never just the
  // release SHA/alias shared by unrelated original obligations.
  if(proof.candidate?.capability_key==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'){
   const preparing=correctivePreparation||['OWNER_PREPARE_EXACT_RELEASE','PREPARE_EXACT_RELEASE'].includes(req.body.intent);
   const approving=ownerApprove&&req.body.intent==='OWNER_APPROVE_EXACT_RELEASE';
   const delegating=ownerChannel&&req.body.intent==='OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS';
   if(!canonical||(transportAuth&&!correctivePreparation)||(!preparing&&!approving&&!delegating)||
     (correctivePreparation&&(proof.candidate.runtime_scope?.retest_identity_sha256!==transportAuth.retest_identity_sha256||
      proof.candidate.runtime_scope?.retest_scope_sha256!==transportAuth.retest_scope_sha256)))
    return result(res,409,'EXACT_FROZEN_TEST_APPROVAL_NOT_A_RELEASE_SWITCH',{release_switch_attempted:false});
   const packet=await adapters.prepareExactRelease({qualification:proof,schedule,currentAlias});
   if(packet.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED')
    return result(res,409,packet.status,{release_switch_attempted:false});
   const scope=packet.runtime_scope;
   if(!scope||scope.isolated_frozen_ci_only!==true||scope.external_publication_authorized!==false||
      scope.installation_authorized!==false||scope.replay_authorized!==false)
    return result(res,409,'EXACT_FROZEN_TEST_PACKET_SCOPE_UNVERIFIED',{release_switch_attempted:false});
   const read=()=>adapters.readExactPreparedCiApproval({requestId:packet.request_id,scope});
   let existing=await read();
   if(delegating){
    if(existing||packet.request_id!==req.body.request_id||packet.proposal_fingerprint!==req.body.proposal_fingerprint)
     return result(res,409,'EXACT_FROZEN_TEST_PACKET_ALREADY_APPROVED_OR_CHANGED_NO_REPLAY',{release_switch_attempted:false});
    const grant=await updateIsolatedTestDelegation(session,packet.shift_id,packet);
    if(grant?.status!=='OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_ACTIVE'||grant.owner_id!==session.user_id||
       grant.shift_id!==packet.shift_id||grant.max_test_admissions!==4||
       !HASH.test(grant.grant_receipt_sha256||'')||grant.installation_permitted!==false||
       grant.production_permitted!==false||grant.external_publication_permitted!==false)
     return result(res,409,'OWNER_ISOLATED_TEST_DELEGATION_UNVERIFIED_NO_REPLAY',{release_switch_attempted:false});
    return result(res,200,grant.status,{grant_receipt_sha256:grant.grant_receipt_sha256,
     expires_at:grant.expires_at,max_test_admissions:4,release_switch_attempted:false,dispatch_attempted:false});
   }
   if(preparing&&!existing){
    const derived=await adapters.deriveExactPreparedCiApproval(packet);
    if(derived?.status==='EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED'){
     existing=await read();
     if(existing?.approval_receipt_sha256!==derived.receipt_sha256)
      return result(res,409,'EXACT_FROZEN_TEST_APPROVAL_READBACK_UNVERIFIED',{release_switch_attempted:false});
    }
   }
   if(correctivePreparation&&!existing)
    return result(res,409,'EXACT_CORRECTIVE_RETEST_AWAITS_CURRENT_START_JOB_SCOPE',{release_switch_attempted:false,dispatch_attempted:false});
   if(preparing){
    return result(res,existing?200:409,existing?
     'EXACT_FROZEN_TEST_APPROVED_FOR_ISOLATED_CLAIM':'SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED',{
      release_switch_attempted:false,...(existing?{request_id:packet.request_id,
       approval_receipt_sha256:existing.approval_receipt_sha256,next_governed_action:'CLAIM_EXACT_PREPARED_FROZEN_TEST_ONCE'}:
       {release_preparation:packet,next_governed_action:'PRESENT_EXACT_OWNER_RELEASE_PACKET'})
     });
   }
   if(existing||packet.request_id!==req.body.request_id||packet.proposal_fingerprint!==req.body.proposal_fingerprint)
    return result(res,409,'EXACT_FROZEN_TEST_PACKET_ALREADY_APPROVED_OR_CHANGED_NO_REPLAY',{release_switch_attempted:false});
   const approved=await approveOwnerPacket(session,packet);
   if(approved?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||approved.owner_id!==session.user_id||
     approved.shift_id!==packet.shift_id||approved.capability_key!==packet.capability_key||
     approved.release_changed!==false||approved.production_change_permitted!==false||
     !HASH.test(approved.receipt_sha256||''))
    return result(res,409,'EXACT_FROZEN_TEST_APPROVAL_UNVERIFIED_NO_REPLAY',{release_switch_attempted:false});
   const observed=await read();
   if(observed?.approval_receipt_sha256!==approved.receipt_sha256)
    return result(res,409,'EXACT_FROZEN_TEST_APPROVAL_READBACK_UNVERIFIED',{release_switch_attempted:false});
   return result(res,200,'EXACT_FROZEN_TEST_APPROVED_FOR_ISOLATED_CLAIM',{
    request_id:packet.request_id,approval_receipt_sha256:observed.approval_receipt_sha256,
    release_switch_attempted:false,next_governed_action:'CLAIM_EXACT_PREPARED_FROZEN_TEST_ONCE'
   });
  }
  const readApproval=()=>adapters.readApprovedRelease({
   owner_id:env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,
   shift_id:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
   release_sha:env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,
   scheduled_alias:env.REALITY_SIGNED_WORKER_STABLE_ALIAS,
   capability_key:env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY
  });
  let approval=await readApproval();
  if(approval?.status==='SIGNED_RELEASE_EXACT_OWNER_APPROVAL_NOT_FOUND'){
   // A qualified but unapproved release must produce a durable owner packet
   // using the existing controller, not simply report a missing approval.
   // The DB rejects a missing authorized shift and stale/different packets.
   const packet=await adapters.prepareExactRelease({
    qualification:proof,schedule,currentAlias
   });
   if(!ownerApprove&&req.body.intent==='SWITCH_EXACT_APPROVED_RELEASE'&&canonical&&
      packet.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'&&packet.runtime_scope?.diagnostic_only===true&&packet.runtime_scope?.activation_artifact){
    if(transportAuth&&(packet.request_id!==transportAuth.request_id||packet.proposal_fingerprint!==transportAuth.proposal_fingerprint))
     return result(res,409,'BENCHMARK_RELEASE_TRANSPORT_PACKET_CHANGED_NO_REPLAY',{release_switch_attempted:false});
    const derived=await adapters.deriveBenchmarkActivation(packet);
    if(derived?.status==='EXACT_BENCHMARK_DELEGATED_RELEASE_APPROVED'){
     approval=await readApproval();
     if(approval?.receipt_sha256!==derived.receipt_sha256||approval?.authority_origin!=='OWNER_STANDING_BENCHMARK_DELEGATION')
      return result(res,409,'DELEGATED_RELEASE_APPROVAL_READBACK_UNVERIFIED_NO_REPLAY',{release_switch_attempted:false});
    }
   }
   if(!ownerApprove&&approval?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED')return result(res,409,packet.status,{
    release_preparation:packet,release_switch_attempted:false,
    authority_gap:describeQualifiedReleaseAuthorityGap({qualification:proof,packet,direction}),
    next_governed_action:packet.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'?
     'PRESENT_EXACT_OWNER_RELEASE_PACKET':
     'RECONCILE_EXISTING_RELEASE_PACKET_WITHOUT_REPLAY'
   });
   if(ownerApprove){
   // Requalification must reproduce the exact displayed immutable packet.
   if(packet.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||
      packet.request_id!==req.body.request_id||
      packet.proposal_fingerprint!==req.body.proposal_fingerprint)
    return result(res,409,'GOVERNED_RELEASE_CHAT_PACKET_CHANGED_NO_APPROVAL',{release_switch_attempted:false});
   const scope=packet.runtime_scope;
   const marked=scope?.additional_source_authority==='EXACT_SOURCE_ADMISSION_ONLY'&&scope?.additional_source_authority_minutes===480&&packet.capability_key==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
   if(sourceAdmissionApproval!==marked)return result(res,409,'GOVERNED_RELEASE_EXACT_ADDITIONAL_SOURCE_AUTHORITY_INTENT_REQUIRED',{release_switch_attempted:false});
   let approved;
   if(ownerDelegate){
    if(!canonical||scope?.diagnostic_only!==true||!scope.activation_artifact||marked)
     return result(res,409,'BENCHMARK_DELEGATION_EXACT_DIAGNOSTIC_ARTIFACT_REQUIRED',{release_switch_attempted:false});
    const grant=await delegateDiagnosticActivation(session,packet);
    if(grant?.status!=='OWNER_BENCHMARK_ACTIVATION_DELEGATION_ACTIVE'||grant.owner_id!==session.user_id||
       grant.shift_id!==packet.shift_id||grant.production_permitted!==false)
     return result(res,409,'BENCHMARK_DELEGATION_READBACK_UNVERIFIED',{release_switch_attempted:false});
    // The standing grant's durable event queues the existing independent
    // controller. Do not race the queued one-use activation in this request.
    if(grant.activation_dispatch?.state==='QUEUED')
     return result(res,200,'DELEGATED_ACTIVATION_QUEUED_AWAITING_INDEPENDENT_READBACK',{
      release_switch_attempted:false,activation_dispatch:grant.activation_dispatch,
      signed_worker_new_release_observed:false});
    return result(res,409,'DELEGATED_ACTIVATION_GRANT_RECORDED_DISPATCH_UNVERIFIED',{
     release_switch_attempted:false,activation_dispatch:grant.activation_dispatch??null});
   }else{
    approved=await approveOwnerPacket(session,packet,sourceAdmissionApproval);
   }
   if(approved?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||
      approved.owner_id!==session.user_id||approved.shift_id!==packet.shift_id||
      approved.release_sha!==packet.release_sha||approved.release_ref!==packet.release_ref||
      approved.scheduled_alias!==packet.scheduled_alias||approved.capability_key!==packet.capability_key||
      approved.production_change_permitted!==false||approved.release_changed!==false||
      !HASH.test(approved.receipt_sha256||''))
    return result(res,409,'GOVERNED_RELEASE_CHAT_APPROVAL_UNVERIFIED_NO_REPLAY',{release_switch_attempted:false});
   approval=await readApproval();
   if(approval?.receipt_sha256!==approved.receipt_sha256)
    return result(res,409,'GOVERNED_RELEASE_CHAT_APPROVAL_READBACK_UNVERIFIED_NO_REPLAY',{release_switch_attempted:false});
   }
  }else if(ownerApprove){
   return result(res,409,'GOVERNED_RELEASE_CHAT_EXISTING_APPROVAL_RECONCILE_NO_REPLAY',{release_switch_attempted:false});
  }
  if(transportAuth&&approval?.authority_origin!=='OWNER_STANDING_BENCHMARK_DELEGATION')
   return result(res,409,'BENCHMARK_RELEASE_TRANSPORT_AUTHORITY_UNVERIFIED',{release_switch_attempted:false});
  if(approval?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED')
   return result(res,409,'GOVERNED_RELEASE_EXACT_OWNER_APPROVAL_PENDING',{
    release_switch_attempted:false
   });
  if(req.body.intent==='PREPARE_EXACT_RELEASE'||req.body.intent==='OWNER_PREPARE_EXACT_RELEASE')
   return result(res,200,'GOVERNED_RELEASE_EXISTING_EXACT_APPROVAL_READ',{
    release_switch_attempted:false,
    next_governed_action:'SWITCH_EXACT_APPROVED_RELEASE_UNDER_EXISTING_ONE_USE_CLAIM'
   });
  if(!ownerApprove&&req.body.intent==='SWITCH_EXACT_APPROVED_RELEASE'&&approval.authority_origin==='OWNER_STANDING_BENCHMARK_DELEGATION'&&approval.decision_state==='CLAIMED_ONCE'){
   const rollback=await adapters.reconcileDelegatedActivation(approval);
   if(rollback.status!=='DELEGATED_ROLLBACK_NOT_REQUIRED')
    return result(res,200,rollback.status,{rollback,release_switch_attempted:false});
  }
  // Only the existing governed delivery executor can consume the exact
  // one-use database claim before one provider alias POST.
  const action=await triggerOneGovernedSignedWorkerReleaseSwitch({
   env,ownerId:env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,
   shiftId:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
   capabilityKey:env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY,
   releaseCandidate:proof.candidate,ci:proof.ci,ownerApproval:approval,
   directionSignal:direction?.operational_trigger_input??null,
   readSchedule:adapters.readSchedule,
   observeAlias:adapters.observeAlias,
   claimApprovedRelease:adapters.claimApprovedRelease,
   assignAlias:adapters.assignAlias
  });
  let governedTrigger=null;
  const maintenanceTargetReview=proof.candidate.capability_key==='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'&&
   proof.candidate.runtime_scope?.maintenance_target_review_only===true;
  if(action.status==='GOVERNED_RELEASE_SWITCH_DELIVERED_AWAITING_SIGNED_WORKER_WAKE'&&
   canonical&&(maintenanceTargetReview||['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL','PREFLIGHT_EXACT_OWNER_APPROVED_BUSINESS_EFFECT_NO_DISPATCH','EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'].includes(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY)||
    (env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&proof.candidate.runtime_scope?.diagnostic_only===true))){
   try{governedTrigger=await adapters.recordObservedReviewDelivery({diagnosticOnly:proof.candidate.runtime_scope?.diagnostic_only===true,
    ...(maintenanceTargetReview?{maintenanceTargetApproval:approval}:{})});}
   catch(error){governedTrigger={status:'REVIEW_RELEASE_ALIAS_OBSERVATION_UNVERIFIED_NO_REPLAY',wake_queued:false,provider_failure:releaseFailureReceipt(error)??adapters.readLastProviderFailure()};}
  }
  return result(res,200,action.status,{
   governed_trigger_observation:governedTrigger,
   operational_trigger_signal:action.operational_trigger_signal??null,
   delivery_status:action.delivery_status??null,
   provider_reconciliation:action.provider_reconciliation??null,
   provider_failure:adapters.readLastProviderFailure(),
   provider_write_attempted:action.provider_write_attempted===true,
   next_governed_action:action.next_governed_action??
    'READ_ACTUAL_SIGNED_WORKER_RELEASE_WAKE',
   signed_worker_new_release_observed:false,
   ...(ownerApprove?{owner_approval_receipt_sha256:approval.receipt_sha256}:{})
  });
 }catch(error){
  // Never return raw provider exceptions, request URLs, bodies or credentials.
  const failure=releaseFailureReceipt(error)??adapters?.readLastProviderFailure()??null;
  // An authenticated preparation can return corroborated read evidence.
  // INSPECT, provider writes, ambiguous effects and owner decisions cannot.
  if(req.body?.intent==='PREPARE_EXACT_RELEASE'&&failure?.effect_reconciliation_required===false&&
    adapters?.confirmedDiagnosticReadFailure?.(error)){
   const observed=await returnConfirmedEvidenceRead({db:shiftDatabase(env),env,
    ownerId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID,shiftId:env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID,
    source:'RELEASE_DIAGNOSTIC',failure:failure.classification==='TIMEOUT'?'TIMEOUT':'UNAVAILABLE',
    confirm:()=>adapters.confirmedDiagnosticReadFailure(error)});
   console.info('REALITY_RELEASE_EVIDENCE_RETURN',observed.status);
  }
  return result(res,503,'GOVERNED_RELEASE_CONTROL_INDEPENDENT_READ_OR_CLAIM_FAILED',{
   provider_failure:failure,
   next_governed_action:failure?.next_governed_action??'READ_PROVIDER_AND_DATABASE_STATE_WITHOUT_REPLAY'
  });
 }
}

// Existing signed-in Chat intents only. The historical archive is reread and
// the current provider release independently qualified on each request. The
// packet is durable but preparation cannot request a wake or start a shift.
async function isolatedCheckpointOwnerPacket(req,res,{env,db,session}){
 const decline=(status)=>result(res,409,status,{release_switch_attempted:false,dispatch_attempted:false});
 if(env.REALITY_ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED!=='true'||
  !['OWNER_PREPARE_EXACT_RELEASE','OWNER_APPROVE_EXACT_RELEASE'].includes(req.body.intent))
  return decline('EXACT_ISOLATED_CHECKPOINT_OWNER_INTENT_REQUIRED');
 const decision={status:'EXACT_MAINTENANCE_DECISION_READ_ONLY',execution_authorized:false,
  controller_handoff_confirmed:false,recovery_decision:'CHECK_EXACT_RECOVERY_DECISION',
  shift_id:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,incident_id:env.REALITY_ISOLATED_HISTORY_LOCAL_INCIDENT_ID};
 const verification=await inspectMaintenanceFollowUpInController({session,db,decision,env});
 const eligible=verification.isolated_approval_eligibility,p=verification.historical_checkpoint?.past;
 const alias=env.REALITY_SIGNED_WORKER_STABLE_ALIAS;
 if(verification.status!=='ISOLATED_CHECKPOINT_ELIGIBLE_FOR_OWNER_APPROVAL'||!eligible?.scope||!p||
  !/^[a-z0-9-]{6,145}[.]vercel[.]app$/.test(alias||'')||alias.startsWith('reality-git-')||
  alias!==env.REALITY_ISOLATED_CHECKPOINT_WORKER_ALIAS||
  !UUID.test(env.REALITY_ISOLATED_CHECKPOINT_NEXT_EVENT_ID||'')||
  !UUID.test(env.REALITY_ISOLATED_CHECKPOINT_NEXT_EVENT_NONCE||'')||
  !HASH.test(env.REALITY_ISOLATED_CHECKPOINT_PLAN_FINGERPRINT||'')||
  !SHA.test(env.REALITY_ISOLATED_CHECKPOINT_PREVIOUS_RELEASE_SHA||'')||
  !/^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/.test(env.REALITY_ISOLATED_CHECKPOINT_PREVIOUS_RELEASE_REF||''))
  return decline('EXACT_ISOLATED_CHECKPOINT_APPROVAL_NOT_QUALIFIED');
 const s={...eligible.scope,authority_lane:'ISOLATED_HISTORICAL_CHECKPOINT',scheduled_alias:alias,
  eligibility_sha256:eligible.eligibility_sha256,
  archived_evidence_event_id:env.REALITY_ISOLATED_HISTORY_UNIVERSE_EVENT_ID,
  event_id:env.REALITY_ISOLATED_CHECKPOINT_NEXT_EVENT_ID,nonce:env.REALITY_ISOLATED_CHECKPOINT_NEXT_EVENT_NONCE,
  plan_fingerprint:env.REALITY_ISOLATED_CHECKPOINT_PLAN_FINGERPRINT,
  source_ref:p.source_ref,investigation_receipt_sha256:p.investigation_receipt_sha256,
  execution_wake_claimed:false,replay_authorized:false,installation_authorized:false,production_changed:false};
 const packet=await shiftRpc(db,'reality_prepare_governed_signed_worker_release_v1',{
  p_owner_id:s.owner_id,p_shift_id:s.shift_id,p_scheduled_alias:alias,p_release_sha:s.release_sha,
  p_release_ref:s.release_ref,p_capability_key:s.capability_key,
  p_previous_release_sha:env.REALITY_ISOLATED_CHECKPOINT_PREVIOUS_RELEASE_SHA,
  p_previous_release_ref:env.REALITY_ISOLATED_CHECKPOINT_PREVIOUS_RELEASE_REF,
  p_independent_ci_run_id:s.independent_ci_run_id,p_provider_release_proof_sha256:s.provider_release_proof_sha256,
  p_independent_isolation_proof_sha256:s.independent_isolation_proof_sha256,p_runtime_scope:s
 },{fetchImpl:(target,options)=>{
  if(target!==db.url+'/rest/v1/rpc/reality_prepare_governed_signed_worker_release_v1')
   throw Error('ISOLATED_APPROVAL_PREPARATION_ORIGIN_MISMATCH');
  const headers={...options.headers};
  if(db.secretKey.startsWith('sb_secret_'))delete headers.authorization;
  return fetch(target,{...options,headers,redirect:'error'});
 }});
 if(packet?.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||
  packet.owner_id!==session.user_id||packet.shift_id!==s.shift_id||packet.release_sha!==s.release_sha||
  packet.owner_approval_granted!==false||packet.execution_authorized!==false||
  !UUID.test(packet.request_id||'')||!HASH.test(packet.proposal_fingerprint||'')||
  Object.keys(s).some(k=>packet.runtime_scope?.[k]!==s[k]))
  return decline('EXACT_ISOLATED_CHECKPOINT_PACKET_UNVERIFIED');
 if(req.body.intent==='OWNER_PREPARE_EXACT_RELEASE')
  return result(res,200,packet.status,{release_preparation:{...packet,target_environment:'ISOLATED_PREVIEW'},
   release_switch_attempted:false,dispatch_attempted:false,next_governed_action:'PRESENT_EXACT_OWNER_RELEASE_PACKET'});
 if(packet.request_id!==req.body.request_id||packet.proposal_fingerprint!==req.body.proposal_fingerprint)
  return decline('GOVERNED_RELEASE_CHAT_PACKET_CHANGED_NO_APPROVAL');
 const approval=await approveOwnerPacket(session,packet);
 if(approval?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||approval.owner_id!==session.user_id||
  approval.shift_id!==s.shift_id||approval.release_sha!==s.release_sha||
  approval.target_environment!=='ISOLATED_PREVIEW'||approval.production_change_permitted!==false||
  !HASH.test(approval.receipt_sha256||''))
  return decline('EXACT_ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED');
 const observed=await shiftRpc(db,'reality_read_governed_signed_worker_release_approval_v1',{
  p_owner_id:s.owner_id,p_shift_id:s.shift_id,p_release_sha:s.release_sha,
  p_scheduled_alias:alias,p_capability_key:s.capability_key
 },{fetchImpl:(target,options)=>{
  if(target!==db.url+'/rest/v1/rpc/reality_read_governed_signed_worker_release_approval_v1')
   throw Error('ISOLATED_APPROVAL_READBACK_ORIGIN_MISMATCH');
  const headers={...options.headers};
  if(db.secretKey.startsWith('sb_secret_'))delete headers.authorization;
  return fetch(target,{...options,headers,redirect:'error'});
 }});
 if(observed?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||
  observed.request_id!==packet.request_id||observed.authority_origin!=='EXACT_ISOLATED_OWNER_CHAT_APPROVAL'||
  observed.receipt_sha256!==approval.receipt_sha256||observed.production_change_permitted!==false||
  Object.keys(s).some(k=>observed.runtime_scope?.[k]!==s[k]))
  return decline('EXACT_ISOLATED_CHECKPOINT_APPROVAL_READBACK_UNVERIFIED');
 return result(res,200,'ISOLATED_CHECKPOINT_OWNER_APPROVAL_RECORDED_AWAITING_SIGNED_WAKE',{
  release_switch_attempted:false,dispatch_attempted:false,approval_receipt_sha256:observed.receipt_sha256});
}
