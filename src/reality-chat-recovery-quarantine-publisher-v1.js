// Existing signed worker -> service-only protected broker staging of an
// untrusted, model-generated recovery candidate. One-shot, isolated PR only.
// The trigger, candidate, original and authority are selected in the database;
// no user/client/model may supply a GitHub write or installation scope.
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/;
const BRANCH=/^(?:repair|reality)\/[A-Za-z0-9/_-]{10,160}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const safe=(status,extra={})=>Object.freeze({
 status,source_installed:false,independent_ci_verified:false,
 feature_acceptance_verified:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,
 new_shift_started:false,...extra
});
export async function stageNextSignedChatRecoveryQuarantine({
 db,env=process.env,fetchImpl=fetch,expectedSignedWake=null,workerRunId=null
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
  db.url!=='https://'+db.project+'.supabase.co'||
  typeof db.secretKey!=='string'||db.secretKey.length<24||
  !SHA.test(env.VERCEL_GIT_COMMIT_SHA||'')||
  !BRANCH.test(env.VERCEL_GIT_COMMIT_REF||'')||
  env.VERCEL_GIT_COMMIT_REF.includes('..')||
  env.VERCEL_GIT_COMMIT_REF.includes('//')||
  env.VERCEL_GIT_COMMIT_REF.startsWith('reality/chat-recovery/')||
  env.VERCEL_GIT_COMMIT_REF.startsWith('reality/chat-development/')||
  env.VERCEL_GIT_COMMIT_REF.startsWith('reality/riley/')||
  typeof fetchImpl!=='function')
  return safe('SIGNED_RECOVERY_QUARANTINE_PREVIEW_BOUNDARY_UNVERIFIED');
 const canonical=env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY==='CANONICAL_BENCHMARK_PREVIEW';
 if((canonical&&!expectedSignedWake)||(expectedSignedWake&&(!canonical||!UUID.test(expectedSignedWake.event_id||'')||
  !UUID.test(expectedSignedWake.lease_id||'')||!UUID.test(workerRunId||'')||
  expectedSignedWake.release_sha!==env.VERCEL_GIT_COMMIT_SHA)))
  return safe('EXACT_SIGNED_QUARANTINE_WAKE_REQUIRED');
 let response,result;
 try{
  response=await fetchImpl(db.url+
   '/functions/v1/reality-chat-recovery-quarantine-broker-v1',{
   method:'POST',cache:'no-store',redirect:'error',
   signal:AbortSignal.timeout(45000),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
    accept:'application/json','content-type':'application/json'},
   body:JSON.stringify({action:expectedSignedWake?'stage_exact_signed_chat_recovery_quarantine':'stage_signed_chat_recovery_quarantine',
    base_branch:env.VERCEL_GIT_COMMIT_REF,base_sha:env.VERCEL_GIT_COMMIT_SHA,
    ...(expectedSignedWake?{event_id:expectedSignedWake.event_id,lease_id:expectedSignedWake.lease_id,worker_run_id:workerRunId}:{})})
  });
  result=await response.json();
 }catch{return safe('SIGNED_RECOVERY_QUARANTINE_EFFECT_UNVERIFIED_NO_REPLAY')}
 if(!result||Array.isArray(result)||typeof result!=='object'||
    typeof result.status!=='string'||
    !/^[A-Z][A-Z0-9_]{8,130}$/.test(result.status)||
    result.source_installed!==false||
    result.feature_acceptance_verified!==false||
    result.independent_ci_verified!==false||
    result.installation_authorized!==false||
    result.original_job_completed!==false||
    result.production_changed!==false||
    result.new_shift_started!==false)
  return safe('SIGNED_RECOVERY_QUARANTINE_RESPONSE_UNTRUSTED');
 if(!response.ok)
  return safe('SIGNED_RECOVERY_QUARANTINE_SERVICE_OR_PROVIDER_UNVERIFIED');
 if(result.status==='SIGNED_CHAT_RECOVERY_QUARANTINE_PROVIDER_RECEIPTED'){
  if(!WORK.test(result.original_work_id||'')||
     !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(
       result.trigger_id||'')||
     !HASH.test(result.quarantine_receipt_sha256||'')||
     !SHA.test(result.artifact_commit_sha||'')||
     !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(
      result.pr_url||'')||
     result.provider_readback_verified!==true)
    return safe('SIGNED_RECOVERY_QUARANTINE_PROVIDER_PROOF_UNTRUSTED');
  if(expectedSignedWake&&(result.wake_event_id!==expectedSignedWake.event_id||result.durable_quarantine_receipt_reobserved!==true))
   return safe('EXACT_QUARANTINE_RECEIPT_UNVERIFIED_NO_REPLAY');
  return safe(result.status,{
   ...(expectedSignedWake?{wake_event_id:result.wake_event_id,durable_quarantine_receipt_reobserved:true}:{}),
   original_work_id:result.original_work_id,trigger_id:result.trigger_id,
   quarantine_receipt_sha256:result.quarantine_receipt_sha256,
   artifact_commit_sha:result.artifact_commit_sha,
   pr_url:result.pr_url,provider_readback_verified:true
  });
 }
 if(['RECOVERY_FENCED_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY',
     'RECOVERY_GITHUB_BRANCH_EFFECT_UNKNOWN_NO_REPLAY'].includes(result.status)){
  const diagnostic=result.broker_read_only_diagnosis;
  const allowed=[
   'GITHUB_BROKER_PUSH_PERMISSION_MISSING',
   'GITHUB_REF_NOT_OBSERVED_PUSH_PERMISSION_PRESENT',
   'GITHUB_REF_NOT_OBSERVED_PERMISSION_UNKNOWN',
   'GITHUB_REF_PRESENT_ARTIFACT_NOT_VERIFIED',
   'GITHUB_READBACK_NOT_VERIFIED',
   'GITHUB_BRANCH_CREATE_PROVIDER_AUTH_REJECTED',
   'GITHUB_BRANCH_CREATE_REF_CONFLICT_UNVERIFIED',
   'GITHUB_BRANCH_CREATE_EFFECT_UNKNOWN'
  ];
  if(allowed.includes(diagnostic)&&
   (result.provider_ref_http_status===undefined||result.provider_ref_http_status===null||
    (Number.isInteger(result.provider_ref_http_status)&&
     result.provider_ref_http_status>=100&&result.provider_ref_http_status<=599))&&
   (result.provider_write_http_status===undefined||result.provider_write_http_status===null||
    (Number.isInteger(result.provider_write_http_status)&&
     result.provider_write_http_status>=100&&result.provider_write_http_status<=599))&&
   [true,false,null,undefined].includes(result.broker_push_permission_verified)&&
   (result.status!=='RECOVERY_GITHUB_BRANCH_EFFECT_UNKNOWN_NO_REPLAY'||
     (Number.isInteger(result.provider_write_http_status)&&
      result.provider_write_http_status>=100&&result.provider_write_http_status<=599))&&
   result.provider_effect_settled===false&&result.write_replay_authorized===false){
   const evidence=result.broker_credential_readback;
   const verifiedEvidence=evidence&&
    result.status==='RECOVERY_FENCED_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY'&&
    evidence.schema==='reality-broker-read-only-credential-provenance-v1'&&
    evidence.repository==='maloney2323/Reality'&&
    ['USER_ACCESS_TOKEN','GITHUB_APP_INSTALLATION_TOKEN',
      'TOKEN_ACTOR_NOT_INDEPENDENTLY_RESOLVED'].includes(evidence.credential_kind)&&
    (evidence.github_actor_login===null||
      (typeof evidence.github_actor_login==='string'&&
      /^[A-Za-z0-9-]{1,39}$/.test(evidence.github_actor_login)))&&
    (evidence.github_actor_user_http_status===null||
      Number.isInteger(evidence.github_actor_user_http_status))&&
    (evidence.installation_repository_http_status===null||
      Number.isInteger(evidence.installation_repository_http_status))&&
    typeof evidence.installation_repository_access_verified==='boolean'&&
    typeof evidence.classic_repo_scope_observed==='boolean'&&
    typeof evidence.oauth_scopes_header_available==='boolean'&&
    (evidence.rulesets_read_http_status===null||
      Number.isInteger(evidence.rulesets_read_http_status))&&
    (evidence.ruleset_count===null||
      (Number.isInteger(evidence.ruleset_count)&&
       evidence.ruleset_count>=0&&evidence.ruleset_count<=1000))&&
    evidence.contents_write_effectively_tested===false&&
    evidence.exact_ref_write_authorized===false&&
    evidence.provider_effect_replayed===false&&
    evidence.action==='VERIFY_EXACT_BROKER_CONTENTS_WRITE_OR_REQUEST_OWNER_PROVIDER_CORRECTION';
   return safe(result.status,{
    broker_read_only_diagnosis:diagnostic,
    provider_ref_http_status:result.provider_ref_http_status??null,
    provider_write_http_status:result.provider_write_http_status??null,
    broker_push_permission_verified:result.broker_push_permission_verified??null,
    broker_credential_readback:verifiedEvidence?evidence:null,
    provider_effect_settled:false,write_replay_authorized:false
   });
  }
 }
 return safe(result.status);
}
