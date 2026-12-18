import {exactPrivateCorrectiveRetestIdentity} from './reality-foundational-vercel-sandbox-adapter-v1.0.js';
import {matchesExactMaintenanceTargetArtifact} from '../supabase/functions/_shared/reality-exact-maintenance-target-artifact-v1.mjs';
import {MAINTENANCE_TARGET_REVIEW_RELEASE,exactMaintenanceTargetReviewerDirection}
 from './reality-exact-maintenance-target-review-direction-v1.js';
// Independent read-only capability release qualification. A release is
// never qualified solely by flags, a model's plan, or Vercel READY status.
// Checks exact current process, CI head, Vercel deployment and actual
// Supabase development branch ancestry. Does not invoke the worker.
import {createHash} from 'node:crypto';
import {EXACT_PREPARED_CI_ADMISSION_ACTION} from './reality-signed-maintenance-case-ci-live-verifier-v1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';
import {validSourceAdmissionScope,EXACT_BUSINESS_EFFECT_RELEASE,validExactBusinessEffectReleaseScope,EXACT_SCHEDULED_EVIDENCE_RELEASE,validExactScheduledEvidenceReleasePins,validExactScheduledEvidenceReleaseScope,matchesWorkerReleaseAuthority} from './reality-signed-worker-capability-delivery-v1.js';
import {inspectFinalLoopSignedWorkerOperatingLane}
 from './reality-signed-worker-operating-lane-v1.js';
import {connectExistingIsolatedChildTransport} from './reality-final-loop-child-transport-v1.js';
import {requestReleaseProviderJson,releaseFailureReceipt,releaseIdentityFailure,verifiedVercelDeploymentReadiness}
 from './reality-governed-signed-worker-control-plane-adapters-v1.js';
const SHA=/^[a-f0-9]{40}$/;
const REF=/^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/;
const PROJECT=/^[a-z0-9]{16,32}$/;
const ID=/^[A-Za-z0-9_-]{8,80}$/;
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const RECOVERY='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY';
const base=Object.freeze({
 schema:'reality-independent-release-qualification-v1',
 read_only:true,owner_approval_granted:false,
 release_activated:false,external_provider_write:false,
 original_job_completed:false,production_changed:false
});
const safe=(status,more={})=>Object.freeze({...base,status,...more});
// Use the native failed-CI record on the exact canonical head. A diagnostic
// approval is not a substitute for the existing original/release authority.
export async function readExactRecoveryReleaseEvidence({db,dbProject,direction,call=shiftRpc,fetchImpl=fetch}={}){
 const d=direction;
 if(db?.project!==dbProject||db?.strictSecrets!==true||
  !['https://'+dbProject+'.supabase.co','https://'+dbProject+'.supabase.co/'].includes(db?.url)||
  d?.authoritative_database!==dbProject||d?.next_qualified_action!==RECOVERY||d.diagnostic_only===true||
  d.read_only!==true||d.release_activated!==false||d.production_changed!==false||
  !UUID.test(d.owner_id||'')||!UUID.test(d.shift_id||'')||!UUID.test(d.continuity_root_id||'')||
  !/^work:[a-f0-9]{32}$/.test(d.original_work_id||'')||typeof d.source_ref!=='string'||
  !HASH.test(d.source_proof_sha256||'')||!HASH.test(d.plan_fingerprint||'')||
  !HASH.test(d.continuity_head_sha256||'')||!HASH.test(d.failed_recovery_evidence_sha256||'')||
  !Number.isSafeInteger(d.continuity_revision)||d.continuity_revision<1)return null;
 const scope={owner_id:d.owner_id,shift_id:d.shift_id,original_work_id:d.original_work_id,source_ref:d.source_ref,
  source_proof_sha256:d.source_proof_sha256,continuity_root_id:d.continuity_root_id,
  continuity_head_sha256:d.continuity_head_sha256,continuity_revision:d.continuity_revision,plan_fingerprint:d.plan_fingerprint};
 let proof;
 try{proof=await call(db,'reality_read_exact_recovery_release_evidence_v2',{
  p_owner:scope.owner_id,p_shift:scope.shift_id,p_work:scope.original_work_id,p_source:scope.source_ref,
  p_source_proof:scope.source_proof_sha256,p_root:scope.continuity_root_id,p_head:scope.continuity_head_sha256,
  p_revision:scope.continuity_revision,p_plan_fingerprint:scope.plan_fingerprint
 },{fetchImpl,timeoutMs:5000});}catch{return null;}
 const privateFailure=d.private_recovery_failure_v1===true;
 if((!privateFailure&&(d.private_recovery_failure_v1!=null||d.refinement_scope_sha256!=null))||
  proof?.status!==(privateFailure?'EXACT_PRIVATE_RECOVERY_RELEASE_EVIDENCE_READ_ONLY':'EXACT_RECOVERY_RELEASE_EVIDENCE_READ_ONLY')||proof.read_only!==true||
  proof.execution_authorized!==false||proof.release_activated!==false||proof.production_changed!==false||
  proof.failed_recovery_evidence_sha256!==d.failed_recovery_evidence_sha256||
  Object.entries(scope).some(([k,v])=>proof[k]!==v)||
  (privateFailure&&(proof.private_recovery_failure_v1!==true||
   !UUID.test(proof.maintenance_id||'')||proof.maintenance_id!==d.maintenance_id||
   !HASH.test(proof.refinement_scope_sha256||'')||proof.refinement_scope_sha256!==d.refinement_scope_sha256))
 )return null;
 return Object.freeze({same_original_recovery_v2:true,source_proof_sha256:scope.source_proof_sha256,
  failed_recovery_evidence_sha256:proof.failed_recovery_evidence_sha256,
  ...(privateFailure?{private_recovery_failure_v1:true,maintenance_id:proof.maintenance_id,
   refinement_scope_sha256:proof.refinement_scope_sha256}:{})});
}

const digest=fields=>'sha256:'+createHash('sha256').update(JSON.stringify(fields)).digest('hex');
async function getJson(fetchImpl,url,token,operation){
 const headers={Accept:'application/json'};
 if(token!==null)headers.Authorization='Bearer '+token;
 return requestReleaseProviderJson(fetchImpl,url,{method:'GET',headers},operation);
}

 // This branch's original queue migration was repaired in-place; its
 // provider workflow still reports failure. Admission runs only against
 // the canonical benchmark. Qualify the isolated acceptance boundary from
 // the exact recorded repair and fresh provider read-only database evidence,
 // not a flag, a caller-supplied receipt, or an assumed migration success.
const admissionRepairQuery="select current_user::text as observed_role,\n (select rolbypassrls from pg_roles where rolname=current_user) as full_row_visibility,\n (select encode(sha256(convert_to(array_to_string(statements,E'\\n'),'UTF8')),'hex') from supabase_migrations.schema_migrations where version='20261125150112' and name='isolated_acceptance_queue_phase_replay_repair_v1') as repair_sha256,\n (select pg_get_constraintdef(oid) from pg_constraint where conrelid='reality_internal.governed_build_queue_v1'::regclass and conname='governed_build_queue_v1_phase_check' and convalidated) as queue_constraint,\n (select count(*) from reality_internal.governed_build_queue_v1)::int as queue_rows,\n (select count(*) from reality_internal.governed_employee_shifts_v1 where authorized_at is not null and closed_at is null)::int as active_shifts,\n (select count(*) from reality_internal.governed_preview_shift_worker_leases_v1 where released_at is null and lease_expires_at>clock_timestamp())::int as active_leases,\n to_regclass('cron.job') is not null as scheduler_present";
const admissionRepairSha="4ddf23251ecbca96412bfdace15b363fedc5464fbd9a3b15e0e5ed66f2c6c37f";
const admissionRepairConstraint="CHECK ((phase = ANY (ARRAY['QUEUED_DISCOVERY'::text, 'CLAIMED_DISCOVERY'::text, 'BLOCKED_MISSING_EVIDENCE'::text, 'BLOCKED_OWNER_AUTHORITY'::text, 'BUILD_TICKET_VERIFIED'::text, 'AWAITING_SANDBOX'::text, 'SANDBOX_REJECTED'::text, 'AWAITING_OWNER_APPROVAL'::text, 'FAILED'::text, 'CANCELLED'::text, 'RUNNING_CONSTITUTIONAL'::text, 'ESCALATED'::text, 'EXECUTION_UNRESOLVED'::text])))";
async function readAdmissionIsolationRepair({fetchImpl,env,isolated,parent,sha,branch}){
 const rows=await requestReleaseProviderJson(fetchImpl,
  'https://api.supabase.com/v1/projects/'+encodeURIComponent(isolated)+'/database/query/read-only',
  {method:'POST',headers:{Accept:'application/json','Content-Type':'application/json',
   Authorization:'Bearer '+env.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN},
   body:JSON.stringify({query:admissionRepairQuery})},'SUPABASE_ADMISSION_ISOLATION_REPAIR_READ');
 const x=Array.isArray(rows)&&rows.length===1?rows[0]:null;
 if(x?.observed_role!=='supabase_read_only_user'||x.full_row_visibility!==true||
  x.repair_sha256!==admissionRepairSha||x.queue_constraint!==admissionRepairConstraint||
  x.queue_rows!==0||x.active_shifts!==0||x.active_leases!==0||x.scheduler_present!==false)return null;
 return Object.freeze({provider_migration_status:'MIGRATIONS_FAILED',
  historical_migration_repair_verified:true,provider_migration_workflow_passed:false,
  isolated_admission_repair_proof_sha256:digest([isolated,parent,sha,branch,'MIGRATIONS_FAILED',
   x.observed_role,x.full_row_visibility,x.repair_sha256,x.queue_constraint,
   x.queue_rows,x.active_shifts,x.active_leases,x.scheduler_present])});
}

// The historical queue repair is not enough to qualify a checkpoint wake.
// Independently match the installed isolated-only preparation, authorization,
// readback, claim and trigger bodies to the reviewed SQL contract.
const checkpointClusterSha='fa3e88b6e23b69a111adcc3229278e1533accae0021123a3c5453126ddf1c6db';
const checkpointContractBodies=Object.freeze({
 record_isolated_checkpoint_review_lease_release_v1:'cc44c96677fabec3384d97375614d210c0ac35418b914def2c102ec357d9e84d',
 reality_settle_isolated_current_source_verification_v1:'49135ed568f20684be38206957af31d70983e638ca15a345def405cf56575f23',
 reality_claim_isolated_current_source_v1:'733ea88ccb5f139091f77eddf31be564e09663cca1eb91185851e62262f5bede',
 on_final_loop_isolated_review_completion_v1:'9e6e9dd15a64f3c03fe9a378059f1bbf797161b2bebdc674bb8f26a6a21434c5',
 reality_read_isolated_checkpoint_review_continuation_v1:'d206ee715306339102b919b7b317bd1fc5b6de6b313e2ca4757bac5107ae48f4',
 reality_record_isolated_checkpoint_review_v1:'e2bd820d6ea8f919fa89599c2344db8cf4676cd69238baeba814f44cfd9a6c48',
 read_isolated_checkpoint_reviewer_assignment_v1:'5b921489709a45fe3df886978c06715a348ece77aeec69e79fbf036dc7170eeb',
 notify_final_loop_governed_trigger_v1:'40d06fe998d6a26fd64b5cdf10aa828851eaddaf2ed889d241a05c09f0f4f323',
 reality_claim_canonical_governed_wake_v1:'6567770d6a8999111e48fa4c855e541652e528b47486455aadebd2d345ef3119',
 reality_claim_governed_signed_worker_release_v1:'aaaab6470fe00dba61dbb677d954f7b9f7cd7051d6ffa45e839e130887832bb6',
 reality_prepare_governed_signed_worker_release_v1:'81cf4518b701f36e0e6ffde4eb72a9591233690be024aff1756437af887864f9',
 reality_owner_approve_governed_signed_worker_release_v1:'8f7aff8cbe7305b09df954a4700d3d2d83f980e4769d7451f4700294c1c3b7c7',
 reality_read_governed_signed_worker_release_approval_v1:'603e8e5c0ac77e363bf2fd94a3f2dfe6af8138588528f266225f182583aa5201',
 isolated_checkpoint_database_identity_v1:'f95ed2b4aaa76c33f4fd9e563b6e3e37ac9ee47bc2b12d1515e5d7b55e70440d'
});
const checkpointContractQuery=`select current_user::text as observed_role,
 encode(sha256(convert_to((pg_control_system()).system_identifier::text,'UTF8')),'hex') as cluster_sha256,
 count(*)::int as bodies,
 bool_and(not has_function_privilege('anon',p.oid,'EXECUTE') and case p.proname
  when 'reality_owner_approve_governed_signed_worker_release_v1' then
   p.prosecdef and has_function_privilege('authenticated',p.oid,'EXECUTE')
  when 'on_final_loop_isolated_review_completion_v1' then
   p.prosecdef and not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('service_role',p.oid,'EXECUTE')
  when 'record_isolated_checkpoint_review_lease_release_v1' then
   p.prosecdef and not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('service_role',p.oid,'EXECUTE')
  when 'notify_final_loop_governed_trigger_v1' then
   p.prosecdef and not has_function_privilege('authenticated',p.oid,'EXECUTE')
  else not p.prosecdef and has_function_privilege('service_role',p.oid,'EXECUTE')
   and not has_function_privilege('authenticated',p.oid,'EXECUTE') end) as exact_roles,
 exists(select 1 from pg_trigger t join pg_proc fn on fn.oid=t.tgfoid
  where t.tgrelid=to_regclass('reality_internal.final_loop_resume_events_v1') and not t.tgisinternal
   and t.tgname='final_loop_governed_resume_v1' and t.tgenabled in ('O','A')
   and fn.proname='on_final_loop_governed_wake_v1' and strpos(fn.prosrc,'notify_final_loop_governed_trigger_v1')>0)
 and exists(select 1 from pg_trigger t join pg_proc fn on fn.oid=t.tgfoid
  where t.tgrelid=to_regclass('reality_internal.signed_worker_actual_runs_v1') and not t.tgisinternal
   and t.tgname='final_loop_completed_investigation_wake_v1' and t.tgenabled in ('O','A')
   and fn.proname='on_final_loop_isolated_review_completion_v1'
   and strpos(pg_get_triggerdef(t.oid),'INDEPENDENT_INVESTIGATION_REVIEW_RESPONSE_PUBLICATION')>0
   and strpos(pg_get_triggerdef(t.oid),'CURRENT_SOURCE_VERIFICATION_RESPONSE_PUBLICATION')>0)
 and exists(select 1 from pg_trigger t join pg_proc fn on fn.oid=t.tgfoid
  where t.tgrelid=to_regclass('reality_internal.governed_preview_shift_worker_leases_v1') and not t.tgisinternal
   and t.tgname='final_loop_governed_release_v1' and t.tgenabled in ('O','A')
   and fn.proname='on_final_loop_governed_wake_v1' and strpos(fn.prosrc,'notify_final_loop_governed_trigger_v1')>0
   and strpos(pg_get_triggerdef(t.oid),'released_at')>0)
 and exists(select 1 from pg_trigger t join pg_proc fn on fn.oid=t.tgfoid
  where t.tgrelid=to_regclass('reality_internal.governed_preview_shift_worker_leases_v1') and not t.tgisinternal
   and t.tgname='isolated_checkpoint_review_lease_closure_v1' and t.tgenabled in ('O','A')
   and fn.proname='record_isolated_checkpoint_review_lease_release_v1'
   and strpos(pg_get_triggerdef(t.oid),'BEFORE UPDATE OF released_at')>0) as existing_trigger,
 jsonb_object_agg(p.proname,encode(sha256(convert_to(p.prosrc,'UTF8')),'hex')) as hashes
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where (n.nspname,p.proname,p.pronargs) in
 (('reality_internal','notify_final_loop_governed_trigger_v1',1),
  ('reality_internal','isolated_checkpoint_database_identity_v1',0),
  ('reality_internal','read_isolated_checkpoint_reviewer_assignment_v1',1),
  ('reality_internal','on_final_loop_isolated_review_completion_v1',0),
  ('reality_internal','record_isolated_checkpoint_review_lease_release_v1',0),
  ('public','reality_record_isolated_checkpoint_review_v1',4),
  ('public','reality_read_isolated_checkpoint_review_continuation_v1',3),
  ('public','reality_claim_canonical_governed_wake_v1',10),
  ('public','reality_settle_isolated_current_source_verification_v1',5),
  ('public','reality_claim_isolated_current_source_v1',10),
  ('public','reality_claim_governed_signed_worker_release_v1',9),
  ('public','reality_prepare_governed_signed_worker_release_v1',12),
  ('public','reality_owner_approve_governed_signed_worker_release_v1',2),
  ('public','reality_read_governed_signed_worker_release_approval_v1',5))`;
export async function readIsolatedCheckpointRuntimeContract({fetchImpl,env,isolated,parent,sha,branch,repair}={}){
 if(!repair?.historical_migration_repair_verified||repair.provider_migration_workflow_passed!==false||
  !HASH.test(repair.isolated_admission_repair_proof_sha256||'')||
  env?.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||
  env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
  env.VERCEL_GIT_COMMIT_SHA!==sha||!SHA.test(sha||'')||
  branch!=='reality/isolated-openai-governance-gateway-20261108'||
  isolated!==env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF||isolated===parent||!PROJECT.test(isolated||'')||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE')return null;
 const rows=await requestReleaseProviderJson(fetchImpl,
  'https://api.supabase.com/v1/projects/'+encodeURIComponent(isolated)+'/database/query/read-only',
  {method:'POST',headers:{Accept:'application/json','Content-Type':'application/json',
   Authorization:'Bearer '+env.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN},
   body:JSON.stringify({query:checkpointContractQuery})},'SUPABASE_ISOLATED_CHECKPOINT_CONTRACT_READ');
 const x=Array.isArray(rows)&&rows.length===1?rows[0]:null;
 if(x?.observed_role!=='supabase_read_only_user'||x.cluster_sha256!==checkpointClusterSha||
  x.exact_roles!==true||x.existing_trigger!==true||
  x.bodies!==Object.keys(checkpointContractBodies).length||
  Object.keys(x.hashes||{}).length!==x.bodies||
  Object.entries(checkpointContractBodies).some(([k,v])=>x.hashes?.[k]!==v))return null;
 return Object.freeze({isolated_checkpoint_runtime_contract_verified:true,
  isolated_checkpoint_runtime_contract_sha256:digest([isolated,parent,sha,branch,
   repair.isolated_admission_repair_proof_sha256,x.cluster_sha256,checkpointContractBodies])});
}

// Explicit public-only policy, never an automatic fallback after denied access.
// An anonymous read cannot grant private access, write authority, or approval.
const publicRepoMatches=(r,repo)=>r?.full_name===repo&&r.private===false&&
 r.visibility==='public'&&Number.isSafeInteger(r.id)&&r.id>0;
const publicRunMatches=(run,repo,identity)=>run?.repository?.full_name===repo&&
 run.repository.private===false&&run.repository.id===identity.id;
const providerFailure=error=>({provider_failure:releaseFailureReceipt(error)});
const TRIAGE_SHA=/^sha256:[a-f0-9]{64}$/;
export function qualifySavedBuilderTriageProof({direction,releaseSha,releaseRef,diagnosticCI,observation}={}){
 const d=direction,x=observation;
 if(d?.builder_failure_triage_v1!==true||d.saved_builder_failure_read_only_verified!==true||
  d.diagnostic_test_preparation_v1===true||!UUID.test(d.builder_failure_incident_id||'')||
  !TRIAGE_SHA.test(d.builder_failure_receipt_sha256||'')||!TRIAGE_SHA.test(d.builder_failure_authority_sha256||'')||
  !UUID.test(d.owner_id||'')||!UUID.test(d.shift_id||'')||!/^work:[a-f0-9]{32}$/.test(d.original_work_id||'')||
  !TRIAGE_SHA.test(d.continuity_head_sha256||'')||!Number.isSafeInteger(d.continuity_revision)||d.continuity_revision<1||
  !SHA.test(releaseSha||'')||!REF.test(releaseRef||'')||!Number.isSafeInteger(diagnosticCI?.id)||
  diagnosticCI.head_sha!==releaseSha||diagnosticCI.head_branch!==releaseRef||diagnosticCI.conclusion!=='success'||
  x?.kind!=='GITHUB_CI_SAVED_BUILDER_TRIAGE_ACCEPTANCE'||x.release_sha!==releaseSha||
  x.run_id!==diagnosticCI.id||!Number.isSafeInteger(x.job_id)||x.job_id<1||
  !Number.isSafeInteger(x.artifact_id)||x.artifact_id<1||!TRIAGE_SHA.test(x.artifact_sha256||''))return null;
 const scope={builder_failure_triage_v1:true,builder_failure_incident_id:d.builder_failure_incident_id,
  builder_failure_receipt_sha256:d.builder_failure_receipt_sha256,builder_failure_authority_sha256:d.builder_failure_authority_sha256,
  builder_failure_triage_ci_run_id:x.run_id,builder_failure_triage_ci_job_id:x.job_id,
  builder_failure_triage_artifact_id:x.artifact_id,builder_failure_triage_artifact_sha256:x.artifact_sha256};
 return Object.freeze({...scope,builder_failure_triage_proof_sha256:digest([
  'SAVED_BUILDER_TRIAGE_V1',d.owner_id,d.shift_id,d.original_work_id,d.source_ref,
  d.continuity_head_sha256,d.continuity_revision,releaseSha,releaseRef,scope
 ])});
}

// Read-only proposed checkpoint for the EXISTING Continuity writer.
// Never claim a durable freeze, renewal lease, or resume authorization.
function githubFailureCheckpoint(error,direction,branch,sha,repo,operation,runId){
 const failure=releaseFailureReceipt(error);
 if(!failure?.connection_recovery||!direction)return providerFailure(error);
 const fields={owner_id:direction.owner_id,shift_id:direction.shift_id,
  original_work_id:direction.original_work_id,continuity_root_id:direction.continuity_root_id,
  continuity_revision:direction.continuity_revision,continuity_head_sha256:direction.continuity_head_sha256,
  plan_fingerprint:direction.plan_fingerprint,source_ref:direction.source_ref,
  qualifier_receipt_sha256:direction.qualifier_receipt_sha256,release_ref:branch,release_sha:sha,
  connection_id:'GITHUB_RELEASE_CI_READ:'+repo,paused_step:operation,run_id:runId,
  policy_id:failure.connection_recovery.policy_id};
 const input=digest(Object.fromEntries(Object.keys(fields).sort().map(k=>[k,fields[k]])));
 return {provider_failure:failure,connection_recovery_checkpoint:Object.freeze({
  ...fields,input_digest:input,idempotency_key:input,
  failure_class:failure.connection_recovery.cause,route:failure.connection_recovery.route,
  renewal_eligibility:failure.connection_recovery.renewal_eligibility,
  evidence_signal:failure.connection_recovery.evidence_signal,
  provider_http_status:failure.http_status,provider_failure_fingerprint:digest(failure),
  state:'CHECKPOINT_CANDIDATE_NOT_DURABLE',durable_freeze_verified:false,
  renewal_authority_verified:false,resume_permitted:false,
  next_governed_action:'FREEZE_EXISTING_CONTINUITY_CHECKPOINT_AND_VERIFY_CONNECTION_AUTHORITY'
 })};
}
// Pinned history qualifies only the exact read-only review release.
export async function readExactPinnedBuilderReviewScope({db,dbProject,direction:d,call=shiftRpc,fetchImpl=fetch}={}){
 if(db?.strictSecrets!==true||db?.project!==dbProject||
  !['https://'+dbProject+'.supabase.co','https://'+dbProject+'.supabase.co/'].includes(db?.url)||
  d?.authoritative_database!==dbProject||d?.diagnostic_only!==true||
  d?.next_qualified_action!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
  d.builder_failure_triage_v1===true||d.diagnostic_test_preparation_v1===true||
  ![d.owner_id,d.shift_id,d.continuity_root_id,d.diagnostic_incident_id,d.pinned_builder_triage_event_id].every(x=>UUID.test(x||''))||
  !HASH.test(d.continuity_head_sha256||'')||!Number.isSafeInteger(d.continuity_revision)||d.continuity_revision<1||
  !/^work:[a-f0-9]{32}$/.test(d.original_work_id||'')||typeof d.source_ref!=='string'||!d.source_ref||
  !HASH.test(d.pinned_builder_investigation_receipt_sha256||'')||
  d.pinned_builder_investigation_receipt_sha256!==d.diagnostic_evidence_sha256)return null;
 let proof;
 try{
  proof=await call(db,'reality_read_pinned_builder_triage_review_evidence_v1',{
   p_triage_event_id:d.pinned_builder_triage_event_id,
   p_investigation_receipt_sha256:d.pinned_builder_investigation_receipt_sha256
  },{fetchImpl,timeoutMs:6000});
 }catch{return null;}
 if(proof?.status!=='EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY'||proof.receipt_rechecked_in_ledger!==true||
  proof.read_only!==true||proof.review_authorized_by_reader!==false||proof.execution_authorized!==false||
  proof.replay_authorized!==false||proof.installation_authorized!==false||proof.original_job_completed!==false||
  proof.production_changed!==false||proof.triage_event_id!==d.pinned_builder_triage_event_id||
  proof.investigation_receipt_sha256!==d.pinned_builder_investigation_receipt_sha256||
  proof.incident_id!==d.diagnostic_incident_id||
  !['owner_id','shift_id','original_work_id','source_ref','continuity_root_id','continuity_head_sha256','continuity_revision'].every(k=>proof[k]===d[k]))return null;
 return Object.freeze({pinned_builder_triage_event_id:proof.triage_event_id,
  pinned_builder_investigation_receipt_sha256:proof.investigation_receipt_sha256});
}

const identityFailure=(operation,value,fields)=>providerFailure(
 releaseIdentityFailure('RELEASE_QUALIFICATION_IDENTITY_MISMATCH',operation,value,fields));

// Independent, read-only provider proof. Do not create or resume a sandbox,
// write or execute the artifact, or treat a builder-supplied digest as proof.
export async function verifyPrivatePreparedCiRunner({db,dbProject,direction,env=process.env,
 fetchImpl=fetch,call=shiftRpc,openSandbox=null}={}){
 const retest=direction?.private_corrective_retest;
 const h=direction?.prepared_frozen_ci_admission;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  db?.strictSecrets!==true||db.project!==dbProject||
  env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF!==dbProject||
  direction?.next_qualified_action!==EXACT_PREPARED_CI_ADMISSION_ACTION||
  !h||!UUID.test(h.maintenance_id||'')||!HASH.test(h.preparation_receipt_sha256||'')||
  !/^prj_[A-Za-z0-9]{10,64}$/.test(env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID||'')||
  env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID===env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
  !/^team_[A-Za-z0-9]{8,64}$/.test(env.REALITY_VERIFIED_VERCEL_TEAM_ID||'')||
  typeof env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN!=='string'||
  env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN.length<20)return null;
 try{
  const e=await call(db,'reality_read_exact_prepared_maintenance_ci_evidence_v1',{
   p_shift_id:direction.shift_id,p_maintenance_id:h.maintenance_id,
   p_original_work_id:direction.original_work_id,p_preparation_receipt_sha256:h.preparation_receipt_sha256
  },{fetchImpl});
  const fields=['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
   'continuity_head_sha256','continuity_revision'];
  const caseFields=['maintenance_id','preparation_receipt_sha256','source_proof_sha256',
   'source_head_sha','frozen_test_source_sha256','target_source_blob_sha','target_source_path'];
  if(e?.status!=='EXACT_FROZEN_CI_PREPARATION_EVIDENCE_VERIFIED'||e.read_only!==true||
   ['ci_provider_dispatch_authorized','external_publication_authorized','execution_authorized',
    'installation_authorized','production_changed'].some(k=>e[k]!==false)||
   fields.some(k=>e[k]==null||e[k]!==direction[k])||
   caseFields.some(k=>e[k]==null||e[k]!==h[k])||
   !HASH.test(e.independent_review_receipt_sha256||'')||!HASH.test(e.frozen_test_source_sha256||'')||
   !SHA.test(e.source_head_sha||'')||!SHA.test(e.target_source_blob_sha||'')||
   !/^src\/[A-Za-z0-9_./-]+[.]js$/.test(e.target_source_path||'')||e.target_source_path.includes('..'))
   return null;
  let patch=null,retestIdentity=null;
  if(retest!=null){
   const expected={provider:'PRIVATE_FROZEN_CI',require_private_stage:true,attempt_id:retest.attempt_id,
    attempt_number:retest.attempt_number,owner_id:e.owner_id,shift_id:e.shift_id,original_work_id:e.original_work_id,
    source_commit_sha:e.source_head_sha,proposed_sha256:retest.proposed_sha256,model_response_id:retest.model_response_id};
   if(!UUID.test(expected.attempt_id||'')||!Number.isSafeInteger(expected.attempt_number)||expected.attempt_number<2||
    !HASH.test(retest.retest_scope_sha256||'')||!HASH.test(expected.proposed_sha256||'')||
    !/^resp_[A-Za-z0-9_-]{4,160}$/.test(expected.model_response_id||''))return null;
   patch=await call(db,'reality_read_exact_same_original_recovery_ci_candidate_v2',{p_expected:expected},{fetchImpl});
   if(patch?.status!=='SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION'||
    patch.read_only!==true||patch.private_stage_scope_verified!==true||
    ['dispatch_authorized','installation_authorized','original_job_completed','production_changed'].some(k=>patch[k]!==false)||
    Object.entries(expected).some(([k,v])=>!['provider','require_private_stage'].includes(k)&&patch[k]!==v)||
    patch.source_ref!==e.source_ref||patch.maintenance_id!==e.maintenance_id||patch.source_path!==e.target_source_path||
    patch.source_blob_sha!==e.target_source_blob_sha||patch.preparation_receipt_sha256!==e.preparation_receipt_sha256||
    patch.frozen_test_source_sha256!==e.frozen_test_source_sha256||patch.retest_scope_sha256!==retest.retest_scope_sha256)
    return null;
   retestIdentity=exactPrivateCorrectiveRetestIdentity(patch);
   if(!retestIdentity)return null;
  }
  const name=patch?'reality-retest-'+retestIdentity.slice(7,47):'reality-prepared-ci-'+e.preparation_receipt_sha256.slice(7,47);
  const options={name,resume:false,projectId:env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID,
   teamId:env.REALITY_VERIFIED_VERCEL_TEAM_ID,token:env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN,
   signal:AbortSignal.timeout(6500)};
  const get=openSandbox??(async args=>(await import('@vercel/sandbox')).Sandbox.get(args));
  const state=sandbox=>{
   if(sandbox?.name!==name||sandbox.status!=='running'||sandbox.persistent!==false||
    sandbox.networkPolicy!=='deny-all'||!Array.isArray(sandbox.mounts)||sandbox.mounts.length!==0)return null;
   const session=sandbox.currentSession();
   return session?.networkPolicy==='deny-all'&&/^sbx_[A-Za-z0-9_-]{8,110}$/.test(session.sessionId||'')?
    session.sessionId:null;
  };
  const sandbox=await get(options);
  const session=state(sandbox);
  if(!session)return null;
  const read=path=>sandbox.readFileToBuffer({path:'/vercel/sandbox/'+path,signal:AbortSignal.timeout(3500)});
  const [head,test,source]=await Promise.all([read('.git/HEAD'),
   read('test/reality-prepared-maintenance-frozen.test.mjs'),read(e.target_source_path)]);
  if(!Buffer.isBuffer(head)||head.toString('utf8')!==e.source_head_sha+'\n'||
   !Buffer.isBuffer(test)||test.length<100||test.length>64000||
   !Buffer.isBuffer(source)||source.length<1||source.length>2000000||
   'sha256:'+createHash('sha256').update(test).digest('hex')!==e.frozen_test_source_sha256||
   (patch?'sha256:'+createHash('sha256').update(source).digest('hex')!==patch.proposed_sha256:
    createHash('sha1').update('blob '+source.length+'\0').update(source).digest('hex')!==e.target_source_blob_sha))
   return null;
  // Re-read fresh provider state to exclude a resumed or reconfigured VM.
  if(state(await get({...options,signal:AbortSignal.timeout(5000)}))!==session)return null;
  // Explicitly distinguish corrective evidence from the legacy release grant.
  if(patch){
   const artifact=digest(['exact-private-corrective-runnable-v1',retestIdentity,e.source_head_sha,
    e.target_source_path,patch.proposed_sha256,e.frozen_test_source_sha256]);
   return Object.freeze({status:'EXACT_PRIVATE_CORRECTIVE_RETEST_RUNNER_VERIFIED_READ_ONLY',
    ...Object.fromEntries([...fields,...caseFields,'independent_review_receipt_sha256'].map(k=>[k,e[k]])),
    retest_identity_sha256:retestIdentity,retest_scope_sha256:patch.retest_scope_sha256,attempt_id:patch.attempt_id,
    proposed_sha256:patch.proposed_sha256,approved_runnable_artifact_sha256:artifact,
    approved_runnable_commit_sha:e.source_head_sha,
    prepared_ci_sandbox_session_id:session,prepared_ci_sandbox_name:name,
    prepared_ci_runner_proof_sha256:digest(['private-corrective-provider-runner-v1',options.projectId,name,session,retestIdentity,artifact]),
    retest_attempt_number:patch.attempt_number,retest_model_response_id:patch.model_response_id,
    read_only:true,execution_authorized:false,installation_authorized:false,replay_authorized:false});
  }
  const artifact=digest(['exact-prepared-ci-input-v1',e.source_head_sha,e.target_source_path,
   e.target_source_blob_sha,e.frozen_test_source_sha256]);
  return Object.freeze(Object.fromEntries([...fields,...caseFields,'independent_review_receipt_sha256'].map(k=>[k,e[k]]).concat([
   ['approved_runnable_commit_sha',e.source_head_sha],['approved_runnable_artifact_sha256',artifact],
   ['prepared_ci_sandbox_name',name],['prepared_ci_sandbox_session_id',session],
   ['prepared_ci_runner_proof_sha256',digest(['private-provider-runner-v1',options.projectId,name,session,
    e.preparation_receipt_sha256,artifact])],
   ['isolated_frozen_ci_only',true],['external_publication_authorized',false],
   ['installation_authorized',false],['replay_authorized',false]
  ])));
 }catch{return null;}
}

// Evidence-only export from the original source plan and qualifier. The
// release configuration pins the bytes separately from the historical triage.
// Neither Chat nor a fresh GitHub response chooses the comparison target.
export function readIsolatedSourceBaseline({env,history}={}){
 const raw=env?.REALITY_ISOLATED_SOURCE_BASELINE,hash=env?.REALITY_ISOLATED_SOURCE_BASELINE_SHA256;
 const p=history?.past;
 if(!p||typeof raw!=='string'||raw.length>4096||!HASH.test(hash||'')||
  'sha256:'+createHash('sha256').update(raw).digest('hex')!==hash)return null;
 let b;try{b=JSON.parse(raw);}catch{return null;}
 if(b?.schema!=='reality-isolated-source-baseline-v1'||b.owner_id!==p.historical_owner_id||
  b.shift_id!==p.historical_shift_id||b.incident_id!==p.historical_incident_id||
  !['original_work_id','source_ref','continuity_head_sha256','continuity_root_id','continuity_revision',
   'investigation_receipt_sha256'].every(k=>b[k]===p[k])||
  !/^https:\/\/github[.]com\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/pull\/[1-9][0-9]*$/.test(b.source_ref||'')||
  !SHA.test(b.source_head_sha||'')||!['source_proof_sha256','source_manifest_sha256','qualifier_receipt_sha256']
   .every(k=>HASH.test(b[k]||''))||
  !['execution_authorized','replay_authorized','installation_authorized'].every(k=>b[k]===false))return null;
 return Object.freeze({source_baseline_sha256:hash,target_current_source_head_sha:b.source_head_sha,
  source_proof_sha256:b.source_proof_sha256,qualifier_receipt_sha256:b.qualifier_receipt_sha256,source_check_only:true});
}

// One binding for the owner-facing eligibility and the worker's independent
// approval read. The evidence fingerprint is deliberately not an approval.
export function projectIsolatedCheckpointApprovalEligibility({env=process.env,db,session,history,qualification}={}){
 const c=qualification?.candidate,ci=qualification?.ci;
 const p=history?.past,n=history?.present;
 const isolated=env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF;
 if(env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||env.VERCEL_ENV!=='preview'||
  env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
  !PROJECT.test(isolated||'')||isolated===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF||
  db?.strictSecrets!==true||db.project!==isolated||db.url!=='https://'+isolated+'.supabase.co'||
  db.project!==env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF||session?.config?.url!==db.url||
  !UUID.test(session?.user_id||'')||session.user_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
  history?.status!=='ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_READ_ONLY'||history.execution_authorized!==false||
  history.replay_authorized!==false||history.installation_authorized!==false||
  p?.historical_shift_id!==n?.shift_id||!UUID.test(p?.historical_shift_id||'')||
  p.historical_shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||n.database_project_ref!==isolated||
  !/^work:[a-f0-9]{32}$/.test(p.original_work_id||'')||
  !HASH.test(p.verified_export_sha256||'')||p.verified_export_sha256!==env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256||
  !HASH.test(p.continuity_head_sha256||'')||!Number.isSafeInteger(p.continuity_revision)||p.continuity_revision<1||
  qualification?.status!=='QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY'||
  qualification.read_only!==true||qualification.owner_approval_granted!==false||
  qualification.release_activated!==false||qualification.production_changed!==false||
  qualification.branch_project_ref!==isolated||
  (qualification.provider_migration_workflow_passed!==true&&
   !(qualification.provider_migration_status==='MIGRATIONS_FAILED'&&
     qualification.historical_migration_repair_verified===true&&
     qualification.isolated_checkpoint_runtime_contract_verified===true&&
     HASH.test(qualification.isolated_checkpoint_runtime_contract_sha256||'')))||
  !ID.test(qualification.provider_deployment_id||'')||
  qualification.provider_deployment_id!==env.VERCEL_DEPLOYMENT_ID||
  c?.isolated_database_independently_verified!==true||c.environment!=='ISOLATED_PREVIEW'||
  c.preview_only!==true||c.production_changed!==false||c.operating_lane!=='NORMAL_SIGNED_SHIFT'||
  c.shift_id!==p.historical_shift_id||c.branch!==env.VERCEL_GIT_COMMIT_REF||
  c.sha!==env.VERCEL_GIT_COMMIT_SHA||!SHA.test(c.sha||'')||
  c.capability_key!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
  c.capability_key!==env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY||
  ci?.status!=='INDEPENDENT_FROZEN_CI_PASSED'||ci.release_sha!==c.sha||
  ci.independently_verified!==true||ci.test_source_pinned!==true||!Number.isSafeInteger(ci.run_id)||ci.run_id<1||
  !HASH.test(qualification.provider_release_proof_sha256||'')||
  !HASH.test(qualification.independent_isolation_proof_sha256||''))return null;
 const baseline=readIsolatedSourceBaseline({env,history});
 if(!baseline)return null;
 const scope=Object.freeze({...baseline,owner_id:session.user_id,shift_id:p.historical_shift_id,
  original_work_id:p.original_work_id,continuity_head_sha256:p.continuity_head_sha256,
  continuity_revision:p.continuity_revision,verified_export_sha256:p.verified_export_sha256,
  runtime_database_project_ref:isolated,release_sha:c.sha,release_ref:c.branch,
  target_deployment_id:qualification.provider_deployment_id,capability_key:c.capability_key,
  independent_ci_run_id:ci.run_id,provider_release_proof_sha256:qualification.provider_release_proof_sha256,
  independent_isolation_proof_sha256:qualification.independent_isolation_proof_sha256});
 return Object.freeze({status:'ISOLATED_CHECKPOINT_ELIGIBLE_FOR_OWNER_APPROVAL',
  scope,eligibility_sha256:digest(['isolated-checkpoint-owner-eligibility-v1',Object.values(scope)]),
  owner_approval_granted:false,execution_authorized:false,replay_authorized:false,
  installation_authorized:false,production_changed:false});
}

// A caller-supplied object is never sufficient; the worker obtains this
// evidence through the same database's service-only approval readback.
export function matchIsolatedCheckpointApprovalReadback({env=process.env,db,wake,receipt,now=Date.now()}={}){
 const s=receipt?.runtime_scope,project=env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF;
 const approved=Date.parse(receipt?.approved_at||''),expires=Date.parse(receipt?.expires_at||'');
 return env.VERCEL_ENV==='preview'&& env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='ISOLATED_PREVIEW'&&
  env.VERCEL_GIT_COMMIT_REF==='reality/isolated-openai-governance-gateway-20261108'&&
  PROJECT.test(project||'')&&project!==env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF&&
  db?.strictSecrets===true&&db.project===project&&db.url==='https://'+project+'.supabase.co'&&
  project===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF&&
  db.secretKey===env.REALITY_UNIVERSE_PERSISTENCE_KEY&&typeof db.secretKey==='string'&&db.secretKey.length>0&&
  receipt?.status==='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'&&receipt.target_environment==='ISOLATED_PREVIEW'&&
  receipt.production_change_permitted===false&&receipt.authority_origin==='EXACT_ISOLATED_OWNER_CHAT_APPROVAL'&&
  HASH.test(receipt.receipt_sha256||'')&&Number.isFinite(approved)&&approved<=now&&expires>now&&expires-approved<=30*60000&&
  wake?.kind==='DIAGNOSTIC'&&UUID.test(wake.event_id||'')&&UUID.test(wake.nonce||'')&&wake.event_id!==wake.shift_id&&
  UUID.test(receipt.owner_id||'')&&receipt.owner_id===wake.owner_id&&wake.owner_id===env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID&&
  UUID.test(receipt.shift_id||'')&&receipt.shift_id===wake.shift_id&&wake.shift_id===env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID&&
  SHA.test(wake.release_sha||'')&&receipt.release_sha===wake.release_sha&&receipt.release_sha===env.VERCEL_GIT_COMMIT_SHA&&
  receipt.release_ref===env.VERCEL_GIT_COMMIT_REF&&
  receipt.scheduled_alias===env.REALITY_SIGNED_WORKER_STABLE_ALIAS&&receipt.capability_key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&
  receipt.capability_key===env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY&&
  s?.runtime_database_project_ref===project&&s.target_deployment_id===env.VERCEL_DEPLOYMENT_ID&&
  s.verified_export_sha256===env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256&&HASH.test(s.verified_export_sha256||'')&&
  s.owner_id===wake.owner_id&&s.shift_id===wake.shift_id&&s.event_id===wake.event_id&&s.nonce===wake.nonce&&
  s.plan_fingerprint===wake.plan_fingerprint&&HASH.test(wake.plan_fingerprint||'')&&
  s.execution_wake_claimed===false&&s.replay_authorized===false&&s.installation_authorized===false&&
  s.production_changed===false;
}

export async function qualifyCurrentIsolatedSignedWorkerRelease({
 env=process.env,dbProject,db=null,fetchImpl=fetch,direction=null
}={}){
 const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
 const branch=env.REALITY_SIGNED_WORKER_TARGET_RELEASE_REF;
 const sha=env.REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA;
 const isolated=env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF;
 const parent=env.REALITY_RELEASE_CONTROL_PARENT_BENCHMARK_PROJECT_REF;
 let ciId=Number(env.REALITY_SIGNED_WORKER_RELEASE_CI_RUN_ID);
 const vercelId=env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID;
 const cap=env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY;
 // Evidence of a closed publication does not qualify the successor release.
 // Until the canonical CI-only approval contract is wired, fail before any
 // provider qualification or one-use release claim can be attempted.
 if(cap==='VERIFY_EXACT_SIGNED_SAVED_CHAT_CANDIDATE_CI')
  return safe(canonical&&direction?.chat_candidate_ci_publication?.status==='EXACT_SAVED_CHAT_CI_PUBLICATION_READY_FOR_RELEASE_QUALIFICATION'?
   'EXACT_SAVED_CHAT_CI_RELEASE_APPROVAL_CONTRACT_NOT_CONNECTED':
   'EXACT_SAVED_CHAT_CI_RELEASE_PUBLICATION_SCOPE_UNVERIFIED');
 const effectPreflight=cap===EXACT_BUSINESS_EFFECT_RELEASE;
 const effectPins=effectPreflight?{
  business_effect_packet_id:env.REALITY_EXACT_BUSINESS_EFFECT_PACKET_ID,
  business_effect_event_id:env.REALITY_EXACT_BUSINESS_EFFECT_EVENT_ID,
  business_effect_approval_receipt_sha256:env.REALITY_EXACT_BUSINESS_EFFECT_APPROVAL_RECEIPT_SHA256,
  source_epoch_fingerprint:env.REALITY_EXACT_BUSINESS_EFFECT_SOURCE_EPOCH_FINGERPRINT
 }:null;
 if(effectPreflight&&(!canonical||db?.strictSecrets!==true||db.project!==dbProject||
  !UUID.test(effectPins.business_effect_packet_id||'')||!UUID.test(effectPins.business_effect_event_id||'')||
  effectPins.business_effect_event_id===direction?.shift_id||
  !HASH.test(effectPins.business_effect_approval_receipt_sha256||'')||
  !/^[a-f0-9]{64}$/.test(effectPins.source_epoch_fingerprint||'')||direction?.diagnostic_only===true))
  return safe('EXACT_BUSINESS_EFFECT_RELEASE_PINS_UNVERIFIED');
 const scheduledEvidence=cap===EXACT_SCHEDULED_EVIDENCE_RELEASE;
 const schedulePins=scheduledEvidence?{
  scheduled_evidence_job_id:env.REALITY_EXACT_SCHEDULED_EVIDENCE_JOB_ID,
  scheduled_evidence_event_id:env.REALITY_EXACT_SCHEDULED_EVIDENCE_EVENT_ID,
  scheduled_evidence_inquiry_claim_id:env.REALITY_EXACT_SCHEDULED_EVIDENCE_INQUIRY_CLAIM_ID,
  scheduled_evidence_work_key:env.REALITY_EXACT_SCHEDULED_EVIDENCE_WORK_KEY,
  scheduled_evidence_qualification_receipt_sha256:env.REALITY_EXACT_SCHEDULED_EVIDENCE_QUALIFICATION_RECEIPT_SHA256,
  scheduled_evidence_source_epoch_sha256:env.REALITY_EXACT_SCHEDULED_EVIDENCE_SOURCE_EPOCH_SHA256
 }:null;
 if(scheduledEvidence&&(!canonical||db?.strictSecrets!==true||db.project!==dbProject||
  !validExactScheduledEvidenceReleasePins(schedulePins)||schedulePins.scheduled_evidence_event_id===direction?.shift_id||
  direction?.diagnostic_only===true))return safe('EXACT_SCHEDULED_EVIDENCE_RELEASE_PINS_UNVERIFIED');
 const employeeInquiry=cap==='EMPLOYEE_INQUIRY_EVIDENCE_ONLY';
 if(employeeInquiry&&(!canonical||env.VERCEL_ENV!=='preview'||
  env.REALITY_EXACT_EMPLOYEE_INQUIRY_ENABLED!=='true'||
  env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED==='true'||
  direction?.diagnostic_only===true||
  !direction||direction.original_work_id!==env.REALITY_EXACT_EMPLOYEE_INQUIRY_ORIGINAL_WORK_ID||
  direction.source_ref!==env.REALITY_EXACT_EMPLOYEE_INQUIRY_SOURCE_REF||
  !/^[A-Za-z0-9][A-Za-z0-9_.:-]{0,99}$/.test(env.REALITY_EXACT_EMPLOYEE_INQUIRY_EMPLOYEE||'')))
  return safe('EXACT_EMPLOYEE_INQUIRY_RELEASE_SCOPE_UNVERIFIED');
 const reviewTransport=cap==='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const admission=cap==='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
 const diagnostic=direction?.diagnostic_only===true;
 const exactRecovery=cap===RECOVERY;
 const preparedCI=cap===EXACT_PREPARED_CI_ADMISSION_ACTION;
 const targetReview=cap===MAINTENANCE_TARGET_REVIEW_RELEASE;
 const reviewArtifact=targetReview?exactMaintenanceTargetReviewerDirection(direction):null;
 if(targetReview&&(!canonical||diagnostic||!reviewArtifact||direction.next_qualified_action!==cap))
  return safe('EXACT_MAINTENANCE_TARGET_REVIEW_RELEASE_SCOPE_UNVERIFIED');
 const currentSourceCheck=direction?.current_source_verification_only_v1===true;
 if(currentSourceCheck&&(!canonical||!diagnostic||cap!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
   !HASH.test(direction.historical_review_receipt_sha256||'')||!HASH.test(direction.target_source_proof_sha256||'')||
   !SHA.test(direction.target_current_source_head_sha||'')||direction.diagnostic_test_preparation_v1===true||
   direction.builder_failure_triage_v1===true||direction.pinned_builder_triage_event_id!=null))
  return safe('EXACT_CURRENT_SOURCE_CHECK_RELEASE_SCOPE_UNVERIFIED');
 const pinnedReviewRequested=direction?.pinned_builder_triage_event_id!=null||
  direction?.pinned_builder_investigation_receipt_sha256!=null;
 if(pinnedReviewRequested&&(!canonical||!diagnostic||cap!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'))
  return safe('EXACT_PINNED_REVIEW_RELEASE_AUTHORITY_LANE_MISMATCH');
 if(preparedCI&&(!canonical||diagnostic||direction?.next_qualified_action!==cap))
  return safe('EXACT_PREPARED_CI_RELEASE_SCOPE_UNVERIFIED');
 if(exactRecovery&&(!canonical||diagnostic))return safe('EXACT_RECOVERY_RELEASE_AUTHORITY_LANE_MISMATCH');
 const repo=env.REALITY_VERIFIED_GITHUB_REPOSITORY;
 const ciReadMode=env.REALITY_RELEASE_GITHUB_CI_READ_MODE??'AUTHENTICATED';
 const publicCI=ciReadMode==='PUBLIC_ONLY';
 const brokerCI=ciReadMode==='EXISTING_GOVERNED_BROKER';
 if(scheduledEvidence&&brokerCI)return safe('EXACT_SCHEDULED_EVIDENCE_RELEASE_CI_TRANSPORT_UNVERIFIED');
 if(effectPreflight&&brokerCI)return safe('EXACT_BUSINESS_EFFECT_RELEASE_CI_TRANSPORT_UNVERIFIED');
 if(employeeInquiry&&brokerCI)return safe('EXACT_EMPLOYEE_INQUIRY_INDEPENDENT_CI_TRANSPORT_UNVERIFIED');
 const discoverCI=canonical&&diagnostic&&brokerCI&&cap==='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
 if(discoverCI&&(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_SHA!==sha||env.VERCEL_GIT_COMMIT_REF!==branch))
  return safe('EXACT_DIAGNOSTIC_DEPLOYMENT_IDENTITY_UNVERIFIED');
 if(!['AUTHENTICATED','PUBLIC_ONLY','EXISTING_GOVERNED_BROKER'].includes(ciReadMode)||typeof fetchImpl!=='function'||!SHA.test(sha||'')||
  !REF.test(branch||'')||!PROJECT.test(dbProject||'')||
  !PROJECT.test(isolated||'')||!PROJECT.test(parent||'')||
  isolated===parent||(canonical?parent!==dbProject:isolated!==dbProject)||
  !UUID.test(env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||'')||
  !UUID.test(env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||'')||
  !ID.test(vercelId||'')||!KEY.test(cap||'')||
  (!discoverCI&&(!Number.isSafeInteger(ciId)||ciId<1))||
  !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo||'')||
  typeof env.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN!=='string'||
  env.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN.length<20||
  (!publicCI&&!brokerCI&&(typeof env.REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN!=='string'||
  env.REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN.length<20))||
  typeof env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN!=='string'||
  env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN.length<20)
  return safe('PINNED_RELEASE_OR_PROVIDER_PROOF_CONFIG_MISSING');
 if(brokerCI&&(!canonical||db?.strictSecrets!==true||db.project!==dbProject||
  !['https://'+dbProject+'.supabase.co/','https://'+dbProject+'.supabase.co'].includes(db.url)||
  typeof db.secretKey!=='string'||db.secretKey.length<20||
  env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF!==dbProject))return safe('EXISTING_GOVERNED_BROKER_SCOPE_NOT_READY');
 const lane=inspectFinalLoopSignedWorkerOperatingLane({env,dbProject});
 if(lane.status!==(canonical?'FINAL_LOOP_WORKER_SHARED_OWNER_PACKET_PREPARATION_ONLY':
    'FINAL_LOOP_WORKER_OWNER_PACKET_LANE_CONFIGURED_NOT_ACTIVATED')||
  lane.running_release_sha!==sha||
  lane.running_release_ref!==branch)
  return safe('QUALIFIED_NORMAL_SIGNED_WORKER_RUNTIME_NOT_PRESENT',{
   operating_lane_status:lane.status
  });
 let gatewayId=Number(env.REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_RUN_ID);
 const gatewayPath=env.REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_WORKFLOW_PATH;
 const admissionId=Number(env.REALITY_SIGNED_WORKER_RELEASE_ADMISSION_CI_RUN_ID);
 const admissionPath='.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml';
 const admissionName='Reality shared Continuity and independent verifier handoff acceptance';
 // The diagnostic path requires the exact independent cross-layer CI too.
 let diagnosticId=Number(env.REALITY_SIGNED_WORKER_RELEASE_DIAGNOSTIC_CI_RUN_ID);
 if(diagnostic&&(!canonical||cap!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
  (direction.builder_failure_triage_v1===true?
   direction.saved_builder_failure_read_only_verified!==true:direction.next_qualified_action!==cap)||
  !UUID.test(direction.diagnostic_incident_id||'')||!/^sha256:[a-f0-9]{64}$/.test(direction.diagnostic_evidence_sha256||'')||
  (direction.diagnostic_test_preparation_v1===true&&!/^sha256:[a-f0-9]{64}$/.test(direction.diagnostic_review_receipt_sha256||''))||
  (!discoverCI&&(!Number.isSafeInteger(diagnosticId)||diagnosticId<1||diagnosticId===ciId||diagnosticId===gatewayId))))
  return safe('EXACT_DIAGNOSTIC_RELEASE_PROOF_CONFIG_MISSING');
 if(canonical&&(
  env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF!==dbProject||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==dbProject||
  env.VERCEL_DEPLOYMENT_ID!==vercelId||
  env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED!=='true'||
  env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED==='true'||
  env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED==='true'||
  !['PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET','REQUALIFY_EXISTING_CONTINUITY_SOURCE','VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM','ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL',RECOVERY,EXACT_PREPARED_CI_ADMISSION_ACTION,MAINTENANCE_TARGET_REVIEW_RELEASE,'EMPLOYEE_INQUIRY_EVIDENCE_ONLY',EXACT_BUSINESS_EFFECT_RELEASE,EXACT_SCHEDULED_EVIDENCE_RELEASE].includes(cap)||
  (reviewTransport&&(direction?.next_qualified_action!==cap||db?.project!==dbProject||db.strictSecrets!==true||
   env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ROLE!=='CANONICAL'))||
  (!discoverCI&&(!Number.isSafeInteger(gatewayId)||gatewayId<1||gatewayId===ciId))||
  !/^\.github\/workflows\/[A-Za-z0-9._-]+\.ya?ml$/.test(gatewayPath||'')||
  !['GOVERNED_RELEASE_DIRECTION_DRIFT_OBSERVED','GOVERNED_RELEASE_DIRECTION_MATCHES_PIN_UNVERIFIED_ACTIVATION'].includes(direction?.status)||
  direction.read_only!==true||direction.release_activated!==false||direction.production_changed!==false||
  direction.authoritative_database!==dbProject||direction.owner_id!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
  direction.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
  direction.configured_target_release_sha!==sha||direction.configured_target_release_ref!==branch||
  direction.scheduled_host!==env.REALITY_SIGNED_WORKER_STABLE_ALIAS||
  !Number.isSafeInteger(direction.cron_job_id)||direction.cron_job_id<1||
  !UUID.test(direction.continuity_root_id||'')||!Number.isSafeInteger(direction.continuity_revision)||direction.continuity_revision<1||
  !/^sha256:[a-f0-9]{64}$/.test(direction.plan_fingerprint||'')||
  !/^sha256:[a-f0-9]{64}$/.test(direction.continuity_head_sha256||'')||
  (admission?(!validSourceAdmissionScope({...direction,capability_key:cap})||env.REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED!=='true'||
   direction.next_qualified_action!==cap||!Number.isSafeInteger(admissionId)||admissionId<1||admissionId===ciId||admissionId===gatewayId):
   (!/^sha256:[a-f0-9]{64}$/.test(direction.qualifier_receipt_sha256||'')||!/^work:[a-f0-9]{32}$/.test(direction.original_work_id||'')))||
  !/^https:\/\/github[.]com\/maloney2323\/Reality\/(issues|pull)\/[1-9][0-9]*$/.test(direction.source_ref||'')))
  return safe('CANONICAL_RUNTIME_SAME_SHIFT_OR_GATEWAY_CONFIG_NOT_VERIFIED');
 // The existing broker has no exact-recovery proof contract. Do not
 // label a diagnostic CI artifact as an exact recovery release.
 if(preparedCI&&brokerCI)return safe('EXACT_PREPARED_CI_RELEASE_PROOF_TRANSPORT_UNVERIFIED');
 if(targetReview&&!brokerCI)return safe('EXACT_MAINTENANCE_TARGET_REVIEW_REQUIRES_COMPLETE_BROKER_QUALIFICATION');
 if(exactRecovery&&brokerCI)return safe('EXACT_RECOVERY_RELEASE_INDEPENDENT_CI_TRANSPORT_UNVERIFIED');
 if((exactRecovery||preparedCI||targetReview||employeeInquiry||effectPreflight||scheduledEvidence)&&(!Number.isSafeInteger(admissionId)||admissionId<1||admissionId===ciId||admissionId===gatewayId))
  return safe('EXACT_RECOVERY_SHARED_CONTINUITY_CI_NOT_PINNED');
 let branches;
 try{
  branches=await getJson(fetchImpl,
   'https://api.supabase.com/v1/projects/'+encodeURIComponent(parent)+'/branches',
   env.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN,'SUPABASE_BRANCH_READ');
 }catch(error){
  return safe('INDEPENDENT_SUPABASE_BRANCH_ANCESTRY_READ_UNAVAILABLE',providerFailure(error));
 }
 const items=Array.isArray(branches)?branches:
  Array.isArray(branches?.branches)?branches.branches:[];
 const isolatedCheckpoint=!canonical&&env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='ISOLATED_PREVIEW'&&
  env.VERCEL_ENV==='preview'&&branch==='reality/isolated-openai-governance-gateway-20261108'&&
  env.VERCEL_GIT_COMMIT_REF===branch&&env.VERCEL_GIT_COMMIT_SHA===sha&&
  cap==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&dbProject===env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF;
 const exact=items.filter(b=>b?.project_ref===isolated&&
  b.parent_project_ref===parent&&
  b.is_default===false&&b.preview_project_status==='ACTIVE_HEALTHY'&&
  (['FUNCTIONS_DEPLOYED','MIGRATIONS_PASSED'].includes(b.status)||
   // A historical migration workflow is not the exact runtime contract.
   // Only the existing read-only review capability may proceed to live
   // independent qualification; the provider's failure remains recorded.
   ((canonical&&(reviewTransport||admission||diagnostic)||isolatedCheckpoint)&&b.status==='MIGRATIONS_FAILED')));
 if(exact.length!==1)
  return safe('ISOLATED_SUPABASE_DEVELOPMENT_BRANCH_NOT_VERIFIED',identityFailure('SUPABASE_BRANCH_READ',branches,['branch_ancestry']));
 const migrationStatus=exact[0].status;
 let admissionIsolationRepair=null;
 let checkpointContract=null;
 if(isolatedCheckpoint&&migrationStatus==='MIGRATIONS_FAILED'){
  try{
   admissionIsolationRepair=await readAdmissionIsolationRepair({fetchImpl,env,isolated,parent,sha,branch});
   checkpointContract=await readIsolatedCheckpointRuntimeContract({fetchImpl,env,isolated,parent,sha,branch,repair:admissionIsolationRepair});
  }catch(error){return safe('INDEPENDENT_ISOLATED_CHECKPOINT_CONTRACT_READ_UNAVAILABLE',providerFailure(error));}
  if(!checkpointContract)return safe('INDEPENDENT_ISOLATED_CHECKPOINT_CONTRACT_UNVERIFIED');
 }
 if(canonical&&(admission||diagnostic)&&migrationStatus==='MIGRATIONS_FAILED'){
  try{admissionIsolationRepair=await readAdmissionIsolationRepair({fetchImpl,env,isolated,parent,sha,branch});}
  catch(error){return safe('INDEPENDENT_ADMISSION_ISOLATION_REPAIR_READ_UNAVAILABLE',providerFailure(error));}
  if(!admissionIsolationRepair)return safe('INDEPENDENT_ADMISSION_ISOLATION_REPAIR_UNVERIFIED');
 }
 if(reviewTransport&&env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_PROBE_ONLY==='true')
  return safe('REVIEW_TRANSPORT_DIAGNOSTIC_ONLY_NOT_RELEASE_CAPACITY');
 const [org,name]=repo.split('/');
 const githubBase='https://api.github.com/repos/'+encodeURIComponent(org)+'/'+encodeURIComponent(name);
 const githubToken=publicCI||brokerCI?null:env.REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN;
 let brokerRead=null;
 if(brokerCI){
  if(gatewayPath!=='.github/workflows/reality-governed-openai-gateway-isolated-20261108.yml')return safe('EXISTING_GOVERNED_BROKER_WORKFLOW_NOT_REGISTERED');
  const scope={mode:'release_ci',owner_id:direction.owner_id,shift_id:direction.shift_id,
   original_work_id:direction.original_work_id,source_ref:direction.source_ref,
   continuity_root_id:direction.continuity_root_id,continuity_revision:direction.continuity_revision,
   continuity_head_sha256:direction.continuity_head_sha256,plan_fingerprint:direction.plan_fingerprint,
   ...(admission?{source_plan_id:direction.source_plan_id,source_head_sha:direction.source_head_sha,
    source_proof_sha256:direction.source_proof_sha256,source_manifest_sha256:direction.source_manifest_sha256,
    source_plan_digest_sha256:direction.source_plan_digest_sha256,admission_run_id:admissionId}:
    {qualifier_receipt_sha256:direction.qualifier_receipt_sha256}),
   ...(diagnostic?{diagnostic_only:true,diagnostic_incident_id:direction.diagnostic_incident_id,
    diagnostic_evidence_sha256:direction.diagnostic_evidence_sha256,diagnostic_run_id:discoverCI?null:diagnosticId}:{}),
   ...(diagnostic&&pinnedReviewRequested?{pinned_builder_triage_event_id:direction.pinned_builder_triage_event_id}:{}),
   ...(targetReview?{exact_target_review_artifact:reviewArtifact,target_review_run_id:admissionId}:{}),
   ...(direction.builder_failure_triage_v1===true?{
    builder_failure_triage_v1:true,builder_failure_incident_id:direction.builder_failure_incident_id,
    builder_failure_receipt_sha256:direction.builder_failure_receipt_sha256}:{}),
   release_ref:branch,release_sha:sha,lifecycle_run_id:discoverCI?null:ciId,gateway_run_id:discoverCI?null:gatewayId};
  try{
   const r=await fetchImpl(db.url.replace(/\/$/,'')+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
    method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(25000),
    headers:{apikey:db.secretKey,Authorization:'Bearer '+db.secretKey,'content-type':'application/json'},body:JSON.stringify(scope)});
   if(!r.ok)return safe('EXISTING_GOVERNED_BROKER_READBACK_BLOCKED');
   brokerRead=await r.json();
   if(brokerRead?.status!=='RELEASE_CI_BROKER_EXACT_READBACK'||brokerRead.provider_read_observed!==true||
    brokerRead.credential_values_exposed!==false||brokerRead.source_read_only!==true||
    brokerRead.installation_authorized!==false||brokerRead.original_job_completed!==false||
    brokerRead.production_changed!==false||!brokerRead.scope||
    Object.keys(scope).some(k=>k==='exact_target_review_artifact'?
     !matchesExactMaintenanceTargetArtifact(reviewArtifact,brokerRead.scope[k]):brokerRead.scope[k]!==scope[k])||
    brokerRead.lifecycle?.repository?.full_name!==repo||brokerRead.gateway?.repository?.full_name!==repo||
    ((admission||targetReview)&&brokerRead.admission?.repository?.full_name!==repo)||
    (diagnostic&&brokerRead.diagnostic?.repository?.full_name!==repo))
    return safe('EXISTING_GOVERNED_BROKER_EVIDENCE_UNVERIFIED');
   if(targetReview){
    const set=brokerRead.qualification_set;
    if(set?.release_sha!==sha||set.release_ref!==branch||set.complete!==true||
     !Number.isSafeInteger(set.workflow_count)||set.workflow_count<47||set.passed_count!==set.workflow_count)
     return safe('EXACT_TARGET_REVIEW_RELEASE_QUALIFICATION_SET_NOT_PASSED');
   }
   if(discoverCI){
    const set=brokerRead.qualification_set;
    const ids=[brokerRead.lifecycle?.id,brokerRead.gateway?.id,brokerRead.diagnostic?.id];
    if(set?.release_sha!==sha||set.release_ref!==branch||set.complete!==true||
     !Number.isSafeInteger(set.workflow_count)||set.workflow_count<44||set.passed_count!==set.workflow_count||
     ids.some(id=>!Number.isSafeInteger(id)||id<1)||new Set(ids).size!==3)
     return safe('EXACT_RELEASE_QUALIFICATION_SET_NOT_PASSED');
    [ciId,gatewayId,diagnosticId]=ids;
   }
  }catch{return safe('EXISTING_GOVERNED_BROKER_READBACK_BLOCKED')}
 }
 let publicIdentity=null;
 if(publicCI){
  try{publicIdentity=await getJson(fetchImpl,githubBase,null,'GITHUB_PUBLIC_REPOSITORY_READ')}
  catch(error){return safe('INDEPENDENT_PUBLIC_REPOSITORY_READ_UNAVAILABLE',githubFailureCheckpoint(error,canonical?direction:null,branch,sha,repo,'GITHUB_PUBLIC_REPOSITORY_READ',null))}
  if(!publicRepoMatches(publicIdentity,repo))return safe('INDEPENDENT_PUBLIC_REPOSITORY_IDENTITY_NOT_VERIFIED',
   identityFailure('GITHUB_PUBLIC_REPOSITORY_READ',publicIdentity,['repository']));
 }
 let ci;
 try{
  ci=brokerCI?brokerRead.lifecycle:await getJson(fetchImpl,
   githubBase+'/actions/runs/'+ciId,githubToken,'GITHUB_LIFECYCLE_CI_READ');
 }catch(error){
  return safe('INDEPENDENT_EXACT_GITHUB_CI_READ_UNAVAILABLE',githubFailureCheckpoint(error,canonical?direction:null,branch,sha,repo,'GITHUB_LIFECYCLE_CI_READ',ciId));
 }
 if(publicCI&&!publicRunMatches(ci,repo,publicIdentity))return safe('INDEPENDENT_PUBLIC_LIFECYCLE_REPOSITORY_IDENTITY_NOT_VERIFIED',
  identityFailure('GITHUB_LIFECYCLE_CI_READ',ci,['repository']));
 if(ci?.id!==ciId||ci.head_sha!==sha||
  ci.head_branch!==branch||
  ci.name!=='Reality Final Loop Engine lifecycle acceptance'||
  ci.path!=='.github/workflows/reality-final-loop-engine-v1-ci.yml'||
  ci.status!=='completed'||ci.conclusion!=='success'||
  !['push','pull_request'].includes(ci.event))
  return safe('INDEPENDENT_EXACT_RELEASE_CI_NOT_PASSED',identityFailure('GITHUB_LIFECYCLE_CI_READ',ci,[...(ci?.head_sha!==sha?['release_sha']:[]),...(ci?.head_branch!==branch?['release_ref']:[]),...(ci?.id!==ciId||ci?.name!=='Reality Final Loop Engine lifecycle acceptance'||ci?.path!=='.github/workflows/reality-final-loop-engine-v1-ci.yml'?['ci_identity']:[]),...(ci?.status!=='completed'||ci?.conclusion!=='success'||!['push','pull_request'].includes(ci?.event)?['ci_result']:[])]));
 let gateway=null;
 if(canonical){
  try{gateway=brokerCI?brokerRead.gateway:await getJson(fetchImpl,githubBase+'/actions/runs/'+gatewayId,githubToken,'GITHUB_GATEWAY_CI_READ')}
  catch(error){return safe('INDEPENDENT_GATEWAY_CI_READ_UNAVAILABLE',githubFailureCheckpoint(error,canonical?direction:null,branch,sha,repo,'GITHUB_GATEWAY_CI_READ',gatewayId))}
  if(publicCI&&!publicRunMatches(gateway,repo,publicIdentity))return safe('INDEPENDENT_PUBLIC_GATEWAY_REPOSITORY_IDENTITY_NOT_VERIFIED',
   identityFailure('GITHUB_GATEWAY_CI_READ',gateway,['repository']));
  if(gateway?.id!==gatewayId||gateway.head_sha!==sha||gateway.head_branch!==branch||
   gateway.name!=='Reality — Isolated governed OpenAI gateway proof'||gateway.path!==gatewayPath||
   gateway.status!=='completed'||gateway.conclusion!=='success'||!['push','pull_request'].includes(gateway.event))
   return safe('INDEPENDENT_GATEWAY_CI_NOT_PASSED',identityFailure('GITHUB_GATEWAY_CI_READ',gateway,[...(gateway?.head_sha!==sha?['release_sha']:[]),...(gateway?.head_branch!==branch?['release_ref']:[]),...(gateway?.id!==gatewayId||gateway?.name!=='Reality — Isolated governed OpenAI gateway proof'||gateway?.path!==gatewayPath?['ci_identity']:[]),...(gateway?.status!=='completed'||gateway?.conclusion!=='success'||!['push','pull_request'].includes(gateway?.event)?['ci_result']:[])]));
 }
 let admissionCI=null;
 if(canonical&&(admission||exactRecovery||preparedCI||targetReview||employeeInquiry||effectPreflight||scheduledEvidence)){
  try{admissionCI=brokerCI?brokerRead.admission:await getJson(fetchImpl,githubBase+'/actions/runs/'+admissionId,githubToken,'GITHUB_ADMISSION_CI_READ')}
  catch(error){return safe('INDEPENDENT_ADMISSION_CI_READ_UNAVAILABLE',providerFailure(error));}
  if((publicCI&&!publicRunMatches(admissionCI,repo,publicIdentity))||
   admissionCI?.repository?.full_name!==repo||admissionCI.id!==admissionId||admissionCI.head_sha!==sha||
   admissionCI.head_branch!==branch||admissionCI.name!==admissionName||admissionCI.path!==admissionPath||
   admissionCI.status!=='completed'||admissionCI.conclusion!=='success'||!['push','pull_request'].includes(admissionCI.event))
   return safe(exactRecovery?'INDEPENDENT_RECOVERY_SHARED_CONTINUITY_CI_NOT_PASSED':'INDEPENDENT_SOURCE_ADMISSION_CI_NOT_PASSED');
 }
 let inquiryJob=null;
 if(employeeInquiry||effectPreflight||scheduledEvidence){
  let jobs;
  try{jobs=await getJson(fetchImpl,githubBase+'/actions/runs/'+admissionId+'/jobs?per_page=100',
   githubToken,'GITHUB_EMPLOYEE_INQUIRY_POSTGRES_JOB_READ')}
  catch(error){return safe('INDEPENDENT_EMPLOYEE_INQUIRY_POSTGRES_JOB_READ_UNAVAILABLE',providerFailure(error));}
  const matches=Array.isArray(jobs?.jobs)?jobs.jobs.filter(job=>job?.name==='prove-recovery-ledger-postgres'):[];
  const job=matches[0];
  const steps=Array.isArray(job?.steps)?job.steps.filter(step=>
   step?.name==='Validate service-only proof recovery migration in ephemeral PostgreSQL 17'):[];
  if(matches.length!==1||!Number.isSafeInteger(job.id)||job.id<1||job.run_id!==admissionId||
   job.head_sha!==sha||job.run_attempt!==admissionCI.run_attempt||!Number.isSafeInteger(job.run_attempt)||job.run_attempt<1||
   job.status!=='completed'||job.conclusion!=='success'||
   steps.length!==1||steps[0].status!=='completed'||steps[0].conclusion!=='success')
   return safe('INDEPENDENT_EMPLOYEE_INQUIRY_POSTGRES_JOB_UNVERIFIED');
  inquiryJob=job.id;
 }
 let diagnosticCI=null;
 if(diagnostic){
  // Require the exact diagnostic receipt from the registered CI reader.
  try{diagnosticCI=brokerCI?brokerRead.diagnostic:await getJson(fetchImpl,githubBase+'/actions/runs/'+diagnosticId,githubToken,'GITHUB_DIAGNOSTIC_CI_READ')}
  catch(error){return safe('INDEPENDENT_DIAGNOSTIC_CI_READ_UNAVAILABLE',providerFailure(error));}
  if((publicCI&&!publicRunMatches(diagnosticCI,repo,publicIdentity))||
   diagnosticCI?.repository?.full_name!==repo||diagnosticCI.id!==diagnosticId||diagnosticCI.head_sha!==sha||
   diagnosticCI.head_branch!==branch||diagnosticCI.name!==admissionName||diagnosticCI.path!==admissionPath||
   diagnosticCI.status!=='completed'||diagnosticCI.conclusion!=='success'||!['push','pull_request'].includes(diagnosticCI.event))
   return safe('INDEPENDENT_DIAGNOSTIC_CI_NOT_PASSED');
 }
 let d;
 try{
  const data=await getJson(fetchImpl,
   'https://api.vercel.com/v13/deployments/'+encodeURIComponent(vercelId)+
   '?teamId='+encodeURIComponent(env.REALITY_VERIFIED_VERCEL_TEAM_ID),
   env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN,'VERCEL_CANDIDATE_READ');
  d=data?.deployment??data;
 }catch(error){
  return safe('INDEPENDENT_EXACT_VERCEL_DEPLOYMENT_READ_UNAVAILABLE',providerFailure(error));
 }
 if(d?.id!==vercelId||
  (d.project?.id??d.projectId)!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
  verifiedVercelDeploymentReadiness(d)!=='READY'||d.target==='production'||
  d.meta?.githubCommitSha!==sha||
  d.meta?.githubCommitRef!==branch||
  d.meta?.githubOrg!==org||d.meta?.githubRepo!==name)
  return safe('VERCEL_RELEASE_COMMIT_OR_PROJECT_IDENTITY_MISMATCH',identityFailure('VERCEL_CANDIDATE_READ',d,[...(d?.id!==vercelId?['deployment_id']:[]),...((d?.project?.id??d?.projectId)!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID?['project_id']:[]),...(verifiedVercelDeploymentReadiness(d)!=='READY'?['ready_state']:[]),...(d?.target==='production'?['preview_target']:[]),...(d?.meta?.githubCommitSha!==sha?['release_sha']:[]),...(d?.meta?.githubCommitRef!==branch?['release_ref']:[]),...(d?.meta?.githubOrg!==org||d?.meta?.githubRepo!==name?['repository']:[])]));
 if(employeeInquiry)return safe('EXACT_EMPLOYEE_INQUIRY_RELEASE_EVIDENCE_READ_ONLY',{
  capability_key:cap,release_sha:sha,release_ref:branch,provider_deployment_id:vercelId,
  lifecycle_run_id:ciId,gateway_run_id:gatewayId,postgres_run_id:admissionId,postgres_job_id:inquiryJob,
  original_work_id:direction.original_work_id,source_ref:direction.source_ref,
  continuity_revision:direction.continuity_revision,continuity_head_sha256:direction.continuity_head_sha256,
  independent_preview_identity_and_ci_readback_verified:true,hosted_inquiry_runtime_verified:false,
  inquiry_authorized:false,execution_authorized:false,dispatch_attempted:false,installation_authorized:false
 });
 let transport=null;
 if(reviewTransport){
  if(!canonical)return safe('CANONICAL_REVIEW_TRANSPORT_REQUIRED');
  const peerId=env.REALITY_FINAL_LOOP_REVIEW_ISOLATED_DEPLOYMENT_ID;
  const peerHost=env.REALITY_FINAL_LOOP_REVIEW_ISOLATED_HOST;
  if(!ID.test(peerId||'')||peerId===vercelId||!/^[-a-z0-9]+\.vercel\.app$/.test(peerHost||''))
   return safe('ISOLATED_REVIEW_DEPLOYMENT_NOT_PINNED');
  let peer;
  try{
   const data=await getJson(fetchImpl,'https://api.vercel.com/v13/deployments/'+encodeURIComponent(peerId)+
    '?teamId='+encodeURIComponent(env.REALITY_VERIFIED_VERCEL_TEAM_ID),env.REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN,'VERCEL_ISOLATED_PEER_READ');
   peer=data?.deployment??data;
  }catch(error){return safe('ISOLATED_REVIEW_DEPLOYMENT_READ_UNAVAILABLE',providerFailure(error))}
  if(peer?.id!==peerId||peer.url!==peerHost||verifiedVercelDeploymentReadiness(peer)!=='READY'||peer.target==='production'||
   (peer.project?.id??peer.projectId)!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
   peer.meta?.githubCommitSha!==sha||peer.meta?.githubOrg!==org||peer.meta?.githubRepo!==name)
   return safe('ISOLATED_REVIEW_DEPLOYMENT_IDENTITY_MISMATCH',identityFailure('VERCEL_ISOLATED_PEER_READ',peer,[...(peer?.id!==peerId?['deployment_id']:[]),...(peer?.url!==peerHost?['peer_host']:[]),...((peer?.project?.id??peer?.projectId)!==env.REALITY_VERIFIED_VERCEL_PROJECT_ID?['project_id']:[]),...(verifiedVercelDeploymentReadiness(peer)!=='READY'?['ready_state']:[]),...(peer?.target==='production'?['preview_target']:[]),...(peer?.meta?.githubCommitSha!==sha?['release_sha']:[]),...(peer?.meta?.githubOrg!==org||peer?.meta?.githubRepo!==name?['repository']:[])]));
  const probe=await connectExistingIsolatedChildTransport({db,env,fetchImpl});
  if(probe.ready!==true||probe.isolated_deployment_id!==peerId||probe.isolated_host!==peerHost||
   probe.canonical_deployment_id!==vercelId||probe.isolated_project_ref!==isolated||
   probe.database_contract_verified!==true||probe.probe_only!==false)
   return safe('INDEPENDENT_REVIEW_TRANSPORT_PROBE_UNVERIFIED');
  transport={isolated_deployment_id:peerId,isolated_transport_host:peerHost,
   provider_migration_status:migrationStatus,exact_runtime_database_contract_verified:true,
   independent_transport_proof_sha256:digest([vercelId,peerId,peerHost,sha,dbProject,isolated,migrationStatus,'LIVE_SERVICE_ROLE_NEGATIVE_CONTROLS'])};
 }
 const requestedTriage=direction?.builder_failure_triage_v1===true;
 const triageProof=requestedTriage&&diagnostic&&canonical&&brokerCI?
  qualifySavedBuilderTriageProof({direction,releaseSha:sha,releaseRef:branch,diagnosticCI,observation:brokerRead?.builder_failure_triage_acceptance}):null;
 if(requestedTriage&&!triageProof)return safe('INDEPENDENT_SAVED_BUILDER_TRIAGE_RELEASE_PROOF_UNAVAILABLE_NO_ACTIVATION');
 const recoveryScope=exactRecovery?await readExactRecoveryReleaseEvidence({db,dbProject,direction,fetchImpl}):null;
 if(exactRecovery&&!recoveryScope)return safe('EXACT_RECOVERY_RELEASE_LIVE_EVIDENCE_NOT_VERIFIED');
 // The existing release controller must provide independent runtime proof;
 // successfully reading a failure is not a test of the signed write path.
 if(exactRecovery&&direction.exact_runtime_database_contract_verified!==true)
  return safe('EXACT_RECOVERY_RELEASE_LIVE_RUNTIME_CONTRACT_NOT_VERIFIED');
 const pinnedReviewScope=pinnedReviewRequested?await readExactPinnedBuilderReviewScope({db,dbProject,direction,fetchImpl}):null;
 if(pinnedReviewRequested&&!pinnedReviewScope)return safe('EXACT_PINNED_REVIEW_RELEASE_EVIDENCE_UNVERIFIED');
 if(preparedCI&&direction.prepared_frozen_ci_admission?.verified_assertion_return!=null&&direction.private_corrective_retest==null)
  return safe('EXACT_SAVED_CORRECTIVE_ATTEMPT_NOT_READY_NO_REPLAY');
 const preparedRunner=preparedCI?await verifyPrivatePreparedCiRunner({db,dbProject,direction,env,fetchImpl}):null;
 if(preparedCI&&!preparedRunner)return safe('EXACT_PREPARED_CI_PRIVATE_RUNNER_ARTIFACT_NOT_VERIFIED');
 const corrective=preparedRunner?.status==='EXACT_PRIVATE_CORRECTIVE_RETEST_RUNNER_VERIFIED_READ_ONLY';
 if(preparedCI&&((direction.private_corrective_retest!=null)!==corrective))
  return safe('EXACT_PRIVATE_CORRECTIVE_RETEST_REQUIRES_DISTINCT_ONE_USE_APPROVAL');
 const retestScope=corrective?Object.fromEntries([
  'owner_id','shift_id','original_work_id','source_ref','continuity_root_id','continuity_head_sha256',
  'continuity_revision','maintenance_id','preparation_receipt_sha256','source_proof_sha256','source_head_sha',
  'frozen_test_source_sha256','target_source_blob_sha','target_source_path','independent_review_receipt_sha256',
  'retest_identity_sha256','retest_scope_sha256','retest_attempt_number','retest_model_response_id',
  'approved_runnable_commit_sha','approved_runnable_artifact_sha256','prepared_ci_sandbox_session_id',
  'prepared_ci_sandbox_name','prepared_ci_runner_proof_sha256'].map(k=>[k,preparedRunner[k]])):null;
 const providerProof=digest([repo,sha,branch,ci.id,ci.path,ci.status,ci.conclusion,d.id,d.project?.id??d.projectId,verifiedVercelDeploymentReadiness(d),d.target??null,
  ...(preparedRunner?[preparedRunner.prepared_ci_runner_proof_sha256]:[]),
  ...(targetReview?[MAINTENANCE_TARGET_REVIEW_RELEASE,reviewArtifact]:[]),
  ...(effectPreflight?[EXACT_BUSINESS_EFFECT_RELEASE,effectPins,inquiryJob]:[]),
  ...(scheduledEvidence?[EXACT_SCHEDULED_EVIDENCE_RELEASE,schedulePins,inquiryJob]:[]),
  ...(transport?[transport.isolated_deployment_id,transport.independent_transport_proof_sha256]:[]),
  ...(canonical?[gateway.id,gateway.path,gateway.status,gateway.conclusion]:[]),
  ...(admissionCI?[admissionCI.id,admissionCI.path,admissionCI.status,admissionCI.conclusion]:[]),
  ...(diagnosticCI?[diagnosticCI.id,diagnosticCI.path,diagnosticCI.status,diagnosticCI.conclusion,direction.diagnostic_incident_id,direction.diagnostic_evidence_sha256]:[]),
  ...(pinnedReviewScope?[pinnedReviewScope.pinned_builder_triage_event_id,pinnedReviewScope.pinned_builder_investigation_receipt_sha256]:[]),
  ...(currentSourceCheck?['EXACT_CURRENT_SOURCE_CHECK',direction.qualifier_receipt_sha256,direction.historical_review_receipt_sha256,
   direction.target_current_source_head_sha,direction.target_source_proof_sha256]:[]),
  ...(recoveryScope?[RECOVERY,recoveryScope.source_proof_sha256,recoveryScope.failed_recovery_evidence_sha256,direction.continuity_head_sha256,
   ...(recoveryScope.private_recovery_failure_v1?[recoveryScope.maintenance_id,recoveryScope.refinement_scope_sha256]:[])]:[]),
  ...(publicCI?['PUBLIC_ONLY',publicIdentity.id]:[])]);
 const isolationProof=digest([exact[0].project_ref,exact[0].parent_project_ref,exact[0].is_default,exact[0].status,
  exact[0].preview_project_status,dbProject,...(admissionIsolationRepair?[admissionIsolationRepair.isolated_admission_repair_proof_sha256]:[]),
  ...(checkpointContract?[checkpointContract.isolated_checkpoint_runtime_contract_sha256]:[])]);
 const art=brokerRead?.activation_artifact;
 const activationControllerHost=typeof d.url==='string'&&/^reality-[a-z0-9]+-maloney2323-5310s-projects[.]vercel[.]app$/.test(d.url)&&d.url!==direction?.scheduled_host?d.url:null;
 const activationArtifact=diagnostic&&activationControllerHost&&art?.artifact_kind==='GITHUB_CI_SOURCE_BUNDLE'&&art.release_sha===sha&&art.run_id===diagnosticId&&Number.isSafeInteger(art.artifact_id)&&art.artifact_id>0&&/^sha256:[a-f0-9]{64}$/.test(art.artifact_sha256||'')&&ID.test(direction.observed_alias_deployment_id||'')?art:null;
 const runtimeScope=canonical?Object.freeze({target_environment:'CANONICAL_BENCHMARK_PREVIEW',owner_id:direction.owner_id,
  shift_id:direction.shift_id,scheduled_alias:direction.scheduled_host,runtime_database_project_ref:dbProject,
  qualification_database_project_ref:isolated,original_work_id:direction.original_work_id,source_ref:direction.source_ref,
  ...(admission?{source_plan_id:direction.source_plan_id,source_head_sha:direction.source_head_sha,
   source_proof_sha256:direction.source_proof_sha256,source_manifest_sha256:direction.source_manifest_sha256,
   source_plan_digest_sha256:direction.source_plan_digest_sha256,admission_ci_run_id:admissionId,
   independent_admission_ci_verified:true,
   ...(env.REALITY_FINAL_LOOP_SOURCE_ADMISSION_AUTHORITY_EXTENSION_ENABLED==='true'?
    {additional_source_authority:'EXACT_SOURCE_ADMISSION_ONLY',additional_source_authority_minutes:480}:{})}:{qualifier_receipt_sha256:direction.qualifier_receipt_sha256}),
  ...(diagnostic?{diagnostic_only:true,diagnostic_incident_id:direction.diagnostic_incident_id,
   diagnostic_evidence_sha256:direction.diagnostic_evidence_sha256,diagnostic_ci_run_id:diagnosticId,
   independent_diagnostic_ci_verified:true,
   ...(triageProof?triageProof:currentSourceCheck?{current_source_verification_only_v1:true,
    historical_review_receipt_sha256:direction.historical_review_receipt_sha256,
    target_current_source_head_sha:direction.target_current_source_head_sha,
    target_source_proof_sha256:direction.target_source_proof_sha256}:{diagnostic_review_continuation_v1:true}),
   ...(pinnedReviewScope??{}),
   ...(direction.diagnostic_test_preparation_v1===true?{diagnostic_test_preparation_v1:true,diagnostic_review_receipt_sha256:direction.diagnostic_review_receipt_sha256}:{}),
   ...(activationArtifact?{activation_artifact:activationArtifact,activation_controller_host:activationControllerHost,rollback_previous_deployment_id:direction.observed_alias_deployment_id,
    rollback_previous_release_sha:direction.observed_alias_release_sha,rollback_previous_release_ref:direction.observed_alias_release_ref}:{})}:{}),
  plan_fingerprint:direction.plan_fingerprint,
  continuity_root_id:direction.continuity_root_id,continuity_head_sha256:direction.continuity_head_sha256,
  continuity_revision:direction.continuity_revision,cron_job_id:direction.cron_job_id,gateway_ci_run_id:gatewayId,
  target_deployment_id:vercelId,release_sha:sha,release_ref:branch,capability_key:cap,
  provider_release_proof_sha256:providerProof,independent_isolation_proof_sha256:isolationProof,
  runtime_same_shift_verified:true,independent_qualification_branch_verified:true,independent_gateway_ci_verified:true,
  child_execution_enabled:false,parent_delivery_enabled:false,production_changed:false,
  ...(effectPreflight?{...effectPins,business_effect_preflight_only:true,independent_business_effect_delivery_ci_verified:true,
   business_effect_delivery_ci_run_id:admissionId}:{}),
  ...(scheduledEvidence?{...schedulePins,scheduled_evidence_read_only:true,independent_scheduled_evidence_delivery_ci_verified:true,
   scheduled_evidence_delivery_ci_run_id:admissionId}:{}),
  ...(recoveryScope?{...recoveryScope,exact_runtime_database_contract_verified:true,
   independent_recovery_shared_continuity_ci_verified:true,recovery_shared_continuity_ci_run_id:admissionId}:{}),
  ...(targetReview?{maintenance_target_review_only:true,exact_target_review_artifact:reviewArtifact,
   maintenance_id:reviewArtifact.maintenance_id,installation_authorized:false,independent_target_review_continuity_ci_verified:true,
   target_review_continuity_ci_run_id:admissionId}:{}),
  ...(corrective?{...retestScope,retest_attempt_id:preparedRunner.attempt_id,
   retest_proposed_sha256:preparedRunner.proposed_sha256,assertion_review_required:true,
   isolated_frozen_ci_only:true,external_publication_authorized:false,installation_authorized:false,replay_authorized:false}
   :(preparedRunner??{})),...(transport||{}),...(admissionIsolationRepair||{})}):null;
 const candidate=Object.freeze({
  sha,branch,shift_id:env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID,
  capability_key:cap,scheduled_alias:env.REALITY_SIGNED_WORKER_STABLE_ALIAS,
  preview_only:true,provider_deployment_ready:true,
  environment:canonical?'CANONICAL_BENCHMARK_PREVIEW':'ISOLATED_PREVIEW',operating_lane:'NORMAL_SIGNED_SHIFT',
  source_staging_only:false,
  isolated_database_independently_verified:!canonical,
  ...(canonical?{runtime_scope:runtimeScope}:{}),
  owner_packet_handler_registered:true,production_changed:false
 });
 if(effectPreflight){
  if(!validExactBusinessEffectReleaseScope(runtimeScope))return safe('EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_UNVERIFIED');
  let r;
  try{r=await shiftRpc(db,'reality_check_exact_business_effect_release_scope_v1',{
   p_owner:runtimeScope.owner_id,p_shift:runtimeScope.shift_id,p_alias:runtimeScope.scheduled_alias,
   p_scope:runtimeScope
  },{fetchImpl});}catch{return safe('EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_READ_UNAVAILABLE');}
  if(r?.status!=='EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_CURRENT_READ_ONLY'||
   r.owner_id!==runtimeScope.owner_id||r.shift_id!==runtimeScope.shift_id||r.read_only!==true||
   r.release_activated!==false||r.execution_authorized!==false||r.production_changed!==false||
   !matchesWorkerReleaseAuthority(candidate,{target_environment:candidate.environment,runtime_scope:r.runtime_scope}))
   return safe('EXACT_BUSINESS_EFFECT_RELEASE_SCOPE_UNVERIFIED');
 }
 if(scheduledEvidence){
  if(!validExactScheduledEvidenceReleaseScope(runtimeScope))return safe('EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_UNVERIFIED');
  let r;
  try{r=await shiftRpc(db,'reality_check_exact_scheduled_evidence_release_scope_v1',{
   p_owner:runtimeScope.owner_id,p_shift:runtimeScope.shift_id,p_alias:runtimeScope.scheduled_alias,p_scope:runtimeScope
  },{fetchImpl});}catch{return safe('EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_READ_UNAVAILABLE');}
  if(r?.status!=='EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_CURRENT_READ_ONLY'||
   r.owner_id!==runtimeScope.owner_id||r.shift_id!==runtimeScope.shift_id||r.read_only!==true||
   r.release_activated!==false||r.execution_authorized!==false||r.production_changed!==false||
   !matchesWorkerReleaseAuthority(candidate,{target_environment:candidate.environment,runtime_scope:r.runtime_scope}))
   return safe('EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_UNVERIFIED');
 }
 const ciProof=Object.freeze({
  status:'INDEPENDENT_FROZEN_CI_PASSED',release_sha:sha,
  independently_verified:true,test_source_pinned:true,run_id:ciId
 });
 return safe(canonical?'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY':'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY',{
  candidate,ci:ciProof,
  github_ci_read_mode:ciReadMode,
  public_repository_independently_verified:publicCI,
  branch_project_ref:isolated,
  provider_migration_status:migrationStatus,
  provider_migration_workflow_passed:['FUNCTIONS_DEPLOYED','MIGRATIONS_PASSED'].includes(migrationStatus),
  ...(admissionIsolationRepair||{}),
  ...(checkpointContract||{}),
  provider_deployment_id:vercelId,
  // Hash only the stable, independently read provider identity fields. No
  // time-varying timestamp or secret can change the existing packet identity.
  provider_release_proof_sha256:providerProof,
  independent_isolation_proof_sha256:isolationProof,
  next_governed_action:'READ_EXACT_OWNER_RELEASE_APPROVAL'
 });
}

