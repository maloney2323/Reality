// Scheduled Reality worker -> exact owner-warranted corrective draft ->
// pre-existing protected Supabase GitHub broker -> isolated candidate CI.
// No browser input, no model-generated authority, no new shift, no install.
const SHA=/^[a-f0-9]{40}$/;
const BRANCH=/^reality\/[A-Za-z0-9/_-]{10,130}$/;
const validStatus=/^(?:AUTO_CORRECTIVE_|CORRECTIVE_|CANDIDATE_|ISOLATED_|NO_)[A-Z0-9_]{4,130}$/;
export async function continueRileyCorrectiveModelIntoIndependentCI({
 db,env=process.env,fetchImpl=fetch,version=1,expectedScope=null
}={}){
 if(![1,2].includes(version))
  return Object.freeze({status:'ISOLATED_CORRECTIVE_CI_PROTOCOL_VERSION_INVALID',
   original_job_completed:false,installation_authorized:false,
   production_changed:false,new_shift_started:false});
 const safe=(status)=>Object.freeze({status,original_job_completed:false,
  installation_authorized:false,production_changed:false,
  new_shift_started:false});
 if(env.VERCEL_ENV!=='preview'||!db?.strictSecrets||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    typeof db?.url!=='string'||!db.url.startsWith('https://')||
    typeof db.secretKey!=='string'||db.secretKey.length<24||
    typeof fetchImpl!=='function')
  return safe('ISOLATED_CORRECTIVE_CI_SERVICE_BOUNDARY_UNVERIFIED');
 const base_branch=String(env.VERCEL_GIT_COMMIT_REF||'');
 const base_sha=String(env.VERCEL_GIT_COMMIT_SHA||'');
 if(!BRANCH.test(base_branch)||base_branch.includes('..')||
    base_branch.includes('//')||base_branch.startsWith('reality/riley/')||
    !SHA.test(base_sha))
  return safe('ISOLATED_CORRECTIVE_CI_DEPLOYED_SOURCE_UNVERIFIED');
 if(version===2&&expectedScope===null)
  return safe('ISOLATED_CORRECTIVE_CI_EXACT_RECOVERY_SCOPE_REQUIRED');
 if(expectedScope!==null&&(!expectedScope||typeof expectedScope!=='object'||
    Object.keys(expectedScope).sort().join(',')!==(version===2?
     'attempt_id,attempt_number,model_response_id,original_work_id,owner_id,proposed_sha256,shift_id,source_commit_sha':
     'model_response_id,original_work_id,owner_id,proposed_sha256,shift_id,source_commit_sha')))
  return safe('ISOLATED_CORRECTIVE_CI_SELECTED_SCOPE_INVALID');
 if(version===2&&(!['owner_id','shift_id'].every(k=>typeof expectedScope[k]==='string'&&
    /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(expectedScope[k]))||
    !/^resp_[A-Za-z0-9_-]{4,160}$/.test(expectedScope.model_response_id||'')||
    !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(expectedScope.attempt_id||'')||
    !Number.isSafeInteger(expectedScope.attempt_number)||expectedScope.attempt_number<2||expectedScope.attempt_number>8||
    !SHA.test(expectedScope.source_commit_sha||'')||!/^sha256:[a-f0-9]{64}$/.test(expectedScope.proposed_sha256||'')||
    !/^work:[a-f0-9]{32}$/.test(expectedScope.original_work_id||'')))
  return safe('ISOLATED_CORRECTIVE_CI_SELECTED_SCOPE_INVALID');
 let res;
 try{
  res=await fetchImpl(db.url+'/functions/v1/reality-riley-auto-corrective-ci-v1',{
   method:'POST',redirect:'error',cache:'no-store',
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
    accept:'application/json','content-type':'application/json'},
   body:JSON.stringify({action:'stage_or_check',base_branch,base_sha,version,
    ...(expectedScope===null?{}:{expected_scope:expectedScope})}),
   signal:AbortSignal.timeout(28000)
  });
 }catch{return safe('ISOLATED_CORRECTIVE_CI_BROKER_EFFECT_UNVERIFIED')}
 const r=await res.json().catch(()=>null);
 if(!r||Array.isArray(r)||typeof r!=='object'||
    r.original_job_completed!==false||
    r.installation_authorized!==false||r.production_changed!==false||
    typeof r.status!=='string'||!validStatus.test(r.status))
  return safe('ISOLATED_CORRECTIVE_CI_PROVIDER_READBACK_UNVERIFIED');
 const terminal=['CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED',
  'CORRECTIVE_CI_REJECTED_ORIGINAL_REMAINS_OPEN'].includes(r.status);
 if(terminal&&(!res.ok||r.independent_ci_verified!==true||
    typeof r.candidate_commit_sha!=='string'||!SHA.test(r.candidate_commit_sha)))
  return safe('ISOLATED_CORRECTIVE_CI_INDEPENDENT_PROOF_INVALID');
 if(!res.ok)return safe(r.status);
 // A no-candidate result may be unscoped, but cannot carry positive proof.
 if(version===2&&r.status.startsWith('NO_')&&r.independent_ci_verified===true)
  return safe('ISOLATED_CORRECTIVE_CI_INDEPENDENT_PROOF_INVALID');
 if(expectedScope!==null&&!r.status.startsWith('NO_')&&
    (r.original_work_id!==expectedScope.original_work_id||
     version===2&&['attempt_id','attempt_number','owner_id','shift_id',
      'source_commit_sha','proposed_sha256','model_response_id'].some(k=>r[k]!==expectedScope[k])))
  return safe('ISOLATED_CORRECTIVE_CI_SELECTED_SCOPE_READBACK_MISMATCH');
 if(version===2&&r.attempt_id!=null&&
   (!/^[a-f0-9-]{36}$/.test(r.attempt_id)||
    !Number.isSafeInteger(r.attempt_number)||
    r.attempt_number<2||r.attempt_number>8))
  return safe('ISOLATED_CORRECTIVE_CI_RECOVERY_ATTEMPT_ID_INVALID');
 if(r.independent_ci_verified===true&&(!terminal||
    !/^work:[a-f0-9]{32}$/.test(r.original_work_id||'')||
    !/^https:\/\/github\.com\/maloney2323\/Reality\/actions\/runs\/[1-9]\d*$/.test(
      r.independent_run_url||'')))
  return safe('ISOLATED_CORRECTIVE_CI_INDEPENDENT_PROOF_INVALID');
 return Object.freeze({...r,new_shift_started:false,
  original_job_completed:false,installation_authorized:false,
  production_changed:false});
}
