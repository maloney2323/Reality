import {MAINTENANCE_TARGET_REVIEW_RELEASE,selectExactMaintenanceTargetReviewDirection}
 from './reality-exact-maintenance-target-review-direction-v1.js';
import {routeQualifiedSourceAdmissionTrigger} from './reality-governed-auto-trigger-v1.0.js';
import {Universe} from './reality-universe-interface-v1.js';
// Trusted service-side Supabase/Vercel adapters for the independent release
// control plane. No LLM callbacks, browser credentials, arbitrary endpoints,
// automatic alias retries or owner-approval fabrication.
import {assertRealityUnifiedShiftGraph} from './reality-shift-unified-execution-controller-v1.js';
import {qualifiedWorkerRuntime,matchesWorkerReleaseAuthority} from './reality-signed-worker-capability-delivery-v1.js';
import {verifySharedFinalLoopContinuityGuard} from './reality-final-loop-signed-worker-bridge-v1.js';
const SHA=/^[a-f0-9]{40}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const BRANCH=/^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/;
const HOST=/^[a-z0-9-]{6,145}\.vercel\.app$/;
const ID=/^[A-Za-z0-9_-]{8,80}$/;
const REPO=/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const ROUTE='/api/reality/governed-employee-shift-worker';
const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
const projectRef=url=>{
 try{
  const u=new URL(url);
  const m=/^([a-z0-9]{16,32})\.supabase\.co$/.exec(u.hostname);
  return u.protocol==='https:'&&u.pathname==='/'&&
   !u.search&&!u.hash?m?.[1]??null:null;
 }catch{return null}
};
function validObservationEnv(env,db){
 return env.VERCEL_ENV==='preview'&&
  db?.strictSecrets===true&&
  typeof db.secretKey==='string'&&db.secretKey.length>=20&&
  db.project===projectRef(db.url)&&
  db.project===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&
  REPO.test(env.REALITY_VERIFIED_GITHUB_REPOSITORY||'')&&
  ID.test(env.REALITY_VERIFIED_VERCEL_PROJECT_ID||'')&&
  ID.test(env.REALITY_VERIFIED_VERCEL_TEAM_ID||'')&&
  typeof env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN==='string'&&
  env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN.length>=20&&
  Number.isSafeInteger(Number(env.REALITY_SIGNED_WORKER_CRON_JOB_ID))&&
  Number(env.REALITY_SIGNED_WORKER_CRON_JOB_ID)>0&&
  HOST.test(env.REALITY_SIGNED_WORKER_STABLE_ALIAS||'')&&
  !env.REALITY_SIGNED_WORKER_STABLE_ALIAS.startsWith('reality-git-');
}
function validEnv(env,db){
 return validObservationEnv(env,db)&&
  env.REALITY_GOVERNED_RELEASE_SWITCH_TRIGGER_ENABLED==='true'&&
  env.REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED==='true'&&
  ID.test(env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID||'')&&
  SHA.test(env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||'')&&
  BRANCH.test(env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||'')&&
  !env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF.includes('..');
}
// Bounded provider evidence, never provider body, raw exception, URL or headers.
const httpCodes=new WeakMap();
const operations=new Set(['VERCEL_ALIAS_READ','VERCEL_DEPLOYMENT_READ','VERCEL_ALIAS_ASSIGN',
 'SUPABASE_BRANCH_READ','GITHUB_PUBLIC_REPOSITORY_READ','GITHUB_LIFECYCLE_CI_READ','GITHUB_GATEWAY_CI_READ','GITHUB_ADMISSION_CI_READ',
 'VERCEL_CANDIDATE_READ','VERCEL_ISOLATED_PEER_READ',
 'reality_read_governed_worker_release_schedule_v1','reality_read_current_shift_execution_graph_v1',
 'reality_read_current_final_loop_proof_envelope_v1','reality_read_final_loop_shared_continuity_guard_v1',
 'reality_record_governed_provider_checkpoint_v1','reality_read_governed_provider_checkpoint_v1',
 'reality_record_exact_target_reviewer_alias_v1','reality_read_owner_maintenance_verified_artifacts_v1','reality_read_exact_saved_chat_ci_release_direction_v1',
 'reality_read_exact_recovery_release_evidence_v2','reality_read_fresh_recovery_release_direction_v1',
 'reality_claim_governed_signed_worker_release_v1','reality_read_governed_signed_worker_release_approval_v1',
 'reality_read_exact_prepared_maintenance_ci_admission_v1','reality_derive_exact_isolated_maintenance_test_approval_v1',
 'reality_prepare_governed_signed_worker_release_v1','reality_record_isolate_diagnostic_test_delivery_v1','reality_record_review_release_alias_observation_v1','reality_read_current_pinned_builder_triage_review_v1','reality_read_qualifier_architecture_diagnostic_v1','reality_read_current_saved_builder_triage_release_evidence_v1','reality_derive_benchmark_activation_approval_v1','reality_claim_benchmark_activation_rollback_v1','reality_record_benchmark_activation_rollback_v1','reality_authenticate_benchmark_release_transport_v1','reality_reconcile_rejected_benchmark_release_v1']);
const identityFields=new Set(['alias','project_id','deployment_id','repository','release_sha','release_ref',
 'ready_state','preview_target','schedule_contract','branch_ancestry','ci_identity','ci_result','peer_host']);
const writeOps=new Set(['reality_record_exact_target_reviewer_alias_v1','reality_derive_exact_isolated_maintenance_test_approval_v1','VERCEL_ALIAS_ASSIGN','reality_record_governed_provider_checkpoint_v1','reality_claim_governed_signed_worker_release_v1',
 'reality_prepare_governed_signed_worker_release_v1','reality_record_isolate_diagnostic_test_delivery_v1','reality_record_review_release_alias_observation_v1','reality_derive_benchmark_activation_approval_v1','reality_claim_benchmark_activation_rollback_v1','reality_record_benchmark_activation_rollback_v1','reality_authenticate_benchmark_release_transport_v1','reality_reconcile_rejected_benchmark_release_v1']);
// Vercel GET /v13/deployments documents readyState; state is the
// legacy compatible shape. Never accept missing or contradictory evidence.
export function verifiedVercelDeploymentReadiness(deployment){
 if(!deployment||typeof deployment!=='object'||Array.isArray(deployment))return null;
 const modern=Object.hasOwn(deployment,'readyState'),legacy=Object.hasOwn(deployment,'state');
 if(!modern&&!legacy)return null;
 if(modern&&legacy&&deployment.readyState!==deployment.state)return null;
 const observed=modern?deployment.readyState:deployment.state;
 return ['READY','BUILDING','ERROR','QUEUED','INITIALIZING','CANCELED'].includes(observed)?observed:null;
}
const numericHttp=n=>Number.isInteger(n)&&n>=100&&n<=599?n:null;
export const observedReleaseHttpStatus=value=>value&&typeof value==='object'?httpCodes.get(value)??null:null;
// Classify only bounded facts supplied by the direct provider response.
// A 401 cannot distinguish expiration, revocation, rotation or bad credentials.
// No token material, raw response headers or authorization URL leave this boundary.
function githubReadRecovery(operation,response,authenticated){
 if(!['GITHUB_PUBLIC_REPOSITORY_READ','GITHUB_LIFECYCLE_CI_READ','GITHUB_GATEWAY_CI_READ'].includes(operation))return null;
 const header=name=>{try{return response?.headers?.get?.(name)??null}catch{return null}};
 const status=numericHttp(response?.status);
 const sso=header('x-github-sso');
 const rate=header('x-ratelimit-remaining');
 const retry=header('retry-after');
 let cause='PROVIDER_READ_CAUSE_UNVERIFIED',route='QUARANTINE_AND_INVESTIGATE';
 let signal='HTTP_STATUS',eligibility='NOT_ESTABLISHED';
 if(status===403&&typeof sso==='string'&&/^required(?:;|$)/i.test(sso)){
  cause='ORGANIZATION_SSO_AUTHORIZATION_REQUIRED';route='REQUEST_EXACT_REAUTHORIZATION';
  signal='HTTP_STATUS_AND_SSO_REQUIRED_HEADER';eligibility='REAUTHORIZATION_ONLY';
 }else if(status===429||(status===403&&(rate==='0'||(typeof retry==='string'&&/^\d{1,8}$/.test(retry))))){
  cause='PROVIDER_RATE_LIMIT_OBSERVED';route='SUSPEND_UNTIL_PROVIDER_RECHECK';
  signal=status===429?'HTTP_STATUS':rate==='0'?'HTTP_STATUS_AND_RATE_LIMIT_REMAINING_ZERO':'HTTP_STATUS_AND_RETRY_AFTER_PRESENT';
  eligibility='NO_CREDENTIAL_REPLACEMENT';
 }else if(status===401&&authenticated){
  cause='BOUND_CREDENTIAL_REJECTED_CAUSE_UNVERIFIED';route='VERIFY_ISSUER_SCOPE_AND_RENEWAL_AUTHORITY';
  eligibility='REQUIRES_VERIFIED_ISSUER_CAUSE_AND_AUTHORITY';
 }else if(status===401){
  cause='ANONYMOUS_READ_REJECTED';route='VERIFY_EXPLICIT_READ_POLICY';eligibility='NO_CREDENTIAL_REPLACEMENT';
 }else if(status===403||status===404){
  cause='RESOURCE_ACCESS_OR_SCOPE_UNVERIFIED';route='VERIFY_REPOSITORY_PERMISSION_AND_SSO';eligibility='SCOPE_OR_AUTHORITY_REVIEW_ONLY';
 }else if(status!==null&&status>=500){
  cause='PROVIDER_SERVER_FAILURE';route='SUSPEND_UNTIL_PROVIDER_RECHECK';eligibility='NO_CREDENTIAL_REPLACEMENT';
 }
 return Object.freeze({policy_id:'GOVERNED_GITHUB_READ_RECOVERY_V1',cause,route,
  credential_mode:authenticated?'AUTHENTICATED':'PUBLIC_ONLY',
  renewal_eligibility:eligibility,evidence_signal:signal,
  renewal_authority_verified:false,renewal_permitted:false,
  automatic_retry_permitted:false,preserve_current_binding:true,
  require_independent_shadow_lease_verification:true,
  effect_replay_permitted:false,raw_secret_material_recorded:false});
}
// One recovery progression, consumed only inside the existing release controller.
// Inputs are internal, independently read receipts, NOT client/model assertions.
// This read model never creates authority, a lease, a pointer, a claim or a receipt.
export function decideProviderRecoveryContinuation({checkpoint,authority,lease,verification,activation,trigger,settlement,now=Date.now()}={}){
 const safe=(status,next,more={})=>Object.freeze({status,next_governed_action:next,...more,
  read_only:true,credential_mutation_authorized:false,renewal_executed:false,
  execution_authorized:false,dispatch_permitted:false,original_job_completed:false,
  production_changed:false,new_shift_started:false});
 if(checkpoint?.status!=='PROVIDER_CHECKPOINT_DURABLE_READBACK'||checkpoint.current_revision_matches!==true||
  !UUID.test(checkpoint.checkpoint_id||'')||!HASH.test(checkpoint.receipt_sha256||'')||
  !HASH.test(checkpoint.idempotency_key||'')||!/^work:[a-f0-9]{32}$/.test(checkpoint.original_work_id||'')||
  !UUID.test(checkpoint.owner_id||'')||!UUID.test(checkpoint.shift_id||'')||!UUID.test(checkpoint.continuity_root_id||'')||
  !HASH.test(checkpoint.continuity_head_sha256||'')||!Number.isSafeInteger(checkpoint.continuity_revision)||
  checkpoint.continuity_revision<1||!/^GITHUB_RELEASE_CI_READ:[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(checkpoint.connection_id||'')||
  !Number.isSafeInteger(now)||now<=0)
  return safe('PROVIDER_RECOVERY_CHECKPOINT_NOT_CURRENT','RECONCILE_EXISTING_CHECKPOINT_WITHOUT_REPLAY');
 const scope={checkpoint_id:checkpoint.checkpoint_id,checkpoint_receipt_sha256:checkpoint.receipt_sha256,
  idempotency_key:checkpoint.idempotency_key,connection_id:checkpoint.connection_id,
  owner_id:checkpoint.owner_id,shift_id:checkpoint.shift_id,original_work_id:checkpoint.original_work_id,
  continuity_root_id:checkpoint.continuity_root_id,continuity_revision:checkpoint.continuity_revision,
  continuity_head_sha256:checkpoint.continuity_head_sha256};
 const stop=(status,next)=>safe(status,next,scope);
 const same=r=>r&&Object.keys(scope).every(k=>r[k]===scope[k]);
 const proof=(r,source)=>same(r)&&r.source===source&&r.independently_verified===true&&HASH.test(r.receipt_sha256||'')&&
  Number.isSafeInteger(r.observed_at_ms)&&r.observed_at_ms<=now&&now-r.observed_at_ms<=300000;
 if(checkpoint.renewal_eligibility!=='REQUIRES_VERIFIED_ISSUER_CAUSE_AND_AUTHORITY')
  return stop('PROVIDER_RECOVERY_NON_RENEWABLE_ROUTE','PRESERVE_CHECKPOINT_AND_FOLLOW_CLASSIFIED_POLICY');
 if(!proof(authority,'INDEPENDENT_PROVIDER_RENEWAL_AUTHORITY_READBACK')||
  authority.cause!=='EXPIRED_RENEWABLE_CREDENTIAL'||authority.issuer_kind!=='GITHUB_APP_INSTALLATION'||
  !/^[1-9][0-9]{0,15}$/.test(String(authority.installation_id??''))||
  authority.scope!=='EXACT_REPOSITORY_ACTIONS_READ_ONLY'||authority.scope_escalation!==false||
  authority.provider_managed_binding_verified!==true||authority.atomic_pointer_capability_verified!==true||
  authority.obligation_freeze_verified!==true||authority.recovery_budget_preserved!==true||
  authority.circuit_state!=='CLOSED'||authority.renewal_attempt_available!==true||
  !HASH.test(authority.active_binding_id_sha256||''))
  return stop('PROVIDER_RECOVERY_EXACT_AUTHORITY_REQUIRED','QUALIFY_EXISTING_PROVIDER_NATIVE_RENEWAL_AND_ATOMIC_BINDING');
 if(!proof(lease,'INDEPENDENT_PROVIDER_SHADOW_LEASE_READBACK')||
  lease.authority_receipt_sha256!==authority.receipt_sha256||lease.scope!==authority.scope||
  lease.installation_id!==authority.installation_id||lease.shadow_only!==true||
  lease.active_binding_id_sha256!==authority.active_binding_id_sha256||
  !UUID.test(lease.lease_id||'')||!HASH.test(lease.shadow_binding_id_sha256||'')||
  lease.shadow_binding_id_sha256===authority.active_binding_id_sha256||
  !Number.isSafeInteger(lease.expires_at_ms)||lease.expires_at_ms<=now||
  lease.expires_at_ms-lease.observed_at_ms>600000)
  return stop('PROVIDER_RECOVERY_SHADOW_LEASE_REQUIRED','QUALIFY_SHORT_LIVED_SHADOW_LEASE_UNDER_EXISTING_AUTHORITY');
 if(!proof(verification,'INDEPENDENT_PROVIDER_SHADOW_VERIFIER_READBACK')||
  verification.lease_id!==lease.lease_id||verification.lease_receipt_sha256!==lease.receipt_sha256||
  verification.shadow_binding_id_sha256!==lease.shadow_binding_id_sha256||
  verification.observed_at_ms<lease.observed_at_ms||verification.observed_at_ms>=lease.expires_at_ms||
  verification.exact_repository_and_ci_access_verified!==true||verification.no_write_scope_verified!==true||
  !UUID.test(verification.verifier_run_id||'')||!UUID.test(lease.issuer_run_id||'')||
  verification.verifier_run_id===lease.issuer_run_id)
  return stop('PROVIDER_RECOVERY_INDEPENDENT_VERIFICATION_REQUIRED','VERIFY_SHADOW_BINDING_WITH_EXISTING_EXACT_PROVIDER_VERIFIER');
 if(!proof(activation,'INDEPENDENT_PROVIDER_ACTIVE_BINDING_READBACK')||
  activation.lease_id!==lease.lease_id||activation.verification_receipt_sha256!==verification.receipt_sha256||
  activation.previous_binding_id_sha256!==authority.active_binding_id_sha256||
  activation.active_binding_id_sha256!==lease.shadow_binding_id_sha256||
  activation.atomic_compare_and_swap_verified!==true||activation.observed_at_ms<verification.observed_at_ms||
  activation.observed_at_ms>=lease.expires_at_ms)
  return stop('PROVIDER_RECOVERY_ATOMIC_ACTIVATION_REQUIRED','RECONCILE_VERIFIED_SHADOW_POINTER_WITHOUT_REPLAY');
 if(!proof(trigger,'INDEPENDENT_EXISTING_GOVERNED_TRIGGER_READBACK')||
  trigger.activation_receipt_sha256!==activation.receipt_sha256||
  trigger.observed_at_ms<activation.observed_at_ms||trigger.observed_at_ms>=lease.expires_at_ms||
  trigger.atomic_claim_verified!==true||trigger.same_original_obligation!==true||
  trigger.recovery_budget_preserved!==true||!UUID.test(trigger.claim_id||''))
  return stop('PROVIDER_RECOVERY_EXISTING_TRIGGER_CLAIM_REQUIRED','QUALIFY_EXISTING_ATOMIC_RESUME_CLAIM_NO_REPLAY');
 if(!proof(settlement,'INDEPENDENT_CONTINUITY_RECOVERY_RECONCILIATION')||
  settlement.trigger_receipt_sha256!==trigger.receipt_sha256||settlement.claim_id!==trigger.claim_id||
  settlement.observed_at_ms<trigger.observed_at_ms||settlement.lifecycle_reconciled!==true||
  settlement.same_original_continuation_observed!==true||settlement.duplicate_effect_absent!==true||
  settlement.original_job_completed!==false)
  return stop('PROVIDER_RECOVERY_RECONCILIATION_REQUIRED','READ_EXISTING_LEDGER_AND_VERIFIER_NO_DUPLICATE_CLAIM');
 return stop('PROVIDER_RECOVERY_CONTINUATION_RECEIPTS_RECONCILED','VERIFY_ORIGINAL_BUSINESS_OUTCOME_SEPARATELY');
}
class ReleaseProviderError extends Error{
 constructor(code,operation,kind,httpStatus=null,mismatches=[],recovery=null){
  super(code);
  const op=operations.has(operation)?operation:'UNKNOWN_RELEASE_OPERATION';
  const effect=writeOps.has(op);
  const status=numericHttp(httpStatus);
  const next=effect?'RECONCILE_EXACT_EFFECT_WITHOUT_REPLAY':
   kind==='AUTHENTICATION_REJECTED'?'VERIFY_BOUND_PROVIDER_CREDENTIAL':
   kind==='ACCESS_DENIED'?'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS':
   kind==='RESOURCE_NOT_FOUND_OR_HIDDEN'?'VERIFY_RESOURCE_ID_AND_PROVIDER_ACCESS':
   kind==='RATE_LIMITED'?'WAIT_FOR_PROVIDER_RATE_LIMIT_RESET':
   kind==='IDENTITY_MISMATCH'?'RECONCILE_EXPECTED_PROVIDER_IDENTITY':
   kind==='INVALID_RESPONSE'?'VERIFY_PROVIDER_RESPONSE_CONTRACT':
   'RECHECK_PROVIDER_READ_CONNECTIVITY';
  this.receipt=Object.freeze({operation:op,provider:op.startsWith('VERCEL_')?'VERCEL':
   op.startsWith('GITHUB_')?'GITHUB':op==='UNKNOWN_RELEASE_OPERATION'?'UNKNOWN':'SUPABASE',
   classification:kind,http_status:status,
   credential_rejected:kind==='AUTHENTICATION_REJECTED',
   access_denied:kind==='ACCESS_DENIED',
   identity_matches:kind==='IDENTITY_MISMATCH'?false:null,
   mismatched_fields:Object.freeze(mismatches.filter(f=>identityFields.has(f))),
   next_governed_action:next,automatic_replay_permitted:false,
   effect_reconciliation_required:effect,credential_values_exposed:false,
   ...(recovery&&!effect?{connection_recovery:recovery}:{})});
 }
}
export function releaseFailureReceipt(error){
 return error instanceof ReleaseProviderError?error.receipt:null;
}
export function releaseIdentityFailure(code,operation,value,fields){
 return new ReleaseProviderError(code,operation,'IDENTITY_MISMATCH',observedReleaseHttpStatus(value),fields);
}
export async function requestReleaseProviderJson(fetchImpl,url,init,operation,timeout=7000){
 const controller=new AbortController();
 const t=setTimeout(()=>controller.abort(),timeout);
 let status=null;
 try{
  const response=await fetchImpl(url,{...init,signal:controller.signal,redirect:'error',cache:'no-store'});
  status=numericHttp(response?.status);
  if(!response?.ok){
   const kind=status===401?'AUTHENTICATION_REJECTED':status===403?'ACCESS_DENIED':
    status===404?'RESOURCE_NOT_FOUND_OR_HIDDEN':status===429?'RATE_LIMITED':
    status!==null&&status>=500?'PROVIDER_SERVER_ERROR':'HTTP_REQUEST_REJECTED';
   const authenticated=typeof init?.headers?.Authorization==='string'||typeof init?.headers?.authorization==='string';
   throw new ReleaseProviderError('RELEASE_CONTROL_PROVIDER_REQUEST_NOT_OK',operation,kind,status,[],
    githubReadRecovery(operation,response,authenticated));
  }
  let data;
  try{data=await response.json()}catch{
   throw new ReleaseProviderError('RELEASE_CONTROL_PROVIDER_RESPONSE_INVALID',operation,'INVALID_RESPONSE',status);
  }
  // These exact read RPCs deliberately return SQL NULL without eligible evidence.
  // A missing match is not a provider error or permission to execute.
  if(data===null&&status===200&&['reality_read_exact_prepared_maintenance_ci_admission_v1',
   'reality_read_exact_recovery_release_evidence_v2','reality_read_exact_saved_chat_ci_release_direction_v1'].includes(operation))return null;
  if(!data||typeof data!=='object')
   throw new ReleaseProviderError('RELEASE_CONTROL_PROVIDER_RESPONSE_INVALID',operation,'INVALID_RESPONSE',status);
  httpCodes.set(data,status);
  return data;
 }catch(error){
  if(error instanceof ReleaseProviderError)throw error;
  throw new ReleaseProviderError('RELEASE_CONTROL_PROVIDER_READ_OR_EFFECT_UNAVAILABLE',operation,
   controller.signal.aborted||error?.name==='AbortError'||error?.name==='TimeoutError'?'TIMEOUT':'NETWORK_OR_TRANSPORT_ERROR',status);
 }finally{clearTimeout(t)}
}
export function createTrustedSignedWorkerReleaseControlPlaneAdapters({
 env=process.env,db,fetchImpl=fetch,inspectionOnly=false
}={}){
 if(typeof fetchImpl!=='function'||!(inspectionOnly===true?validObservationEnv(env,db):validEnv(env,db)))
  return Object.freeze({
   status:'RELEASE_CONTROL_TRUSTED_PROVIDER_CONFIG_NOT_READY',
   ready:false,read_only:true,owner_approval_granted:false,
   provider_assignment_attempted:false
  });
 let lastFailure=null;
 let confirmedReadError=null;
 const fail=error=>{lastFailure=releaseFailureReceipt(error);throw error;};
 const requestJson=async(fetcher,url,init,operation)=>{
  try{
   const data=await requestReleaseProviderJson(fetcher,url,init,operation);
   if(Array.isArray(data))throw new ReleaseProviderError('RELEASE_CONTROL_PROVIDER_RESPONSE_INVALID',operation,'INVALID_RESPONSE',observedReleaseHttpStatus(data));
   return data;
  }catch(error){return fail(error)}
 };
 const team=encodeURIComponent(env.REALITY_VERIFIED_VERCEL_TEAM_ID);
 const api='https://api.vercel.com';
 const providerHeaders={
  Authorization:'Bearer '+env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN,
  Accept:'application/json'
 };
 const dbHeaders={
  apikey:db.secretKey,Authorization:'Bearer '+db.secretKey,
  'Content-Type':'application/json',Accept:'application/json'
 };
 const serviceRpc=async(name,payload)=>{
  // Static allowlist: never put caller input into an RPC pathname.
  const readRpcs=['reality_read_governed_worker_release_schedule_v1','reality_read_exact_prepared_maintenance_ci_admission_v1',
   'reality_read_owner_maintenance_verified_artifacts_v1','reality_read_exact_saved_chat_ci_release_direction_v1',
   'reality_read_exact_recovery_release_evidence_v2','reality_read_fresh_recovery_release_direction_v1',
   'reality_read_current_shift_execution_graph_v1','reality_read_current_final_loop_proof_envelope_v1','reality_read_final_loop_shared_continuity_guard_v1','reality_read_final_loop_pr_source_plans_v1','reality_read_qualifier_architecture_diagnostic_v1','reality_read_current_saved_builder_triage_release_evidence_v1',
   'reality_read_current_pinned_builder_triage_review_v1'];
  if(inspectionOnly===true&&!readRpcs.includes(name))throw Error('RELEASE_INSPECTION_MUTATION_FORBIDDEN');
  if(![...readRpcs,'reality_record_governed_provider_checkpoint_v1','reality_read_governed_provider_checkpoint_v1',
    'reality_claim_governed_signed_worker_release_v1',
    'reality_read_governed_signed_worker_release_approval_v1',
    'reality_prepare_governed_signed_worker_release_v1','reality_derive_exact_isolated_maintenance_test_approval_v1',
    'reality_record_isolate_diagnostic_test_delivery_v1','reality_record_review_release_alias_observation_v1','reality_record_exact_target_reviewer_alias_v1','reality_derive_benchmark_activation_approval_v1','reality_claim_benchmark_activation_rollback_v1','reality_record_benchmark_activation_rollback_v1','reality_authenticate_benchmark_release_transport_v1','reality_reconcile_rejected_benchmark_release_v1'].includes(name))
   throw Error('RELEASE_CONTROL_RPC_NOT_ALLOWLISTED');
  return requestJson(fetchImpl,db.url.replace(/\/$/,'')+'/rest/v1/rpc/'+name,{
   method:'POST',headers:name==='reality_record_isolate_diagnostic_test_delivery_v1'&&db.secretKey.startsWith('sb_secret_')&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='ISOLATED_PREVIEW'?
    {apikey:db.secretKey,'Content-Type':'application/json',Accept:'application/json'}:dbHeaders,body:JSON.stringify(payload)
  },name);
 };
 const deployment=async id=>{
  if(!ID.test(id||''))throw Error('RELEASE_DEPLOYMENT_ID_UNVERIFIED');
  const d=await requestJson(fetchImpl,
   api+'/v13/deployments/'+encodeURIComponent(id)+'?teamId='+team,
   {method:'GET',headers:providerHeaders},'VERCEL_DEPLOYMENT_READ');
  const info=d.deployment??d;
  const expectedRepo=env.REALITY_VERIFIED_GITHUB_REPOSITORY.split('/');
  const mismatches=[
   ...(info.id!==id?['deployment_id']:[]),
   ...((info.project?.id??info.projectId)!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID?['project_id']:[]),
   ...(info.meta?.githubOrg!==expectedRepo[0]||info.meta?.githubRepo!==expectedRepo[1]?['repository']:[]),
   ...(!SHA.test(info.meta?.githubCommitSha||'')?['release_sha']:[]),
   ...(!BRANCH.test(info.meta?.githubCommitRef||'')?['release_ref']:[]),
   ...(verifiedVercelDeploymentReadiness(info)!=='READY'?['ready_state']:[]),
   ...(info.target==='production'?['preview_target']:[])];
  if(mismatches.length)fail(releaseIdentityFailure('RELEASE_PROVIDER_PROJECT_OR_COMMIT_UNVERIFIED','VERCEL_DEPLOYMENT_READ',d,mismatches));
  return info;
 };
 async function observeAlias(host){
  if(!HOST.test(host||''))throw Error('RELEASE_ALIAS_HOST_UNVERIFIED');
  const a=await requestJson(fetchImpl,
   api+'/v4/aliases/'+encodeURIComponent(host)+'?teamId='+team,
   {method:'GET',headers:providerHeaders},'VERCEL_ALIAS_READ');
  const mismatches=[...(a.alias!==host?['alias']:[]),
   ...(a.projectId!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID?['project_id']:[]),
   ...(!ID.test(a.deploymentId||'')?['deployment_id']:[])];
  if(mismatches.length)fail(releaseIdentityFailure('RELEASE_ALIAS_PROJECT_BINDING_UNVERIFIED','VERCEL_ALIAS_READ',a,mismatches));
  const d=await deployment(a.deploymentId);
  return Object.freeze({
   provider:'VERCEL',independently_observed:true,
   project_verified:true,preview_only:true,alias:host,
   deployment_id:d.id,resolved_release_sha:d.meta.githubCommitSha,
   resolved_branch:d.meta.githubCommitRef
  });
 }
 async function readSchedule(){
  const info=await serviceRpc('reality_read_governed_worker_release_schedule_v1',{
   p_job_id:Number(env.REALITY_SIGNED_WORKER_CRON_JOB_ID)
  });
  if(info.status!=='GOVERNED_RELEASE_CRON_SCHEDULE_READ_ONLY'||
   info.job_id!==Number(env.REALITY_SIGNED_WORKER_CRON_JOB_ID)||
   info.provider!=='SUPABASE_PG_CRON'||
   info.active!==true||info.method!=='POST'||
   info.endpoint_path!==ROUTE||!HOST.test(info.host||'')||
   typeof info.schedule!=='string'||
   info.credential_values_exposed!==false)
   fail(releaseIdentityFailure('RELEASE_SCHEDULE_INDEPENDENT_DB_READBACK_UNVERIFIED','reality_read_governed_worker_release_schedule_v1',info,['schedule_contract']));
  // A parsed DB hostname is not sufficient: verify the actual provider
  // alias resolves to the configured project and a READY preview commit.
  const alias=await observeAlias(info.host);
  if(!alias.project_verified)throw Error('SCHEDULE_PROVIDER_UNVERIFIED');
  return Object.freeze({
   status:'GOVERNED_SCHEDULE_INDEPENDENTLY_READ',
   job_id:info.job_id,provider:'SUPABASE_PG_CRON',
   host:info.host,active:true,schedule:info.schedule,
   method:'POST',endpoint_path:ROUTE,
   credential_values_exposed:false,
   signed_worker_target_verified:true,
   branch_automanaged:info.host.startsWith('reality-git-'),
   dedicated_stable_release_alias:
    info.host===env.REALITY_SIGNED_WORKER_STABLE_ALIAS
  });
 }
 // Observe the actual authoritative shift and scheduler, even when no
 // eligible target or release authority exists. No approval/claim/provider write.
 async function readDirection({ownerId,shiftId,runningReleaseSha=null}={}){
  const safe=(status,extra={})=>Object.freeze({status,read_only:true,
   release_activated:false,owner_approval_granted:false,original_job_completed:false,
   production_changed:false,provider_assignment_attempted:false,...extra});
  if(!UUID.test(ownerId||'')||!UUID.test(shiftId||'')||
   db.project!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF||
   db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
   ownerId!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID||
   shiftId!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID)
   return safe('GOVERNED_RELEASE_AUTHORITATIVE_SHIFT_SCOPE_REQUIRED');
  const rawGraph=await serviceRpc('reality_read_current_shift_execution_graph_v1',{});
  // Chat-backed originals have their own signed source contract. Do not
  // broaden the unified GitHub/connector graph validator to accept them.
  if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI'){
   const target=env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA;
   if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
    !SHA.test(target||'')||rawGraph?.owner_id!==ownerId||rawGraph.shift_id!==shiftId||
    !HASH.test(rawGraph.plan_fingerprint||''))
    return safe('GOVERNED_RELEASE_CHAT_CI_DIRECTION_SCOPE_UNVERIFIED');
   const g=await serviceRpc('reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:shiftId});
   if(g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'||g.owner_id!==ownerId||g.shift_id!==shiftId||
    g.execution_authorized!==false||g.worldline_parent_links_verified!==true||g.unverified_handoffs!==0||
    !UUID.test(g.continuity_root_id||'')||!HASH.test(g.continuity_head_sha256||'')||
    !Number.isSafeInteger(g.revision)||g.revision<1||!Array.isArray(g.obligations))
    return safe('GOVERNED_RELEASE_CHAT_CI_CONTINUITY_NOT_VERIFIED');
   const saved=g.obligations.filter(h=>h?.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&
    h.source_proof_verified===true&&h.independent_original_outcome_verified===false&&
    /^work:[a-f0-9]{32}$/.test(h.original_work_id||'')&&/^supabase:reality_chat_messages:[a-f0-9-]{36}$/.test(h.source_ref||''));
   // Open neighbors do not stop a unique closed publication. Do not
   // pick among several eligible candidates or read beyond this shift.
   if(saved.length===0||saved.length>8)return safe('GOVERNED_RELEASE_CHAT_CI_ORIGINAL_SCOPE_NOT_BOUNDED');
   let found=null;
   for(const h of saved){
    const pinned={owner_id:ownerId,shift_id:shiftId,release_sha:target,original_work_id:h.original_work_id,
     source_ref:h.source_ref,continuity_head_sha256:g.continuity_head_sha256,continuity_revision:g.revision,
     plan_fingerprint:rawGraph.plan_fingerprint};
    const proof=await serviceRpc('reality_read_exact_saved_chat_ci_release_direction_v1',{
     p_owner:ownerId,p_shift:shiftId,p_release:target,p_original:h.original_work_id,p_source:h.source_ref,
     p_root:g.continuity_root_id,p_head:g.continuity_head_sha256,p_revision:g.revision,p_plan:rawGraph.plan_fingerprint
    });
    if(proof===null)continue;
    const p=proof?.publication_scope;
    if(proof?.status!=='EXACT_SAVED_CHAT_CI_PUBLICATION_READY_FOR_RELEASE_QUALIFICATION'||
     proof.capability_key!==env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY||proof.read_only!==true||
     [proof.execution_authorized,proof.installation_authorized,proof.owner_approval_granted,
      proof.release_activated,proof.production_changed].some(v=>v!==false)||
     Object.entries(pinned).some(([k,v])=>proof[k]!==v)||
     !p||p.continuity_root_id!==g.continuity_root_id||
     !UUID.test(p.saved_chat_publish_event_id||'')||!HASH.test(p.saved_chat_candidate_sha256||'')||
     !SHA.test(p.saved_chat_artifact_commit_sha||'')||!HASH.test(proof.source_receipt_sha256||'')||
     !UUID.test(proof.publisher_worker_run_id||''))
     return safe('GOVERNED_RELEASE_CHAT_CI_PUBLICATION_NOT_QUALIFIED');
    if(found)return safe('GOVERNED_RELEASE_CHAT_CI_PUBLICATION_NOT_UNIQUE');
    found=proof;
   }
   return found?safe('GOVERNED_RELEASE_CHAT_CI_PUBLICATION_READY_FOR_QUALIFICATION',{
    owner_id:ownerId,shift_id:shiftId,authoritative_database:db.project,
    next_qualified_action:env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY,chat_candidate_ci_publication:found
   }):safe('GOVERNED_RELEASE_CHAT_CI_PUBLICATION_NOT_QUALIFIED');
  }
  let graph;
  try{graph=assertRealityUnifiedShiftGraph(rawGraph,{expectedShiftId:shiftId})}
  catch{return safe('GOVERNED_RELEASE_AUTHORITATIVE_SHIFT_NOT_VERIFIED')}
  if(graph.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==ownerId||graph.shift_id!==shiftId)
   return safe('GOVERNED_RELEASE_AUTHORITATIVE_SHIFT_NOT_VERIFIED');
  const p=await serviceRpc('reality_read_current_final_loop_proof_envelope_v1',{p_shift_id:shiftId});
  if(p?.schema!=='reality-final-loop-canonical-proof-readback-v1'||
   p.status!=='FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'||
   p.read_only!==true||p.independent_owner_scope_verified!==true||
   p.owner_acceptance_verified!==false||p.execution_authorized!==false||
   p.installation_authorized!==false||p.original_job_completed!==false||p.production_changed!==false)
   return safe('GOVERNED_RELEASE_CONTINUITY_SCOPE_NOT_VERIFIED');
  // Diagnostic qualification observes a current incident, not a verified
  // original execution handoff. Other release targets use the full guard.
  let diagnostic=null;
  if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'){
   // A diagnostic release must not depend on the execution proof that it
   // is investigating. Recheck only a failed read, once, under the same
   // exact scope. Never retry authentication, preparation or other writes.
   // Discover the saved failure from the existing benchmark direction.
   // This is a read only; matching evidence never grants activation.
   let saved=null;
   if(env.VERCEL_ENV==='preview'&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&
      env.REALITY_RELEASE_GITHUB_CI_READ_MODE==='EXISTING_GOVERNED_BROKER'){
    try{saved=await serviceRpc('reality_read_current_saved_builder_triage_release_evidence_v1',{p_shift_id:shiftId});}
    catch(error){
     // A rolling deployment may still have the old benchmark database.
     // Let its existing diagnostic path work; never treat a failed read as a match.
     const failure=releaseFailureReceipt(error);
     if(failure?.operation!=='reality_read_current_saved_builder_triage_release_evidence_v1'||failure.http_status!==404)
      return safe('GOVERNED_RELEASE_SAVED_FAILURE_READ_UNAVAILABLE');
     lastFailure=null;
    }
   }
   if(saved?.status==='NO_CURRENT_SAVED_BUILDER_TRIAGE_FAILURE'&&saved.owner_id===ownerId&&saved.shift_id===shiftId&&
     saved.read_only===true&&saved.execution_authorized===false)saved=null;
   if(saved!==null){
    if(saved?.status!=='CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED'||saved.builder_failure_triage_v1!==true||
       saved.saved_builder_failure_read_only_verified!==true||saved.owner_id!==ownerId||saved.shift_id!==shiftId||
       saved.plan_fingerprint!==graph.plan_fingerprint||saved.continuity_root_id!==p.continuity_root_id||
       saved.continuity_head_sha256!==p.continuity_head_sha256||saved.continuity_revision!==p.revision||
       saved.read_only!==true||saved.execution_authorized!==false||saved.replay_authorized!==false||
       !UUID.test(saved.builder_failure_incident_id||'')||!HASH.test(saved.builder_failure_receipt_sha256||'')||
       !HASH.test(saved.builder_failure_authority_sha256||''))
     return safe('GOVERNED_RELEASE_SAVED_FAILURE_SCOPE_UNVERIFIED');
    diagnostic=saved;
   }else{
   let observed;
   if(env.VERCEL_ENV==='preview'&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'&&
      env.REALITY_RELEASE_GITHUB_CI_READ_MODE==='EXISTING_GOVERNED_BROKER'){
    try{
     const pinned=await serviceRpc('reality_read_current_pinned_builder_triage_review_v1',{p_shift_id:shiftId});
     if(pinned?.status==='EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'&&UUID.test(pinned.pinned_builder_triage_event_id||''))
      observed=pinned;
     else if(pinned?.status!=='NO_CURRENT_PINNED_TRIAGE_REVIEW'||pinned.owner_id!==ownerId||pinned.shift_id!==shiftId||
       pinned.read_only!==true||pinned.execution_authorized!==false)
      return safe('GOVERNED_RELEASE_SAVED_TRIAGE_REVIEW_SCOPE_UNVERIFIED');
    }catch(error){
     const failure=releaseFailureReceipt(error);
     if(failure?.operation!=='reality_read_current_pinned_builder_triage_review_v1'||failure.http_status!==404)
      return safe('GOVERNED_RELEASE_SAVED_TRIAGE_REVIEW_READ_UNAVAILABLE');
     lastFailure=null;
    }
   }
   try{if(!observed)observed=await serviceRpc('reality_read_qualifier_architecture_diagnostic_v1',{p_shift_id:shiftId});}
   catch(error){
    const failure=releaseFailureReceipt(error);
    if(failure?.operation!=='reality_read_qualifier_architecture_diagnostic_v1'||
       failure.effect_reconciliation_required!==false||
       !['TIMEOUT','NETWORK_OR_TRANSPORT_ERROR'].includes(failure.classification))throw error;
    try{observed=await serviceRpc('reality_read_qualifier_architecture_diagnostic_v1',{p_shift_id:shiftId});}
    catch(second){
     const check=releaseFailureReceipt(second);
     if(!inspectionOnly&&check?.operation===failure.operation&&check.effect_reconciliation_required===false&&
      check.classification===failure.classification)confirmedReadError=second;
     throw second;
    }
    lastFailure=null;
   }
   if(observed?.status==='EXACT_HISTORICAL_DIAGNOSTIC_CURRENT_SOURCE_CHECK_REQUIRED'){
    const h=observed;
    const matches=j=>j.original_work_id===h.original_work_id&&j.source_ref===h.source_ref&&
     j.source_proof_sha256===h.target_source_proof_sha256&&j.independent_source_proof_verified===true;
    const jobs=(Array.isArray(p.jobs)?p.jobs:[]).filter(matches);
    if(p.owner_id!==ownerId||p.shift_id!==shiftId||
     h.owner_id!==ownerId||h.shift_id!==shiftId||h.continuity_root_id!==p.continuity_root_id||
     h.continuity_head_sha256!==p.continuity_head_sha256||h.continuity_revision!==p.revision||
     !/^work:[a-f0-9]{32}$/.test(h.original_work_id||'')||
     !/^https:\/\/github\.com\/[a-z0-9_.-]+\/[a-z0-9_.-]+\/pull\/[1-9][0-9]*$/i.test(h.source_ref||'')||
     jobs.length!==1||graph.jobs.filter(matches).length!==1||!SHA.test(h.target_current_source_head_sha||'')||
     !UUID.test(h.diagnostic_incident_id||'')||
     ![h.historical_review_receipt_sha256,h.diagnostic_evidence_sha256,h.qualifier_receipt_sha256,h.target_source_proof_sha256].every(x=>HASH.test(x||''))||
     h.next_action!=='REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY'||h.historical_source_verified!==true||
     h.read_only!==true||[h.current_execution_target_qualified,h.investigation_authorized,h.execution_authorized,
      h.installation_authorized,h.replay_authorized,h.original_job_completed,h.production_changed].some(x=>x!==false))
     return safe('GOVERNED_RELEASE_EXACT_CURRENT_SOURCE_CHECK_UNVERIFIED');
    if(Object.hasOwn(h,'verified_current_source_return')){
     const r=h.verified_current_source_return;
     if(!r||r.status!=='EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN'||
      !UUID.test(r.event_id||'')||!UUID.test(r.worker_run_id||'')||!UUID.test(r.worker_lease_id||'')||
      !HASH.test(r.receipt_sha256||'')||!HASH.test(r.provider_proof_sha256||'')||
      r.canonical_source_receipt_recorded!==true||r.read_only!==true||
      ['owner_id','shift_id','original_work_id','source_ref','continuity_root_id','continuity_head_sha256',
       'continuity_revision','historical_review_receipt_sha256','target_current_source_head_sha'].some(k=>r[k]!==h[k])||
      !SHA.test(r.observed_source_head_sha||'')||
      r.source_head_matches_qualified_target!==(r.observed_source_head_sha===h.target_current_source_head_sha)||
      [r.current_execution_target_qualified,r.investigation_authorized,r.execution_authorized,
       r.installation_authorized,r.replay_authorized,r.original_job_completed,r.production_changed].some(x=>x!==false))
      return safe('GOVERNED_RELEASE_EXACT_CURRENT_SOURCE_RETURN_UNVERIFIED',{execution_authorized:false});
     // Observed source is not independently frozen RED or an existing repair warrant.
     // Don't prepare the already-read source again, and don't fall into the old diagnosis.
     return safe(r.source_head_matches_qualified_target?
      'GOVERNED_RELEASE_CURRENT_SOURCE_VERIFIED_CORRECTIVE_QUALIFICATION_REQUIRED':
      'GOVERNED_RELEASE_CURRENT_SOURCE_DRIFT_REQUALIFICATION_REQUIRED',{
      shift_id:h.shift_id,original_work_id:h.original_work_id,source_ref:h.source_ref,
      source_receipt_sha256:r.receipt_sha256,historical_review_receipt_sha256:r.historical_review_receipt_sha256,
      observed_source_head_sha:r.observed_source_head_sha,read_only:true,
      next_governed_action:r.source_head_matches_qualified_target?
       'QUALIFY_EXACT_CORRECTIVE_EVIDENCE_AND_EXISTING_AUTHORITY':'REQUALIFY_EXACT_SOURCE_EPOCH_NO_REPLAY',
      execution_authorized:false,installation_authorized:false,replay_authorized:false,original_job_completed:false
     });
    }
    diagnostic={...h,diagnostic_only:true,current_source_verification_only_v1:true};
   }

   if(observed?.status==='EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'&&
    observed.owner_id===ownerId&&observed.shift_id===shiftId&&observed.plan_fingerprint===graph.plan_fingerprint&&
    observed.continuity_root_id===p.continuity_root_id&&observed.continuity_head_sha256===p.continuity_head_sha256&&
    observed.continuity_revision===p.revision&&UUID.test(observed.diagnostic_incident_id||'')&&
    /^sha256:[a-f0-9]{64}$/.test(observed.diagnostic_evidence_sha256||'')&&
    /^sha256:[a-f0-9]{64}$/.test(observed.qualifier_receipt_sha256||'')&&
    /^work:[a-f0-9]{32}$/.test(observed.original_work_id||'')&&
    typeof observed.source_ref==='string'&&observed.diagnostic_only===true&&observed.read_only===true&&
    observed.execution_authorized===false&&observed.replay_authorized===false&&
    observed.installation_authorized===false&&observed.original_job_completed===false&&observed.production_changed===false&&
    observed.signal_integrity_state==='INDETERMINATE_MISSING_EVIDENCE'&&
    ((observed.pinned_builder_triage_event_id==null&&observed.pinned_builder_investigation_receipt_sha256==null)||
     (UUID.test(observed.pinned_builder_triage_event_id||'')&&
      observed.pinned_builder_investigation_receipt_sha256===observed.diagnostic_evidence_sha256&&
      observed.diagnostic_test_preparation_v1!==true)))diagnostic=observed;
   }
   if(!diagnostic)return safe('GOVERNED_RELEASE_DIAGNOSTIC_SCOPE_NOT_VERIFIED');
  }
  let guard=null;
  if(!diagnostic){
   const g=await serviceRpc('reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:shiftId});
   guard=verifySharedFinalLoopContinuityGuard({g,p,graph,shiftId});
   if(guard.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY')
    return safe('GOVERNED_RELEASE_CONTINUITY_SCOPE_NOT_VERIFIED',{proof_status:guard.status});
  }
  let admission=null;
  if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'){
   const staged=await serviceRpc('reality_read_final_loop_pr_source_plans_v1',{p_shift_id:shiftId});
   admission=routeQualifiedSourceAdmissionTrigger({graph,staged,guard});
   if(admission.status!=='FINAL_LOOP_GOVERNED_ADMISSION_SOURCE_BOUND_PROPOSAL')
    return safe('GOVERNED_RELEASE_SOURCE_ADMISSION_SCOPE_UNVERIFIED',{admission_trigger:admission});
  }
  const schedule=await readSchedule();
  const alias=await observeAlias(schedule.host);
  const target=env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA;
  const targetRef=env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF;
  const targetPinned=SHA.test(target||'')&&BRANCH.test(targetRef||'');
  const unfinished=(guard?.handoffs??[]).filter(h=>/^work:[a-f0-9]{32}$/.test(h.original_work_id||'')&&h.qualifier_digest_verified===true&&
   h.independent_original_outcome_verified===false&&h.original_job_completed===false);
  const targetCapability=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY;
  const candidates=targetCapability==='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'?
   unfinished.filter(h=>h.next_qualified_action===targetCapability&&h.continuity_identity_verified===true&&
    Array.isArray(h.unresolved_proof_gates)&&
    !h.unresolved_proof_gates.includes('OWNER_GOAL_ACCEPTANCE_EVENT_MISSING')&&
    !h.unresolved_proof_gates.includes('EXACT_ACCEPTANCE_APPROVAL_MISSING')):
   targetCapability==='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'||targetCapability==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'?
    unfinished.filter(h=>h.next_qualified_action===targetCapability&&h.continuity_identity_verified===true):unfinished;
  let targetReview=null;
  if(targetCapability===MAINTENANCE_TARGET_REVIEW_RELEASE){
   if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW')
    return safe('GOVERNED_RELEASE_EXACT_MAINTENANCE_TARGET_SCOPE_UNVERIFIED');
   const artifactReadback=await serviceRpc('reality_read_owner_maintenance_verified_artifacts_v1',{p_owner_id:ownerId});
   targetReview=selectExactMaintenanceTargetReviewDirection({artifactReadback,graph,guard,ownerId,shiftId});
   if(!targetReview)return safe('GOVERNED_RELEASE_EXACT_MAINTENANCE_TARGET_NOT_QUALIFIED');
  }
  const exact=targetReview??diagnostic??(candidates.length===1?candidates[0]:null);
  let correctiveRetest=null;
  const prepared=exact?.prepared_frozen_ci_admission;
  const verdict=prepared?.verified_assertion_return;
  if(targetCapability==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'&&
     verdict?.status==='EXACT_PRIVATE_CI_ASSERTION_RETURN_VERIFIED_FOR_QUALIFICATION'){
   if(verdict.asserted_outcome!=='REVIEWED_ASSERTION_REPRODUCED'||verdict.corrective_retest===true||verdict.read_only!==true||
      verdict.replay_authorized!==false||verdict.execution_authorized!==false||
      verdict.owner_id!==ownerId||verdict.shift_id!==shiftId||verdict.original_work_id!==exact.original_work_id||
      verdict.preparation_receipt_sha256!==prepared.preparation_receipt_sha256||
      verdict.frozen_test_source_sha256!==prepared.frozen_test_source_sha256||
      !HASH.test(verdict.assertion_receipt_sha256||''))
    return safe('GOVERNED_RELEASE_ORIGINAL_TEST_ALREADY_HAS_VERDICT_NO_REPLAY');
   const found=await serviceRpc('reality_read_exact_same_original_recovery_ci_candidate_v2',{p_expected:{
    provider:'PRIVATE_FROZEN_CI',discover_closed_correction:true,owner_id:ownerId,shift_id:shiftId,
    original_work_id:exact.original_work_id,source_ref:exact.source_ref,maintenance_id:prepared.maintenance_id,
    source_commit_sha:prepared.source_head_sha,preparation_receipt_sha256:prepared.preparation_receipt_sha256,
    frozen_test_source_sha256:prepared.frozen_test_source_sha256,failure_receipt_sha256:verdict.assertion_receipt_sha256}});
   if(found?.status!=='SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION'||
      found.private_stage_scope_verified!==true||found.read_only!==true||found.dispatch_authorized!==false||
      found.installation_authorized!==false||found.original_job_completed!==false||found.production_changed!==false||
      found.owner_id!==ownerId||found.shift_id!==shiftId||found.original_work_id!==exact.original_work_id||
      found.maintenance_id!==prepared.maintenance_id||found.preparation_receipt_sha256!==prepared.preparation_receipt_sha256||
      found.frozen_test_source_sha256!==prepared.frozen_test_source_sha256||
      found.failure_receipt_sha256!==verdict.assertion_receipt_sha256||!UUID.test(found.attempt_id||'')||
      !HASH.test(found.proposed_sha256||'')||!HASH.test(found.retest_scope_sha256||'')||
      !Number.isSafeInteger(found.attempt_number)||found.attempt_number<2||
      !/^resp_[A-Za-z0-9_-]{4,160}$/.test(found.model_response_id||''))
    return safe('GOVERNED_RELEASE_EXACT_CORRECTIVE_RETEST_INPUT_UNVERIFIED_NO_REPLAY');
   correctiveRetest={attempt_id:found.attempt_id,attempt_number:found.attempt_number,
    proposed_sha256:found.proposed_sha256,retest_scope_sha256:found.retest_scope_sha256,model_response_id:found.model_response_id};
  }
  let exactRecovery=null;
  if(targetCapability==='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'){
   // An unresolved attempt requires reconciliation, not a new model effect.
   if(exact?.operational_position?.reconcile_before_new_attempt===true)
    return safe('GOVERNED_RELEASE_ORIGINAL_OUTCOME_RECONCILIATION_REQUIRED_NO_REPLAY',{
     operational_position:exact.operational_position,execution_authorized:false});
   if(!exact||!HASH.test(exact.qualifier_receipt_sha256||''))
    return safe('GOVERNED_RELEASE_EXACT_RECOVERY_QUALIFIER_DIRECTION_REQUIRED');
   const jobs=graph.jobs.filter(j=>j.original_work_id===exact.original_work_id&&j.source_ref===exact.source_ref&&
    j.independent_source_proof_verified===true&&HASH.test(j.source_proof_sha256||''));
   if(jobs.length!==1)return safe('GOVERNED_RELEASE_EXACT_RECOVERY_SOURCE_NOT_VERIFIED');
   const bound={owner_id:ownerId,shift_id:shiftId,original_work_id:exact.original_work_id,source_ref:exact.source_ref,
    source_proof_sha256:jobs[0].source_proof_sha256,continuity_root_id:guard.continuity_root_id,
    continuity_head_sha256:guard.continuity_head_sha256,continuity_revision:guard.revision,plan_fingerprint:graph.plan_fingerprint};
   const seen=await serviceRpc('reality_read_exact_recovery_release_evidence_v2',{
    p_owner:ownerId,p_shift:shiftId,p_work:bound.original_work_id,p_source:bound.source_ref,
    p_source_proof:bound.source_proof_sha256,p_root:bound.continuity_root_id,p_head:bound.continuity_head_sha256,
    p_revision:bound.continuity_revision,p_plan_fingerprint:bound.plan_fingerprint
   });
   const evidence=Universe.normalizeVerifiedRecoveryFailure({ledgerReadback:seen,scope:bound});
   if(!evidence)
    return safe(seen?.status==='EXACT_PRIVATE_RECOVERY_RELEASE_EVIDENCE_READ_ONLY'?
     'GOVERNED_RELEASE_EXACT_PRIVATE_RECOVERY_EVIDENCE_NOT_VERIFIED':
     'GOVERNED_RELEASE_EXACT_RECOVERY_EVIDENCE_NOT_VERIFIED');
   const privateFailure=evidence.tested_subject_kind==='APPROVED_RUNNABLE_ARTIFACT';
   if(privateFailure&&(seen?.private_recovery_failure_v1!==true||
     !UUID.test(seen.maintenance_id||'')||seen.maintenance_id!==seen.failure_evidence?.maintenance_id||
     !HASH.test(seen.refinement_scope_sha256||'')))
    return safe('GOVERNED_RELEASE_PRIVATE_REFINEMENT_AUTHORITY_NOT_VERIFIED',{
     exact_private_failure_evidence:evidence,execution_authorized:false,release_activated:false});
   exactRecovery={source_proof_sha256:evidence.source_proof_sha256,failed_recovery_evidence_sha256:evidence.evidence_sha256,
    ...(privateFailure?{private_recovery_failure_v1:true,maintenance_id:seen.maintenance_id,
     refinement_scope_sha256:seen.refinement_scope_sha256}:{})};
  }
  // Transport verified recovery evidence into the existing qualifier's direction
  // without treating a saved decision as a preparation or activation grant.
  let freshRecovery=null;
  if(diagnostic?.builder_failure_triage_v1===true){
   let seen;
   try{seen=await serviceRpc('reality_read_fresh_recovery_release_direction_v1',{
    p_owner_id:ownerId,p_shift_id:shiftId,p_original_work_id:diagnostic.original_work_id,p_source_ref:diagnostic.source_ref,
    p_root:diagnostic.continuity_root_id,p_head:diagnostic.continuity_head_sha256,p_revision:diagnostic.continuity_revision
   });}
   catch(error){
    // Rolling deployments may not yet have this read-only RPC.
    const failure=releaseFailureReceipt(error);
    if(failure?.operation!=='reality_read_fresh_recovery_release_direction_v1'||failure.http_status!==404)
     freshRecovery=Object.freeze({status:'GOVERNED_RELEASE_FRESH_RECOVERY_DIRECTION_UNAVAILABLE',read_only:true,preparation_authorized:false});
    lastFailure=null;
   }
   if(seen!=null){
    const noExact=['NO_EXACT_FRESH_RECOVERY_DIRECTION','AMBIGUOUS_FRESH_RECOVERY_DIRECTION'].includes(seen.status);
    if(seen.read_only!==true||seen.preparation_authorized!==false||seen.execution_authorized!==false||
       seen.installation_authorized!==false||seen.replay_authorized!==false||
       (!noExact&&(seen.owner_id!==ownerId||seen.shift_id!==shiftId||
         seen.original_work_id!==diagnostic.original_work_id||seen.source_ref!==diagnostic.source_ref||
         seen.continuity_root_id!==diagnostic.continuity_root_id||seen.continuity_head_sha256!==diagnostic.continuity_head_sha256||
         seen.continuity_revision!==diagnostic.continuity_revision||!UUID.test(seen.request_id||'')||
         !HASH.test(seen.qualification_demand_sha256||''))))
     freshRecovery=Object.freeze({status:'GOVERNED_RELEASE_FRESH_RECOVERY_DIRECTION_UNVERIFIED',read_only:true,preparation_authorized:false});
    else if(seen.status!=='NO_EXACT_FRESH_RECOVERY_DIRECTION')freshRecovery=Object.freeze({...seen});
   }
  }
  const current={original_work_id:admission?null:exact?.original_work_id??null,source_ref:admission?.source_ref??exact?.source_ref??null,
   ...(freshRecovery?{fresh_recovery_direction:freshRecovery}:{}),
   ...(correctiveRetest?{private_corrective_retest:correctiveRetest}:{}),
   ...(exactRecovery??{}),
   ...(targetReview?{maintenance_target_review_only:true,exact_target_review_artifact:targetReview.exact_target_review_artifact,
    installation_authorized:false}:{}),
   ...(targetCapability==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'?{prepared_frozen_ci_admission:exact?.prepared_frozen_ci_admission??null}:{}),
   ...(admission?{source_plan_id:admission.source_plan_id,source_head_sha:admission.source_head_sha,
    source_proof_sha256:admission.source_proof_sha256,source_manifest_sha256:admission.source_manifest_sha256,
    source_plan_digest_sha256:admission.source_plan_digest_sha256}:{}),
   qualifier_receipt_sha256:admission?null:exact?.qualifier_receipt_sha256??null,next_qualified_action:admission?'ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL':diagnostic?'REQUALIFY_EXISTING_CONTINUITY_SOURCE':exact?.next_qualified_action??null,owner_id:ownerId,shift_id:shiftId,authoritative_database:db.project,
   ...(diagnostic?{diagnostic_only:true,diagnostic_incident_id:diagnostic.diagnostic_incident_id,diagnostic_evidence_sha256:diagnostic.diagnostic_evidence_sha256,...(diagnostic.diagnostic_test_preparation_v1===true?{diagnostic_test_preparation_v1:true,diagnostic_review_receipt_sha256:diagnostic.diagnostic_review_receipt_sha256}:{}),
    ...(diagnostic.current_source_verification_only_v1===true?{current_source_verification_only_v1:true,
     historical_review_receipt_sha256:diagnostic.historical_review_receipt_sha256,
     target_current_source_head_sha:diagnostic.target_current_source_head_sha,
     target_source_proof_sha256:diagnostic.target_source_proof_sha256}:{}),
    ...(diagnostic.pinned_builder_triage_event_id?{
     pinned_builder_triage_event_id:diagnostic.pinned_builder_triage_event_id,
     pinned_builder_investigation_receipt_sha256:diagnostic.pinned_builder_investigation_receipt_sha256}:{}),
    ...(diagnostic.builder_failure_triage_v1===true?{builder_failure_triage_v1:true,saved_builder_failure_read_only_verified:true,
     builder_failure_incident_id:diagnostic.builder_failure_incident_id,
     builder_failure_receipt_sha256:diagnostic.builder_failure_receipt_sha256,
     builder_failure_authority_sha256:diagnostic.builder_failure_authority_sha256}:{})}:{}),
   plan_fingerprint:graph.plan_fingerprint,continuity_root_id:diagnostic?.continuity_root_id??guard?.continuity_root_id,
   continuity_head_sha256:diagnostic?.continuity_head_sha256??guard?.continuity_head_sha256,continuity_revision:diagnostic?.continuity_revision??guard?.revision,
   scheduled_host:schedule.host,cron_job_id:schedule.job_id,
   observed_alias_release_sha:alias.resolved_release_sha,observed_alias_release_ref:alias.resolved_branch,
   observed_alias_deployment_id:alias.deployment_id,
   running_release_sha:SHA.test(runningReleaseSha||'')?runningReleaseSha:null,
   configured_target_release_sha:targetPinned?target:null,configured_target_release_ref:targetPinned?targetRef:null,
   target_runtime_database_independently_verified:false};
  // Read-only source-bound Cleaner intake, shared with the Auto Trigger.
  // A diagnostic remains admissible on missing signal evidence; the original
  // guard/incident, exact release and owner claim still control every effect.
  current.operational_trigger_input=Universe.inspectOperationalTriggerInput({scope:current,guard,
   evidenceDigest:current.source_plan_digest_sha256??current.qualifier_receipt_sha256});
  if(!schedule.dedicated_stable_release_alias||schedule.branch_automanaged)
   return safe('GOVERNED_RELEASE_SCHEDULER_DIRECTION_NOT_STABLE',{...current,
    next_governed_action:'QUALIFY_EXISTING_STABLE_WORKER_ALIAS_WITH_EXACT_AUTHORITY'});
  if(!targetPinned)return safe('GOVERNED_RELEASE_TARGET_QUALIFICATION_REQUIRED',{...current,
   next_governed_action:'QUALIFY_EXACT_REGISTERED_CAPABILITY_RELEASE_FOR_SAME_SHIFT'});
  const drift=alias.resolved_release_sha!==target||alias.resolved_branch!==targetRef;
  return safe(drift?'GOVERNED_RELEASE_DIRECTION_DRIFT_OBSERVED':'GOVERNED_RELEASE_DIRECTION_MATCHES_PIN_UNVERIFIED_ACTIVATION',{
   ...current,release_direction_drift:drift,
   next_governed_action:drift?'VERIFY_CANDIDATE_RUNTIME_DATABASE_AND_SAME_SHIFT_BEFORE_EXACT_APPROVAL':
    'INDEPENDENTLY_VERIFY_ACTUAL_SIGNED_SCHEDULED_WAKE_AND_CAPABILITY'});
 }
 // Evidence-only checkpoint on the existing Continuity incident ledger.
 // A failed/ambiguous write is never automatically repeated within this call.
 async function persistProviderCheckpoint(checkpoint){
  if(inspectionOnly||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
   checkpoint?.state!=='CHECKPOINT_CANDIDATE_NOT_DURABLE'||
   checkpoint.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
   checkpoint.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
   checkpoint.release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   checkpoint.release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
   checkpoint.connection_id!=='GITHUB_RELEASE_CI_READ:'+env.REALITY_VERIFIED_GITHUB_REPOSITORY||
   !HASH.test(checkpoint.idempotency_key||'')||checkpoint.input_digest!==checkpoint.idempotency_key||
   checkpoint.resume_permitted!==false||checkpoint.renewal_authority_verified!==false)
   throw Error('PROVIDER_CHECKPOINT_SCOPE_UNVERIFIED');
  const written=await serviceRpc('reality_record_governed_provider_checkpoint_v1',{p_checkpoint:checkpoint});
  if(written?.status!=='PROVIDER_CHECKPOINT_RECORDED_OR_EXISTING'||
   written.idempotency_key!==checkpoint.idempotency_key||!UUID.test(written.checkpoint_id||'')||
   !HASH.test(written.receipt_sha256||'')||written.resume_permitted!==false)
   return Object.freeze({status:'PROVIDER_CHECKPOINT_NOT_VERIFIED',resume_permitted:false});
  const observed=await serviceRpc('reality_read_governed_provider_checkpoint_v1',{
   p_owner_id:checkpoint.owner_id,p_shift_id:checkpoint.shift_id,p_checkpoint_id:written.checkpoint_id});
  if(observed?.status!=='PROVIDER_CHECKPOINT_DURABLE_READBACK'||
   observed.checkpoint_id!==written.checkpoint_id||observed.receipt_sha256!==written.receipt_sha256||
   observed.idempotency_key!==checkpoint.idempotency_key||
   observed.original_work_id!==checkpoint.original_work_id||
   observed.continuity_revision!==checkpoint.continuity_revision||
   observed.continuity_head_sha256!==checkpoint.continuity_head_sha256||
   observed.resume_permitted!==false||observed.renewal_authority_verified!==false||
   observed.execution_freeze_verified!==false||observed.recovery_budget_changed!==false||
   observed.current_revision_matches!==true)
   return Object.freeze({status:'PROVIDER_CHECKPOINT_READBACK_UNVERIFIED',resume_permitted:false});
  return Object.freeze({...observed,lease_created:false,credential_changed:false,
   recovery_progress:decideProviderRecoveryContinuation({checkpoint:observed})});
 }
 async function readApprovedRelease({
  owner_id,shift_id,release_sha,scheduled_alias,capability_key
 }={}){
  if(!UUID.test(owner_id||'')||!UUID.test(shift_id||'')||
   release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   scheduled_alias!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
   !KEY.test(capability_key||''))
   throw Error('SIGNED_RELEASE_APPROVAL_READ_SCOPE_UNVERIFIED');
  if(capability_key==='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY')
   throw Error('EXACT_TEST_APPROVAL_REQUIRES_PREPARATION_REQUEST_ID');
  const approval=await serviceRpc(
   'reality_read_governed_signed_worker_release_approval_v1',{
    p_owner_id:owner_id,p_shift_id:shift_id,
    p_release_sha:release_sha,p_scheduled_alias:scheduled_alias,
    p_capability_key:capability_key
   });
  return approval;
 }
 async function readExactPreparedCiApproval({requestId,scope}={}){
  if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||
   !UUID.test(requestId||'')||scope?.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
   scope?.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
   scope?.capability_key!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||
   !UUID.test(scope.maintenance_id||'')||!/^work:[a-f0-9]{32}$/.test(scope.original_work_id||'')||
   !HASH.test(scope.preparation_receipt_sha256||''))
   throw Error('EXACT_TEST_APPROVAL_REQUEST_SCOPE_UNVERIFIED');
  const result=await serviceRpc('reality_read_exact_prepared_maintenance_ci_admission_v1',{
   p_shift_id:scope.shift_id,p_maintenance_id:scope.maintenance_id,p_original_work_id:scope.original_work_id,
   p_preparation_receipt_sha256:scope.preparation_receipt_sha256,p_request_id:requestId
  });
  if(result===null)return null;
  if(result?.status!=='EXACT_PREPARED_FROZEN_CI_INDEPENDENT_ADMISSION_VERIFIED'||
   result.approval_request_id!==requestId||result.independent_admission_verified!==true||
   result.dispatch_claim_required!==true||result.ci_provider_dispatch_authorized!==false||
   result.external_publication_authorized!==false||result.original_job_completed!==false||
   result.installation_authorized!==false||result.production_changed!==false||
   !HASH.test(result.approval_receipt_sha256||'')||
   ['owner_id','shift_id','original_work_id','maintenance_id','preparation_receipt_sha256','source_ref',
    'frozen_test_source_sha256','source_head_sha','target_source_path','target_source_blob_sha',
    'approved_runnable_commit_sha','approved_runnable_artifact_sha256',
    'independent_isolation_proof_sha256'].some(k=>scope[k]==null||scope[k]!==result[k]))
   throw Error('EXACT_TEST_APPROVAL_READBACK_UNVERIFIED');
  return Object.freeze(result);
 }
 async function deriveExactPreparedCiApproval(packet){
  if(inspectionOnly||env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||
   packet?.capability_key!==env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY||
   packet?.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||packet.owner_approval_granted!==false||
   packet.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
   packet.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
   !UUID.test(packet.request_id||'')||!HASH.test(packet.proposal_fingerprint||'')||
   packet.runtime_scope?.isolated_frozen_ci_only!==true)
   throw Error('EXACT_ISOLATED_TEST_DELEGATION_PACKET_UNVERIFIED');
  const receipt=await serviceRpc('reality_derive_exact_isolated_maintenance_test_approval_v1',{
   p_request_id:packet.request_id,p_proposal_fingerprint:packet.proposal_fingerprint
  });
  if(receipt?.status==='EXACT_ISOLATED_TEST_DELEGATED_APPROVAL_RECORDED'&&
   (receipt.request_id!==packet.request_id||receipt.owner_id!==packet.owner_id||receipt.shift_id!==packet.shift_id||
    receipt.ci_provider_dispatch_authorized!==false||receipt.installation_authorized!==false||
    receipt.production_changed!==false||!HASH.test(receipt.receipt_sha256||'')))
   throw Error('EXACT_ISOLATED_TEST_DELEGATION_RECEIPT_UNVERIFIED');
  return receipt;
 }
 // Reuse the existing durable preparation RPC. This does not grant consent,
 // consume the one-use claim, change an alias, or start another shift.
 async function prepareExactRelease({qualification,schedule,currentAlias}={}){
  const c=qualification?.candidate,ci=qualification?.ci;
  const owner=env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID;
  const shift=env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID;
  const cap=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY;
  const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
  if(!UUID.test(owner||'')||!UUID.test(shift||'')||!KEY.test(cap||'')||
   qualification?.status!==(canonical?'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY':'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY')||
   qualification.read_only!==true||qualification.owner_approval_granted!==false||
   qualification.release_activated!==false||qualification.production_changed!==false||
   qualification.branch_project_ref!==(canonical?env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:db.project)||
   qualification.provider_deployment_id!==env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID||
   c?.sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   c.branch!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||c.shift_id!==shift||
   c.capability_key!==cap||c.scheduled_alias!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
   c.operating_lane!=='NORMAL_SIGNED_SHIFT'||c.source_staging_only!==false||
   !qualifiedWorkerRuntime(c,env)||c.preview_only!==true||
   (canonical&&(c.runtime_scope?.owner_id!==owner||c.runtime_scope?.runtime_database_project_ref!==db.project||
    c.runtime_scope?.provider_release_proof_sha256!==qualification.provider_release_proof_sha256||
    c.runtime_scope?.independent_isolation_proof_sha256!==qualification.independent_isolation_proof_sha256))||c.production_changed!==false||
   ci?.status!=='INDEPENDENT_FROZEN_CI_PASSED'||ci.release_sha!==c.sha||
   ci.independently_verified!==true||ci.test_source_pinned!==true||
   !Number.isSafeInteger(ci.run_id)||ci.run_id<1||
   !HASH.test(qualification.provider_release_proof_sha256||'')||
   !HASH.test(qualification.independent_isolation_proof_sha256||'')||
   schedule?.status!=='GOVERNED_SCHEDULE_INDEPENDENTLY_READ'||
   schedule.job_id!==Number(env.REALITY_SIGNED_WORKER_CRON_JOB_ID)||
   schedule.host!==c.scheduled_alias||schedule.dedicated_stable_release_alias!==true||
   schedule.branch_automanaged!==false||schedule.signed_worker_target_verified!==true||
   currentAlias?.provider!=='VERCEL'||currentAlias.independently_observed!==true||
   currentAlias.project_verified!==true||currentAlias.preview_only!==true||
   currentAlias.alias!==schedule.host||!SHA.test(currentAlias.resolved_release_sha||'')||
   !BRANCH.test(currentAlias.resolved_branch||''))
   throw Error('RELEASE_PREPARATION_EXACT_INDEPENDENT_SCOPE_UNVERIFIED');
  if(cap!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'&&
   currentAlias.resolved_release_sha===c.sha&&currentAlias.resolved_branch===c.branch)
   return Object.freeze({status:'SIGNED_RELEASE_ALREADY_AT_TARGET_NO_PREPARATION',
    owner_approval_granted:false,release_changed:false,original_job_completed:false});
  const packet=await serviceRpc('reality_prepare_governed_signed_worker_release_v1',{
   p_owner_id:owner,p_shift_id:shift,p_scheduled_alias:schedule.host,
   p_release_sha:c.sha,p_release_ref:c.branch,p_capability_key:cap,
   p_previous_release_sha:currentAlias.resolved_release_sha,
   p_previous_release_ref:currentAlias.resolved_branch,p_independent_ci_run_id:ci.run_id,
   p_provider_release_proof_sha256:qualification.provider_release_proof_sha256,
   p_independent_isolation_proof_sha256:qualification.independent_isolation_proof_sha256,
   ...(canonical?{p_runtime_scope:c.runtime_scope}:{})
  });
  if(packet.status==='SIGNED_RELEASE_STALE_OR_DIFFERENT_PACKET_NO_REPLAY')
   return Object.freeze({status:packet.status,owner_approval_granted:false,
    release_changed:false,original_job_completed:false});
  if(packet.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||
   packet.owner_id!==owner||packet.shift_id!==shift||packet.release_sha!==c.sha||
   packet.release_ref!==c.branch||packet.scheduled_alias!==schedule.host||
   packet.capability_key!==cap||!UUID.test(packet.request_id||'')||
   !HASH.test(packet.proposal_fingerprint||'')||
   (canonical&&!matchesWorkerReleaseAuthority(c,packet))||
   packet.owner_approval_granted!==false||packet.release_changed!==false||
   packet.original_job_completed!==false)
   throw Error('RELEASE_PREPARATION_DURABLE_PACKET_UNVERIFIED');
  return Object.freeze(packet);
 }
 async function authenticateBenchmarkTransport(message){
  if(inspectionOnly||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==
    (message?.intent==='PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST'?'INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY':'REQUALIFY_EXISTING_CONTINUITY_SOURCE')||
   db.project!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF||
   !UUID.test(message?.request_id||'')||!HASH.test(message?.proposal_fingerprint||'')||
   !['SWITCH_EXACT_APPROVED_RELEASE','RECOVER_REJECTED_DIAGNOSTIC_RELEASE','PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR',
    'OBSERVE_BENCHMARK_ACTIVATION_TIMEOUT','PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST'].includes(message?.intent)||
   !Number.isSafeInteger(message?.issued_at)||! /^[a-f0-9]{64}$/.test(message?.signature||''))
   throw Error('EXACT_RELEASE_TRANSPORT_REQUIRED');
  const auth=await serviceRpc('reality_authenticate_benchmark_release_transport_v1',{
   p_request_id:message.request_id,p_proposal_fingerprint:message.proposal_fingerprint,
   p_intent:message.intent,p_issued_at:message.issued_at,p_signature:message.signature,
   p_target_commit:env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA,
   p_target_deployment:env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID
  });
  if(auth?.status!=='EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED'||
   auth.request_id!==message.request_id||auth.proposal_fingerprint!==message.proposal_fingerprint||
   auth.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||auth.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
   auth.target_commit!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||auth.target_deployment!==env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID||
   auth.intent!==message.intent||auth.execution_authorized!==false||auth.production_changed!==false||
   (message.intent==='PREPARE_EXACT_PRIVATE_CORRECTIVE_RETEST'&&
    (auth.preparation_only!==true||auth.target_release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
     !UUID.test(auth.maintenance_id||'')||!UUID.test(auth.retest_attempt_id||'')||
     ['retest_scope_sha256','retest_identity_sha256','preparation_receipt_sha256','frozen_test_source_sha256']
      .some(k=>!HASH.test(auth[k]||''))))||
   (message.intent==='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR'&&
    (auth.preparation_only!==true||auth.target_release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
     (auth.preparation_kind==='INTERRUPTED_DIAGNOSTIC_SUCCESSOR'?
      (!HASH.test(auth.interruption_receipt_sha256||'')||!UUID.test(auth.diagnostic_incident_id||'')||!HASH.test(auth.diagnostic_evidence_sha256||'')||auth.investigation_receipt_sha256!=null||auth.diagnostic_review_receipt_sha256!=null):
      auth.preparation_kind==='FAILED_DIAGNOSTIC_INVESTIGATION_RETRY'?
       (!HASH.test(auth.retry_receipt_sha256||'')||!UUID.test(auth.diagnostic_incident_id||'')||!HASH.test(auth.diagnostic_evidence_sha256||'')||auth.investigation_receipt_sha256!=null||auth.diagnostic_review_receipt_sha256!=null||auth.interruption_receipt_sha256!=null):
       auth.preparation_kind==='EXACT_CURRENT_SOURCE_CHECK_PREPARATION'?
       (!HASH.test(auth.qualifier_receipt_sha256||'')||!HASH.test(auth.historical_review_receipt_sha256||'')||
        !SHA.test(auth.target_current_source_head_sha||'')||!HASH.test(auth.target_source_proof_sha256||'')||
        auth.investigation_receipt_sha256!=null||auth.diagnostic_review_receipt_sha256!=null):
       auth.preparation_kind==='SIGNED_BUILDER_FAILURE_TRIAGE'?
     (!HASH.test(auth.builder_failure_receipt_sha256||'')||!UUID.test(auth.diagnostic_incident_id||'')||
      !HASH.test(auth.diagnostic_evidence_sha256||'')||auth.investigation_receipt_sha256!=null||
      auth.diagnostic_review_receipt_sha256!=null||auth.interruption_receipt_sha256!=null||auth.retry_receipt_sha256!=null):
     (auth.preparation_kind!=null||!HASH.test(auth.investigation_receipt_sha256||''))))))return null;
  return Object.freeze(auth);
 }
 async function reconcileRejectedBenchmarkTransport(auth,qualification,schedule){
  if(inspectionOnly||auth?.status!=='EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED'||
   auth.intent!=='RECOVER_REJECTED_DIAGNOSTIC_RELEASE'||
   qualification?.status!=='QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY'||
   qualification.candidate?.runtime_scope?.diagnostic_only!==true||
   qualification.candidate?.runtime_scope?.original_work_id!==auth.original_work_id||
   qualification.candidate?.runtime_scope?.source_ref!==auth.source_ref||
   schedule?.dedicated_stable_release_alias!==true||schedule.host!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS)
   throw Error('REJECTED_RELEASE_FRESH_QUALIFICATION_REQUIRED');
  const observed=await observeAlias(schedule.host);
  return serviceRpc('reality_reconcile_rejected_benchmark_release_v1',{
   p_request_id:auth.request_id,p_proposal_fingerprint:auth.proposal_fingerprint,
   p_observation:observed,p_target_commit:auth.target_commit,p_target_deployment:auth.target_deployment
  });
 }
 async function deriveBenchmarkActivation(packet){
  if(inspectionOnly||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
   packet?.status!=='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'||packet.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
   packet.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||packet.release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   packet.capability_key!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||packet.runtime_scope?.diagnostic_only!==true||
   !UUID.test(packet.request_id||'')||!HASH.test(packet.proposal_fingerprint||'')||
   !HASH.test(packet.runtime_scope?.activation_artifact?.artifact_sha256||''))
   throw Error('DELEGATED_ACTIVATION_EXACT_PACKET_REQUIRED');
  return serviceRpc('reality_derive_benchmark_activation_approval_v1',{
   p_request_id:packet.request_id,p_proposal_fingerprint:packet.proposal_fingerprint});
 }
 async function reconcileDelegatedActivation(approval){
  const no=()=>({status:'DELEGATED_ROLLBACK_NOT_REQUIRED',provider_write_attempted:false});
  if(inspectionOnly||approval?.authority_origin!=='OWNER_STANDING_BENCHMARK_DELEGATION'||
   approval.decision_state!=='CLAIMED_ONCE'||approval.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
   approval.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||!UUID.test(approval.claim_id||''))return no();
  const current=await observeAlias(approval.scheduled_alias);
  const scope=approval.runtime_scope;
  if(current.deployment_id!==scope.target_deployment_id||current.resolved_release_sha!==approval.release_sha)return no();
  const previous=await deployment(scope.rollback_previous_deployment_id);
  if(previous.meta.githubCommitSha!==scope.rollback_previous_release_sha||previous.meta.githubCommitRef!==scope.rollback_previous_release_ref)
   return {status:'DELEGATED_ROLLBACK_PREVIOUS_DEPLOYMENT_UNVERIFIED',provider_write_attempted:false};
  const claim=await serviceRpc('reality_claim_benchmark_activation_rollback_v1',{p_claim_id:approval.claim_id});
  if(claim.status!=='DELEGATED_ROLLBACK_CLAIMED_ONCE')return no();
  const before=await observeAlias(approval.scheduled_alias);
  if(before.deployment_id!==scope.target_deployment_id||before.resolved_release_sha!==approval.release_sha)
   return {status:'DELEGATED_ROLLBACK_ALIAS_DRIFT_NO_WRITE',provider_write_attempted:false};
  if(!UUID.test(claim.rollback_claim_id||'')||claim.previous_deployment_id!==previous.id||
    !Number.isFinite(Date.parse(claim.rollback_claimed_at||''))||Date.now()-Date.parse(claim.rollback_claimed_at)>=60000)
   return {status:'DELEGATED_ROLLBACK_CLAIM_NOT_CURRENT',provider_write_attempted:false};
  try{
   await requestJson(fetchImpl,api+'/v2/deployments/'+encodeURIComponent(previous.id)+'/aliases?teamId='+team,{
    method:'POST',headers:{...providerHeaders,'Content-Type':'application/json'},
    body:JSON.stringify({alias:approval.scheduled_alias})},'VERCEL_ALIAS_ASSIGN');
  }catch{return {status:'DELEGATED_ROLLBACK_PROVIDER_OUTCOME_UNKNOWN_NO_REPLAY',provider_write_attempted:true};}
  const after=await observeAlias(approval.scheduled_alias);
  if(after.deployment_id!==previous.id||after.resolved_release_sha!==scope.rollback_previous_release_sha)
   return {status:'DELEGATED_ROLLBACK_PROVIDER_READBACK_UNVERIFIED_NO_REPLAY',provider_write_attempted:true};
  return serviceRpc('reality_record_benchmark_activation_rollback_v1',{
   p_claim_id:approval.claim_id,p_rollback_claim_id:claim.rollback_claim_id,p_observed_deployment_id:after.deployment_id});
 }
 async function claimApprovedRelease({
  owner_id,shift_id,release_sha,release_ref,capability_key,
  scheduled_alias,previous_release_sha,previous_release_ref,
  independent_ci_run_id,runtime_scope
 }={}){
  const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
  if(canonical&&(!runtime_scope||runtime_scope.owner_id!==owner_id||runtime_scope.shift_id!==shift_id||runtime_scope.release_sha!==release_sha||runtime_scope.release_ref!==release_ref||runtime_scope.capability_key!==capability_key||runtime_scope.scheduled_alias!==scheduled_alias||runtime_scope.runtime_database_project_ref!==db.project))
   throw Error('RELEASE_CANONICAL_RUNTIME_CLAIM_SCOPE_UNVERIFIED');
  if(!UUID.test(owner_id||'')||!UUID.test(shift_id||'')||
   !SHA.test(release_sha||'')||!BRANCH.test(release_ref||'')||
   !SHA.test(previous_release_sha||'')||
   !BRANCH.test(previous_release_ref||'')||
   !KEY.test(capability_key||'')||
   scheduled_alias!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
   release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
   !Number.isSafeInteger(independent_ci_run_id)||
   independent_ci_run_id<1)
   throw Error('RELEASE_OWNER_CLAIM_EXACT_INPUT_UNVERIFIED');
  return serviceRpc('reality_claim_governed_signed_worker_release_v1',{
   p_owner_id:owner_id,p_shift_id:shift_id,p_release_sha:release_sha,
   p_release_ref:release_ref,p_capability_key:capability_key,
   p_scheduled_alias:scheduled_alias,
   p_previous_release_sha:previous_release_sha,
   p_previous_release_ref:previous_release_ref,
   p_independent_ci_run_id:independent_ci_run_id,
   ...(canonical?{p_runtime_scope:runtime_scope}:{})
  });
 }
 async function assignAlias({
  alias,release_sha,release_ref,owner_id,shift_id,capability_key,claim_id
 }={}){
  if(inspectionOnly===true)throw Error('RELEASE_INSPECTION_MUTATION_FORBIDDEN');
  if(alias!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
   release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   release_ref!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF||
   !UUID.test(owner_id||'')||!UUID.test(shift_id||'')||
   !UUID.test(claim_id||'')||!KEY.test(capability_key||''))
   throw Error('RELEASE_PROVIDER_ASSIGNMENT_SCOPE_UNVERIFIED');
  const id=env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID;
  const target=await deployment(id);
  if(target.meta.githubCommitSha!==release_sha||
   target.meta.githubCommitRef!==release_ref)
   fail(releaseIdentityFailure('RELEASE_PROVIDER_PINNED_DEPLOYMENT_DRIFT','VERCEL_DEPLOYMENT_READ',target,[...(target.meta.githubCommitSha!==release_sha?['release_sha']:[]),...(target.meta.githubCommitRef!==release_ref?['release_ref']:[])]));
  // An earlier claim is not standing release authority. The canonical
  // controller must independently re-read the exact claimed packet after
  // verifying the target deployment, immediately before the provider write.
  // Missing, stale, observed/consumed or drifted authority fails closed.
  if(env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW'){
   const approval=await readApprovedRelease({owner_id,shift_id,release_sha,
    scheduled_alias:alias,capability_key});
   const now=Date.now(),claimed=Date.parse(approval?.claimed_at||''),
    approved=Date.parse(approval?.approved_at||''),expires=Date.parse(approval?.activation_expires_at||'');
   if(approval?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||
    approval.decision_state!=='CLAIMED_ONCE'||approval.activation_claim_current!==true||
    approval.claim_id!==claim_id||approval.owner_id!==owner_id||approval.shift_id!==shift_id||
    approval.release_sha!==release_sha||approval.release_ref!==release_ref||
    approval.capability_key!==capability_key||approval.scheduled_alias!==alias||
    approval.target_environment!=='CANONICAL_BENCHMARK_PREVIEW'||
    approval.runtime_scope?.target_deployment_id!==id||
    approval.runtime_scope?.runtime_database_project_ref!==db.project||
    approval.production_change_permitted!==false||!HASH.test(approval.receipt_sha256||'')||
    !Number.isFinite(claimed)||!Number.isFinite(approved)||!Number.isFinite(expires)||
    approved>claimed||claimed>now||now-claimed>=60000||expires<=now)
    throw Error('RELEASE_PROVIDER_CURRENT_ACTIVATION_CLAIM_REQUIRED_NO_WRITE');
  }
  // Exactly one provider POST after the caller consumed a database-backed
  // one-use approval. No retry here, including on timeout.
  const result=await requestJson(fetchImpl,
   api+'/v2/deployments/'+encodeURIComponent(id)+'/aliases?teamId='+team,{
    method:'POST',headers:{...providerHeaders,
     'Content-Type':'application/json'},
    body:JSON.stringify({alias})
   },'VERCEL_ALIAS_ASSIGN');
  if(result.alias!==alias)fail(releaseIdentityFailure('RELEASE_PROVIDER_ASSIGNMENT_ACK_UNVERIFIED','VERCEL_ALIAS_ASSIGN',result,['alias']));
  return Object.freeze({provider:'VERCEL',alias,release_sha,claim_id});
 }
 // Isolated diagnostic preparation is already independently deployed and
 // claimed. This is reconciliation only: never request an alias switch or
 // create an approval. The database rechecks the signed review and warrant.
 async function reconcileIsolatedDiagnosticTestDelivery(){
  const owner=env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,shift=env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID;
  if(inspectionOnly||env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||
   db.project!=='txqgqqievsttobujcsli'||env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF!==db.project||
   env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
   env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_PROBE_ONLY==='true'||!UUID.test(owner||'')||!UUID.test(shift||''))
   throw Error('ISOLATED_TEST_DELIVERY_SCOPE_UNVERIFIED');
  const a=await observeAlias(env.REALITY_SIGNED_WORKER_STABLE_ALIAS);
  if(a.deployment_id!==env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID||
   a.resolved_release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   a.resolved_branch!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF)
   throw Error('ISOLATED_TEST_DELIVERY_ALIAS_DRIFT_NO_REPLAY');
  const r=await serviceRpc('reality_record_isolate_diagnostic_test_delivery_v1',{
   p_owner_id:owner,p_shift_id:shift,p_release_sha:a.resolved_release_sha,p_release_ref:a.resolved_branch,
   p_scheduled_alias:a.alias,p_deployment_id:a.deployment_id
  });
  if(r?.status!=='ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED'||r.owner_id!==owner||r.shift_id!==shift||
   r.release_sha!==a.resolved_release_sha||r.release_ref!==a.resolved_branch||r.scheduled_alias!==a.alias||
   r.deployment_id!==a.deployment_id||!UUID.test(r.claim_id||'')||!UUID.test(r.event_id||'')||
   !/^work:[a-f0-9]{32}$/.test(r.original_work_id||'')||
   ['execution_authorized','installation_authorized','original_job_completed','production_changed','replay_authorized'].some(k=>r[k]!==false))
   throw Error('ISOLATED_TEST_DELIVERY_READBACK_UNVERIFIED');
  return Object.freeze(r);
 }
 async function recordObservedReviewDelivery({diagnosticOnly=false,maintenanceTargetApproval=null}={}){
  const exactTarget=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY===MAINTENANCE_TARGET_REVIEW_RELEASE&&
   maintenanceTargetApproval?.capability_key===MAINTENANCE_TARGET_REVIEW_RELEASE&&
   maintenanceTargetApproval.runtime_scope?.maintenance_target_review_only===true&&HASH.test(maintenanceTargetApproval.receipt_sha256||'');
  if(inspectionOnly===true||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
   !(exactTarget||['VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL'].includes(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY)||
    (diagnosticOnly===true&&env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'))||
   env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_PROBE_ONLY==='true')
   throw Error('REVIEW_RELEASE_OBSERVATION_SCOPE_UNVERIFIED');
  const a=await observeAlias(env.REALITY_SIGNED_WORKER_STABLE_ALIAS);
  if(a.deployment_id!==env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID||
   a.resolved_release_sha!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA||
   a.resolved_branch!==env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF)
   throw Error('REVIEW_RELEASE_ALIAS_DRIFT_NO_REPLAY');
  if(exactTarget)return serviceRpc('reality_record_exact_target_reviewer_alias_v1',{
   p_owner:env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,p_shift:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
   p_sha:a.resolved_release_sha,p_ref:a.resolved_branch,p_alias:a.alias,p_deployment:a.deployment_id,
   p_approval:maintenanceTargetApproval.receipt_sha256
  });
  return serviceRpc('reality_record_review_release_alias_observation_v1',{
   p_owner_id:env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,
   p_shift_id:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
   p_release_sha:a.resolved_release_sha,p_release_ref:a.resolved_branch,
   p_scheduled_alias:a.alias,p_deployment_id:a.deployment_id
  });
 }
 return Object.freeze({
  status:'TRUSTED_SIGNED_WORKER_RELEASE_ADAPTERS_CONFIGURED',
  ready:true,read_only:inspectionOnly===true,
  readSchedule,observeAlias,readDirection,readApprovedRelease,readExactPreparedCiApproval,deriveExactPreparedCiApproval,prepareExactRelease,deriveBenchmarkActivation,reconcileDelegatedActivation,authenticateBenchmarkTransport,reconcileRejectedBenchmarkTransport,claimApprovedRelease,assignAlias,recordObservedReviewDelivery,reconcileIsolatedDiagnosticTestDelivery,persistProviderCheckpoint,
  readLastProviderFailure:()=>lastFailure,
  confirmedDiagnosticReadFailure:error=>error&&error===confirmedReadError?
   (releaseFailureReceipt(error).classification==='TIMEOUT'?'TIMEOUT':'UNAVAILABLE'):null,
  owner_approval_granted:false,provider_assignment_attempted:false
 });
}
