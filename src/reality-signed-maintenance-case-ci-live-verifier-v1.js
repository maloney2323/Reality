import {createHash} from 'node:crypto';
// Actual signed shift worker -> existing Supabase GitHub credential broker.
// The broker independently rechecks GitHub's pinned red/green Actions job,
// frozen source, registered work scope and artifact before a DB test receipt
// can advance. No new job/shift, model-authored proof, install or settlement.
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/;
const ORIGINAL=/^work:[a-f0-9]{32}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const error=x=>{throw Error('SIGNED_CASE_CI_LIVE_'+x)};
const safe=(status,extra={})=>Object.freeze({
 status,...extra,case_specific_frozen_red_attested:false,
 code_regression_green_verified:false,repair_installed:false,
 original_job_completed:false,installation_authorized:false,
 production_changed:false,new_shift_started:false
});
export const EXACT_PREPARED_CI_ADMISSION_ACTION='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
// This is an exact, read-only hold from the independently checked qualifier.
// It is never a dispatch grant, provider observation, RED or GREEN receipt.
export function projectExactPreparedCaseCiAdmissionHold(proof,scope){
 if(!proof||!scope||proof.status!=='EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED'||
  proof.next_qualified_action!==EXACT_PREPARED_CI_ADMISSION_ACTION||
  !UUID.test(proof.maintenance_id||'')||!UUID.test(proof.owner_id||'')||!UUID.test(proof.shift_id||'')||
  !UUID.test(proof.continuity_root_id||'')||!ORIGINAL.test(proof.original_work_id||'')||
  !UUID.test(proof.preparation_event_id||'')||!UUID.test(proof.preparation_worker_run_id||'')||
  !SHA.test(proof.source_head_sha||'')||!HASH.test(proof.preparation_receipt_sha256||'')||
  typeof proof.frozen_test_source_sha256!=='string'||!HASH.test(proof.frozen_test_source_sha256)||
  typeof proof.target_source_blob_sha!=='string'||!SHA.test(proof.target_source_blob_sha)||
  typeof proof.target_source_path!=='string'||
  !/^src\/[A-Za-z0-9_./-]+[.]js$/.test(proof.target_source_path||'')||
  proof.target_source_path.includes('..')||
  !HASH.test(proof.source_proof_sha256||'')||!HASH.test(proof.continuity_head_sha256||'')||
  !Number.isSafeInteger(proof.continuity_revision)||proof.continuity_revision<1||
  ['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
   'continuity_head_sha256','continuity_revision','source_proof_sha256'].some(k=>proof[k]!==scope[k])||
  proof.read_only!==true||['independent_admission_verified','ci_provider_dispatch_authorized',
   'historical_dispatch_permitted','independent_ci_verified','execution_authorized','replay_authorized',
   'external_publication_authorized','installation_authorized','original_job_completed',
   'production_changed'].some(k=>proof[k]!==false))return null;
 const fields=['status','next_qualified_action','owner_id','shift_id','maintenance_id','original_work_id',
  'source_ref','source_head_sha','source_proof_sha256','continuity_root_id','continuity_head_sha256',
  'continuity_revision','preparation_event_id','preparation_worker_run_id','preparation_receipt_sha256',
  'frozen_test_source_sha256','target_source_path','target_source_blob_sha',
  'read_only','independent_admission_verified','ci_provider_dispatch_authorized','historical_dispatch_permitted',
  'independent_ci_verified','execution_authorized','replay_authorized','external_publication_authorized',
  'installation_authorized','original_job_completed','production_changed'];
 const returned=proof.verified_assertion_return;
 if(Object.hasOwn(proof,'verified_assertion_return')){
  // Accept only the independently verified closed Ledger result for this
  // exact preparation. There is no CI, installation or original authority.
  const next=returned?.asserted_outcome==='REVIEWED_ASSERTION_REPRODUCED'?
   'QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY':returned?.asserted_outcome==='REVIEWED_ASSERTION_PASSED'?
   'VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW':null;
  const identity=['owner_id','shift_id','original_work_id','source_ref','continuity_head_sha256',
   'continuity_revision','preparation_receipt_sha256','frozen_test_source_sha256'];
  const denied=['execution_authorized','installation_authorized','replay_authorized','original_job_completed','production_changed'];
  if(!next||returned?.status!=='EXACT_PRIVATE_CI_ASSERTION_RETURN_VERIFIED_FOR_QUALIFICATION'||
   returned.next_qualified_action!==next||returned.read_only!==true||
   !UUID.test(returned.approval_request_id||'')||!HASH.test(returned.assertion_receipt_sha256||'')||
   identity.some(k=>returned[k]!==proof[k])||denied.some(k=>returned[k]!==false))return null;
  const typedAttempt=Object.hasOwn(returned,'corrective_retest')||Object.hasOwn(returned,'execution_identity_sha256');
  if(typedAttempt&&(typeof returned.corrective_retest!=='boolean'||!HASH.test(returned.execution_identity_sha256||'')||
   returned.corrective_retest===(returned.execution_identity_sha256===proof.preparation_receipt_sha256)))return null;
  const exact=Object.freeze(Object.fromEntries([...identity,...denied,'status','read_only','next_qualified_action',
   'asserted_outcome','approval_request_id','assertion_receipt_sha256',
   ...(typedAttempt?['corrective_retest','execution_identity_sha256']:[])].map(k=>[k,returned[k]])));
  return Object.freeze({...Object.fromEntries(fields.map(k=>[k,proof[k]])),verified_assertion_return:exact});
 }
 return Object.freeze(Object.fromEntries(fields.map(k=>[k,proof[k]])));
}
// A resume signal is a routing hint, not a warrant or proof. The broker
// independently re-reads the exact signal and current signed maintenance scope.
export function selectSignedCaseCiResumeEvent(shadow,shiftId){
 if(shadow?.status!=='FINAL_LOOP_EVENT_SUBSCRIPTIONS_AND_SIGNAL_TRACE_READ_ONLY'||
    shadow.shift_id!==shiftId||shadow.execution_authorized!==false||
    !Array.isArray(shadow.events)||!Array.isArray(shadow.subscriptions))return null;
 const matches=shadow.events.filter(e=>
  UUID.test(e?.event_id||'')&&e.event_state==='SHADOW_PENDING'&&
  e.source_current===true&&e.would_resume_suspended_obligation===true&&
  ['QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT'].includes(e.event_kind)&&
  HASH.test(e.source_receipt_sha256||'')&&
  shadow.subscriptions.some(s=>s.original_work_id===e.original_work_id&&
   s.source_ref===e.source_ref&&s.continuity_revision===e.continuity_revision&&
   s.condition_kind===e.event_kind&&
   s.next_qualified_action==='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'));
 return matches.length===1?Object.freeze({event_id:matches[0].event_id,
  source_ref:matches[0].source_ref,original_work_id:matches[0].original_work_id}):null;
}
export async function continueSignedMaintenanceCaseCiVerification({
 db,env=process.env,shiftId,workerRunId,resumeEvent=null,fetchImpl=fetch
}={}){
 if(env.VERCEL_ENV!=='preview'||db?.strictSecrets!==true||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
  typeof db.url!=='string'||
  db.url!=='https://'+db.project+'.supabase.co'||
  typeof db.secretKey!=='string'||db.secretKey.length<24||
  !UUID.test(shiftId||'')||!UUID.test(workerRunId||'')||
  !SHA.test(env.VERCEL_GIT_COMMIT_SHA||'')||
  typeof fetchImpl!=='function')
  error('EXACT_EXISTING_SIGNED_SHIFT_WORKER_REQUIRED');
 if(resumeEvent!==null&&(!UUID.test(resumeEvent.event_id||'')||!ORIGINAL.test(resumeEvent.original_work_id||'')||
  !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(resumeEvent.source_ref||'')))
  error('EXACT_RESUME_EVENT_REQUIRED');
 let response;
 try{
  response=await fetchImpl(
   db.url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
    method:'POST',cache:'no-store',redirect:'error',
    signal:AbortSignal.timeout(27000),
    headers:{apikey:db.secretKey,
     authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
    body:JSON.stringify({mode:'case_ci',shift_id:shiftId,
     worker_run_id:workerRunId,release_sha:env.VERCEL_GIT_COMMIT_SHA,
     ...(resumeEvent?{resume_event_id:resumeEvent.event_id}:{})})
   });
 }catch{
  return safe('EXACT_SIGNED_CASE_CI_BROKER_TRANSPORT_UNVERIFIED');
 }
 if(!response?.ok)
  return safe('EXACT_SIGNED_CASE_CI_BROKER_PROOF_UNAVAILABLE');
 const r=await response.json().catch(()=>null);
 if(!r||Array.isArray(r)||r.ok!==true||
  r.source_read_only!==true||
  r.model_generated!==false||
  r.independent_frozen_red_verified!==false||
  r.repair_executed!==false||
  r.original_job_completed!==false||
  r.installation_authorized!==false||
  r.production_changed!==false||
  r.new_shift_started!==false)
  error('CASE_CI_SIGNED_BROKER_RESULT_INVALID');
 if([
  'NO_CURRENT_SIGNED_MAINTENANCE_CASE_CI_REVIEW_WARRANT',
  'NO_UNREVIEWED_SIGNED_MAINTENANCE_CASE_CI_SCOPE',
  'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET',
  'NO_MATCHING_FROZEN_SOURCE_CASE_OR_PINNED_ARTIFACT',
  'NO_CURRENT_EXACT_CASE_CI_RESUME_EVENT'
 ].includes(r.status)&&r.case_specific_frozen_red_attested!==true)
  return safe(r.status,{reviewed_count:r.reviewed_count??0});
 if(r.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'||
  r.shift_id!==shiftId||!UUID.test(r.maintenance_id||'')||
  (resumeEvent!==null&&(r.resume_event_id!==resumeEvent.event_id||r.source_ref!==resumeEvent.source_ref||
   r.original_work_id!==resumeEvent.original_work_id))||
  !Number.isSafeInteger(r.github_run_id)||r.github_run_id<1||
  !HASH.test(r.case_specific_ci_receipt_sha256||'')||
  r.case_specific_frozen_red_attested!==true||
  r.code_regression_green_verified!==true||
  r.repair_installed!==undefined&&r.repair_installed!==false)
  error('EXACT_MAINTENANCE_INDEPENDENT_FROZEN_RECEIPT_INVALID');
 return Object.freeze({
  status:r.status,shift_id:shiftId,maintenance_id:r.maintenance_id,
  ...(resumeEvent?{resume_event_id:r.resume_event_id,source_ref:r.source_ref,original_work_id:r.original_work_id}:{}),
  github_run_id:r.github_run_id,
  case_specific_ci_receipt_sha256:r.case_specific_ci_receipt_sha256,
  case_specific_frozen_red_attested:true,
  code_regression_green_verified:true,
  original_customer_work_completed:false,
  repair_installed:false,repair_executed:false,
  original_job_completed:false,installation_authorized:false,
  production_changed:false,new_shift_started:false,
  next_action:'EXACT_SOURCE_PATCH_INDEPENDENT_REPAIR_AND_INSTALL_REVIEW_REQUIRED'
 });
}

// Exact event handoff from the existing Continuity trigger. This does not
// choose work and never invokes the broker without a matching one-use claim.
export async function verifyClaimedMaintenanceCaseCi({
 db,env=process.env,delivery,claim,wake,workerRunId,trigger,fetchImpl=fetch
}={}){
 const event=trigger?.resume_event;
 if(trigger?.status==='FINAL_LOOP_GOVERNED_TRIGGER_EXACT_PREPARED_CI_ADMISSION_REQUIRED'&&
  trigger.next_action===EXACT_PREPARED_CI_ADMISSION_ACTION&&trigger.dispatch_permitted===false&&
  trigger.execution_authorized_by_trigger===false)
  return safe('EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED',{
   next_action:EXACT_PREPARED_CI_ADMISSION_ACTION,replay_authorized:false});
 if(env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
    delivery?.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
    !UUID.test(delivery.event_id||'')||!UUID.test(workerRunId||'')||
    claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||
    claim.event_id!==delivery.event_id||claim.worker_run_id!==workerRunId||
    claim.shift_id!==delivery.shift_id||claim.execution_authorized!==false||
    claim.original_job_completed!==false||claim.production_changed!==false||
    claim.parent_continuation_stage!=null||claim.ledger_return_only!==false||
    claim.investigation_only!==false||claim.independent_review_only!==false||
    claim.terminal_technical_evidence_only!==false||
    wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||
    wake.shift_id!==claim.shift_id||wake.installation_authorized!==false||
    trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'||
    trigger.next_action!=='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC'||
    trigger.owner_id!==delivery.owner_id||trigger.shift_id!==claim.shift_id||
    trigger.event_id!==claim.event_id||trigger.dispatch_permitted!==true||
    trigger.execution_authorized_by_trigger!==false||
    event?.event_id!==claim.event_id||event.source_ref!==trigger.source_ref||
    event.original_work_id!==trigger.original_work_id||!ORIGINAL.test(event.original_work_id||''))
  return safe('EXACT_SIGNED_CASE_CI_DISPATCH_SCOPE_UNVERIFIED');
 return continueSignedMaintenanceCaseCiVerification({
  db,env,shiftId:claim.shift_id,workerRunId,resumeEvent:event,fetchImpl
 });
}

// Read the exact private command from the provider with reader credentials.
// This is process-outcome evidence only. Universe still requires a canonical
// Continuity return before acting, including when this process exits nonzero.
export async function readPreparedPrivateCiCommandOutcome({
 db,direction,requestId,env=process.env,fetchImpl=fetch,
 readPin,verifyRunner,openSandbox,waitForCompletion=false
}={}){
 const hold=status=>safe(status,{independent_ci_verified:false,execution_authorized:false,replay_authorized:false});
 const h=direction?.prepared_frozen_ci_admission;
 const secret=env.REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN;
 const dispatchSecret=env.REALITY_EXACT_PREPARED_CI_SANDBOX_DISPATCH_TOKEN;
 const stageSecret=env.REALITY_EXACT_PREPARED_CI_SANDBOX_STAGE_TOKEN;
 const project=env.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID;
 const team=env.REALITY_VERIFIED_VERCEL_TEAM_ID;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  !db?.strictSecrets||!db.project||db.project!==env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF||
  direction?.next_qualified_action!==EXACT_PREPARED_CI_ADMISSION_ACTION||
  !UUID.test(requestId||'')||!UUID.test(direction.owner_id||'')||!UUID.test(direction.shift_id||'')||
  !UUID.test(direction.continuity_root_id||'')||!HASH.test(direction.continuity_head_sha256||'')||
  !Number.isSafeInteger(direction.continuity_revision)||direction.continuity_revision<1||
  !UUID.test(h?.maintenance_id||'')||!HASH.test(h?.preparation_receipt_sha256||'')||
  !HASH.test(h?.frozen_test_source_sha256||'')||!SHA.test(h?.source_head_sha||'')||
  !ORIGINAL.test(direction.original_work_id||'')||typeof direction.source_ref!=='string'||!direction.source_ref||
  !/^prj_[A-Za-z0-9]{10,64}$/.test(project||'')||project===env.REALITY_VERIFIED_VERCEL_PROJECT_ID||
  !/^team_[A-Za-z0-9]{8,64}$/.test(team||'')||
  [secret,dispatchSecret,stageSecret].some(x=>typeof x!=='string'||x.length<20)||
  new Set([secret,dispatchSecret,stageSecret]).size!==3)
  return hold('EXACT_PRIVATE_CI_VERIFIER_SCOPE_UNVERIFIED');
 try{
  const read=readPin??(await import('./reality-governed-shift-boundary-v1.js')).shiftRpc;
  const pinned=await read(db,'reality_read_exact_prepared_ci_provider_run_v1',{
   p_shift_id:direction.shift_id,p_maintenance_id:h.maintenance_id,p_original_work_id:direction.original_work_id,
   p_preparation_receipt_sha256:h.preparation_receipt_sha256,p_request_id:requestId
  },{fetchImpl,timeoutMs:4500});
  if(!pinned)return hold('EXACT_PRIVATE_CI_COMMAND_NOT_PINNED_NO_REPLAY');
  const directionKeys=['owner_id','shift_id','original_work_id','source_ref','continuity_root_id',
   'continuity_head_sha256','continuity_revision'];
  const prepareKeys=['maintenance_id','preparation_receipt_sha256','frozen_test_source_sha256','source_head_sha'];
  if(pinned.status!=='EXACT_PREPARED_CI_PROVIDER_RUN_PINNED_AWAITING_INDEPENDENT_VERIFICATION'||
   pinned.approval_request_id!==requestId||!UUID.test(pinned.dispatch_claim_id||'')||
   !UUID.test(pinned.dispatch_worker_run_id||'')||
   directionKeys.some(k=>pinned[k]!==direction[k])||prepareKeys.some(k=>pinned[k]!==h[k])||
   ['independent_ci_verified','execution_authorized','installation_authorized','replay_authorized',
    'original_job_completed','production_changed'].some(k=>pinned[k]!==false)||
   !/^sbx_[A-Za-z0-9_-]{8,110}$/.test(pinned.runner_session_id||'')||
   !/^cmd_[A-Za-z0-9_-]{8,110}$/.test(pinned.provider_command_id||'')||
   !HASH.test(pinned.runner_proof_sha256||''))
   return hold('EXACT_PRIVATE_CI_PIN_SCOPE_MISMATCH_NO_REPLAY');
  const verify=verifyRunner??(await import('./reality-governed-release-independent-qualification-v1.js')).verifyPrivatePreparedCiRunner;
  const expectedName='reality-prepared-ci-'+h.preparation_receipt_sha256.slice(7,47);
  const match=sandbox=>sandbox?.name===expectedName&&sandbox.status==='running'&&
   sandbox.persistent===false&&sandbox.networkPolicy==='deny-all'&&Array.isArray(sandbox.mounts)&&
   sandbox.mounts.length===0&&sandbox.currentSession()?.sessionId===pinned.runner_session_id&&
   sandbox.currentSession()?.networkPolicy==='deny-all';
  const get=openSandbox??(async args=>(await import('@vercel/sandbox')).Sandbox.get(args));
  // Use the very same provider handle checked by the artifact verifier.
  let verifiedHandle;
  const runner=await verify({db,dbProject:db.project,direction,env,fetchImpl,openSandbox:async args=>{
   const handle=await get(args);
   if(match(handle))verifiedHandle=handle;
   return handle;
  }});
  if(!runner||runner.prepared_ci_sandbox_name!==expectedName||
   runner.prepared_ci_sandbox_session_id!==pinned.runner_session_id||
   runner.prepared_ci_runner_proof_sha256!==pinned.runner_proof_sha256||!match(verifiedHandle))
   return hold('EXACT_PRIVATE_CI_RUNNER_PROOF_MISMATCH_NO_REPLAY');
  const session=verifiedHandle.currentSession();
  if(typeof session?.getCommand!=='function')return hold('EXACT_PRIVATE_CI_COMMAND_UNVERIFIED_NO_REPLAY');
  let command=await session.getCommand(pinned.provider_command_id,{signal:AbortSignal.timeout(5000)});
  if(waitForCompletion&&command?.cmdId===pinned.provider_command_id&&command.exitCode==null&&typeof command.wait==='function')
   command=await command.wait({signal:AbortSignal.timeout(22000)});
  if(!match(verifiedHandle)||command?.cmdId!==pinned.provider_command_id)
   return hold('EXACT_PRIVATE_CI_COMMAND_UNVERIFIED_NO_REPLAY');
  if(command.exitCode==null)return hold('EXACT_PRIVATE_CI_COMMAND_PENDING_NO_REPLAY');
  if(!Number.isSafeInteger(command.exitCode)||command.exitCode<0||command.exitCode>255)
   return hold('EXACT_PRIVATE_CI_COMMAND_UNVERIFIED_NO_REPLAY');
  const {reviewed_frozen_assertion:review,...publicPin}=pinned;
  const observed=Object.freeze({...publicPin,...hold('EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED'),
   independent_provider_command_exit_verified:true,provider_exit_code:command.exitCode,
   continuity_return_verified:false,next_action_authorized:false});
  const assertion=await readPinnedPreparedCiAssertion({
   command,review,pinned,observed,stillCurrent:()=>match(verifiedHandle)
  });
  return assertion?Object.freeze({...observed,technical_assertion_readback:assertion}):observed;
 }catch{return hold('EXACT_PRIVATE_CI_COMMAND_UNVERIFIED_NO_REPLAY');}
}


// Only the trusted exact pin read supplies independently reviewed assertion
// evidence. Never take review data from command output, caller, or model.
async function readPinnedPreparedCiAssertion({command,review,pinned,observed,stillCurrent}){
 if(review?.status!=='EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY'||
  review.independently_reviewed_assertion_verified!==true||
  review.read_only!==true||review.execution_authorized!==false||review.installation_authorized!==false||
  !UUID.test(review.independent_reviewer_worker_run_id||'')||
  review.independent_reviewer_worker_run_id===pinned.dispatch_worker_run_id||
  ['owner_id','shift_id','original_work_id','source_ref','continuity_root_id','continuity_head_sha256',
   'continuity_revision','maintenance_id','source_head_sha','preparation_receipt_sha256',
   'frozen_test_source_sha256','approval_request_id'].some(k=>review[k]!==pinned[k])||
  !reviewedPreparedCiAssertionMatches(review,review.contract)||typeof command.logs!=='function'||
  ![0,1].includes(observed.provider_exit_code)||!stillCurrent())return null;
 const timeout=AbortSignal.timeout(4500);
 const controller=new AbortController();
 const signal=AbortSignal.any([timeout,controller.signal]);
 let tap='',bytes=0;
 try{
  for await(const entry of command.logs({signal})){
   if(signal.aborted||typeof entry?.data!=='string'||
    !['stdout','stderr'].includes(entry.stream))return null;
   if(entry.stream==='stderr'&&entry.data!=='')return null;
   bytes+=Buffer.byteLength(entry.data,'utf8');
   if(bytes>32000)return null;
   if(entry.stream==='stdout')tap+=entry.data;
  }
  if(signal.aborted||!stillCurrent()||command.cmdId!==observed.provider_command_id||
   command.exitCode!==observed.provider_exit_code)return null;
  const outcome=assessPreparedCiAssertionEvidence({scope:review,contract:review.contract,
   observation:observed,tap,stderr:''});
  return outcome.status==='EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_MATCHED'?outcome:null;
 }catch{return null;}
 finally{controller.abort();}
}

function reviewedPreparedCiAssertionMatches(scope,contract){
 const sha=x=>'sha256:'+createHash('sha256').update(x,'utf8').digest('hex');
 const assertion=contract?.assertion_name,message=contract?.expected_failure_message,expected=contract?.expected_value;
 return contract?.schema==='reality-reviewed-frozen-assertion-v1'&&
  scope?.independently_reviewed_assertion_verified===true&&
  HASH.test(scope?.independent_review_receipt_sha256||'')&&
  HASH.test(scope?.preparation_receipt_sha256||'')&&HASH.test(scope?.frozen_test_source_sha256||'')&&
  HASH.test(scope?.reviewed_assertion_sha256||'')&&
  typeof assertion==='string'&&/^[A-Za-z0-9][A-Za-z0-9 _.:()-]{2,99}$/.test(assertion)&&
  typeof message==='string'&&/^[A-Za-z0-9][A-Za-z0-9 _.:()-]{7,119}$/.test(message)&&
  typeof expected==='string'&&/^[A-Za-z0-9][A-Za-z0-9 _.:()-]{0,79}$/.test(expected)&&
  sha(JSON.stringify([contract.schema,scope.original_work_id,scope.shift_id,scope.preparation_receipt_sha256,
   scope.frozen_test_source_sha256,scope.independent_review_receipt_sha256,assertion,message,expected]))===
   scope.reviewed_assertion_sha256;
}

// Compare *reporter output* to one predeclared, independently reviewed
// assertion. This is evidence interpretation, not a model verdict, permission
// grant, or proof that a repair should be installed. Missing review fails shut.
export function assessPreparedCiAssertionEvidence({scope,contract,observation,tap,stderr}={}){
 const hold=reason=>Object.freeze({status:'EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_UNVERIFIED',
  reason,installation_authorized:false,execution_authorized:false,replay_authorized:false});
 const sha=x=>'sha256:'+createHash('sha256').update(x,'utf8').digest('hex');
 const assertion=contract?.assertion_name;
 const message=contract?.expected_failure_message;
 const expected=contract?.expected_value;
 if(!reviewedPreparedCiAssertionMatches(scope,contract))
  return hold('INDEPENDENT_EXPECTED_ASSERTION_NOT_PROVEN');
 if(observation?.status!=='EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED'||
  observation.independent_provider_command_exit_verified!==true||
  observation.preparation_receipt_sha256!==scope.preparation_receipt_sha256||
  observation.frozen_test_source_sha256!==scope.frozen_test_source_sha256||
  observation.original_work_id!==scope.original_work_id||observation.shift_id!==scope.shift_id||
  !ORIGINAL.test(scope.original_work_id||'')||!UUID.test(scope.shift_id||'')||
  !/^sbx_[A-Za-z0-9_-]{8,110}$/.test(observation.runner_session_id||'')||
  !/^cmd_[A-Za-z0-9_-]{8,110}$/.test(observation.provider_command_id||'')||
  ![0,1].includes(observation.provider_exit_code))
  return hold('PINNED_PROVIDER_OBSERVATION_UNVERIFIED');
 if(typeof tap!=='string'||Buffer.byteLength(tap,'utf8')>32000||stderr!==''||
  !tap.startsWith('TAP version 13\n')||/\r|\0/.test(tap))
  return hold('RUNNER_OUTPUT_UNVERIFIED');
 const lines=tap.split('\n');
 // Indented or commented output never supplies result/counter lines.
 const results=lines.filter(x=>/^(?:not )?ok\b/.test(x));
 const counts=(key,value)=>lines.filter(x=>x.startsWith('# '+key+' ')).join('\n')==='# '+key+' '+value;
 if(results.length!==1||lines.filter(x=>/^1\.\./.test(x)).join('\n')!=='1..1'||
  !counts('tests',1)||!counts('cancelled',0)||!counts('skipped',0)||!counts('todo',0)||
  lines.some(x=>/^Bail out!/i.test(x)))
  return hold('TEST_PLAN_OR_EXECUTION_INCOMPLETE');
 const red=observation.provider_exit_code===1;
 if(results[0]!==(red?'not ok':'ok')+' 1 - '+assertion||
  !counts('fail',red?1:0)||!counts('pass',red?0:1))
  return hold('APPROVED_ASSERTION_RESULT_MISMATCH');
 if(red){
  const after=lines.slice(lines.indexOf(results[0])+1);
  const end=after.indexOf('  ...');
  // Node TAP emits this block for AssertionError. Do not search raw
  // stdout for substrings a test or runner could have printed itself.
  const exactField=(k,values)=>after.slice(1,end).filter(x=>x.startsWith('  '+k+': ')).length===1&&
   after.slice(1,end).some(x=>values.includes(x));
  if(after[0]!=='  ---'||end<4||
   !exactField('failureType',["  failureType: 'testCodeFailure'","  failureType: testCodeFailure"])||
   !exactField('code',["  code: 'ERR_ASSERTION'","  code: ERR_ASSERTION"])||
   !exactField('operator',["  operator: 'strictEqual'","  operator: strictEqual"])||
   !exactField('expected',["  expected: '"+expected+"'","  expected: "+expected])||
   !(exactField('error',["  error: '"+message+"'","  error: "+message])||
     (exactField('error',['  error: |-'])&&after[after.indexOf('  error: |-')+1]==='    '+message)))
   return hold('FAILURE_IS_NOT_THE_REVIEWED_ASSERTION');
 }else if(lines.includes('  ---')){
  const after=lines.slice(lines.indexOf(results[0])+1);
  const end=after.indexOf('  ...');
  if(after[0]!=='  ---'||end<2||
   !after.slice(1,end).every(x=>/^  duration_ms: [0-9]+(?:\.[0-9]+)?$/.test(x)||x==="  type: 'test'"))
   return hold('UNEXPECTED_RUNNER_DIAGNOSTIC');
 }
 return Object.freeze({status:'EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_MATCHED',
  asserted_outcome:red?'REVIEWED_ASSERTION_REPRODUCED':'REVIEWED_ASSERTION_PASSED',
  original_work_id:scope.original_work_id,shift_id:scope.shift_id,
  preparation_receipt_sha256:scope.preparation_receipt_sha256,
  independent_review_receipt_sha256:scope.independent_review_receipt_sha256,
  frozen_test_source_sha256:scope.frozen_test_source_sha256,
  reviewed_assertion_sha256:scope.reviewed_assertion_sha256,
  transcript_sha256:sha(tap),provider_command_id:observation.provider_command_id,
  runner_session_id:observation.runner_session_id,
  // A keyed result becomes actionable only after separate canonical settlement.
  continuity_return_verified:false,next_action_authorized:false,
  installation_authorized:false,execution_authorized:false,replay_authorized:false});
}
