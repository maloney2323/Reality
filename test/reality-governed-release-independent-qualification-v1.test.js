import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {qualifyCurrentIsolatedSignedWorkerRelease as qualify,readExactRecoveryReleaseEvidence,readExactPinnedBuilderReviewScope,verifyPrivatePreparedCiRunner}
 from '../src/reality-governed-release-independent-qualification-v1.js';

const sha='a'.repeat(40),branch='feature/final-loop-qualified';
const project='abcdefghijklmnopqrst',parent='bcdefghijklmnopqrstu';
const env={
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:sha,
 VERCEL_GIT_COMMIT_REF:branch,
 REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLAN_STAGING_ENABLED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'true',
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:project,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:parent,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_FINAL_LOOP_CHILD_APPROVAL_PREPARATION_ENABLED:'true',
 REALITY_RELEASE_CONTROL_PARENT_BENCHMARK_PROJECT_REF:parent,
 REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:sha,
 REALITY_SIGNED_WORKER_TARGET_RELEASE_REF:branch,
 REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa',
 REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:'bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb',
 REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:'dpl_verified1234',
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_FINAL_LOOP_CHILD_OWNER_PACKET',
 REALITY_SIGNED_WORKER_RELEASE_CI_RUN_ID:'2004',
 REALITY_VERIFIED_GITHUB_REPOSITORY:'org/repo',
 REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN:'s'.repeat(32),
 REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:'g'.repeat(32),
 REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN:'v'.repeat(32),
 REALITY_VERIFIED_VERCEL_TEAM_ID:'team_verified1234',
 REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_verified1234',
 REALITY_SIGNED_WORKER_STABLE_ALIAS:'governed-release-preview.vercel.app'
};
function fixture({e={},branches=null,ci=null,deploy=null}={}){
 const calls=[];
 const b=branches??[
  {name:'new-preview',project_ref:project,parent_project_ref:parent,
   is_default:false,preview_project_status:'ACTIVE_HEALTHY',
   status:'FUNCTIONS_DEPLOYED'}];
 const c=ci??{id:2004,head_sha:sha,head_branch:branch,
  name:'Reality Final Loop Engine lifecycle acceptance',
  path:'.github/workflows/reality-final-loop-engine-v1-ci.yml',
  status:'completed',conclusion:'success',event:'push'};
 const d=deploy??{id:'dpl_verified1234',project:{id:'prj_verified1234'},
  state:'READY',target:null,
  meta:{githubCommitSha:sha,githubCommitRef:branch,
   githubOrg:'org',githubRepo:'repo'}};
 const fetchImpl=async url=>{
  calls.push(String(url));
  return {ok:true,status:200,json:async()=>{
   if(String(url).includes('api.supabase.com'))return b;
   if(String(url).includes('api.github.com'))return c;
   if(String(url).includes('api.vercel.com'))return d;
   throw Error('unknown provider');
  }};
 };
 return {result:qualify({env:{...env,...e},dbProject:project,fetchImpl}),
  calls};
}
test('isolated release needs real Supabase branch, matching CI, matching Vercel',async()=>{
 const f=fixture();
 const r=await f.result;
 assert.equal(r.status,'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(r.candidate.isolated_database_independently_verified,true);
 assert.equal(r.candidate.source_staging_only,false);
 assert.equal(r.candidate.owner_packet_handler_registered,true);
 assert.equal(r.ci.independently_verified,true);
 assert.match(r.provider_release_proof_sha256,/^sha256:[a-f0-9]{64}$/);
 assert.match(r.independent_isolation_proof_sha256,/^sha256:[a-f0-9]{64}$/);
 const again=await fixture().result;
 assert.equal(again.provider_release_proof_sha256,r.provider_release_proof_sha256);
 assert.equal(again.independent_isolation_proof_sha256,r.independent_isolation_proof_sha256);
 assert.equal(f.calls.length,3);
 assert.equal(r.release_activated,false);
 assert.equal(r.owner_approval_granted,false);
});
test('live shared benchmark or staging-only preview cannot qualify',async()=>{
 const staging=await fixture({e:{REALITY_FINAL_LOOP_PREVIEW_SOURCE_PLAN_WAKE_ONLY:'true'}}).result;
 assert.equal(staging.status,'QUALIFIED_NORMAL_SIGNED_WORKER_RUNTIME_NOT_PRESENT');
 const wrong=await fixture({e:{REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:parent}}).result;
 assert.equal(wrong.status,'PINNED_RELEASE_OR_PROVIDER_PROOF_CONFIG_MISSING');
});
test('missing or default-only Supabase branch fails before CI and Vercel',async()=>{
 const f=fixture({branches:[{project_ref:parent,parent_project_ref:parent,
  is_default:true,preview_project_status:'ACTIVE_HEALTHY',
  status:'FUNCTIONS_DEPLOYED'}]});
 const r=await f.result;
 assert.equal(r.status,'ISOLATED_SUPABASE_DEVELOPMENT_BRANCH_NOT_VERIFIED');
 assert.equal(f.calls.length,1);
});
test('a passing CI run on another commit cannot qualify a release',async()=>{
 const f=fixture({ci:{id:2004,head_sha:'b'.repeat(40),head_branch:branch,
  name:'Reality Final Loop Engine lifecycle acceptance',
  path:'.github/workflows/reality-final-loop-engine-v1-ci.yml',
  status:'completed',conclusion:'success',event:'push'}});
 const r=await f.result;
 assert.equal(r.status,'INDEPENDENT_EXACT_RELEASE_CI_NOT_PASSED');
 assert.equal(f.calls.length,2);
});
test('Vercel READY on a different commit is not sufficient',async()=>{
 const f=fixture({deploy:{id:'dpl_verified1234',
  project:{id:'prj_verified1234'},state:'READY',target:null,
  meta:{githubCommitSha:'b'.repeat(40),githubCommitRef:branch,
   githubOrg:'org',githubRepo:'repo'}}});
 const r=await f.result;
 assert.equal(r.status,'VERCEL_RELEASE_COMMIT_OR_PROJECT_IDENTITY_MISMATCH');
 assert.equal(r.provider_failure.http_status,200);
 assert.deepEqual(r.provider_failure.mismatched_fields,['release_sha']);
 assert.equal(r.provider_failure.identity_matches,false);
 assert.equal(f.calls.length,3);
});

test('canonical benchmark qualification is a distinct topology, requires same current shift and independent gateway pass',async()=>{
 const owner=env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID,shift=env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID;
 const gatewayPath='.github/workflows/reality-gateway-proof.yml';
 const e={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:parent,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:parent,
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'false',REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',VERCEL_DEPLOYMENT_ID:env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,
  REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_RUN_ID:'2005',REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_WORKFLOW_PATH:gatewayPath};
 const direction={status:'GOVERNED_RELEASE_DIRECTION_DRIFT_OBSERVED',read_only:true,release_activated:false,production_changed:false,
  authoritative_database:parent,owner_id:owner,shift_id:shift,configured_target_release_sha:sha,configured_target_release_ref:branch,
  scheduled_host:env.REALITY_SIGNED_WORKER_STABLE_ALIAS,cron_job_id:7,continuity_root_id:shift,continuity_revision:3,
  plan_fingerprint:'sha256:'+'1'.repeat(64),continuity_head_sha256:'sha256:'+'2'.repeat(64),qualifier_receipt_sha256:'sha256:'+'3'.repeat(64),
  original_work_id:'work:'+'4'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/307'};
 const calls=[];let gatewayPass=true;let branchStatus='FUNCTIONS_DEPLOYED';
 let peerReadiness=null;
 let publicMode=false,publicGatewayRepoMatches=true;
 const publicRepo={id:91423,full_name:'org/repo',private:false,visibility:'public'};
 const transportCap='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM';
 const fetchImpl=async (url,init)=>{
  calls.push(String(url));
  if(publicMode&&String(url).includes('api.github.com'))assert.equal(Object.hasOwn(init.headers,'Authorization'),false);
  let data;
  if(String(url).includes('api.supabase.com'))data=[{project_ref:project,parent_project_ref:parent,is_default:false,preview_project_status:'ACTIVE_HEALTHY',status:branchStatus}];
  else if(String(url).endsWith('/org/repo'))data=publicRepo;
  else if(String(url).endsWith('/2004'))data={id:2004,head_sha:sha,head_branch:branch,name:'Reality Final Loop Engine lifecycle acceptance',
   path:'.github/workflows/reality-final-loop-engine-v1-ci.yml',status:'completed',conclusion:'success',event:'push',repository:publicRepo};
  else if(String(url).endsWith('/2005'))data={id:2005,head_sha:sha,head_branch:branch,name:'Reality — Isolated governed OpenAI gateway proof',
   path:gatewayPath,status:'completed',conclusion:gatewayPass?'success':'failure',event:'push',repository:publicGatewayRepoMatches?publicRepo:{...publicRepo,id:91424}};
  else if(String(url).includes('dpl_peer12345678')&&peerReadiness!==null)
   data={id:'dpl_peer12345678',url:'isolated-pinned-test.vercel.app',project:{id:env.REALITY_VERIFIED_VERCEL_PROJECT_ID},target:null,
    meta:{githubCommitSha:sha,githubCommitRef:'feature/isolated-peer',githubOrg:'org',githubRepo:'repo'},...peerReadiness};
  else data={id:env.REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID,project:{id:env.REALITY_VERIFIED_VERCEL_PROJECT_ID},state:'READY',target:null,
   meta:{githubCommitSha:sha,githubCommitRef:branch,githubOrg:'org',githubRepo:'repo'}};
  return {ok:true,json:async()=>data};
 };
 const run=extra=>qualify({env:e,dbProject:parent,direction,fetchImpl,...extra});
 const result=await run();
 assert.equal(result.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 const inquiryEnv={...e,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'EMPLOYEE_INQUIRY_EVIDENCE_ONLY',
  REALITY_EXACT_EMPLOYEE_INQUIRY_ENABLED:'true',REALITY_EXACT_EMPLOYEE_INQUIRY_EMPLOYEE:'Riley',
  REALITY_EXACT_EMPLOYEE_INQUIRY_ORIGINAL_WORK_ID:direction.original_work_id,
  REALITY_EXACT_EMPLOYEE_INQUIRY_SOURCE_REF:direction.source_ref,REALITY_SIGNED_WORKER_RELEASE_ADMISSION_CI_RUN_ID:'2006'};
 let inquiryJobPatch={};
 const inf=async(url,init)=>{
  assert.equal(init.method,'GET');
  if(String(url).endsWith('/2006'))return {ok:true,json:async()=>({
   id:2006,head_sha:sha,head_branch:branch,run_attempt:1,repository:publicRepo,
   name:'Reality shared Continuity and independent verifier handoff acceptance',
   path:'.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml',status:'completed',conclusion:'success',event:'push'
  })};
  if(String(url).endsWith('/2006/jobs?per_page=100'))return {ok:true,json:async()=>({jobs:[{
   name:'prove-recovery-ledger-postgres',id:77,run_id:2006,run_attempt:1,head_sha:sha,status:'completed',conclusion:'success',
   steps:[{name:'Validate service-only proof recovery migration in ephemeral PostgreSQL 17',status:'completed',conclusion:'success'}],
   ...inquiryJobPatch
  }]})};
  return fetchImpl(url,init);
 };
 const proof=await run({env:inquiryEnv,fetchImpl:inf});
 assert.equal(proof.status,'EXACT_EMPLOYEE_INQUIRY_RELEASE_EVIDENCE_READ_ONLY');
 assert.equal(proof.postgres_job_id,77);
 for(const k of ['hosted_inquiry_runtime_verified','release_activated','owner_approval_granted','execution_authorized','dispatch_attempted'])
  assert.equal(proof[k],false,k);
 assert.equal(Object.hasOwn(proof,'candidate'),false);
 assert.equal((await run({env:{...inquiryEnv,REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED:'true'},fetchImpl:inf})).status,
  'EXACT_EMPLOYEE_INQUIRY_RELEASE_SCOPE_UNVERIFIED');
 assert.equal((await run({env:inquiryEnv,direction:{...direction,source_ref:direction.source_ref+'/changed'},fetchImpl:inf})).status,
  'EXACT_EMPLOYEE_INQUIRY_RELEASE_SCOPE_UNVERIFIED');
 assert.equal((await run({env:{...inquiryEnv,REALITY_RELEASE_GITHUB_CI_READ_MODE:'EXISTING_GOVERNED_BROKER'},fetchImpl:inf})).status,
  'EXACT_EMPLOYEE_INQUIRY_INDEPENDENT_CI_TRANSPORT_UNVERIFIED');
 for(const patch of [{head_sha:'c'.repeat(40)},{run_attempt:2},{steps:[]},{conclusion:'skipped'}]){
  inquiryJobPatch=patch;
  assert.equal((await run({env:inquiryEnv,fetchImpl:inf})).status,'INDEPENDENT_EMPLOYEE_INQUIRY_POSTGRES_JOB_UNVERIFIED');
 }
 const brokerPath='.github/workflows/reality-governed-openai-gateway-isolated-20261108.yml';
 const be={...e,REALITY_RELEASE_GITHUB_CI_READ_MODE:'EXISTING_GOVERNED_BROKER',
  REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:undefined,REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_WORKFLOW_PATH:brokerPath};
 const bd={project:parent,strictSecrets:true,url:'https://'+parent+'.supabase.co',secretKey:'x'.repeat(30)};
 let brokerCalls=0,blockedBroker=false,tampered=false;
 const bf=async(url,init)=>{
  assert.ok(!String(url).includes('api.github.com'));
  if(!String(url).includes('/functions/v1/'))return fetchImpl(url,init);
  brokerCalls++;
  assert.equal(init.method,'POST');assert.equal(init.headers.Authorization,'Bearer '+bd.secretKey);
  const scope=JSON.parse(init.body);
  assert.equal(scope.original_work_id,direction.original_work_id);
  if(blockedBroker)return {ok:false,status:503};
  const mk=(id,name,path)=>({id,head_sha:sha,head_branch:branch,name,path,status:'completed',conclusion:'success',event:'push',repository:{full_name:'org/repo'}});
  return {ok:true,json:async()=>({status:'RELEASE_CI_BROKER_EXACT_READBACK',provider_read_observed:true,
   credential_values_exposed:false,source_read_only:true,installation_authorized:false,original_job_completed:false,production_changed:false,
   scope:tampered?{...scope,continuity_revision:4}:scope,
   lifecycle:mk(2004,'Reality Final Loop Engine lifecycle acceptance','.github/workflows/reality-final-loop-engine-v1-ci.yml'),
   gateway:mk(2005,'Reality — Isolated governed OpenAI gateway proof',brokerPath)})};
 };
 const br=()=>run({env:be,db:bd,fetchImpl:bf});
 assert.equal((await br()).status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 tampered=true;assert.equal((await br()).status,'EXISTING_GOVERNED_BROKER_EVIDENCE_UNVERIFIED');
 tampered=false;blockedBroker=true;assert.equal((await br()).status,'EXISTING_GOVERNED_BROKER_READBACK_BLOCKED');
 assert.equal(brokerCalls,3);
 const admissionCap='ADMIT_EXACT_QUALIFIED_PARENT_ORIGINAL';
 const ad={...direction,original_work_id:null,next_qualified_action:admissionCap,
  source_plan_id:shift,source_head_sha:'b'.repeat(40),source_proof_sha256:'sha256:'+'a'.repeat(64),
  source_manifest_sha256:'sha256:'+'b'.repeat(64),source_plan_digest_sha256:'sha256:'+'c'.repeat(64)};
 const ae={...be,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:admissionCap,
  REALITY_FINAL_LOOP_PARENT_ADMISSION_ENABLED:'true',REALITY_SIGNED_WORKER_RELEASE_ADMISSION_CI_RUN_ID:'2006'};
 let admissionConclusion='failure';
 let repairRows=[{"observed_role":"supabase_read_only_user","full_row_visibility":true,"repair_sha256":"4ddf23251ecbca96412bfdace15b363fedc5464fbd9a3b15e0e5ed66f2c6c37f","queue_constraint":"CHECK ((phase = ANY (ARRAY['QUEUED_DISCOVERY'::text, 'CLAIMED_DISCOVERY'::text, 'BLOCKED_MISSING_EVIDENCE'::text, 'BLOCKED_OWNER_AUTHORITY'::text, 'BUILD_TICKET_VERIFIED'::text, 'AWAITING_SANDBOX'::text, 'SANDBOX_REJECTED'::text, 'AWAITING_OWNER_APPROVAL'::text, 'FAILED'::text, 'CANCELLED'::text, 'RUNNING_CONSTITUTIONAL'::text, 'ESCALATED'::text, 'EXECUTION_UNRESOLVED'::text])))","queue_rows":0,"active_shifts":0,"active_leases":0,"scheduler_present":false}],repairHttp=200,repairReads=0;

 const af=async(url,init)=>{
  if(String(url).endsWith('/database/query/read-only')){
   repairReads++;
   assert.equal(String(url),'https://api.supabase.com/v1/projects/'+project+'/database/query/read-only');
   assert.equal(init.method,'POST');
   assert.equal(init.headers.Authorization,'Bearer '+ae.REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN);
   const query=JSON.parse(init.body).query;
   assert.match(query,/^select current_user/);
   assert.match(query,/20261125150112/);
   return {ok:repairHttp===200,status:repairHttp,json:async()=>repairRows};
  }
  if(!String(url).includes('/functions/v1/'))return fetchImpl(url,init);
  const scope=JSON.parse(init.body);
  assert.equal(scope.original_work_id,null);assert.equal(scope.source_plan_id,shift);
  assert.equal(scope.admission_run_id,2006);assert.equal(Object.hasOwn(scope,'qualifier_receipt_sha256'),false);
  const mk=(id,name,path,conclusion='success')=>({id,head_sha:sha,head_branch:branch,name,path,status:'completed',conclusion,event:'push',repository:{full_name:'org/repo'}});
  return {ok:true,json:async()=>({status:'RELEASE_CI_BROKER_EXACT_READBACK',provider_read_observed:true,
   credential_values_exposed:false,source_read_only:true,installation_authorized:false,original_job_completed:false,production_changed:false,
   scope,lifecycle:mk(2004,'Reality Final Loop Engine lifecycle acceptance','.github/workflows/reality-final-loop-engine-v1-ci.yml'),
   gateway:mk(2005,'Reality — Isolated governed OpenAI gateway proof',brokerPath),
   admission:mk(2006,'Reality shared Continuity and independent verifier handoff acceptance','.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml',admissionConclusion)})};
 };
 const ar=()=>run({env:ae,direction:ad,db:bd,fetchImpl:af});
 assert.equal((await ar()).status,'INDEPENDENT_SOURCE_ADMISSION_CI_NOT_PASSED');
 admissionConclusion='success';
 const qualifiedAdmission=await ar();
 assert.equal(qualifiedAdmission.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(qualifiedAdmission.candidate.runtime_scope.admission_ci_run_id,2006);
 assert.equal(qualifiedAdmission.candidate.runtime_scope.original_work_id,null);
 assert.equal(repairReads,0);
 branchStatus='MIGRATIONS_FAILED';
 const validRepair=repairRows[0];
 const repaired=await ar();
 assert.equal(repaired.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(repaired.provider_migration_status,'MIGRATIONS_FAILED');
 assert.equal(repaired.provider_migration_workflow_passed,false);
 assert.equal(repaired.candidate.runtime_scope.historical_migration_repair_verified,true);
 assert.match(repaired.candidate.runtime_scope.isolated_admission_repair_proof_sha256,/^sha256:[a-f0-9]{64}$/);
 assert.notEqual(repaired.independent_isolation_proof_sha256,qualifiedAdmission.independent_isolation_proof_sha256);
 assert.equal((await ar()).independent_isolation_proof_sha256,repaired.independent_isolation_proof_sha256);
 assert.equal(repaired.release_activated,false);
 for(const bad of [{observed_role:'postgres'},{full_row_visibility:false},{repair_sha256:'bad'},
  {queue_constraint:'CHECK (true)'},{queue_rows:1},{active_shifts:1},{active_leases:1},{scheduler_present:true}]){
  repairRows=[{...validRepair,...bad}];
  assert.equal((await ar()).status,'INDEPENDENT_ADMISSION_ISOLATION_REPAIR_UNVERIFIED');
 }
 repairRows=[];assert.equal((await ar()).status,'INDEPENDENT_ADMISSION_ISOLATION_REPAIR_UNVERIFIED');
 repairRows=[validRepair,validRepair];assert.equal((await ar()).status,'INDEPENDENT_ADMISSION_ISOLATION_REPAIR_UNVERIFIED');
 repairRows=[validRepair];repairHttp=403;
 assert.equal((await ar()).status,'INDEPENDENT_ADMISSION_ISOLATION_REPAIR_READ_UNAVAILABLE');
 repairHttp=200;admissionConclusion='failure';
 assert.equal((await ar()).status,'INDEPENDENT_SOURCE_ADMISSION_CI_NOT_PASSED');
 admissionConclusion='success';branchStatus='FUNCTIONS_DEPLOYED';
 const diagnosticCap='REQUALIFY_EXISTING_CONTINUITY_SOURCE';
 const dd={...direction,next_qualified_action:diagnosticCap,diagnostic_only:true,diagnostic_incident_id:shift,
  diagnostic_evidence_sha256:'sha256:'+'d'.repeat(64)};
 const de={...be,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:diagnosticCap,REALITY_SIGNED_WORKER_RELEASE_DIAGNOSTIC_CI_RUN_ID:'2007'};
 let diagnosticConclusion='success',diagnosticTamper=false,diagnosticOmitted=false,qualificationCount=44;
 const df=async(url,init)=>{
  if(String(url).endsWith('/database/query/read-only'))return af(url,init);
  assert.ok(!String(url).includes('api.github.com'));
  if(!String(url).includes('/functions/v1/'))return fetchImpl(url,init);
  const scope=JSON.parse(init.body);
  assert.equal(scope.diagnostic_only,true);assert.equal(scope.diagnostic_incident_id,dd.diagnostic_incident_id);
  assert.equal(scope.diagnostic_evidence_sha256,dd.diagnostic_evidence_sha256);assert.equal(scope.diagnostic_run_id,null);
  assert.equal(scope.lifecycle_run_id,null);assert.equal(scope.gateway_run_id,null);
  assert.equal(scope.original_work_id,dd.original_work_id);assert.equal(Object.hasOwn(scope,'admission_run_id'),false);
  const mk=(id,name,path,conclusion='success')=>({id,head_sha:sha,head_branch:branch,name,path,status:'completed',conclusion,event:'push',repository:{full_name:'org/repo'}});
  return {ok:true,json:async()=>({status:'RELEASE_CI_BROKER_EXACT_READBACK',provider_read_observed:true,
   credential_values_exposed:false,source_read_only:true,installation_authorized:false,original_job_completed:false,production_changed:false,
   scope:diagnosticTamper?{...scope,diagnostic_evidence_sha256:'sha256:'+'e'.repeat(64)}:scope,
   qualification_set:{release_sha:sha,release_ref:branch,workflow_count:44,passed_count:qualificationCount,complete:true},
   lifecycle:mk(2004,'Reality Final Loop Engine lifecycle acceptance','.github/workflows/reality-final-loop-engine-v1-ci.yml'),
   gateway:mk(2005,'Reality — Isolated governed OpenAI gateway proof',brokerPath),
   ...(diagnosticOmitted?{}:{diagnostic:mk(2007,'Reality shared Continuity and independent verifier handoff acceptance','.github/workflows/reality-shared-continuity-verifier-handoff-v1.yml',diagnosticConclusion)})})};
 };
 const dr=(overrides={})=>run({env:{...de,...overrides},direction:dd,db:bd,fetchImpl:df});
 const diagnosticResult=await dr();
 assert.equal(diagnosticResult.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(diagnosticResult.candidate.runtime_scope.diagnostic_only,true);
 assert.equal(diagnosticResult.candidate.runtime_scope.diagnostic_ci_run_id,2007);
 assert.equal(diagnosticResult.candidate.runtime_scope.independent_diagnostic_ci_verified,true);
 assert.equal(diagnosticResult.candidate.runtime_scope.child_execution_enabled,false);
 assert.equal(diagnosticResult.candidate.runtime_scope.parent_delivery_enabled,false);
 assert.equal(diagnosticResult.owner_approval_granted,false);
 assert.equal(diagnosticResult.release_activated,false);
 diagnosticConclusion='failure';assert.equal((await dr()).status,'INDEPENDENT_DIAGNOSTIC_CI_NOT_PASSED');
 diagnosticConclusion='success';diagnosticTamper=true;assert.equal((await dr()).status,'EXISTING_GOVERNED_BROKER_EVIDENCE_UNVERIFIED');
 diagnosticTamper=false;diagnosticOmitted=true;assert.equal((await dr()).status,'EXISTING_GOVERNED_BROKER_EVIDENCE_UNVERIFIED');
 diagnosticOmitted=false;
 assert.equal((await dr({REALITY_SIGNED_WORKER_RELEASE_CI_RUN_ID:'1',REALITY_SIGNED_WORKER_RELEASE_GATEWAY_CI_RUN_ID:'2',REALITY_SIGNED_WORKER_RELEASE_DIAGNOSTIC_CI_RUN_ID:'2005'})).status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 qualificationCount=43;assert.equal((await dr()).status,'EXACT_RELEASE_QUALIFICATION_SET_NOT_PASSED');qualificationCount=44;
 branchStatus='MIGRATIONS_FAILED';
 const diagnosticRepair=await dr();
 assert.equal(diagnosticRepair.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(diagnosticRepair.provider_migration_workflow_passed,false);
 assert.equal(diagnosticRepair.candidate.runtime_scope.historical_migration_repair_verified,true);
 repairRows=[{...validRepair,active_shifts:1}];
 assert.equal((await dr()).status,'INDEPENDENT_ADMISSION_ISOLATION_REPAIR_UNVERIFIED');
 repairRows=[validRepair];branchStatus='FUNCTIONS_DEPLOYED';
 const rejected=()=>run({fetchImpl:async(url,init)=>String(url).endsWith('/2004')?
  {ok:false,status:401}:fetchImpl(url,init)});
 const blocked=await rejected(),checkpoint=blocked.connection_recovery_checkpoint;
 assert.equal(blocked.status,'INDEPENDENT_EXACT_GITHUB_CI_READ_UNAVAILABLE');
 assert.equal(checkpoint.original_work_id,direction.original_work_id);
 assert.equal(checkpoint.shift_id,direction.shift_id);
 assert.equal(checkpoint.continuity_root_id,direction.continuity_root_id);
 assert.equal(checkpoint.continuity_revision,3);
 assert.equal(checkpoint.paused_step,'GITHUB_LIFECYCLE_CI_READ');
 assert.equal(checkpoint.run_id,2004);
 assert.equal(checkpoint.state,'CHECKPOINT_CANDIDATE_NOT_DURABLE');
 assert.equal(checkpoint.resume_permitted,false);
 assert.equal(checkpoint.durable_freeze_verified,false);
 assert.equal(checkpoint.idempotency_key,(await rejected()).connection_recovery_checkpoint.idempotency_key);
 assert.equal(blocked.release_activated,false);
 assert.equal(result.candidate.isolated_database_independently_verified,false);
 assert.equal(result.candidate.runtime_scope.runtime_database_project_ref,parent);
 assert.equal(result.candidate.runtime_scope.qualification_database_project_ref,project);
 assert.equal(result.candidate.runtime_scope.original_work_id,direction.original_work_id);
 assert.equal(result.release_activated,false);
 gatewayPass=false;
 assert.equal((await run()).status,'INDEPENDENT_GATEWAY_CI_NOT_PASSED');
 assert.equal((await run({direction:{...direction,shift_id:owner}})).status,'CANONICAL_RUNTIME_SAME_SHIFT_OR_GATEWAY_CONFIG_NOT_VERIFIED');
 gatewayPass=true;
 publicMode=true;
 const publicEnv={...e,REALITY_RELEASE_GITHUB_CI_READ_MODE:'PUBLIC_ONLY',REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:undefined};
 const publicResult=await run({env:publicEnv});
 assert.equal(publicResult.status,'QUALIFIED_EXACT_CANONICAL_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(publicResult.github_ci_read_mode,'PUBLIC_ONLY');
 publicGatewayRepoMatches=false;
 assert.equal((await run({env:publicEnv})).status,'INDEPENDENT_PUBLIC_GATEWAY_REPOSITORY_IDENTITY_NOT_VERIFIED');
 publicGatewayRepoMatches=true;gatewayPass=false;
 assert.equal((await run({env:publicEnv})).status,'INDEPENDENT_GATEWAY_CI_NOT_PASSED');
 gatewayPass=true;publicMode=false;
 const transportEnv={...e,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:transportCap,
  REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ROLE:'CANONICAL'};
 const transportDirection={...direction,next_qualified_action:transportCap};
 const transportDb={project:parent,strictSecrets:true};
 const transportRun=extra=>run({env:transportEnv,direction:transportDirection,db:transportDb,...extra});
 assert.equal((await transportRun({direction})).status,'CANONICAL_RUNTIME_SAME_SHIFT_OR_GATEWAY_CONFIG_NOT_VERIFIED');
 assert.equal((await transportRun()).status,'ISOLATED_REVIEW_DEPLOYMENT_NOT_PINNED');
 const peerEnv={...transportEnv,REALITY_FINAL_LOOP_REVIEW_ISOLATED_DEPLOYMENT_ID:'dpl_peer12345678',
  REALITY_FINAL_LOOP_REVIEW_ISOLATED_HOST:'isolated-pinned-test.vercel.app'};
 assert.equal((await transportRun({env:peerEnv})).status,'ISOLATED_REVIEW_DEPLOYMENT_IDENTITY_MISMATCH');
 for(const readiness of [{},{readyState:'BUILDING'},{readyState:'READY',state:'ERROR'}]){
  peerReadiness=readiness;
  const blocked=await transportRun({env:peerEnv});
  assert.equal(blocked.status,'ISOLATED_REVIEW_DEPLOYMENT_IDENTITY_MISMATCH');
  assert.deepEqual(blocked.provider_failure.mismatched_fields,['ready_state']);
 }
 // A ready exact peer advances only to the still-required signed transport proof.
 peerReadiness={readyState:'READY'};
 assert.equal((await transportRun({env:peerEnv})).status,'INDEPENDENT_REVIEW_TRANSPORT_PROBE_UNVERIFIED');
 peerReadiness=null;
 branchStatus='MIGRATIONS_FAILED';
 assert.equal((await run()).status,'ISOLATED_SUPABASE_DEVELOPMENT_BRANCH_NOT_VERIFIED');
 assert.equal((await transportRun()).status,'ISOLATED_REVIEW_DEPLOYMENT_NOT_PINNED');
 assert.equal((await transportRun({env:{...peerEnv,REALITY_FINAL_LOOP_REVIEW_TRANSPORT_PROBE_ONLY:'true'}})).status,
  'REVIEW_TRANSPORT_DIAGNOSTIC_ONLY_NOT_RELEASE_CAPACITY');
 assert.equal((await transportRun({env:peerEnv})).status,'ISOLATED_REVIEW_DEPLOYMENT_IDENTITY_MISMATCH');
});

test('qualification reports rejected provider access without treating it as proof or leaking response bodies',async()=>{
 let calls=0;
 const r=await qualify({env,dbProject:project,fetchImpl:async()=>{
  calls++;return {ok:false,status:403,json:async()=>{throw Error('SECRET_PROVIDER_BODY')}};
 }});
 assert.equal(calls,1);
 assert.equal(r.status,'INDEPENDENT_SUPABASE_BRANCH_ANCESTRY_READ_UNAVAILABLE');
 assert.equal(r.provider_failure.operation,'SUPABASE_BRANCH_READ');
 assert.equal(r.provider_failure.http_status,403);
 assert.equal(r.provider_failure.access_denied,true);
 assert.equal(r.provider_failure.next_governed_action,'VERIFY_PROVIDER_TOKEN_SCOPE_AND_RESOURCE_ACCESS');
 assert.equal(r.owner_approval_granted,false);
 assert.equal(r.release_activated,false);
 assert.equal(JSON.stringify(r).includes('SECRET'),false);
});

test('candidate readiness is fail closed and modern/legacy proofs are identical',async()=>{
 const deploy={id:'dpl_verified1234',project:{id:'prj_verified1234'},target:null,
  meta:{githubCommitSha:sha,githubCommitRef:branch,githubOrg:'org',githubRepo:'repo'}};
 const good=await fixture({deploy:{...deploy,readyState:'READY'}}).result;
 assert.equal(good.status,'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY');
 for(const readiness of [{state:'READY'},{state:'READY',readyState:'READY'}]){
  const same=await fixture({deploy:{...deploy,...readiness}}).result;
  assert.equal(same.provider_release_proof_sha256,good.provider_release_proof_sha256);
 }
 for(const readiness of [{},{readyState:'BUILDING'},{readyState:'ERROR'},{readyState:'READY',state:'ERROR'}]){
  const blocked=await fixture({deploy:{...deploy,...readiness}}).result;
  assert.equal(blocked.status,'VERCEL_RELEASE_COMMIT_OR_PROJECT_IDENTITY_MISMATCH');
  assert.deepEqual(blocked.provider_failure.mismatched_fields,['ready_state']);
  assert.equal(blocked.release_activated,false);
 }
 const production=await fixture({deploy:{...deploy,readyState:'READY',target:'production'}}).result;
 assert.deepEqual(production.provider_failure.mismatched_fields,['preview_target']);
 const foreign=await fixture({deploy:{...deploy,readyState:'READY',project:{id:'prj_other'}}}).result;
 assert.deepEqual(foreign.provider_failure.mismatched_fields,['project_id']);
});

test('public CI is explicit, credential-free, exact and never falls back after rejection',async()=>{
 const repository={id:91423,full_name:'org/repo',private:false,visibility:'public'};
 const publicEnv={...env,REALITY_RELEASE_GITHUB_CI_READ_MODE:'PUBLIC_ONLY',
  REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:undefined};
 const ci={id:2004,head_sha:sha,head_branch:branch,
  name:'Reality Final Loop Engine lifecycle acceptance',
  path:'.github/workflows/reality-final-loop-engine-v1-ci.yml',
  status:'completed',conclusion:'success',event:'push',repository};
 const dep={id:'dpl_verified1234',project:{id:'prj_verified1234'},readyState:'READY',target:null,
  meta:{githubCommitSha:sha,githubCommitRef:branch,githubOrg:'org',githubRepo:'repo'}};
 const run=async({e=publicEnv,repo=repository,workflow=ci,repoStatus=200,ciStatus=200}={})=>{
  const calls=[];
  const result=await qualify({env:e,dbProject:project,fetchImpl:async(url,init)=>{
   const u=String(url);calls.push(u);
   assert.equal(init.method,'GET');assert.equal(init.redirect,'error');
   if(u.includes('api.github.com')){
    if(e.REALITY_RELEASE_GITHUB_CI_READ_MODE==='PUBLIC_ONLY')
     assert.equal(Object.hasOwn(init.headers,'Authorization'),false);
    else assert.equal(init.headers.Authorization,'Bearer '+e.REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN);
    const meta=u.endsWith('/org/repo');
    const status=meta?repoStatus:ciStatus;
    return {ok:status===200,status,json:async()=>meta?repo:workflow};
   }
   return {ok:true,status:200,json:async()=>u.includes('api.supabase.com')?
    [{project_ref:project,parent_project_ref:parent,is_default:false,
      preview_project_status:'ACTIVE_HEALTHY',status:'FUNCTIONS_DEPLOYED'}]:dep};
  }});
  return {result,calls};
 };
 const good=await run();
 assert.equal(good.result.status,'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY');
 assert.equal(good.result.github_ci_read_mode,'PUBLIC_ONLY');
 assert.equal(good.result.public_repository_independently_verified,true);
 assert.equal(good.result.owner_approval_granted,false);
 assert.equal(good.result.release_activated,false);
 assert.equal(good.calls.length,4);
 const ignoredSecret=await run({e:{...publicEnv,REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:'unused-private-token'}});
 assert.equal(ignoredSecret.result.provider_release_proof_sha256,good.result.provider_release_proof_sha256);
 for(const badRepo of [{...repository,private:true},{...repository,visibility:'internal'},
  {...repository,full_name:'other/repo'},{...repository,id:undefined},{...repository,visibility:undefined}]){
  const blocked=await run({repo:badRepo});
  assert.equal(blocked.result.status,'INDEPENDENT_PUBLIC_REPOSITORY_IDENTITY_NOT_VERIFIED');
  assert.equal(blocked.calls.length,2);
 }
 for(const badRun of [{...ci,repository:{...repository,id:91424}},
  {...ci,repository:{...repository,private:true}},{...ci,repository:undefined}]){
  const blocked=await run({workflow:badRun});
  assert.equal(blocked.result.status,'INDEPENDENT_PUBLIC_LIFECYCLE_REPOSITORY_IDENTITY_NOT_VERIFIED');
  assert.equal(blocked.calls.length,3);
 }
 for(const badRun of [{...ci,head_sha:'b'.repeat(40)},{...ci,head_branch:'wrong'},
  {...ci,conclusion:'failure'},{...ci,path:'.github/workflows/wrong.yml'}]){
  assert.equal((await run({workflow:badRun})).result.status,'INDEPENDENT_EXACT_RELEASE_CI_NOT_PASSED');
 }
 for(const status of [401,403,404,429,503]){
  const blocked=await run({repoStatus:status});
  assert.equal(blocked.result.status,'INDEPENDENT_PUBLIC_REPOSITORY_READ_UNAVAILABLE');
  assert.equal(blocked.result.provider_failure.http_status,status);
  assert.equal(blocked.calls.length,2);
  const ciBlocked=await run({ciStatus:status});
  assert.equal(ciBlocked.result.status,'INDEPENDENT_EXACT_GITHUB_CI_READ_UNAVAILABLE');
  assert.equal(ciBlocked.calls.length,3);
 }
 const authRejected=await run({e:env,ciStatus:401});
 assert.equal(authRejected.result.status,'INDEPENDENT_EXACT_GITHUB_CI_READ_UNAVAILABLE');
 assert.equal(authRejected.result.provider_failure.credential_rejected,true);
 assert.equal(authRejected.result.provider_failure.connection_recovery.cause,'BOUND_CREDENTIAL_REJECTED_CAUSE_UNVERIFIED');
 assert.equal(authRejected.result.provider_failure.connection_recovery.renewal_permitted,false);
 assert.equal(authRejected.result.provider_failure.connection_recovery.automatic_retry_permitted,false);
 assert.equal(authRejected.result.provider_failure.connection_recovery.effect_replay_permitted,false);
 assert.equal(authRejected.calls.length,2);
 assert.equal((await run({e:{...publicEnv,REALITY_RELEASE_GITHUB_CI_READ_MODE:'AUTO'}})).result.status,
  'PINNED_RELEASE_OR_PROVIDER_PROOF_CONFIG_MISSING');
 assert.equal((await run({e:{...env,REALITY_RELEASE_CONTROL_GITHUB_READ_TOKEN:undefined}})).result.status,
  'PINNED_RELEASE_OR_PROVIDER_PROOF_CONFIG_MISSING');
});

test('exact recovery qualification rejects diagnostic scope, stale evidence and release side effects',async()=>{
 const id=c=>c.repeat(8)+'-'+c.repeat(4)+'-'+c.repeat(4)+'-'+c.repeat(4)+'-'+c.repeat(12);
 const hash=c=>'sha256:'+c.repeat(64);
 const db={project:parent,url:'https://'+parent+'.supabase.co',strictSecrets:true};
 const identity={owner_id:id('a'),shift_id:id('b'),original_work_id:'work:'+'1'.repeat(32),
  source_ref:'https://github.com/example/project/issues/12',source_proof_sha256:hash('c'),
  continuity_root_id:id('c'),continuity_head_sha256:hash('d'),continuity_revision:7,plan_fingerprint:hash('e')};
 const direction={...identity,authoritative_database:parent,next_qualified_action:'PREPARE_EXACT_SAME_ORIGINAL_RECOVERY',
  failed_recovery_evidence_sha256:hash('a'),read_only:true,release_activated:false,production_changed:false};
 const durable={...identity,failed_recovery_evidence_sha256:hash('a'),status:'EXACT_RECOVERY_RELEASE_EVIDENCE_READ_ONLY',
  read_only:true,release_activated:false,production_changed:false,execution_authorized:false};
 const read=(value=durable,input=direction)=>readExactRecoveryReleaseEvidence({db,dbProject:parent,direction:input,
  call:async(_db,rpc,args)=>{
   assert.equal(rpc,'reality_read_exact_recovery_release_evidence_v2');
   assert.deepEqual(args,{p_owner:identity.owner_id,p_shift:identity.shift_id,p_work:identity.original_work_id,
    p_source:identity.source_ref,p_source_proof:identity.source_proof_sha256,p_root:identity.continuity_root_id,
    p_head:identity.continuity_head_sha256,p_revision:identity.continuity_revision,p_plan_fingerprint:identity.plan_fingerprint});
   return value;
  }});
 assert.deepEqual(await read(),{same_original_recovery_v2:true,source_proof_sha256:hash('c'),failed_recovery_evidence_sha256:hash('a')});
 assert.equal(await read({...durable,failed_recovery_evidence_sha256:hash('b')}),null);
 assert.equal(await read({...durable,continuity_revision:6}),null);
 assert.equal(await read({...durable,original_work_id:'work:'+'2'.repeat(32)}),null);
 assert.equal(await read({...durable,execution_authorized:true}),null);
 assert.equal(await read(durable,{...direction,diagnostic_only:true}),null);
 const native={private_recovery_failure_v1:true,maintenance_id:id('e'),refinement_scope_sha256:hash('f')};
 const qualified={...durable,...native,status:'EXACT_PRIVATE_RECOVERY_RELEASE_EVIDENCE_READ_ONLY'};
 const requested={...direction,...native};
 assert.deepEqual(await read(qualified,requested),{same_original_recovery_v2:true,source_proof_sha256:hash('c'),failed_recovery_evidence_sha256:hash('a'),...native});
 assert.equal(await read({...qualified,refinement_scope_sha256:hash('1')},requested),null);
 assert.equal(await read({...qualified,maintenance_id:id('f')},requested),null);
 assert.equal(await read(qualified,direction),null);
 assert.equal(await read(durable,requested),null);
});

test('pinned diagnostic release binds the exact signed receipt without authority or drift',async()=>{
 const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
 const hash='sha256:'+'b'.repeat(64);
 const scope={owner_id:id(1),shift_id:id(2),continuity_root_id:id(3),
  continuity_head_sha256:hash,continuity_revision:22,original_work_id:'work:'+'c'.repeat(32),
  source_ref:'https://github.com/org/repo/pull/1'};
 const direction={...scope,authoritative_database:parent,diagnostic_only:true,
  next_qualified_action:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',diagnostic_incident_id:id(4),
  diagnostic_evidence_sha256:hash,pinned_builder_triage_event_id:id(5),
  pinned_builder_investigation_receipt_sha256:hash};
 const proof={...scope,status:'EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',triage_event_id:id(5),
  incident_id:id(4),investigation_receipt_sha256:hash,receipt_rechecked_in_ledger:true,
  read_only:true,review_authorized_by_reader:false,execution_authorized:false,replay_authorized:false,
  installation_authorized:false,original_job_completed:false,production_changed:false};
 const input={db:{project:parent,url:'https://'+parent+'.supabase.co',strictSecrets:true},dbProject:parent,direction};
 const read=p=>readExactPinnedBuilderReviewScope({...input,call:async(db,name,args)=>{
  assert.equal(name,'reality_read_pinned_builder_triage_review_evidence_v1');
  assert.deepEqual(args,{p_triage_event_id:id(5),p_investigation_receipt_sha256:hash});
  return p;
 }});
 assert.deepEqual(await read(proof),{pinned_builder_triage_event_id:id(5),pinned_builder_investigation_receipt_sha256:hash});
 for(const change of [{triage_event_id:id(6)},{shift_id:id(6)},{incident_id:id(6)},
  {continuity_revision:21},{original_work_id:'work:'+'0'.repeat(32)},
  {execution_authorized:true},{receipt_rechecked_in_ledger:false}])
  assert.equal(await read({...proof,...change}),null);
 assert.equal(await readExactPinnedBuilderReviewScope({...input,direction:{...direction,diagnostic_test_preparation_v1:true},
  call:async()=>assert.fail('a historical review is not a test preparation')}),null);
});

test('private frozen CI proof re-reads exact bytes and refuses foreign, drifted or networked runners',async()=>{
 const action='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const testBytes=Buffer.from('frozen fixture only\n'.repeat(8));
 const targetBytes=Buffer.from('export const checked = true;\n');
 const sha256=b=>'sha256:'+createHash('sha256').update(b).digest('hex');
 const head='8'.repeat(40);
 const e={status:'EXACT_FROZEN_CI_PREPARATION_EVIDENCE_VERIFIED',read_only:true,
  owner_id:'11111111-1111-4111-8111-111111111111',shift_id:'22222222-2222-4222-8222-222222222222',
  original_work_id:'work:'+'d'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/7',
  continuity_root_id:'33333333-3333-4333-8333-333333333333',continuity_revision:4,
  continuity_head_sha256:sha256('continuity'),source_proof_sha256:sha256('source'),
  maintenance_id:'44444444-4444-4444-8444-444444444444',preparation_receipt_sha256:sha256('saved'),
  independent_review_receipt_sha256:sha256('review'),source_head_sha:head,
  frozen_test_source_sha256:sha256(testBytes),target_source_path:'src/fixture.js',
  target_source_blob_sha:createHash('sha1').update('blob '+targetBytes.length+'\0').update(targetBytes).digest('hex'),
  ci_provider_dispatch_authorized:false,external_publication_authorized:false,execution_authorized:false,
  installation_authorized:false,production_changed:false};
 const direction={...e,next_qualified_action:action,prepared_frozen_ci_admission:{...e}};
 const dbProject='isolatedcontroller00',db={project:dbProject,strictSecrets:true};
 const config={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:dbProject,REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_ControllerOnly00',
  REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID:'prj_IsolatedOnly000',REALITY_VERIFIED_VERCEL_TEAM_ID:'team_TestRealm000',
  REALITY_EXACT_PREPARED_CI_SANDBOX_READ_TOKEN:'fixture-unused-sandbox-read-token'};
 const edited=Buffer.from('export const checked = false;\n');
 const correction={attempt_id:'55555555-5555-4555-8555-555555555555',attempt_number:2,
  proposed_sha256:sha256(edited),retest_scope_sha256:sha256('scope'),model_response_id:'resp_fixture_retest'};
 async function run(variant){
  const retest=variant.startsWith('retest');
  let opens=0;const read=[];
  const proof=await verifyPrivatePreparedCiRunner({db,dbProject,direction:retest?{...direction,private_corrective_retest:correction}:direction,env:config,
   call:async(_db,rpc,args)=>{
    if(rpc==='reality_read_exact_same_original_recovery_ci_candidate_v2'){
     assert.equal(retest,true);
     assert.equal(args.p_expected.require_private_stage,true);
     return {...args.p_expected,status:'SAME_ORIGINAL_PRIVATE_CORRECTION_READY_FOR_RETEST_QUALIFICATION',read_only:true,
      private_stage_scope_verified:variant!=='retest-unauthorized',maintenance_id:e.maintenance_id,source_ref:e.source_ref,
      source_path:e.target_source_path,source_blob_sha:e.target_source_blob_sha,
      preparation_receipt_sha256:e.preparation_receipt_sha256,frozen_test_source_sha256:e.frozen_test_source_sha256,
      retest_scope_sha256:correction.retest_scope_sha256,dispatch_authorized:false,execution_authorized:false,
      installation_authorized:false,original_job_completed:false,production_changed:false};
    }
    assert.equal(rpc,'reality_read_exact_prepared_maintenance_ci_evidence_v1');
    assert.equal(args.p_preparation_receipt_sha256,e.preparation_receipt_sha256);
    return {...e,...(variant==='foreign'?{original_work_id:'work:'+'e'.repeat(32)}:{})};
   },
   openSandbox:async({name,resume,projectId})=>{
    assert.equal(resume,false);assert.equal(projectId,config.REALITY_EXACT_PREPARED_CI_SANDBOX_PROJECT_ID);
    if(retest)assert.match(name,/^reality-retest-[a-f0-9]{40}$/);
    else assert.equal(name,'reality-prepared-ci-'+e.preparation_receipt_sha256.slice(7,47));
    opens++;
    return {name,status:'running',persistent:false,networkPolicy:variant==='networked'?'allow-all':'deny-all',
     mounts:[],currentSession:()=>({sessionId:variant==='resumed'&&opens>1?'sbx_other001':'sbx_fixture001',
      networkPolicy:'deny-all'}),readFileToBuffer:async({path})=>{
       read.push(path);
       switch(path){
        case '/vercel/sandbox/.git/HEAD': return Buffer.from((variant==='source-revision'?'9'.repeat(40):head)+'\n');
        case '/vercel/sandbox/test/reality-prepared-maintenance-frozen.test.mjs': return variant==='changed'?Buffer.alloc(135):testBytes;
        case '/vercel/sandbox/src/fixture.js': return retest&&variant!=='retest-old-source'?edited:targetBytes;
        default: throw Error('UNEXPECTED_PATH');
       }
      }};
   }});
  return {proof,opens,read};
 }
 const valid=await run('valid');
 assert.equal(valid.opens,2);
 const correct=await run('retest');
 assert.equal(correct.opens,2);
 assert.equal(correct.proof?.status,'EXACT_PRIVATE_CORRECTIVE_RETEST_RUNNER_VERIFIED_READ_ONLY');
 assert.equal(correct.proof?.frozen_test_source_sha256,e.frozen_test_source_sha256);
 assert.equal(correct.proof?.execution_authorized,false);
 assert.notEqual(correct.proof?.approved_runnable_artifact_sha256,valid.proof?.approved_runnable_artifact_sha256);
 assert.equal((await run('retest-old-source')).proof,null);
 assert.equal((await run('retest-unauthorized')).opens,0);
 assert.equal(valid.read.length,3);
 assert.ok(valid.proof);
 assert.equal(valid.proof.approved_runnable_commit_sha,head);
 assert.equal(valid.proof.prepared_ci_sandbox_session_id,'sbx_fixture001');
 assert.equal(valid.proof.isolated_frozen_ci_only,true);
 assert.equal(valid.proof.installation_authorized,false);
 assert.doesNotMatch(JSON.stringify(valid.proof),/frozen fixture only|fixture-unused-sandbox-read-token/);
 for(const kind of ['foreign','networked','resumed','source-revision','changed']){
  const bad=await run(kind);
  assert.equal(bad.proof,null,kind);
  if(kind==='foreign')assert.equal(bad.opens,0);
  if(kind==='networked')assert.equal(bad.read.length,0);
 }
});
