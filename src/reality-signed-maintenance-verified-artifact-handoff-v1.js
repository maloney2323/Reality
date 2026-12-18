import {exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact,exactMaintenanceArtifactCiScope}
 from '../supabase/functions/_shared/reality-exact-maintenance-target-artifact-v1.mjs';
// Reality's EXISTING signed worker advances independently tested source into
// an exact reviewable artifact in the same shift, not a new AI coordinator.
// Provider-backed broker reads the existing GitHub run + source; database
// protects owner/shift identity. This stage cannot authorize installation.
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const fail=x=>{throw Error('SIGNED_REPAIR_ARTIFACT_'+x)};
const hold=(status,extra={})=>Object.freeze({
 status,...extra,verified_repair_artifact:false,
 installation_authorized:false,repair_installed:false,
 original_job_completed:false,production_changed:false,new_shift_started:false
});
export async function reconcileSignedVerifiedMaintenanceArtifact({
 db,env=process.env,shiftId,workerRunId,expectedCi=null,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
  db.url!=='https://'+db.project+'.supabase.co'||
  typeof db.secretKey!=='string'||db.secretKey.length<24||
  !UUID.test(shiftId||'')||!UUID.test(workerRunId||'')||
  !SHA.test(env.VERCEL_GIT_COMMIT_SHA||'')||
  typeof fetchImpl!=='function')
  fail('EXACT_SIGNED_EXISTING_WORKER_REQUIRED');
 const exact=exactMaintenanceArtifactCiScope(expectedCi);
 if((expectedCi!==null||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW')&&
  (!exact||exact.shift_id!==shiftId))return hold('EXACT_MAINTENANCE_ARTIFACT_CI_SCOPE_REQUIRED');
 let r;
 try{
  r=await fetchImpl(db.url+
   '/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
    method:'POST',cache:'no-store',redirect:'error',
    signal:AbortSignal.timeout(27000),
    headers:{apikey:db.secretKey,
     authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
    body:JSON.stringify({mode:'artifact',shift_id:shiftId,
     worker_run_id:workerRunId,release_sha:env.VERCEL_GIT_COMMIT_SHA,...(exact?{expected_ci:exact}:{})})
   });
 }catch{
  return hold('VERIFIED_MAINTENANCE_ARTIFACT_PROVIDER_UNAVAILABLE');
 }
 if(!r?.ok)return hold('VERIFIED_MAINTENANCE_ARTIFACT_BROKER_UNVERIFIED');
 const d=await r.json().catch(()=>null);
 if(!d||Array.isArray(d)||d.ok!==true||
  d.source_read_only!==true||d.model_generated!==false||
  d.repair_executed!==false||d.original_job_completed!==false||
  d.installation_authorized!==false||d.production_changed!==false||
  d.new_shift_started!==false)
  fail('ARTIFACT_BROKER_AUTHORITY_UNTRUSTED');
 if(['NO_SIGNED_MAINTENANCE_ARTIFACT_WORKER_SCOPE',
  'NO_UNRECONCILED_VERIFIED_MAINTENANCE_ARTIFACT',
  'NO_PINNED_MAINTENANCE_ARTIFACT_CI_YET',
  'ARTIFACT_PINNED_CI_STEPS_MISSING',
  'NO_PINNED_VERIFIED_REPAIR_ARTIFACT_MATCHED_CASE','EXACT_MAINTENANCE_ARTIFACT_CI_SCOPE_MISMATCH'].includes(d.status))
  return hold(d.status);
 if(d.status!=='EXACT_MAINTENANCE_SOURCE_REPAIR_ARTIFACT_RECORDED'||
  (exact&&Object.entries(exact).some(([key,value])=>d[key]!==value))||
  d.shift_id!==shiftId||!UUID.test(d.owner_id||'')||
  !UUID.test(d.maintenance_id||'')||
  !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(d.source_ref||'')||
  d.candidate_commit_sha!==env.VERCEL_GIT_COMMIT_SHA||
  !SHA.test(d.source_blob_sha||'')||
  !HASH.test(d.review_receipt_sha256||'')||
  !HASH.test(d.case_ci_receipt_sha256||'')||
  !HASH.test(d.github_artifact_digest||'')||
  !Number.isSafeInteger(d.github_run_id)||d.github_run_id<1||
  !Number.isSafeInteger(d.github_artifact_id)||d.github_artifact_id<1||
  d.exact_artifact_review_verified!==true||
  d.owner_approval_ready!==false||
  d.install_target_verified!==false||
  d.repair_installed!==false)
  fail('EXACT_SIGNED_VERIFIED_REPAIR_ARTIFACT_INVALID');
 return Object.freeze({
  status:d.status,shift_id:shiftId,
  maintenance_id:d.maintenance_id,source_ref:d.source_ref,
  candidate_commit_sha:d.candidate_commit_sha,
  source_blob_sha:d.source_blob_sha,
  github_run_id:d.github_run_id,
  github_artifact_id:d.github_artifact_id,
  github_artifact_digest:d.github_artifact_digest,
  independent_case_ci_receipt_sha256:d.case_ci_receipt_sha256,
  review_receipt_sha256:d.review_receipt_sha256,
  verified_repair_artifact:true,
  owner_approval_ready:false,install_target_verified:false,
  installation_authorized:false,repair_installed:false,
  original_job_completed:false,production_changed:false,
  new_shift_started:false,
  next_action:'INDEPENDENT_INSTALL_TARGET_AND_OWNER_APPROVAL_REVIEW_REQUIRED'
 });
}


// Existing signed worker delegates EXACT GitHub target/rollback inspection
// to Reality's ALREADY credentialed, source-read-only Supabase broker. This
// avoids copying a production GitHub secret into an isolated Vercel preview.
// Only the existing owner/shift ledger can grant this readback and persist it.
export async function independentlyReviewSignedMaintenanceInstallTarget({
 db,env=process.env,shiftId,workerRunId,expectedArtifact=null,fetchImpl=fetch
}={}){
 const safe=(status,extra={})=>Object.freeze({
  status,...extra,install_target_verified:false,owner_approval_ready:false,
  installation_authorized:false,repair_installed:false,
  original_job_completed:false,production_changed:false,new_shift_started:false
 });
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
  db.url!=='https://'+db.project+'.supabase.co'||
  typeof db.secretKey!=='string'||db.secretKey.length<25||
  !UUID.test(shiftId||'')||!UUID.test(workerRunId||'')||
  !SHA.test(env.VERCEL_GIT_COMMIT_SHA||'')||
  typeof fetchImpl!=='function')
  fail('INSTALL_TARGET_SIGNED_OWNER_SCOPE_REQUIRED');
 const exact=exactMaintenanceTargetArtifact(expectedArtifact);
 if((expectedArtifact!==null||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW')&&
  (!exact||exact.shift_id!==shiftId))
  return safe('EXACT_MAINTENANCE_TARGET_ARTIFACT_REQUIRED_NO_REPLAY');
 let response;
 try{
  response=await fetchImpl(db.url+
   '/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
    method:'POST',cache:'no-store',redirect:'error',
    signal:AbortSignal.timeout(27000),
    headers:{apikey:db.secretKey,
     authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
    body:JSON.stringify({mode:'target',shift_id:shiftId,
     worker_run_id:workerRunId,release_sha:env.VERCEL_GIT_COMMIT_SHA,...(exact?{expected_artifact:exact}:{})})
   });
 }catch{return safe('SIGNED_MAINTENANCE_TARGET_PROVIDER_UNAVAILABLE')}
 if(!response?.ok)return safe('SIGNED_MAINTENANCE_TARGET_BROKER_UNVERIFIED');
 const r=await response.json().catch(()=>null);
 if(!r||Array.isArray(r)||r.ok!==true||
  r.source_read_only!==true||r.model_generated!==false||
  r.independent_frozen_red_verified!==false||
  r.independent_ci_verified!==false||
  r.installation_authorized!==false||r.repair_executed!==false||
  r.original_job_completed!==false||r.production_changed!==false||
  r.new_shift_started!==false)
  fail('INSTALL_TARGET_BROKER_AUTHORITY_INVALID');
 if(['NO_SIGNED_MAINTENANCE_INSTALL_TARGET_REVIEW_DUE',
  'SIGNED_MAINTENANCE_INSTALL_TARGET_SOURCE_DRIFT_REQUALIFICATION_REQUIRED',
  'SIGNED_MAINTENANCE_INSTALL_TARGET_PROVIDER_PROOF_UNAVAILABLE',
  'EXACT_MAINTENANCE_TARGET_ARTIFACT_SCOPE_MISMATCH_NO_REPLAY'].includes(r.status))
  return safe(r.status,{maintenance_id:r.maintenance_id||null});
 if(r.status!=='EXACT_SIGNED_MAINTENANCE_INSTALL_TARGET_INDEPENDENTLY_REVIEWED'||
  (exact&&!matchesExactMaintenanceTargetArtifact(exact,r))||
  r.shift_id!==shiftId||!UUID.test(r.maintenance_id||'')||
  !UUID.test(r.owner_id||'')||
  !SHA.test(r.candidate_commit_sha||'')||
  !SHA.test(r.candidate_source_blob_sha||'')||
  r.target_branch!=='reality/chat-direct-work-handoff-20261115'||
  !SHA.test(r.target_head_sha||'')||
  !SHA.test(r.target_existing_blob_sha||'')||
  !HASH.test(r.target_review_receipt_sha256||'')||
  r.owner_approval_ready!==false||r.installation_authorized!==false||
  r.repair_installed!==false||r.original_job_completed!==false||
  r.production_changed!==false||r.new_shift_started!==false)
  fail('INSTALL_TARGET_SIGNED_RECEIPT_INVALID');
 return Object.freeze({...r,install_target_verified:true,
  owner_approval_ready:false,installation_authorized:false,
  repair_installed:false,original_job_completed:false,
  production_changed:false,new_shift_started:false});
}
