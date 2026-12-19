import {readPpfHistoricalLedgerViaBroker} from '../_shared/reality-ppf-historical-ledger-broker-v1.mjs';
import {exactMaintenanceTargetArtifact,matchesExactMaintenanceTargetArtifact,exactMaintenanceArtifactCiScope}
 from '../_shared/reality-exact-maintenance-target-artifact-v1.mjs';
import {selectExactCaseCiScope} from "./exact-case-scope.js";
// Read-only GitHub source transport for EXACT existing signed maintenance
// candidates. Reuses Reality's Supabase GitHub broker credential. Never
// writes GitHub, executes model source, changes owner authority, or settles.
const PROJECT='hvkfreoagbrphwghjajw';
const REPO='https://api.github.com/repos/maloney2323/Reality';
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/;
const FILE=/^(?:src|api\/reality)\/[A-Za-z0-9_./-]+\.js$/;
const fail=(reason:string):never=>{throw Error('SIGNED_SOURCE_BROKER_'+reason)};
const response=(code:number,status:string,extra:Record<string,unknown>={})=>
 new Response(JSON.stringify({
  ok:code===200,status,...extra,
  source_read_only:true,model_generated:false,
  independent_frozen_red_verified:false,independent_ci_verified:false,
  installation_authorized:false,repair_executed:false,
  original_job_completed:false,production_changed:false,
  new_shift_started:false
 }),{status:code,headers:{'content-type':'application/json',
  'cache-control':'no-store','x-content-type-options':'nosniff'}});
function same(a:string,b:string){
 if(a.length!==b.length)return false;
 let z=0;for(let i=0;i<a.length;i++)z|=a.charCodeAt(i)^b.charCodeAt(i);
 return z===0;
}
function config(){
 const url=Deno.env.get('SUPABASE_URL')||'';
 const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')||'';
 const github=Deno.env.get('REALITY_GITHUB_BROKER_TOKEN')||'';
 if(url!=='https://'+PROJECT+'.supabase.co'||
    key.length<25||github.length<25)
  fail('PINNED_PROJECT_CREDENTIALS_UNVERIFIED');
 return {url,key,github};
}
async function rpc(c:{url:string,key:string},name:string,args:Record<string,unknown>){
 if(![
  'reality_read_current_final_loop_proof_envelope_v1',
  'reality_read_qualifier_architecture_diagnostic_v1',
  'reality_read_current_pinned_builder_triage_review_v1',
  'reality_read_final_loop_terminal_technical_context_v1',
  'reality_read_final_loop_shared_continuity_guard_v1',
  'reality_read_owner_maintenance_verified_artifacts_v1',
  'reality_read_final_loop_pr_source_plans_v1',
  'reality_read_signed_maintenance_repair_source_scope_v1',
  'reality_read_signed_maintenance_frozen_test_draft_scope_v1',
  // These exact RPCs verify the signed triage claim and are not caller-selectable.
  'reality_read_current_saved_builder_triage_release_evidence_v1',
  'reality_read_signed_builder_source_triage_scope_v1',
  'reality_record_signed_builder_source_triage_v1',
  'reality_read_signed_existing_maintenance_case_ci_scope_v1',
  'reality_read_final_loop_event_resume_shadow_v1',
  'reality_record_signed_existing_maintenance_case_ci_v1',
  'reality_read_signed_existing_maintenance_artifact_scope_v1',
  'reality_record_signed_existing_maintenance_artifact_v1',
  'reality_read_signed_maintenance_install_target_review_v1',
  'reality_record_signed_maintenance_install_target_review_v1'
 ].includes(name))fail('UNREGISTERED_SOURCE_RPC');
 const r=await fetch(c.url+'/rest/v1/rpc/'+name,{
  method:'POST',redirect:'error',cache:'no-store',
  signal:AbortSignal.timeout(9000),
  headers:{apikey:c.key,authorization:'Bearer '+c.key,
   'content-type':'application/json'},
  body:JSON.stringify(args)
 });
 if(!r.ok)fail('OWNER_SIGNED_SOURCE_SCOPE_READ_UNAVAILABLE');
 const d=await r.json().catch(()=>null);
 if(!d||Array.isArray(d)||typeof d!=='object')fail('SOURCE_SCOPE_RESPONSE_INVALID');
 return d;
}
async function github(c:{github:string},path:string){
 const r=await fetch(REPO+path,{
  method:'GET',redirect:'error',cache:'no-store',
  signal:AbortSignal.timeout(11000),
  headers:{authorization:'Bearer '+c.github,
   accept:'application/vnd.github+json',
   'x-github-api-version':'2022-11-28',
   'user-agent':'Reality-signed-maintenance-source-inspection-v1'}
 });
 if(!r.ok)fail('PINNED_GITHUB_PROVIDER_UNAVAILABLE');
 const d=await r.json().catch(()=>null);
 if(!d||Array.isArray(d)||typeof d!=='object')fail('PINNED_GITHUB_RESPONSE_INVALID');
 return d;
}
// Explicit public evidence policy for the existing diagnostic release-CI lane.
// This is not a retry with weaker access after an authenticated denial:
// the public repository identity is independently checked before any public
// read, the caller still needs the canonical service and current owner scope,
// and all private-source, write and non-diagnostic broker paths are unchanged.
async function publicReleaseCiRead(path:string){
 const r=await fetch(REPO+path,{
  method:'GET',redirect:'error',cache:'no-store',
  signal:AbortSignal.timeout(11000),
  headers:{accept:'application/vnd.github+json',
   'x-github-api-version':'2022-11-28',
   'user-agent':'Reality-signed-maintenance-source-inspection-v1'}
 });
 if(!r.ok)throw Object.assign(Error('PUBLIC_RELEASE_CI_PROVIDER_UNAVAILABLE'),{providerHttpStatus:r.status});
 const d=await r.json().catch(()=>null);
 if(!d||Array.isArray(d)||typeof d!=='object')throw Error('PUBLIC_RELEASE_CI_RESPONSE_INVALID');
 return d;
}
const SIGNED_WORKER_ROOT_MAX_BYTES=512*1024;
// This cap applies to the pinned worker entry point, not to the smaller
// dependency files exposed to a model. Bind Contents API bytes to the
// exact Git tree entry before parsing imports.
function decodePinnedSignedWorkerRoot(worker:any,entry:any,workerPath:string){
 if(!entry||entry.path!==workerPath||entry.type!=='blob'||!SHA.test(entry.sha||'')||
    !Number.isSafeInteger(entry.size)||entry.size<1000||entry.size>SIGNED_WORKER_ROOT_MAX_BYTES||
    worker?.path!==workerPath||worker.encoding!=='base64'||worker.sha!==entry.sha||
    worker.size!==entry.size||typeof worker.content!=='string')
  fail('PINNED_SIGNED_WORKER_SOURCE_UNVERIFIED');
 // Reject an oversized or malformed encoding before allocating decoded bytes.
 const width=4*Math.ceil(entry.size/3);
 if(worker.content.length>width+Math.ceil(width/32)+128)
  fail('PINNED_SIGNED_WORKER_BASE64_OUT_OF_BOUNDS');
 const bytes=worker.content.replace(/\s/g,'');
 if(bytes.length!==width||!/^[A-Za-z0-9+/]+={0,2}$/.test(bytes))
  fail('PINNED_SIGNED_WORKER_BASE64_OUT_OF_BOUNDS');
 const decoded=Uint8Array.from(atob(bytes),v=>v.charCodeAt(0));
 if(decoded.length!==entry.size)
  fail('SIGNED_WORKER_GIT_SOURCE_HASH_INVALID');
 return decoded;
}
async function gitBlobSha(buffer:Uint8Array):Promise<string>{
 const prefix=new TextEncoder().encode('blob '+buffer.length+'\0');
 const body=new Uint8Array(prefix.length+buffer.length);
 body.set(prefix);body.set(buffer,prefix.length);
 const h=await crypto.subtle.digest('SHA-1',body);
 return [...new Uint8Array(h)].map(x=>x.toString(16).padStart(2,'0')).join('');
}

// Existing maintenance signed-worker CI reviewer. Both Github source and
// Actions CI evidence are rechecked using Reality's existing private
// broker credential before a same-shift receipt is recorded.
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORKFLOW='.github/workflows/reality-registered-signed-maintenance-executor-v1.yml';
const EXECUTOR_BRANCH='repair/maintenance-warrant-scope-handoff-20261119';
async function optionalGithub(c:{github:string},path:string){
 const r=await fetch(REPO+path,{method:'GET',redirect:'error',
  cache:'no-store',signal:AbortSignal.timeout(11000),
  headers:{authorization:'Bearer '+c.github,
   accept:'application/vnd.github+json',
   'x-github-api-version':'2022-11-28',
   'user-agent':'Reality-signed-maintenance-sourcecase-review-v1'}});
 if(r.status===404)return null;
 if(!r.ok)fail('CASE_CI_INDEPENDENT_GITHUB_PROVIDER_UNAVAILABLE');
 return r.json();
}
async function verifiedGithubBlob(c:{github:string},path:string,ref:string){
 const file=await optionalGithub(c,'/contents/'+path+'?ref='+ref);
 if(file===null)return null;
 if(file.path!==path||file.encoding!=='base64'||
    !SHA.test(file.sha||'')||typeof file.content!=='string'||
    !Number.isSafeInteger(file.size)||file.size<20||
    file.size>90000)fail('CASE_CI_BLOB_METADATA_UNVERIFIED');
 const bytes=Uint8Array.from(atob(file.content.replace(/\s/g,'')),
   x=>x.charCodeAt(0));
 if(bytes.length!==file.size||await gitBlobSha(bytes)!==file.sha)
  fail('CASE_CI_GITHUB_BLOB_SHA_MISMATCH');
 return {sha:file.sha,text:new TextDecoder().decode(bytes)};
}
async function verifyOneCase(c:{url:string,key:string,github:string},
 b:any,scope:any,run:any,jobs:any,arts:any){
 if(!UUID.test(scope.maintenance_id||'')||
    !UUID.test(scope.owner_id||'')||scope.shift_id!==b.shift_id||
    !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(scope.source_ref||'')||
    !HASH.test(scope.signed_repair_handoff_receipt_sha256||'')||
    !HASH.test(scope.source_epoch_receipt_sha256||'')||
    !HASH.test(scope.independent_failure_baseline_receipt_sha256||'')||
    typeof scope.historical_failure_kind!=='string')
  fail('CASE_CI_SIGNED_MAINTENANCE_SOURCE_UNVERIFIED');
 const prefix='reality-maintenance-case-specs/'+scope.maintenance_id+'.json';
 const specFile=await verifiedGithubBlob(c,prefix,b.release_sha);
 if(specFile===null)return null; // Other signed incidents require their own frozen suite.
 let spec:any;
 try{spec=JSON.parse(specFile.text)}catch{fail('CASE_CI_SPEC_JSON_INVALID')}
 if(spec?.schema!=='reality-maintenance-case-frozen-ci-v1'||
    spec.maintenance_id!==scope.maintenance_id||
    spec.shift_id!==scope.shift_id||
    spec.source_ref!==scope.source_ref||
    spec.historical_failure_kind!==scope.historical_failure_kind||
    !SHA.test(spec.historical_commit_sha||'')||
    !/^test\/reality-frozen-regressions\/[a-z0-9._-]+\.test\.js$/.test(spec.frozen_test_path||'')||
    !/^src\/[a-z0-9_./-]+\.js$/.test(spec.target_source_path||'')||
    String(spec.target_source_path).includes('..')||
    String(spec.frozen_test_path).includes('..')||
    typeof spec.expected_red_test_name!=='string'||
    spec.expected_red_test_name.length<35||
    spec.original_customer_execution_proven!==false||
    spec.case_regression_only!==true||
    spec.installation_authorized!==false)
  fail('CASE_CI_SPEC_DOES_NOT_MATCH_SIGNED_SCOPE');
 const triggerPath='reality-maintenance-ci-triggers/'+scope.maintenance_id+'.json';
 const triggerFile=await verifiedGithubBlob(c,triggerPath,b.release_sha);
 if(!triggerFile)fail('CASE_CI_EXISTING_SIGNED_TRIGGER_MISSING');
 let trigger:any;
 try{trigger=JSON.parse(triggerFile.text)}catch{fail('CASE_CI_TRIGGER_JSON_INVALID')}
 if(trigger.schema!=='reality-signed-maintenance-case-ci-trigger-v1'||
    trigger.maintenance_id!==scope.maintenance_id||
    trigger.shift_id!==scope.shift_id||
    trigger.source_ref!==scope.source_ref||
    trigger.historical_failure_kind!==scope.historical_failure_kind||
    trigger.source_epoch_receipt_sha256!==scope.source_epoch_receipt_sha256||
    trigger.frozen_ci_red_verified!==false||
    trigger.repair_executed!==false||
    trigger.original_job_completed!==false||
    trigger.installation_authorized!==false||
    trigger.production_changed!==false)
  fail('CASE_CI_OLD_SIGNED_TRIGGER_SOURCE_DRIFT');
 const scriptPath='scripts/reality-maintenance-sourcebound-case-ci-v1.mjs';
 const [script,testFile,corrected,historical]=await Promise.all([
  verifiedGithubBlob(c,scriptPath,b.release_sha),
  verifiedGithubBlob(c,spec.frozen_test_path,b.release_sha),
  verifiedGithubBlob(c,spec.target_source_path,b.release_sha),
  verifiedGithubBlob(c,spec.target_source_path,spec.historical_commit_sha)
 ]);
 if(!script||!testFile||!corrected||!historical||
    !script.text.includes('SIGNED_CASE_RED_GREEN_INDEPENDENT_TEST_PROVED')||
    !script.text.includes('verifySuite(red,{expectsRed:true')||
    !script.text.includes('copyFileSync(spec.frozen_test_path,testDest)')||
    !testFile.text.includes(spec.expected_red_test_name)||
    !historical.text.includes(spec.historical_defect_marker)||
    historical.text.includes(spec.corrected_defect_guard)||
    !corrected.text.includes(spec.corrected_defect_guard))
  fail('CASE_CI_HISTORICAL_RED_CORRECTED_GREEN_SOURCE_MISMATCH');
 const actualJobs=Array.isArray(jobs?.jobs)?jobs.jobs.filter((x:any)=>
  x.run_id===run.id&&x.name==='verify-exact-registered-handoff'&&
  x.status==='completed'&&x.conclusion==='success'&&
  x.head_sha===run.head_sha&&
  Array.isArray(x.steps)&&
  x.steps.some((v:any)=>v.name===
    'Execute SAME signed maintenance source-epoch frozen regression on historical RED and corrected GREEN'&&v.conclusion==='success')&&
  x.steps.some((v:any)=>v.name===
    'Preserve exact signed source-case RED GREEN evidence without claiming original settlement'&&v.conclusion==='success')
 ):[];
 const actualArtifacts=Array.isArray(arts?.artifacts)?
  arts.artifacts.filter((x:any)=>
   x.name==='reality-maintenance-sourcebound-case-red-green-'+run.id&&
   x.expired===false&&HASH.test(x.digest||'')&&
   Number.isSafeInteger(x.id)&&x.id>0&&
   Number.isSafeInteger(x.size_in_bytes)&&x.size_in_bytes>=300&&
   x.size_in_bytes<=20000&&
   (!x.workflow_run?.head_sha||x.workflow_run.head_sha===run.head_sha)
  ):[];
 if(actualJobs.length!==1||actualArtifacts.length!==1)
  return null;
 const result=await rpc(c,'reality_record_signed_existing_maintenance_case_ci_v1',{
  p_shift_id:b.shift_id,
  p_worker_run_id:b.worker_run_id,
  p_maintenance_id:scope.maintenance_id,
  p_release_sha:b.release_sha,
  p_github_run_id:run.id,
  p_github_job_id:actualJobs[0].id,
  p_artifact_id:actualArtifacts[0].id,
  p_artifact_digest:actualArtifacts[0].digest,
  p_frozen_test_blob_sha:testFile.sha,
  p_signed_case_spec_blob_sha:specFile.sha,
  p_signed_trigger_blob_sha:triggerFile.sha,
  p_independent_runner_blob_sha:script.sha
 });
 if(result?.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'||
    result.maintenance_id!==scope.maintenance_id||
    result.owner_id!==scope.owner_id||
    result.shift_id!==b.shift_id||
    result.source_ref!==scope.source_ref||
    result.github_run_id!==run.id||
    !HASH.test(result.case_specific_ci_receipt_sha256||'')||
    result.case_specific_frozen_red_attested!==true||
    result.code_regression_green_verified!==true||
    result.repair_installed!==false||result.repair_executed!==false||
    result.original_job_completed!==false||
    result.installation_authorized!==false||
    result.production_changed!==false||
    result.new_shift_started!==false)
  fail('CASE_CI_DURABLE_SIGNED_RECEIPT_UNVERIFIED');
 return result;
}
async function verifiedCaseCi(c:{url:string,key:string,github:string},b:any){
 const scoped=Object.prototype.hasOwnProperty.call(b,'resume_event_id');
 if(Object.keys(b).sort().join(',')!==(scoped?'mode,release_sha,resume_event_id,shift_id,worker_run_id':'mode,release_sha,shift_id,worker_run_id')||
    (scoped&&!UUID.test(b.resume_event_id||''))||
    !UUID.test(b.shift_id||'')||!UUID.test(b.worker_run_id||'')||
    !SHA.test(b.release_sha||''))
  return response(400,'CASE_CI_EXACT_SIGNED_WORKER_REQUEST_INVALID');
 const scope=await rpc(c,'reality_read_signed_existing_maintenance_case_ci_scope_v1',{
  p_shift_id:b.shift_id,p_worker_run_id:b.worker_run_id
 });
 if(scope.status==='NO_CURRENT_SIGNED_MAINTENANCE_CASE_CI_REVIEW_WARRANT'||
    scope.status==='NO_UNREVIEWED_SIGNED_MAINTENANCE_CASE_CI_SCOPE')
  return response(200,scope.status,{reviewed_count:0});
 if(scope.status!=='SIGNED_EXISTING_MAINTENANCE_CASE_CI_INDEPENDENT_REVIEW_READY'||
    scope.shift_id!==b.shift_id||
    !UUID.test(scope.owner_id||'')||
    !Array.isArray(scope.cases)||
    scope.cases.length!==scope.case_count||
    scope.case_count<1||scope.case_count>4||
    scope.case_ci_read_authorized!==true||
    scope.original_job_completed!==false||
    scope.installation_authorized!==false||
    scope.production_changed!==false)
  fail('CASE_CI_WARRANT_READBACK_INVALID');
 let cases=scope.cases;
 if(scoped){
  const shadow=await rpc(c,'reality_read_final_loop_event_resume_shadow_v1',{p_shift_id:b.shift_id});
  const events=Array.isArray(shadow?.events)?shadow.events.filter((e:any)=>
   e.event_id===b.resume_event_id&&e.event_state==='SHADOW_PENDING'&&
   e.source_current===true&&e.would_resume_suspended_obligation===true&&
   ['QUALIFIER_PROOF_CHANGED','INDEPENDENT_FROZEN_CI_RECEIPT'].includes(e.event_kind)&&
   Array.isArray(shadow.subscriptions)&&shadow.subscriptions.some((s:any)=>
    s.original_work_id===e.original_work_id&&s.source_ref===e.source_ref&&
    s.continuity_revision===e.continuity_revision&&s.condition_kind===e.event_kind&&
    s.next_qualified_action==='VERIFY_DISTINCT_CASE_SPECIFIC_FROZEN_CI_REUSE_PRIOR_DIAGNOSTIC')):[];
  if(shadow?.status!=='FINAL_LOOP_EVENT_SUBSCRIPTIONS_AND_SIGNAL_TRACE_READ_ONLY'||
     shadow.shift_id!==b.shift_id||shadow.execution_authorized!==false||events.length!==1)
   return response(200,'NO_CURRENT_EXACT_CASE_CI_RESUME_EVENT',{reviewed_count:0});
  cases=selectExactCaseCiScope(scope.cases,events[0],scope.owner_id,b.shift_id);
  if(cases.length!==1)return response(200,'NO_CURRENT_EXACT_CASE_CI_RESUME_EVENT',{reviewed_count:0});
 }
 const runs=await github(c,'/actions/runs?branch='+
   encodeURIComponent(EXECUTOR_BRANCH)+'&per_page=100');
 const matches=Array.isArray(runs?.workflow_runs)?
  runs.workflow_runs.filter((x:any)=>
   x.name==='Reality registered signed maintenance executor'&&
   x.path===WORKFLOW&&
   x.head_sha===b.release_sha&&
   x.head_branch===EXECUTOR_BRANCH&&
   ['push','pull_request'].includes(x.event)&&
   x.status==='completed'&&x.conclusion==='success'&&
   Number.isSafeInteger(x.id)&&x.id>0&&
   x.html_url==='https://github.com/maloney2323/Reality/actions/runs/'+x.id
  ):[];
 if(matches.length===0)
  return response(200,'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET',{
   reviewed_count:0,expected_sha:b.release_sha});
 const run=matches.sort((x:any,y:any)=>y.id-x.id)[0];
 const [jobs,arts]=await Promise.all([
   github(c,'/actions/runs/'+run.id+'/jobs?per_page=100'),
   github(c,'/actions/runs/'+run.id+'/artifacts?per_page=100')
 ]);
 for(const original of cases){
  const result=await verifyOneCase(c,b,original,run,jobs,arts);
  if(result!==null)
   return response(200,result.status,{
    maintenance_id:result.maintenance_id,shift_id:result.shift_id,
    ...(scoped?{resume_event_id:b.resume_event_id,source_ref:original.source_ref,
     original_work_id:original.existing_original_work_id}:{}),
    github_run_id:result.github_run_id,
    case_specific_ci_receipt_sha256:result.case_specific_ci_receipt_sha256,
    case_specific_frozen_red_attested:true,
    code_regression_green_verified:true,
    original_job_completed:false,installation_authorized:false,
    production_changed:false,new_shift_started:false,
    next_action:result.next_action
   });
 }
 return response(200,'NO_MATCHING_FROZEN_SOURCE_CASE_OR_PINNED_ARTIFACT',{
  reviewed_count:0,expected_sha:b.release_sha});
}


// The existing signed shift controller re-observes a real verified artifact.
// No GitHub write, independent install permission or customer settlement.
async function verifiedArtifact(c:{url:string,key:string,github:string},b:any){
 if(!b||Array.isArray(b)||typeof b!=='object'||
 !['mode,release_sha,shift_id,worker_run_id','expected_ci,mode,release_sha,shift_id,worker_run_id'].includes(Object.keys(b).sort().join(','))||
 !UUID.test(b.shift_id||'')||!UUID.test(b.worker_run_id||'')||
 !SHA.test(b.release_sha||''))
  return response(400,'ARTIFACT_SIGNED_WORKER_REQUEST_INVALID');
 const exact=exactMaintenanceArtifactCiScope(b.expected_ci);
 if(Object.hasOwn(b,'expected_ci')&&(!exact||exact.shift_id!==b.shift_id))
  return response(400,'ARTIFACT_SIGNED_WORKER_REQUEST_INVALID');
 const scope=await rpc(c,'reality_read_signed_existing_maintenance_artifact_scope_v1',{
  p_shift_id:b.shift_id,p_worker_run_id:b.worker_run_id});
 if(['NO_SIGNED_MAINTENANCE_ARTIFACT_WORKER_SCOPE',
  'NO_UNRECONCILED_VERIFIED_MAINTENANCE_ARTIFACT'].includes(scope.status))
  return response(200,scope.status,{reconciled_count:0});
 if(scope.status!=='SIGNED_MAINTENANCE_VERIFIED_ARTIFACT_CANDIDATE_READY'||
  scope.shift_id!==b.shift_id||!UUID.test(scope.owner_id||'')||
  !Array.isArray(scope.cases)||scope.candidate_count!==scope.cases.length||
  scope.candidate_count<1||scope.candidate_count>4||
  scope.installation_authorized!==false||
  scope.original_job_completed!==false||scope.production_changed!==false)
   fail('ARTIFACT_SIGNED_LEDGER_SCOPE_INVALID');
 // An exact continuation never searches other cases or chooses a newer run.
 const cases=exact?scope.cases.filter((item:any)=>scope.owner_id===exact.owner_id&&
  ['owner_id','shift_id','maintenance_id','source_ref','case_ci_receipt_sha256'].every(k=>item?.[k]===exact[k])):scope.cases;
 if(exact&&cases.length!==1)return response(200,'EXACT_MAINTENANCE_ARTIFACT_CI_SCOPE_MISMATCH');
 const runs=await github(c,'/actions/runs?branch='+
  encodeURIComponent(EXECUTOR_BRANCH)+'&per_page=100');
 const eligible=(runs?.workflow_runs||[]).filter((r:any)=>
  r.name==='Reality registered signed maintenance executor'&&
  r.path===WORKFLOW&&r.head_branch===EXECUTOR_BRANCH&&
  r.head_sha===b.release_sha&&r.status==='completed'&&
  r.conclusion==='success'&&['push','pull_request'].includes(r.event)&&
  Number.isSafeInteger(r.id)&&r.id>10000&&
  r.html_url==='https://github.com/maloney2323/Reality/actions/runs/'+r.id);
 const pinned=exact?eligible.filter((r:any)=>r.id===exact.github_run_id):eligible;
 if(!pinned.length||(exact&&pinned.length!==1))return response(200,'NO_PINNED_MAINTENANCE_ARTIFACT_CI_YET');
 const run=pinned.sort((x:any,y:any)=>y.id-x.id)[0];
 const [jobs,arts,builder,workflow]=await Promise.all([
  github(c,'/actions/runs/'+run.id+'/jobs?per_page=100'),
  github(c,'/actions/runs/'+run.id+'/artifacts?per_page=100'),
  verifiedGithubBlob(c,
   'scripts/reality-maintenance-build-verified-repair-artifact-v1.mjs',
   b.release_sha),
  verifiedGithubBlob(c,WORKFLOW,b.release_sha)]);
 if(!builder||!workflow||
  !builder.text.includes('REALITY_SIGNED_MAINTENANCE_EXACT_ARTIFACT_BUILT')||
  !builder.text.includes('case_specific_source_epoch_regression_verified')||
  !workflow.text.includes('node scripts/reality-maintenance-build-verified-repair-artifact-v1.mjs'))
  fail('ARTIFACT_SIGNED_BUILDER_SOURCE_UNVERIFIED');
 const jobsMatched=(jobs?.jobs||[]).filter((j:any)=>
  j.run_id===run.id&&j.name==='verify-exact-registered-handoff'&&
  j.head_sha===b.release_sha&&j.conclusion==='success'&&
  j.status==='completed'&&Array.isArray(j.steps)&&[
   'Execute SAME signed maintenance source-epoch frozen regression on historical RED and corrected GREEN',
   'Build exact reviewed candidate source artifact after independent RED GREEN',
   'Preserve owner-reviewable source artifact, not installation authority'
  ].every(name=>j.steps.some((z:any)=>z.name===name&&z.conclusion==='success')));
 if(jobsMatched.length!==1)
  return response(200,'ARTIFACT_PINNED_CI_STEPS_MISSING');
 for(const item of cases){
  if(!UUID.test(item.maintenance_id||'')||
   item.owner_id!==scope.owner_id||item.shift_id!==b.shift_id||
   !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(item.source_ref||'')||
   !HASH.test(item.case_ci_receipt_sha256||'')||
   !SHA.test(item.frozen_test_blob_sha||''))
   fail('ARTIFACT_SIGNED_CASE_MISMATCH');
  const specFile=await verifiedGithubBlob(c,
   'reality-maintenance-case-specs/'+item.maintenance_id+'.json',
   b.release_sha);
  if(!specFile)continue;
  const triggerFile=await verifiedGithubBlob(c,
   'reality-maintenance-ci-triggers/'+item.maintenance_id+'.json',
   b.release_sha);
  if(!triggerFile)fail('ARTIFACT_SIGNED_TRIGGER_ABSENT');
  let spec:any,trigger:any;
  try{spec=JSON.parse(specFile.text);trigger=JSON.parse(triggerFile.text)}
  catch{fail('ARTIFACT_SIGNED_SPEC_JSON_INVALID')}
  if(spec.schema!=='reality-maintenance-case-frozen-ci-v1'||
   spec.maintenance_id!==item.maintenance_id||
   spec.shift_id!==b.shift_id||spec.source_ref!==item.source_ref||
   spec.historical_failure_kind!==item.historical_failure_kind||
   !SHA.test(spec.historical_commit_sha||'')||
   !/^src\/[a-z0-9._/-]+\.js$/.test(spec.target_source_path||'')||
   String(spec.target_source_path).includes('..')||
   !/^test\/reality-frozen-regressions\/[a-z0-9._-]+\.test\.js$/.test(spec.frozen_test_path||'')||
   String(spec.frozen_test_path).includes('..')||
   spec.installation_authorized!==false||
   spec.original_customer_execution_proven!==false||
   spec.case_regression_only!==true||
   trigger.maintenance_id!==item.maintenance_id||
   trigger.shift_id!==b.shift_id||trigger.source_ref!==item.source_ref||
   trigger.historical_failure_kind!==item.historical_failure_kind||
   trigger.installation_authorized!==false||
   trigger.production_changed!==false||
   trigger.original_job_completed!==false||
   trigger.repair_executed!==false)
   fail('ARTIFACT_SIGNED_CASE_SOURCE_DRIFT');
  const matches=(arts?.artifacts||[]).filter((a:any)=>
   a.name==='reality-maintenance-exact-repair-approval-packet-'+run.id&&
   a.expired===false&&HASH.test(a.digest||'')&&
   Number.isSafeInteger(a.id)&&a.id>10000&&
   Number.isSafeInteger(a.size_in_bytes)&&
   a.size_in_bytes>=500&&a.size_in_bytes<=150000&&
   (!a.workflow_run?.head_sha||a.workflow_run.head_sha===b.release_sha));
  if(matches.length!==1)continue;
  const [corrected,historical,test]=await Promise.all([
   verifiedGithubBlob(c,spec.target_source_path,b.release_sha),
   verifiedGithubBlob(c,spec.target_source_path,spec.historical_commit_sha),
   verifiedGithubBlob(c,spec.frozen_test_path,b.release_sha)]);
  if(!corrected||!historical||!test||
   test.sha!==item.frozen_test_blob_sha||
   historical.sha===corrected.sha||
   !historical.text.includes(spec.historical_defect_marker)||
   historical.text.includes(spec.corrected_defect_guard)||
   !corrected.text.includes(spec.corrected_defect_guard))
   fail('ARTIFACT_SOURCE_AND_FROZEN_FAILURE_UNVERIFIED');
  const record=await rpc(c,'reality_record_signed_existing_maintenance_artifact_v1',{
   p_shift_id:b.shift_id,p_worker_run_id:b.worker_run_id,
   p_maintenance_id:item.maintenance_id,
   p_case_ci_receipt_sha256:item.case_ci_receipt_sha256,
   p_candidate_commit_sha:b.release_sha,
   p_source_path:spec.target_source_path,
   p_candidate_blob_sha:corrected.sha,
   p_historical_blob_sha:historical.sha,
   p_frozen_test_blob_sha:test.sha,p_builder_blob_sha:builder.sha,
   p_github_run_id:run.id,p_github_job_id:jobsMatched[0].id,
   p_github_artifact_id:matches[0].id,
   p_github_artifact_digest:matches[0].digest,
   p_artifact_packet_sha256:matches[0].digest});
  if(record.status!=='EXACT_MAINTENANCE_SOURCE_REPAIR_ARTIFACT_RECORDED'||
   record.maintenance_id!==item.maintenance_id||record.source_ref!==item.source_ref||
   record.case_ci_receipt_sha256!==item.case_ci_receipt_sha256||
   record.shift_id!==b.shift_id||record.owner_id!==scope.owner_id||
   record.candidate_commit_sha!==b.release_sha||
   record.source_blob_sha!==corrected.sha||
   record.github_run_id!==run.id||
   record.github_artifact_id!==matches[0].id||
   record.github_artifact_digest!==matches[0].digest||
   !HASH.test(record.review_receipt_sha256||'')||
   record.install_target_verified!==false||
   record.owner_approval_ready!==false||
   record.installation_authorized!==false||
   record.repair_installed!==false||
   record.original_job_completed!==false||
   record.production_changed!==false)
   fail('ARTIFACT_RECORD_NOT_INDEPENDENTLY_ATTESTED');
  return response(200,record.status,{
   owner_id:record.owner_id,shift_id:record.shift_id,
   maintenance_id:record.maintenance_id,source_ref:record.source_ref,
   candidate_commit_sha:record.candidate_commit_sha,
   source_blob_sha:record.source_blob_sha,
   github_run_id:record.github_run_id,
   github_artifact_id:record.github_artifact_id,
   github_artifact_digest:record.github_artifact_digest,
   review_receipt_sha256:record.review_receipt_sha256,
   case_ci_receipt_sha256:record.case_ci_receipt_sha256,
   exact_artifact_review_verified:true,
   owner_approval_ready:false,install_target_verified:false,
   repair_installed:false,
   next_action:'INDEPENDENT_INSTALL_TARGET_AND_OWNER_APPROVAL_REVIEW_REQUIRED'});
 }
 return response(200,'NO_PINNED_VERIFIED_REPAIR_ARTIFACT_MATCHED_CASE');
}


const TARGET_BRANCH='reality/chat-direct-work-handoff-20261115';
// Existing broker performs read-only GitHub target and rollback inspection;
// its independent service-role receipt NEVER creates owner approval.
async function verifiedTarget(c:{url:string,key:string,github:string},b:any){
 if(!b||!['mode,release_sha,shift_id,worker_run_id','expected_artifact,mode,release_sha,shift_id,worker_run_id'].includes(Object.keys(b).sort().join(','))||
  !UUID.test(b.shift_id||'')||!UUID.test(b.worker_run_id||'')||!SHA.test(b.release_sha||''))
  return response(400,'TARGET_REVIEW_EXACT_SIGNED_REQUEST_REQUIRED');
 const exact=exactMaintenanceTargetArtifact(b.expected_artifact);
 if(Object.hasOwn(b,'expected_artifact')&&(!exact||exact.shift_id!==b.shift_id))
  return response(400,'TARGET_REVIEW_EXACT_SIGNED_REQUEST_REQUIRED');
 const x=await rpc(c,'reality_read_signed_maintenance_install_target_review_v1',{
  p_shift_id:b.shift_id,p_worker_run_id:b.worker_run_id});
 if(x.status==='NO_SIGNED_MAINTENANCE_INSTALL_TARGET_REVIEW_DUE'&&
  x.installation_authorized===false&&x.repair_installed===false&&
  x.original_job_completed===false&&x.production_changed===false)
  return response(200,x.status);
 if(x.status!=='SIGNED_MAINTENANCE_EXACT_INSTALL_TARGET_REVIEW_DUE'||
  x.shift_id!==b.shift_id||!UUID.test(x.owner_id||'')||
  !UUID.test(x.maintenance_id||'')||
  x.reviewer_worker_run_id!==b.worker_run_id||
  x.artifact_worker_run_id===b.worker_run_id||
  !UUID.test(x.artifact_worker_run_id||'')||
  x.target_branch!==TARGET_BRANCH||
  !/^src\/[a-z0-9_./-]+\.js$/.test(x.source_path||'')||
  x.source_path.includes('..')||
  !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(x.source_ref||'')||
  !SHA.test(x.candidate_commit_sha||'')||
  !SHA.test(x.candidate_source_blob_sha||'')||
  !SHA.test(x.historical_source_blob_sha||'')||
  !HASH.test(x.case_ci_receipt_sha256||'')||
  !HASH.test(x.artifact_receipt_sha256||'')||
  x.installation_authorized!==false||x.original_job_completed!==false||
  x.owner_approval_ready!==false||x.production_changed!==false||
  x.new_shift_started!==false)
  fail('TARGET_REVIEW_OWNER_WARRANT_OR_ARTIFACT_UNVERIFIED');
 if(exact&&!matchesExactMaintenanceTargetArtifact(exact,x))
  return response(200,'EXACT_MAINTENANCE_TARGET_ARTIFACT_SCOPE_MISMATCH_NO_REPLAY');
 const ref=await github(c,'/git/ref/heads/'+TARGET_BRANCH);
 if(ref.ref!=='refs/heads/'+TARGET_BRANCH||!SHA.test(ref.object?.sha||''))
  fail('TARGET_REVIEW_TARGET_BRANCH_UNVERIFIED');
 const [candidate,target]=await Promise.all([
  verifiedGithubBlob(c,x.source_path,x.candidate_commit_sha),
  verifiedGithubBlob(c,x.source_path,ref.object.sha)
 ]);
 if(!candidate||!target||candidate.sha!==x.candidate_source_blob_sha)
  return response(200,'SIGNED_MAINTENANCE_INSTALL_TARGET_PROVIDER_PROOF_UNAVAILABLE',{
   maintenance_id:x.maintenance_id});
 if(target.sha!==x.historical_source_blob_sha)
  return response(200,'SIGNED_MAINTENANCE_INSTALL_TARGET_SOURCE_DRIFT_REQUALIFICATION_REQUIRED',{
   maintenance_id:x.maintenance_id});
 const second=await github(c,'/git/ref/heads/'+TARGET_BRANCH);
 if(second.ref!==ref.ref||second.object?.sha!==ref.object.sha)
  return response(200,'SIGNED_MAINTENANCE_INSTALL_TARGET_SOURCE_DRIFT_REQUALIFICATION_REQUIRED',{
   maintenance_id:x.maintenance_id});
 const y=await rpc(c,'reality_record_signed_maintenance_install_target_review_v1',{
  p_shift_id:b.shift_id,p_worker_run_id:b.worker_run_id,
  p_maintenance_id:x.maintenance_id,p_candidate_blob_sha:candidate.sha,
  p_target_branch:TARGET_BRANCH,p_target_head_sha:ref.object.sha,
  p_target_existing_blob_sha:target.sha});
 if(y.status!=='EXACT_SIGNED_MAINTENANCE_INSTALL_TARGET_INDEPENDENTLY_REVIEWED'||
  y.shift_id!==b.shift_id||y.owner_id!==x.owner_id||
  y.maintenance_id!==x.maintenance_id||
  y.candidate_commit_sha!==x.candidate_commit_sha||
  y.candidate_source_blob_sha!==candidate.sha||
  y.target_branch!==TARGET_BRANCH||y.target_head_sha!==ref.object.sha||
  y.target_existing_blob_sha!==target.sha||
  !HASH.test(y.target_review_receipt_sha256||'')||
  y.owner_approval_ready!==false||y.installation_authorized!==false||
  y.repair_installed!==false||y.original_job_completed!==false||
  y.production_changed!==false||y.new_shift_started!==false)
  fail('TARGET_REVIEW_DURABLE_INDEPENDENT_RECEIPT_UNVERIFIED');
 return response(200,y.status,{
  ...(exact?{source_ref:x.source_ref,case_ci_receipt_sha256:x.case_ci_receipt_sha256,
   artifact_receipt_sha256:x.artifact_receipt_sha256,github_artifact_digest:x.github_artifact_digest}:{}),
  maintenance_id:y.maintenance_id,owner_id:y.owner_id,shift_id:y.shift_id,
  candidate_commit_sha:y.candidate_commit_sha,
  candidate_source_blob_sha:y.candidate_source_blob_sha,
  target_branch:y.target_branch,target_head_sha:y.target_head_sha,
  target_existing_blob_sha:y.target_existing_blob_sha,
  target_review_receipt_sha256:y.target_review_receipt_sha256,
  install_target_verified:true,owner_approval_ready:false,repair_installed:false});
}

// Read-only release evidence through the existing protected broker.
// No generic URL, new credential, provider write or authority grant.
async function verifiedReleaseCi(c:{url:string,key:string,github:string},b:any){
 const admission=b.original_work_id===null;
 const diagnostic=b.diagnostic_only===true;
 // Exact-commit discovery uses the same scope check and exact run readback.
 // Null IDs mean discover; mixed null/explicit IDs remain invalid.
 const discover=diagnostic&&!admission&&b.lifecycle_run_id===null&&b.gateway_run_id===null&&b.diagnostic_run_id===null;
 const triage=diagnostic&&b.builder_failure_triage_v1===true;
 const pinnedReview=Object.hasOwn(b,'pinned_builder_triage_event_id');
 const targetReview=Object.hasOwn(b,'exact_target_review_artifact')||Object.hasOwn(b,'target_review_run_id');
 const targetArtifact=targetReview?exactMaintenanceTargetArtifact(b.exact_target_review_artifact):null;
 const keys=targetReview?
  'continuity_head_sha256,continuity_revision,continuity_root_id,exact_target_review_artifact,gateway_run_id,lifecycle_run_id,mode,original_work_id,owner_id,plan_fingerprint,qualifier_receipt_sha256,release_ref,release_sha,shift_id,source_ref,target_review_run_id':diagnostic?
  'continuity_head_sha256,continuity_revision,continuity_root_id,diagnostic_evidence_sha256,diagnostic_incident_id,diagnostic_only,diagnostic_run_id,gateway_run_id,lifecycle_run_id,mode,original_work_id,owner_id,plan_fingerprint,qualifier_receipt_sha256,release_ref,release_sha,shift_id,source_ref':admission?
  'admission_run_id,continuity_head_sha256,continuity_revision,continuity_root_id,gateway_run_id,lifecycle_run_id,mode,original_work_id,owner_id,plan_fingerprint,release_ref,release_sha,shift_id,source_head_sha,source_manifest_sha256,source_plan_digest_sha256,source_plan_id,source_proof_sha256,source_ref':
  'continuity_head_sha256,continuity_revision,continuity_root_id,gateway_run_id,lifecycle_run_id,mode,original_work_id,owner_id,plan_fingerprint,qualifier_receipt_sha256,release_ref,release_sha,shift_id,source_ref';
 const expectedKeys=pinnedReview?[...keys.split(','),'pinned_builder_triage_event_id'].sort().join(','):
  triage?'builder_failure_incident_id,builder_failure_receipt_sha256,builder_failure_triage_v1,'+keys:keys;
 if(Object.keys(b).sort().join(',')!==expectedKeys||
  (pinnedReview&&(!diagnostic||triage||!UUID.test(b.pinned_builder_triage_event_id||'')))||
  (targetReview&&(diagnostic||admission||!targetArtifact||
   targetArtifact.owner_id!==b.owner_id||targetArtifact.shift_id!==b.shift_id||targetArtifact.source_ref!==b.source_ref||
   !Number.isSafeInteger(b.target_review_run_id)||b.target_review_run_id<1||
   b.target_review_run_id===b.lifecycle_run_id||b.target_review_run_id===b.gateway_run_id))||
  (triage&&(!UUID.test(b.builder_failure_incident_id||'')||!HASH.test(b.builder_failure_receipt_sha256||'')))||
  (diagnostic&&(admission||!UUID.test(b.diagnostic_incident_id||'')||!HASH.test(b.diagnostic_evidence_sha256||'')||
   (!discover&&(!Number.isSafeInteger(b.diagnostic_run_id)||b.diagnostic_run_id<1||b.diagnostic_run_id===b.lifecycle_run_id||b.diagnostic_run_id===b.gateway_run_id))))||
  !UUID.test(b.owner_id||'')||!UUID.test(b.shift_id||'')||!UUID.test(b.continuity_root_id||'')||
  (admission?(!UUID.test(b.source_plan_id||'')||!SHA.test(b.source_head_sha||'')||
   !HASH.test(b.source_proof_sha256||'')||!HASH.test(b.source_manifest_sha256||'')||!HASH.test(b.source_plan_digest_sha256||'')||
   !Number.isSafeInteger(b.admission_run_id)||b.admission_run_id<1||b.admission_run_id===b.lifecycle_run_id||b.admission_run_id===b.gateway_run_id||
   !/^https:\/\/github[.]com\/maloney2323\/Reality\/pull\/[1-9][0-9]*$/.test(b.source_ref||'')):
   (!/^work:[a-f0-9]{32}$/.test(b.original_work_id||'')||!HASH.test(b.qualifier_receipt_sha256||'')))||
  !HASH.test(b.continuity_head_sha256||'')||!HASH.test(b.plan_fingerprint||'')||
  !Number.isSafeInteger(b.continuity_revision)||b.continuity_revision<1||
  !SHA.test(b.release_sha||'')||!(/^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/).test(b.release_ref||'')||
  !/^https:\/\/github[.]com\/maloney2323\/Reality\/(issues|pull)\/[1-9][0-9]*$/.test(b.source_ref||'')||
  (!discover&&(!Number.isSafeInteger(b.lifecycle_run_id)||b.lifecycle_run_id<1||
  !Number.isSafeInteger(b.gateway_run_id)||b.gateway_run_id<1||b.gateway_run_id===b.lifecycle_run_id)))
  return response(400,'RELEASE_CI_BROKER_EXACT_SCOPE_REQUIRED');
 async function scopeCurrent(){
  const p=await rpc(c,'reality_read_current_final_loop_proof_envelope_v1',{p_shift_id:b.shift_id});
  const g=await rpc(c,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:b.shift_id});
  const jobs=Array.isArray(p.jobs)?p.jobs.filter((j:any)=>j.original_work_id===b.original_work_id&&j.source_ref===b.source_ref):[];
  const hs=Array.isArray(g.obligations)?g.obligations.filter((j:any)=>j.original_work_id===b.original_work_id&&j.source_ref===b.source_ref):[];
  const common=p.status==='FINAL_LOOP_FROZEN_SCOPE_VERIFIED_ORIGINAL_ACCEPTANCE_PENDING'&&
   p.read_only===true&&p.independent_owner_scope_verified===true&&
   (g.status==='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'||(diagnostic&&g.status==='FINAL_LOOP_SHARED_CONTINUITY_HANDOFF_PROOF_GAP'))&&
   p.owner_id===b.owner_id&&g.owner_id===b.owner_id&&p.shift_id===b.shift_id&&g.shift_id===b.shift_id&&
   p.plan_fingerprint===b.plan_fingerprint&&p.continuity_root_id===b.continuity_root_id&&g.continuity_root_id===b.continuity_root_id&&
   p.continuity_head_sha256===b.continuity_head_sha256&&g.continuity_head_sha256===b.continuity_head_sha256&&
   p.revision===b.continuity_revision&&g.revision===b.continuity_revision&&
   jobs.length===1&&jobs[0].independent_source_proof_verified===true&&hs.length===1;
  if(!common)return false;
  if(targetReview){
   if(p.execution_authorized!==false||p.installation_authorized!==false||p.production_changed!==false||
    g.read_only!==true||g.execution_authorized!==false||g.production_changed!==false||
    hs[0].qualifier_digest_verified!==true||hs[0].continuity_identity_verified!==true||
    hs[0].independent_original_outcome_verified!==false||hs[0].qualifier_receipt_sha256!==b.qualifier_receipt_sha256||
    hs[0].internal_maintenance_independent_frozen_ci_verified!==true||
    hs[0].internal_maintenance_verifier_receipt_sha256!==targetArtifact?.case_ci_receipt_sha256)return false;
   const artifacts=await rpc(c,'reality_read_owner_maintenance_verified_artifacts_v1',{p_owner_id:b.owner_id});
   if(artifacts?.status!=='OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY'||artifacts.owner_id!==b.owner_id||
    artifacts.installation_authorized!==false||artifacts.production_changed!==false||
    !Array.isArray(artifacts.items)||artifacts.count!==artifacts.items.length)return false;
   return artifacts.items.filter((x:any)=>x?.install_target_verified===false&&x.repair_installed===false&&
    x.installation_authorized===false&&x.owner_approval_ready===false&&x.original_job_completed===false&&
    matchesExactMaintenanceTargetArtifact(targetArtifact,{...x,owner_id:artifacts.owner_id,artifact_receipt_sha256:x.review_receipt_sha256})).length===1;
  }
  if(triage){
   const saved=await rpc(c,'reality_read_current_saved_builder_triage_release_evidence_v1',{p_shift_id:b.shift_id});
   return p.execution_authorized===false&&p.installation_authorized===false&&p.production_changed===false&&
    g.read_only===true&&g.execution_authorized===false&&g.production_changed===false&&
    jobs[0].source_phase==='BLOCKED'&&hs[0].source_proof_verified===true&&
    saved?.status==='CURRENT_SAVED_BUILDER_TRIAGE_RELEASE_EVIDENCE_VERIFIED'&&
    saved.owner_id===b.owner_id&&saved.shift_id===b.shift_id&&saved.original_work_id===b.original_work_id&&
    saved.source_ref===b.source_ref&&saved.builder_failure_incident_id===b.builder_failure_incident_id&&
    saved.builder_failure_receipt_sha256===b.builder_failure_receipt_sha256&&
    saved.diagnostic_incident_id===b.diagnostic_incident_id&&saved.diagnostic_evidence_sha256===b.diagnostic_evidence_sha256&&
    saved.continuity_root_id===b.continuity_root_id&&saved.continuity_head_sha256===b.continuity_head_sha256&&
    saved.continuity_revision===b.continuity_revision&&saved.plan_fingerprint===b.plan_fingerprint&&
    saved.qualifier_receipt_sha256===b.qualifier_receipt_sha256&&
    saved.read_only===true&&saved.replay_authorized===false&&saved.execution_authorized===false;
  }
  if(diagnostic){
   const d=await rpc(c,pinnedReview?'reality_read_current_pinned_builder_triage_review_v1':
    'reality_read_qualifier_architecture_diagnostic_v1',{p_shift_id:b.shift_id});
   // A current exact diagnostic incident is investigation evidence, not execution authority.
   return p.execution_authorized===false&&p.installation_authorized===false&&p.production_changed===false&&
    g.read_only===true&&g.execution_authorized===false&&g.production_changed===false&&
    jobs[0].source_phase==='BLOCKED'&&hs[0].source_proof_verified===true&&
    d?.status==='EXACT_QUALIFIER_DIAGNOSTIC_DEMAND_READ_ONLY'&&d.owner_id===b.owner_id&&d.shift_id===b.shift_id&&
    (!pinnedReview||d.pinned_builder_triage_event_id===b.pinned_builder_triage_event_id)&&
    d.original_work_id===b.original_work_id&&d.source_ref===b.source_ref&&d.plan_fingerprint===b.plan_fingerprint&&
    d.continuity_root_id===b.continuity_root_id&&d.continuity_revision===b.continuity_revision&&d.continuity_head_sha256===b.continuity_head_sha256&&
    d.qualifier_receipt_sha256===b.qualifier_receipt_sha256&&d.diagnostic_incident_id===b.diagnostic_incident_id&&
    d.diagnostic_evidence_sha256===b.diagnostic_evidence_sha256&&d.signal_integrity_state==='INDETERMINATE_MISSING_EVIDENCE'&&
    d.diagnostic_only===true&&d.read_only===true&&d.execution_authorized===false&&d.replay_authorized===false&&
    d.installation_authorized===false&&d.original_job_completed===false&&d.production_changed===false;
  }
  if(admission){
   const staged=await rpc(c,'reality_read_final_loop_pr_source_plans_v1',{p_shift_id:b.shift_id});
   const plans=Array.isArray(staged.plans)?staged.plans.filter((x:any)=>x.plan_id===b.source_plan_id&&x.source_ref===b.source_ref):[];
   return p.execution_authorized===false&&p.production_changed===false&&g.read_only===true&&g.execution_authorized===false&&
    g.production_changed===false&&g.first_signal_anchor_verified===true&&g.worldline_parent_links_verified===true&&
    g.shift_scope_authority_event_present===true&&g.unverified_handoffs===0&&
    jobs[0].source_phase==='NOT_ADMITTED'&&jobs[0].source_proof_sha256===b.source_proof_sha256&&
    hs[0].status==='SOURCE_NOT_ADMITTED'&&hs[0].source_proof_verified===true&&
    hs[0].continuity_identity_verified===true&&hs[0].execution_permitted_by_handoff===false&&
    staged.status==='FINAL_LOOP_PROPOSED_SOURCE_PLANS_NOT_EXECUTABLE'&&staged.owner_id===b.owner_id&&
    staged.shift_id===b.shift_id&&staged.plan_fingerprint===b.plan_fingerprint&&staged.read_only===true&&staged.execution_authorized===false&&
    plans.length===1&&plans[0].parent_original_work_id===null&&plans[0].parent_source_phase==='NOT_ADMITTED'&&
    plans[0].source_head_sha===b.source_head_sha&&plans[0].source_manifest_sha256===b.source_manifest_sha256&&
    plans[0].source_plan_digest_sha256===b.source_plan_digest_sha256&&
    plans[0].state==='PROPOSED_SOURCE_PLAN_AWAITING_INDEPENDENT_ADMISSION';
  }
  return hs[0].qualifier_digest_verified===true&&hs[0].continuity_identity_verified===true&&
   hs[0].independent_original_outcome_verified===false&&hs[0].qualifier_receipt_sha256===b.qualifier_receipt_sha256;
 }
 if(!await scopeCurrent())return response(409,'RELEASE_CI_BROKER_CURRENT_AUTHORITY_UNVERIFIED');
 const repo=REPO.slice('https://api.github.com/repos/'.length);
 let publicIdentity:any=null;
 if(diagnostic){
  try{publicIdentity=await publicReleaseCiRead('');}
  catch(e){return response(503,'RELEASE_CI_BROKER_PROVIDER_READ_UNAVAILABLE',
   {failed_operation:'GITHUB_PUBLIC_REPOSITORY_READ',provider_http_status:Number.isInteger((e as any)?.providerHttpStatus)?(e as any).providerHttpStatus:null});}
  if(publicIdentity?.full_name!==repo||publicIdentity.private!==false||publicIdentity.visibility!=='public'||
   !Number.isSafeInteger(publicIdentity.id)||publicIdentity.id<1)
   return response(409,'RELEASE_CI_BROKER_PUBLIC_REPOSITORY_IDENTITY_UNVERIFIED');
 }
 const readCi=(path:string)=>diagnostic?publicReleaseCiRead(path):github(c,path);
 const repoMatches=(r:any)=>r?.full_name===repo&&(!diagnostic||
  (r.id===publicIdentity.id&&r.private===false));
 const paths=['.github/workflows/reality-final-loop-engine-v1-ci.yml','.github/workflows/reality-governed-openai-gateway-isolated-20261108.yml'];
 const names=['Reality Final Loop Engine lifecycle acceptance','Reality — Isolated governed OpenAI gateway proof'];
 const ids=[b.lifecycle_run_id,b.gateway_run_id];
 if(admission||diagnostic||targetReview){ids.push(targetReview?b.target_review_run_id:diagnostic?b.diagnostic_run_id:b.admission_run_id);paths.push('.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml');names.push('Reality shared Continuity and independent verifier handoff acceptance');}
 let qualificationSet=null;
 if(discover||targetReview){
  // Read the complete exact-commit set, never a mutable branch's latest result.
  // Artifact-to-installation review requires the current full release matrix.
  // Keep the existing diagnostic-discovery floor separate from that gate.
  // Every returned workflow must pass; incomplete pagination, ambiguous
  // duplicate workflow/event pairs, other commits/branches and foreign repos fail.
  // Both push and pull_request may legitimately report the same workflow.
  // Every run must pass; count distinct workflows, not duplicate trigger events.
  let listing:any;
   try{listing=await readCi('/actions/runs?head_sha='+encodeURIComponent(b.release_sha)+'&per_page=100');}
   catch(e){return response(503,'RELEASE_CI_BROKER_PROVIDER_READ_UNAVAILABLE',
    {failed_operation:'GITHUB_EXACT_RELEASE_CI_LIST_READ',provider_http_status:Number.isInteger((e as any)?.providerHttpStatus)?(e as any).providerHttpStatus:null});}
  const all=Array.isArray(listing.workflow_runs)?listing.workflow_runs:[];
  if(!Number.isSafeInteger(listing.total_count)||listing.total_count!==all.length||all.length>100||
   all.some((r:any)=>!Number.isSafeInteger(r.id)||r.id<1||r.head_sha!==b.release_sha||
    r.head_branch!==b.release_ref||!repoMatches(r.repository)||
    !/^\.github\/workflows\/[A-Za-z0-9._-]+\.ya?ml$/.test(r.path||'')||
    r.status!=='completed'||r.conclusion!=='success'||!['push','pull_request'].includes(r.event))||
   new Set(all.map((r:any)=>r.path+'|'+r.event)).size!==all.length||new Set(all.map((r:any)=>r.id)).size!==all.length)
   return response(409,'RELEASE_CI_BROKER_QUALIFICATION_SET_NOT_PASSED');
  const byPath=new Map<string,any[]>();
  for(const run of all){const group=byPath.get(run.path)??[];group.push(run);byPath.set(run.path,group);}
  if(byPath.size<(targetReview?47:44)||[...byPath.values()].some(group=>new Set(group.map(r=>r.name)).size!==1))
   return response(409,'RELEASE_CI_BROKER_QUALIFICATION_SET_NOT_PASSED');
  for(let i=0;i<paths.length;i++){
   const group=byPath.get(paths[i]);
   if(!group||group.some(r=>r.name!==names[i]))return response(409,'RELEASE_CI_BROKER_REQUIRED_WORKFLOW_UNVERIFIED');
   if(targetReview){
    if(!group.some(r=>r.id===ids[i]))return response(409,'RELEASE_CI_BROKER_TARGET_REVIEW_PIN_NOT_IN_QUALIFIED_SET');
   }else ids[i]=(group.find(r=>r.event==='pull_request')??group[0]).id;
  }
  qualificationSet={release_sha:b.release_sha,release_ref:b.release_ref,workflow_count:byPath.size,passed_count:byPath.size,complete:true};
 }
 const runs=[];
 for(let i=0;i<ids.length;i++){
  let r:any;
  try{r=await readCi('/actions/runs/'+ids[i])}
  catch(e){return response(503,'RELEASE_CI_BROKER_PROVIDER_READ_UNAVAILABLE',{failed_operation:i===0?'GITHUB_LIFECYCLE_CI_READ':i===1?'GITHUB_GATEWAY_CI_READ':diagnostic?'GITHUB_DIAGNOSTIC_CI_READ':'GITHUB_ADMISSION_CI_READ',provider_http_status:Number.isInteger((e as any)?.providerHttpStatus)?(e as any).providerHttpStatus:null})}
  if(r.id!==ids[i]||r.head_sha!==b.release_sha||r.head_branch!==b.release_ref||
   !repoMatches(r.repository)||r.name!==names[i]||r.path!==paths[i]||
   r.status!=='completed'||r.conclusion!=='success'||!['push','pull_request'].includes(r.event))
   return response(409,'RELEASE_CI_BROKER_EXACT_RUN_UNVERIFIED');
  runs.push({id:r.id,head_sha:r.head_sha,head_branch:r.head_branch,name:r.name,path:r.path,
   status:r.status,conclusion:r.conclusion,event:r.event,repository:{full_name:repo}});
 }
 let activationArtifact=null,triageAcceptance=null;
 if(diagnostic){
  let result:any;
   try{result=await readCi('/actions/runs/'+ids[2]+'/artifacts?per_page=100');}
   catch(e){return response(503,'RELEASE_CI_BROKER_PROVIDER_READ_UNAVAILABLE',{failed_operation:'GITHUB_RELEASE_ARTIFACT_READ',provider_http_status:Number.isInteger((e as any)?.providerHttpStatus)?(e as any).providerHttpStatus:null});}
  const artifacts=(Array.isArray(result?.artifacts)?result.artifacts:[]).filter((x:any)=>
   x.name==='reality-qualified-release-source-bundle'&&x.expired===false&&
   Number.isSafeInteger(x.id)&&x.id>0&&HASH.test(x.digest||'')&&
   (!x.workflow_run||(x.workflow_run.id===ids[2]&&x.workflow_run.head_sha===b.release_sha)));
  if(artifacts.length===1)activationArtifact={artifact_id:artifacts[0].id,artifact_sha256:artifacts[0].digest,
   artifact_kind:'GITHUB_CI_SOURCE_BUNDLE',release_sha:b.release_sha,run_id:ids[2]};
  if(triage){
   let jobs:any;
   try{jobs=await readCi('/actions/runs/'+ids[2]+'/jobs?per_page=100');}
   catch{return response(503,'RELEASE_CI_BROKER_TRIAGE_ACCEPTANCE_JOBS_UNAVAILABLE');}
   const runMatches=(x:any)=>x.run_id===ids[2]&&x.head_sha===b.release_sha&&x.status==='completed'&&x.conclusion==='success';
   const matched=(Array.isArray(jobs?.jobs)?jobs.jobs:[]).filter((x:any)=>
    x.name==='prove-recovery-ledger-postgres'&&runMatches(x)&&Number.isSafeInteger(x.id)&&x.id>0&&
    Array.isArray(x.steps)&&x.steps.some((step:any)=>step.name==='Prove exact saved-failure triage with two different originals'&&
     step.status==='completed'&&step.conclusion==='success'));
   const proof=(Array.isArray(result?.artifacts)?result.artifacts:[]).filter((x:any)=>
    x.name==='reality-saved-builder-triage-acceptance-v1'&&x.expired===false&&
    Number.isSafeInteger(x.id)&&x.id>0&&HASH.test(x.digest||'')&&
    Number.isSafeInteger(x.size_in_bytes)&&x.size_in_bytes>0&&x.size_in_bytes<=65536&&
    x.workflow_run?.id===ids[2]&&x.workflow_run?.head_sha===b.release_sha);
   if(matched.length!==1||proof.length!==1)return response(409,'RELEASE_CI_BROKER_EXACT_TRIAGE_ACCEPTANCE_UNVERIFIED');
   triageAcceptance={kind:'GITHUB_CI_SAVED_BUILDER_TRIAGE_ACCEPTANCE',release_sha:b.release_sha,run_id:ids[2],
    job_id:matched[0].id,artifact_id:proof[0].id,artifact_sha256:proof[0].digest};
  }
 }
 if(!await scopeCurrent())return response(409,'RELEASE_CI_BROKER_CONTINUITY_CHANGED');
 return response(200,'RELEASE_CI_BROKER_EXACT_READBACK',{scope:b,lifecycle:runs[0],gateway:runs[1],...(admission||targetReview?{admission:runs[2]}:{}),...(diagnostic?{diagnostic:runs[2],activation_artifact:activationArtifact}:{}),
  ...(qualificationSet?{qualification_set:qualificationSet}:{}),...(triageAcceptance?{builder_failure_triage_acceptance:triageAcceptance}:{}),
  ...(diagnostic?{public_repository_independently_verified:true,public_repository_id:publicIdentity.id,ci_read_policy:'PUBLIC_DIAGNOSTIC_EXACT_READ_ONLY'}:{}),
  provider_read_observed:true,credential_values_exposed:false});
}
// Exact signed terminal evidence transport. The existing verifier, not this
// broker, evaluates the technical result. No dispatch, mutation or new warrant.
async function terminalTechnicalCi(c:{url:string,key:string,github:string},b:any){
 if(!b||Array.isArray(b)||Object.keys(b).sort().join(',')!==
  'event_id,mode,release_sha,shift_id,worker_run_id'||
  !UUID.test(b.shift_id||'')||!UUID.test(b.event_id||'')||
  !UUID.test(b.worker_run_id||'')||!SHA.test(b.release_sha||''))
  return response(400,'TERMINAL_CI_BROKER_EXACT_SCOPE_REQUIRED');
 const branch='feature/final-loop-governed-qualification-handoff-20261123';
 const dirPath='reality-final-loop-recovery-case-specs';
 const workflow='.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml';
 const workflowName='Reality shared Continuity and independent verifier handoff acceptance';
 async function scope(){
  const x=await rpc(c,'reality_read_final_loop_terminal_technical_context_v1',{
   p_shift_id:b.shift_id,p_event_id:b.event_id,p_worker_run_id:b.worker_run_id});
  const t=x.terminal_history;
  if(x.status!=='TERMINAL_TECHNICAL_CONTEXT_VERIFIED_READ_ONLY'||
   x.shift_id!==b.shift_id||x.event_id!==b.event_id||x.worker_run_id!==b.worker_run_id||
   x.running_release_sha!==b.release_sha||x.running_release_ref!==branch||
   !UUID.test(x.release_claim_id||'')||!UUID.test(x.owner_id||'')||
   !UUID.test(x.continuity_root_id||'')||!/^work:[a-f0-9]{32}$/.test(x.original_work_id||'')||
   !/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(x.source_ref||'')||
   !SHA.test(x.frozen_source_head_sha||'')||!HASH.test(x.continuity_head_sha256||'')||
   !Number.isSafeInteger(x.continuity_revision)||x.continuity_revision<1||
   !HASH.test(x.qualifier_receipt_sha256||'')||!HASH.test(x.review_receipt_sha256||'')||
   !HASH.test(x.investigation_receipt_sha256||'')||x.read_only!==true||
   x.execution_authorized!==false||x.replay_authorized!==false||
   x.installation_authorized!==false||x.original_job_completed!==false||x.production_changed!==false||
   x.new_attempt_authorized!==false||x.previous_attempt_budget_preserved!==true||
   t?.remaining_attempts!==0||t.replay_permitted!==false||t.new_attempt_authorized!==false||
   !UUID.test(t.maintenance_id||'')||!HASH.test(t.independent_diagnostic_receipt_sha256||''))
    return null;
  return {owner_id:x.owner_id,shift_id:x.shift_id,event_id:x.event_id,worker_run_id:x.worker_run_id,
   release_claim_id:x.release_claim_id,release_sha:x.running_release_sha,release_ref:x.running_release_ref,
   original_work_id:x.original_work_id,source_ref:x.source_ref,source_revision:x.frozen_source_head_sha,
   continuity_root_id:x.continuity_root_id,continuity_revision:x.continuity_revision,
   continuity_head_sha256:x.continuity_head_sha256,qualifier_receipt_sha256:x.qualifier_receipt_sha256,
   review_receipt_sha256:x.review_receipt_sha256,investigation_receipt_sha256:x.investigation_receipt_sha256,
   maintenance_id:t.maintenance_id,diagnostic_receipt_sha256:t.independent_diagnostic_receipt_sha256};
 }
 const before=await scope();
 if(!before)return response(409,'TERMINAL_CI_BROKER_CURRENT_AUTHORITY_UNVERIFIED');
 let operation='EXACT_WORKFLOW_RUN',httpStatus:number|null=null;
 async function read(path:string){
  const r=await fetch(REPO+path,{method:'GET',redirect:'error',cache:'no-store',
   signal:AbortSignal.timeout(10000),headers:{authorization:'Bearer '+c.github,
    accept:'application/vnd.github+json','x-github-api-version':'2022-11-28',
    'user-agent':'Reality-terminal-technical-evidence-readonly-v1'}});
  if(!r.ok){httpStatus=r.status;throw Error('TERMINAL_CI_PROVIDER_READ_FAILED');}
  return r.json();
 }
 try{
  const runs=await read('/actions/workflows/reality-shared-continuity-verifier-handoff-v1.yml/runs?branch='+
   encodeURIComponent(branch)+'&head_sha='+b.release_sha+'&per_page=15');
  const matched=(Array.isArray(runs?.workflow_runs)?runs.workflow_runs:[]).filter((r:any)=>
   r.name===workflowName&&r.path===workflow&&r.head_branch===branch&&r.head_sha===b.release_sha&&
   r.repository?.full_name==='maloney2323/Reality'&&['push','pull_request'].includes(r.event)&&
   r.status==='completed'&&r.conclusion==='success'&&Number.isSafeInteger(r.id)&&r.id>0);
  if(!matched.length)return response(409,'TERMINAL_CI_BROKER_EXACT_RUN_PENDING');
  const r=matched.sort((a:any,z:any)=>z.id-a.id)[0];
  const run={id:r.id,name:r.name,path:r.path,head_branch:r.head_branch,head_sha:r.head_sha,
   repository:{full_name:r.repository.full_name},event:r.event,status:r.status,conclusion:r.conclusion};
  operation='EXACT_CASE_DIRECTORY';
  const dir=await read('/contents/'+dirPath+'?ref='+b.release_sha);
  if(!Array.isArray(dir)||dir.length<1||dir.length>8||dir.some((f:any)=>
   f.type!=='file'||!/^[-a-z0-9]+\.json$/.test(f.name||'')||f.path!==dirPath+'/'+f.name||!SHA.test(f.sha||'')))
   return response(409,'TERMINAL_CI_BROKER_CASE_DIRECTORY_UNVERIFIED');
  let selected:any=null,entry:any=null;
  for(const f of dir){
   operation='EXACT_CASE_BLOB';
   const v=await read('/contents/'+f.path+'?ref='+b.release_sha);
   if(v?.path!==f.path||v.sha!==f.sha||v.encoding!=='base64'||!Number.isSafeInteger(v.size)||
    v.size<500||v.size>12000||typeof v.content!=='string'||v.content.length>20000)
    return response(409,'TERMINAL_CI_BROKER_CASE_BLOB_UNVERIFIED');
   const bytes=Uint8Array.from(atob(v.content.replace(/\s/g,'')),k=>k.charCodeAt(0));
   if(bytes.length!==v.size||await gitBlobSha(bytes)!==v.sha)
    return response(409,'TERMINAL_CI_BROKER_CASE_BLOB_HASH_MISMATCH');
   const spec=JSON.parse(new TextDecoder().decode(bytes));
   if(spec.original_work_id!==before.original_work_id||spec.source_ref!==before.source_ref||
    spec.maintenance_id!==before.maintenance_id)continue;
   if(selected||spec.owner_id!==before.owner_id||spec.shift_id!==before.shift_id||
    spec.continuity_root_id!==before.continuity_root_id||spec.source_head_sha!==before.source_revision||
    spec.independent_prior_ci_diagnostic_receipt_sha256!==before.diagnostic_receipt_sha256)
    return response(409,'TERMINAL_CI_BROKER_CASE_SCOPE_UNVERIFIED');
   selected={path:v.path,sha:v.sha,size:v.size,encoding:v.encoding,content:v.content};
   entry={type:f.type,name:f.name,path:f.path,sha:f.sha};
  }
  if(!selected)return response(409,'TERMINAL_CI_BROKER_EXACT_CASE_MISSING');
  operation='EXACT_WORKFLOW_JOB';
  const jobs=await read('/actions/runs/'+run.id+'/jobs?per_page=100');
  operation='EXACT_WORKFLOW_ARTIFACT';
  const arts=await read('/actions/runs/'+run.id+'/artifacts?per_page=100');
  const js=(Array.isArray(jobs?.jobs)?jobs.jobs:[]).filter((j:any)=>j.name==='prove-cross-layer-continuity'&&
   j.run_id===run.id&&j.head_sha===b.release_sha&&j.status==='completed'&&j.conclusion==='success'&&
   Number.isSafeInteger(j.id)&&j.id>0&&Array.isArray(j.steps)&&
   ['Execute genuine historical RED and corrected GREEN for source-bound technical blocker',
    'Preserve case-specific RED and GREEN proof as CI artifact only'].every(n=>j.steps.some((s:any)=>s.name===n&&s.conclusion==='success')));
  const ar=(Array.isArray(arts?.artifacts)?arts.artifacts:[]).filter((a:any)=>
   a.name==='reality-final-loop-technical-recovery-frozen-red-green'&&a.expired===false&&
   a.workflow_run?.id===run.id&&a.workflow_run?.head_sha===b.release_sha&&HASH.test(a.digest||'')&&
   Number.isSafeInteger(a.id)&&a.id>0&&Number.isSafeInteger(a.size_in_bytes)&&a.size_in_bytes>500&&a.size_in_bytes<20000);
  if(js.length!==1||ar.length!==1)return response(409,'TERMINAL_CI_BROKER_JOB_OR_ARTIFACT_UNVERIFIED');
  const j=js[0],a=ar[0];
  operation='RECHECK_CURRENT_AUTHORITY';
  if(JSON.stringify(await scope())!==JSON.stringify(before))
   return response(409,'TERMINAL_CI_BROKER_CONTINUITY_CHANGED');
  return response(200,'TERMINAL_CI_BROKER_EXACT_READBACK',{scope:before,provider_read_observed:true,
   credential_values_exposed:false,run,entry,blob:selected,
   jobs:{jobs:[{id:j.id,name:j.name,run_id:j.run_id,head_sha:j.head_sha,status:j.status,conclusion:j.conclusion,
    steps:j.steps.filter((s:any)=>['Execute genuine historical RED and corrected GREEN for source-bound technical blocker',
     'Preserve case-specific RED and GREEN proof as CI artifact only'].includes(s.name)).map((s:any)=>({name:s.name,conclusion:s.conclusion}))}]},
   artifacts:{artifacts:[{id:a.id,name:a.name,digest:a.digest,expired:a.expired,size_in_bytes:a.size_in_bytes,
    workflow_run:{id:a.workflow_run.id,head_sha:a.workflow_run.head_sha}}]}});
 }catch{return response(503,'TERMINAL_CI_BROKER_PROVIDER_READ_UNAVAILABLE',{failed_operation:operation,provider_http_status:httpStatus});}
}

async function readExactSignedWorkerRoot(c:ReturnType<typeof config>,tree:any,releaseSha:string){
  const workerPath='api/reality/governed-employee-shift-worker.js';
  const workerEntries=tree.tree.filter((x:any)=>x?.path===workerPath);
  const root=workerEntries[0];
  if(workerEntries.length!==1||root?.type!=='blob'||!SHA.test(root.sha||'')||
     !Number.isSafeInteger(root.size)||root.size<1000)
   fail('PINNED_SIGNED_WORKER_TREE_ENTRY_UNVERIFIED');
  if(root.size>SIGNED_WORKER_ROOT_MAX_BYTES)
   return {tooLarge:true as const,sourceBytes:root.size};
  const worker=await github(c,'/contents/'+workerPath+'?ref='+releaseSha);
  const workerBytes=decodePinnedSignedWorkerRoot(worker,root,workerPath);
  if(await gitBlobSha(workerBytes)!==root.sha)
   fail('SIGNED_WORKER_GIT_SOURCE_HASH_INVALID');

  return {tooLarge:false as const,worker,workerBytes};
}

async function verifySavedBuilderSource(c:ReturnType<typeof config>,b:any){
 if(!b||Array.isArray(b)||Object.keys(b).sort().join(',')!=='event_id,failure_receipt_sha256,mode,worker_run_id'||
  !UUID.test(b.event_id||'')||!UUID.test(b.worker_run_id||'')||!HASH.test(b.failure_receipt_sha256||''))
  return response(400,'SIGNED_SOURCE_TRIAGE_EXACT_REQUEST_REQUIRED');
 const scope=()=>rpc(c,'reality_read_signed_builder_source_triage_scope_v1',{
  p_event_id:b.event_id,p_worker_run_id:b.worker_run_id,p_failure_receipt_sha256:b.failure_receipt_sha256
 });
 const before=await scope();
 if(before?.status!=='SIGNED_EXACT_BUILDER_SOURCE_TRIAGE_SCOPE_VERIFIED'||
  before.event_id!==b.event_id||before.triage_worker_run_id!==b.worker_run_id||
  before.failure_receipt_sha256!==b.failure_receipt_sha256||!SHA.test(before.failed_worker_release_sha||'')||
  !UUID.test(before.shift_id||'')||!UUID.test(before.maintenance_id||'')||
  before.read_only!==true||before.source_read_authorized!==true||before.replay_authorized!==false||
  before.execution_authorized!==false||before.installation_authorized!==false||before.production_changed!==false)
  return response(403,'SIGNED_SOURCE_TRIAGE_LIVE_SCOPE_REQUIRED');
 const release=before.failed_worker_release_sha;
 const commit=await github(c,'/git/commits/'+release);
 if(commit.sha!==release||!SHA.test(commit.tree?.sha||''))fail('PINNED_GIT_COMMIT_DRIFT');
 const tree=await github(c,'/git/trees/'+commit.tree.sha+'?recursive=1');
 if(tree.sha!==commit.tree.sha||tree.truncated===true||!Array.isArray(tree.tree))fail('PINNED_SOURCE_TREE_DRIFT');
 const check=await readExactSignedWorkerRoot(c,tree,release);
 if(JSON.stringify(await scope())!==JSON.stringify(before))
  return response(409,'SIGNED_SOURCE_TRIAGE_SCOPE_CHANGED_NO_REPLAY');
 if(check.tooLarge)return response(413,'SIGNED_SOURCE_BROKER_WORKER_SOURCE_TOO_LARGE',{
  source_bytes:check.sourceBytes,limit_bytes:SIGNED_WORKER_ROOT_MAX_BYTES,source_read_only:true
 });
 // Return evidence for this probe only. Do not return source bytes or grant
 // permission to run CI, retry, install, or complete the original job.
 const observation={
  event_id:b.event_id,worker_run_id:b.worker_run_id,shift_id:before.shift_id,
  maintenance_id:before.maintenance_id,failure_receipt_sha256:b.failure_receipt_sha256,
  pinned_release_sha:release,source_tree_sha:tree.sha,worker_source_blob_sha:check.worker.sha,
  source_bytes:check.workerBytes.length,observed_at:new Date().toISOString(),source_read_only:true,
  replay_authorized:false,execution_authorized:false,installation_authorized:false,
  production_changed:false,original_job_completed:false
 };
 const recorded=await rpc(c,'reality_record_signed_builder_source_triage_v1',{
  p_event_id:b.event_id,p_worker_run_id:b.worker_run_id,p_observation:observation
 });
 if(recorded?.status!=='SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED'||
  recorded.event_id!==b.event_id||recorded.worker_run_id!==b.worker_run_id||
  recorded.failure_receipt_sha256!==b.failure_receipt_sha256||!HASH.test(recorded.receipt_sha256||'')||
  recorded.reentry_authorized!==false||recorded.execution_authorized!==false||recorded.installation_authorized!==false||
  recorded.production_changed!==false||recorded.original_job_completed!==false)
  return response(409,'SIGNED_SOURCE_TRIAGE_RECEIPT_UNVERIFIED_NO_REPLAY');
 return response(200,'SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED',{
  ...observation,receipt_sha256:recorded.receipt_sha256,reentry_authorized:false
 });
}

Deno.serve(async req=>{
 try{
  if(req.method!=='POST')return response(405,'SIGNED_SOURCE_BROKER_POST_ONLY');

  // Platform admission must permit the separately scoped private mode.
  // The legacy maintenance branch continues to require service credentials.
  if(req.headers.get('x-reality-source-mode')==='historical_ppf_ledger'){
   if(req.headers.get('content-type')!=='application/json')
    return response(415,'HISTORICAL_LEDGER_JSON_REQUIRED');
   let pin,body;
   try{
    pin=JSON.parse(Deno.env.get('REALITY_BENCHMARK_PPF_HISTORICAL_SOURCE_SCOPE')||'null');
    if(!/^[a-f0-9]{64}$/.test(pin?.transport_key||'')||
       !same(req.headers.get('x-reality-historical-capability')||'','Bearer '+pin.transport_key))
     return response(403,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
    const length=Number(req.headers.get('content-length')||'0');
    if(!Number.isSafeInteger(length)||length<1||length>512)
     return response(400,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
    const raw=await req.text();
    if(raw.length!==length)return response(400,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
    body=JSON.parse(raw);
   }catch{return response(403,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');}
   const url=Deno.env.get('SUPABASE_URL')||'';
   const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')||'';
   if(url!=='https://'+PROJECT+'.supabase.co'||key.length<25)
    return response(503,'HISTORICAL_LEDGER_SOURCE_ENVIRONMENT_UNAVAILABLE');
   const result=await readPpfHistoricalLedgerViaBroker({
    body,authorization:req.headers.get('x-reality-historical-capability'),pin,
    checkGrant:async wanted=>{
     const r=await fetch('https://'+pin.isolate_host+'/api/reality/personal-chat?ppf_historical_grant_check=1',{
      method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5000),
      headers:{authorization:'Bearer '+pin.callback_key,'content-type':'application/json'},
      body:JSON.stringify({grant_id:wanted.grant_id,scope_fingerprint:wanted.scope_fingerprint})});
     return r.ok?await r.json():null;
    },
    readExact:async wanted=>{
     const r=await fetch(url+'/rest/v1/rpc/reality_read_exact_ppf_historical_ledger_v1',{
      method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5000),
      headers:{apikey:key,authorization:'Bearer '+key,'content-type':'application/json'},
      body:JSON.stringify({p_owner:wanted.owner_id,p_scope:wanted.scope_fingerprint,
       p_deployment:wanted.qualification_deployment_id,p_revision:wanted.qualification_revision})});
     return r.ok?await r.json():null;
    }
   });
   return response(result.status==='EXACT_HISTORICAL_PPF_LEDGER_READ'?200:403,result.status,result);
  }
  const c=config();
  if(!same(req.headers.get('apikey')||'',c.key)||
     !same(req.headers.get('authorization')||'','Bearer '+c.key))
   return response(403,'SIGNED_SOURCE_BROKER_SERVICE_AUTH_REQUIRED');
  if(req.headers.get('content-type')!=='application/json')
   return response(415,'SIGNED_SOURCE_BROKER_JSON_ONLY');
  const raw=await req.text();
  if(raw.length<120||raw.length>1800)
   return response(400,'SIGNED_SOURCE_BROKER_EXACT_BODY_REQUIRED');
  const b=JSON.parse(raw);
  if(b?.mode==='release_ci')return await verifiedReleaseCi(c,b);
  if(b?.mode==='terminal_ci')return await terminalTechnicalCi(c,b);
  if(raw.length>620&&!(b?.mode==='target'&&Object.hasOwn(b,'expected_artifact')))
   return response(400,'SIGNED_SOURCE_BROKER_EXACT_BODY_REQUIRED');
  if(b?.mode==='saved_builder_source_triage')return await verifySavedBuilderSource(c,b);
  if(b?.mode==='case_ci'){
   return await verifiedCaseCi(c,b);
  }
  if(b?.mode==='artifact'){
   return await verifiedArtifact(c,b);
  }
  if(b?.mode==='target'){
   return await verifiedTarget(c,b);
  }
  const testDraft=['test_manifest','test_source'].includes(b?.mode);
  const mode=testDraft?b.mode.slice(5):b?.mode;
  if(!b||Array.isArray(b)||typeof b!=='object'||
     !['manifest','source'].includes(mode)||
     !UUID.test(b.maintenance_id||'')||
     !UUID.test(b.request_id||'')||
     !SHA.test(b.release_sha||'')||
     Object.keys(b).sort().join(',')!==
      (mode==='manifest'?'maintenance_id,mode,release_sha,request_id':
       'maintenance_id,mode,release_sha,request_id,target_path')||
     (mode==='source'&&(!FILE.test(b.target_path||'')||
       b.target_path.includes('..')||b.target_path.includes('//'))))
   return response(400,'SIGNED_SOURCE_BROKER_SCOPE_INVALID');
  const scope=await rpc(c,testDraft?'reality_read_signed_maintenance_frozen_test_draft_scope_v1':
   'reality_read_signed_maintenance_repair_source_scope_v1',{
   p_maintenance_id:b.maintenance_id,p_request_id:b.request_id,
   p_release_sha:b.release_sha
  });
  if(scope.status!=='SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED'||
     scope.maintenance_id!==b.maintenance_id||
     scope.request_id!==b.request_id||
     scope.release_sha!==b.release_sha||
     !UUID.test(scope.owner_id||'')||
     !UUID.test(scope.shift_id||'')||
     scope.source_read_authorized!==true||
     scope.model_candidate_only!==true||
     scope.installation_authorized!==false||
     scope.original_job_completed!==false||
     scope.production_changed!==false)
   return response(403,'SIGNED_SOURCE_BROKER_LEDGER_SCOPE_REQUIRED');
  // Approved repair scope can inspect only its one exact already approved blob.
  // The maintenance warrant uses the same existing runtime-module manifest.
  if(testDraft&&scope.authority_basis==='APPROVED_EXACT_SOURCE_SCOPE'){
   const path=scope.approved_target_path,rev=scope.source_revision;
   if(!FILE.test(path||'')||path.includes('..')||!SHA.test(rev||'')||
      !SHA.test(scope.approved_target_blob_sha||'')||(mode==='source'&&b.target_path!==path))
    return response(403,'SIGNED_FROZEN_TEST_APPROVED_TARGET_SCOPE_INVALID');
   const file=await github(c,'/contents/'+path+'?ref='+rev);
   if(file.path!==path||file.sha!==scope.approved_target_blob_sha||
      file.encoding!=='base64'||typeof file.content!=='string'||
      !Number.isSafeInteger(file.size)||file.size<300||file.size>60000)
    fail('FROZEN_TEST_APPROVED_SOURCE_DRIFT');
   const bytes=Uint8Array.from(atob(file.content.replace(/\s/g,'')),v=>v.charCodeAt(0));
   if(bytes.length!==file.size||await gitBlobSha(bytes)!==file.sha)
    fail('FROZEN_TEST_APPROVED_BLOB_HASH_MISMATCH');
   const commit=await github(c,'/git/commits/'+rev);
   if(commit.sha!==rev||!SHA.test(commit.tree?.sha||''))fail('FROZEN_TEST_APPROVED_COMMIT_DRIFT');
   const id={maintenance_id:b.maintenance_id,request_id:b.request_id,
    release_sha:b.release_sha,source_tree_sha:commit.tree.sha};
   return mode==='manifest'?response(200,'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED',{
    ...id,runtime_imports_count:1,files:[{path,sha:file.sha,size:file.size}]}):
    response(200,'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',{
    ...id,path,sha:file.sha,size:file.size,encoding:'base64',content:file.content});
  }
  if(testDraft&&(scope.authority_basis!=='SIGNED_EXISTING_WARRANT'||scope.source_revision!==b.release_sha))
   return response(403,'SIGNED_FROZEN_TEST_WARRANT_SCOPE_INVALID');
  const commit=await github(c,'/git/commits/'+b.release_sha);
  if(commit.sha!==b.release_sha||!SHA.test(commit.tree?.sha||''))
   fail('PINNED_GIT_COMMIT_DRIFT');
  const tree=await github(c,'/git/trees/'+commit.tree.sha+'?recursive=1');
  if(tree.sha!==commit.tree.sha||tree.truncated===true||
     !Array.isArray(tree.tree))
   fail('PINNED_SOURCE_TREE_DRIFT');
  const files=tree.tree.filter((x:any)=>x?.type==='blob'&&
   FILE.test(x.path||'')&&!x.path.includes('..')&&
   SHA.test(x.sha||'')&&Number.isSafeInteger(x.size)&&
   x.size>=300&&x.size<=60000)
   .map((x:any)=>({path:x.path,sha:x.sha,size:x.size}));
  if(!files.length||files.length>2500)
   fail('PINNED_SOURCE_LIST_OUT_OF_BOUNDS');
  // Source selection is restricted to the RUNNING signed executor's
  // own exact static dependency graph, not incidental UI/projection
  // files whose vocabulary happens to resemble a GitHub PR description.
  const graphRoot=await readExactSignedWorkerRoot(c,tree,b.release_sha);
  if(graphRoot.tooLarge)
   return response(413,'SIGNED_SOURCE_BROKER_WORKER_SOURCE_TOO_LARGE',{
    source_bytes:graphRoot.sourceBytes,limit_bytes:SIGNED_WORKER_ROOT_MAX_BYTES,source_read_only:true
   });
  const {worker,workerBytes}=graphRoot;
  const workerText=new TextDecoder().decode(workerBytes);
  const imported=new Set([...workerText.matchAll(
   /from\s+['"]\.\.\/\.\.\/(src\/[A-Za-z0-9_./-]+\.js)['"]/g
  )].map(m=>m[1]).filter(x=>!x.includes('..')));
  const eligible=files.filter((x:{path:string})=>imported.has(x.path));
  if(!eligible.length||eligible.length>350)
   fail('SIGNED_WORKER_EXECUTABLE_MODULE_GRAPH_UNVERIFIED');
  if(mode==='manifest')
   return response(200,'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED',{
    maintenance_id:b.maintenance_id,request_id:b.request_id,
    release_sha:b.release_sha,source_tree_sha:tree.sha,
    worker_source_blob_sha:worker.sha,runtime_imports_count:eligible.length,
    files:eligible
   });
  const match=eligible.find((x:{path:string})=>x.path===b.target_path);
  if(!match)fail('SOURCE_FILE_NOT_IN_PINNED_TREE');
  const file=await github(c,'/contents/'+b.target_path+
   '?ref='+b.release_sha);
  if(file.path!==match.path||file.sha!==match.sha||
     file.size!==match.size||file.encoding!=='base64'||
     typeof file.content!=='string')
   fail('SOURCE_FILE_METADATA_DRIFT');
  const data=Uint8Array.from(atob(file.content.replace(/\s/g,'')),
   v=>v.charCodeAt(0));
  if(data.length!==match.size||await gitBlobSha(data)!==match.sha)
   fail('SOURCE_FILE_GIT_BLOB_MISMATCH');
  return response(200,'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',{
   maintenance_id:b.maintenance_id,request_id:b.request_id,
   release_sha:b.release_sha,source_tree_sha:tree.sha,
   path:file.path,sha:file.sha,size:data.length,
   encoding:'base64',content:file.content
  });
 }catch(e){
  const msg=String(e instanceof Error?e.message:'UNKNOWN');
  if(/^SIGNED_SOURCE_BROKER_[A-Z0-9_]{3,90}$/.test(msg))
   console.warn('REALITY_SIGNED_SOURCE_PROVIDER',msg);
  return response(503,'SIGNED_SOURCE_BROKER_PROVIDER_OR_SCOPE_UNVERIFIED');
 }
});
