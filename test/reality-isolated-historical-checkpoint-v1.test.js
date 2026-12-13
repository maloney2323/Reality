import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {readIsolatedCheckpointRuntimeContract} from '../src/reality-governed-release-independent-qualification-v1.js';
import {Universe,readIsolatedSignedCheckpointScope} from '../src/reality-universe-interface-v1.js';
import {inspectMaintenanceFollowUpInController,ownerReleaseScopeMatches} from '../api/reality/governed-worker-release-control-plane.js';
const id=(c)=>c.repeat(8)+'-'+c.repeat(4)+'-4'+c.repeat(3)+'-8'+c.repeat(3)+'-'+c.repeat(12);
const hash=(c)=>'sha256:'+c.repeat(64);
const owner=id('a'),shift=id('b'),incident=id('c'),event=id('d');
const project='txqgqqievsttobujcsli',origin='hvkfreoagbrphwghjajw',url='https://'+project+'.supabase.co';
const key='sb_secret_fixture_only';
const baseline={
 status:'EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',
 receipt_rechecked_in_ledger:true,read_only:true,review_authorized_by_reader:false,
 execution_authorized:false,replay_authorized:false,installation_authorized:false,
 original_job_completed:false,production_changed:false,owner_id:id('1'),shift_id:shift,
 incident_id:id('3'),continuity_root_id:id('4'),triage_event_id:id('5'),triage_worker_run_id:id('6'),
 pinned_release_sha:'1'.repeat(40),source_tree_sha:'2'.repeat(40),worker_source_blob_sha:'3'.repeat(40),
 continuity_head_sha256:hash('4'),investigation_receipt_sha256:hash('5'),continuity_revision:3,
 original_work_id:'work:'+'a'.repeat(32),source_ref:'https://github.com/example/repo/pull/1'
};
function sourceConfig(extra={}){
 const {owner_id,shift_id,incident_id,original_work_id,source_ref,continuity_root_id,continuity_revision,
  continuity_head_sha256,investigation_receipt_sha256}=baseline;
 const raw=JSON.stringify({schema:'reality-isolated-source-baseline-v1',owner_id,shift_id,incident_id,
  original_work_id,source_ref,continuity_root_id,continuity_revision,continuity_head_sha256,
  investigation_receipt_sha256,source_proof_sha256:hash('6'),source_head_sha:'a'.repeat(40),
  source_manifest_sha256:hash('7'),qualifier_receipt_sha256:hash('8'),
  execution_authorized:false,replay_authorized:false,installation_authorized:false,...extra});
 return {REALITY_ISOLATED_SOURCE_BASELINE:raw,
  REALITY_ISOLATED_SOURCE_BASELINE_SHA256:'sha256:'+createHash('sha256').update(raw).digest('hex')};
}
function args({exports=baseline,rows=null,env={},request={},expectedExport=exports}={}){
 const pack=proof=>JSON.stringify({source_project_ref:origin,proof});
 const encoded=pack(exports);
 const call=[];
 const scope={
  VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
  REALITY_ISOLATED_HISTORY_READ_ENABLED:'true',REALITY_ISOLATED_HISTORY_UNIVERSE_EVENT_ID:event,
  REALITY_ISOLATED_HISTORY_LOCAL_INCIDENT_ID:incident,
  REALITY_ISOLATED_HISTORY_EXPORT_SHA256:'sha256:'+createHash('sha256').update(pack(expectedExport)).digest('hex'),
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:project,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:origin,REALITY_UNIVERSE_PERSISTENCE_KEY:key,
  REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:owner,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shift,
  REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,...env
 };
 const row={event_id:event,provenance:{source_project_ref:origin},payload:{isolated_owner_id:owner,
  isolated_shift_id:shift,isolated_incident_id:incident,original_verified_export:encoded}};
 return {call,row,options:{
  db:{strictSecrets:true,project,url,secretKey:key},session:{user_id:owner,config:{url}},env:scope,
  decision:{status:'EXACT_MAINTENANCE_DECISION_READ_ONLY',execution_authorized:false,
   controller_handoff_confirmed:false,recovery_decision:'CHECK_EXACT_RECOVERY_DECISION',shift_id:shift,incident_id:incident},
  fetchImpl:async(target,opts)=>{call.push({target,opts});return new Response(JSON.stringify(rows??[row]));},
  createAdapters(){assert.fail('isolated history cannot access canonical release adapters');},
  qualify(){assert.fail('isolated history cannot qualify a release by itself');},
  ...request}};
}
test('the same controller can consume a verified checkpoint as Past with no live authority',async()=>{
 const {call,options}=args();
 const r=await inspectMaintenanceFollowUpInController(options);
 assert.equal(r.status,'ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_NO_ACTIVATION');
 assert.equal(r.historical_checkpoint.past.historical_shift_id,baseline.shift_id);
 assert.equal(r.historical_checkpoint.present.shift_id,shift);
 assert.equal(r.historical_checkpoint.present.eligibility_verified,false);
 for(const field of ['owner_approval_granted','execution_authorized','dispatch_attempted','installation_authorized','release_switch_attempted','original_job_completed','production_changed'])
  assert.equal(r[field],false);
 assert.equal(ownerReleaseScopeMatches(options.session,options.db,options.env),false);
 assert.equal(call.length,1);
 const [{target,opts}]=call;
 assert.equal(new URL(target).origin,url);
 assert.equal(new URL(target).searchParams.get('event_id'),'eq.'+event);
 assert.equal(opts.redirect,'error');
 assert.equal(opts.method,'GET');
 assert.equal(opts.headers.apikey,key);
 assert.equal(opts.headers.Authorization,undefined);
});
test('mismatched database, owner, or isolated routing cannot initiate even a read',async()=>{
 for(const input of [
  {env:{REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:origin}},
  {env:{REALITY_ISOLATED_HISTORY_LOCAL_INCIDENT_ID:id('9')}},
  {env:{REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:origin}},
  {env:{VERCEL_ENV:'production'}},
  {request:{session:{user_id:id('9'),config:{url}}}},
  {request:{session:{user_id:owner,config:{url:'https://'+origin+'.supabase.co'}}}},
  {request:{db:{strictSecrets:true,project,url:'https://'+origin+'.supabase.co',secretKey:key}}}
 ]){
  const {call,options}=args(input);
  assert.equal((await inspectMaintenanceFollowUpInController(options)).status,'ISOLATED_HISTORICAL_CHECKPOINT_UNVERIFIED_NO_ACTIVATION');
  assert.equal(call.length,0);
 }
});
test('tampered, missing, duplicate, or authority-bearing history cannot pass',async()=>{
 const good=args();
 for(const input of [
  {expectedExport:baseline,exports:{...baseline,source_ref:'https://github.com/other/repo/pull/1'}},
  {exports:{...baseline,shift_id:id('2')}},
  {exports:{...baseline,execution_authorized:true}},
  {exports:{...baseline,replay_authorized:true}},
  {exports:{...baseline,receipt_rechecked_in_ledger:false}},
  {rows:[]},{rows:[good.row,good.row]},
  {rows:[{...good.row,payload:{...good.row.payload,isolated_owner_id:id('9')}}]}
 ]){
  const {options}=args(input);
  const result=await inspectMaintenanceFollowUpInController(options);
  assert.equal(result.status,'ISOLATED_HISTORICAL_CHECKPOINT_UNVERIFIED_NO_ACTIVATION');
  assert.equal(result.execution_authorized,false);
 }
});

test('verified historical continuity cannot substitute for a signed isolated worker claim',async(t)=>{
 const {options}=args();
 const view=await inspectMaintenanceFollowUpInController(options);
 assert.equal(view.status,'ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_NO_ACTIVATION');
 const {default:worker}=await import('../api/reality/governed-employee-shift-worker.js');
 const settings={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:'a'.repeat(64),REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED:'true'};
 const before=Object.fromEntries(Object.keys(settings).map(k=>[k,process.env[k]]));
 t.after(()=>{
  for(const [k,value] of Object.entries(before)){
   if(value===undefined)delete process.env[k];else process.env[k]=value;
  }
 });
 Object.assign(process.env,settings);
 let body,status;
 const res={setHeader(){},status(n){status=n;return this;},json(v){body=v;return this;}};
 // No signed wake or authority is created by reading the history.
 await worker({method:'POST',headers:{authorization:'Bearer '+settings.REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN},query:{},body:{}},res);
 assert.equal(status,409);
 assert.equal(body.status,'CANONICAL_SIGNED_EVENT_WORKER_REQUIRED');
 assert.equal(body.worker_started,false);
 assert.equal(body.installation_authorized,false);
 assert.equal(body.production_changed,false);
});

test('independent current release proof upgrades exact history to eligibility, never authority',async()=>{
 const {options}=args();
 const sha='7'.repeat(40),deployment='dpl_isolatedReviewFixture';
 const env={...options.env,...sourceConfig(),REALITY_ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED:'true',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  VERCEL_GIT_COMMIT_SHA:sha,VERCEL_DEPLOYMENT_ID:deployment};
 const proof={
  status:'QUALIFIED_EXACT_ISOLATED_SIGNED_WORKER_RELEASE_READ_ONLY',
  read_only:true,owner_approval_granted:false,release_activated:false,production_changed:false,
  provider_migration_workflow_passed:true,branch_project_ref:project,provider_deployment_id:deployment,
  provider_release_proof_sha256:hash('8'),independent_isolation_proof_sha256:hash('9'),
  candidate:{isolated_database_independently_verified:true,environment:'ISOLATED_PREVIEW',preview_only:true,
   production_changed:false,operating_lane:'NORMAL_SIGNED_SHIFT',shift_id:shift,branch:env.VERCEL_GIT_COMMIT_REF,
   sha,capability_key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'},
  ci:{status:'INDEPENDENT_FROZEN_CI_PASSED',release_sha:sha,independently_verified:true,test_source_pinned:true,run_id:8821}
 };
 const first=await inspectMaintenanceFollowUpInController({...options,env,qualify:async()=>proof});
 assert.equal(first.status,'ISOLATED_CHECKPOINT_ELIGIBLE_FOR_OWNER_APPROVAL');
 assert.equal(first.isolated_approval_eligibility.scope.shift_id,shift);
 assert.equal(first.isolated_approval_eligibility.scope.target_current_source_head_sha,'a'.repeat(40));
 for(const bad of [{REALITY_ISOLATED_SOURCE_BASELINE:undefined},{REALITY_ISOLATED_SOURCE_BASELINE_SHA256:hash('a')},
  ...[{owner_id:owner},{shift_id:id('f')},{incident_id:incident},{source_ref:baseline.source_ref+'0'},
   {original_work_id:'work:'+'c'.repeat(32)},{continuity_revision:4},{investigation_receipt_sha256:hash('f')},
   {execution_authorized:true},{replay_authorized:true},{installation_authorized:true}].map(sourceConfig)]){
  const held=await inspectMaintenanceFollowUpInController({...options,env:{...env,...bad},qualify:async()=>proof});
  assert.equal(held.isolated_approval_eligibility,undefined);
 }
 assert.equal(first.isolated_approval_eligibility.scope.verified_export_sha256,env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256);
 for(const flag of ['owner_approval_granted','execution_authorized','installation_authorized','dispatch_attempted'])
  assert.equal(first[flag],false);
 const repaired={...proof,provider_migration_workflow_passed:false,provider_migration_status:'MIGRATIONS_FAILED',
  historical_migration_repair_verified:true,isolated_checkpoint_runtime_contract_verified:true,
  isolated_checkpoint_runtime_contract_sha256:hash('2')};
 const repairedResult=await inspectMaintenanceFollowUpInController({...options,env,qualify:async()=>repaired});
 assert.equal(repairedResult.status,'ISOLATED_CHECKPOINT_ELIGIBLE_FOR_OWNER_APPROVAL');
 assert.equal(repairedResult.execution_authorized,false);
 for(const wrong of [
  {...proof,branch_project_ref:origin}, {...proof,provider_deployment_id:'dpl_different_fixture'},
  {...proof,provider_migration_workflow_passed:false},{...proof,owner_approval_granted:true},
  {...repaired,isolated_checkpoint_runtime_contract_verified:false},
  {...repaired,isolated_checkpoint_runtime_contract_sha256:null},
  {...repaired,historical_migration_repair_verified:false},
  {...proof,ci:{...proof.ci,release_sha:'8'.repeat(40)}}
 ]){
  const r=await inspectMaintenanceFollowUpInController({...options,env,qualify:async()=>wrong});
  assert.equal(r.status,'ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_NO_ACTIVATION');
  assert.equal(r.isolated_approval_eligibility,undefined);
 }
});

test('historical migration repair requires a fresh exact isolated contract read',async()=>{
 const {options}=args(),sha='7'.repeat(40),branch=options.env.VERCEL_GIT_COMMIT_REF;
 const env={...options.env,VERCEL_GIT_COMMIT_SHA:sha,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN:'fixture-only'};
 const source=readFileSync(new URL('../sql/reality-isolated-checkpoint-owner-ledger-connection-v1.sql',import.meta.url),'utf8');
 const names=['reality_prepare_governed_signed_worker_release_v1','reality_owner_approve_governed_signed_worker_release_v1',
  'reality_read_governed_signed_worker_release_approval_v1','reality_claim_canonical_governed_wake_v1',
  'notify_final_loop_governed_trigger_v1','reality_claim_governed_signed_worker_release_v1',
  'isolated_checkpoint_database_identity_v1','read_isolated_checkpoint_reviewer_assignment_v1',
  'reality_record_isolated_checkpoint_review_v1','reality_read_isolated_checkpoint_review_continuation_v1','on_final_loop_isolated_review_completion_v1',
  'reality_claim_isolated_current_source_v1','reality_settle_isolated_current_source_verification_v1',
  'record_isolated_checkpoint_review_lease_release_v1'];
 const hashes=Object.fromEntries(names.map(n=>{
  const body=source.match(new RegExp('FUNCTION (?:public|reality_internal)\\.'+n+'\\([\\s\\S]*?AS \\$fn\\$([\\s\\S]*?)\\$fn\\$;','i'))?.[1];
  assert.ok(body,n);
  return [n,createHash('sha256').update(body).digest('hex')];
 }));
 const exact={observed_role:'supabase_read_only_user',cluster_sha256:source.match(/= '([0-9a-f]{64})'/)[1],bodies:names.length,hashes,
  exact_roles:true,existing_trigger:true};
 const input={env,isolated:project,parent:origin,sha,branch,repair:{historical_migration_repair_verified:true,
  provider_migration_workflow_passed:false,isolated_admission_repair_proof_sha256:hash('6')}};
 const call=(rows,extra={})=>readIsolatedCheckpointRuntimeContract({...input,...extra,fetchImpl:async(target,request)=>{
  assert.equal(target,'https://api.supabase.com/v1/projects/'+project+'/database/query/read-only');
  assert.equal(request.method,'POST');
  assert.match(request.body,/pg_proc/);
  return new Response(JSON.stringify(rows));
 }});
 const verified=await call([exact]);
 assert.equal(verified.isolated_checkpoint_runtime_contract_verified,true);
 assert.match(verified.isolated_checkpoint_runtime_contract_sha256,/^sha256:[a-f0-9]{64}$/);
 for(const bad of [{cluster_sha256:'9'.repeat(64)},{observed_role:'service_role'},{bodies:4},{exact_roles:false},
  {existing_trigger:false},{hashes:{...hashes,[names[0]]:'9'.repeat(64)}}])
  assert.equal(await call([{...exact,...bad}]),null);
 assert.equal(await call([exact,exact]),null);
 assert.equal(await call([exact],{repair:null}),null);
 assert.equal(await call([exact],{env:{...env,VERCEL_GIT_COMMIT_SHA:'8'.repeat(40)}}),null);
});

test('signed isolated continuation re-reads the original checkpoint before any lease or claim',async()=>{
 const {options,call}=args();
 const scope={kind:'DIAGNOSTIC',owner_id:owner,shift_id:shift,release_sha:'7'.repeat(40),
  plan_fingerprint:hash('9'),event_id:id('e'),nonce:id('f')};
 const approved={...scope,authority_lane:'ISOLATED_HISTORICAL_CHECKPOINT',
  archived_evidence_event_id:event,runtime_database_project_ref:project,
  execution_wake_claimed:false,replay_authorized:false,installation_authorized:false,production_changed:false,
  verified_export_sha256:options.env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256,
  original_work_id:baseline.original_work_id,source_ref:baseline.source_ref,
  continuity_head_sha256:baseline.continuity_head_sha256,continuity_revision:baseline.continuity_revision,
  investigation_receipt_sha256:baseline.investigation_receipt_sha256};
 approved.reviewer_assignment={
  schema:'reality-isolated-checkpoint-independent-reviewer-assignment-v1',
  reviewer_function_id:'quality_security_reliability',
  required_capability:'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
  review_event_id:scope.event_id,release_sha:scope.release_sha,owner_id:owner,shift_id:shift,
  historical_incident_id:baseline.incident_id,archived_evidence_event_id:event,
  assignment_receipt_sha256:hash('7'),
  ...Object.fromEntries(['original_work_id','source_ref','triage_event_id','triage_worker_run_id','continuity_root_id',
  'continuity_head_sha256','continuity_revision','investigation_receipt_sha256'].map(k=>[k,baseline[k]])),
  verified_export_sha256:approved.verified_export_sha256,
  independent_review_recorded:false,execution_authorized:false,replay_authorized:false,
  installation_authorized:false,production_changed:false};
 const receipt={status:'EXACT_PREVIEW_RELEASE_OWNER_APPROVED',authority_origin:'EXACT_ISOLATED_OWNER_CHAT_APPROVAL',
  target_environment:'ISOLATED_PREVIEW',production_change_permitted:false,runtime_scope:approved};
 for(const x of [{owner_id:id('1')},{shift_id:id('2')},{nonce:id('3')}])
  assert.equal(await readIsolatedSignedCheckpointScope({...options,scope:{...scope,...x},receipt}),null);
 assert.equal(await readIsolatedSignedCheckpointScope({...options,scope,
  receipt:{...receipt,authority_origin:'LEGACY_BENCHMARK_APPROVAL'}}),null);
 assert.equal(call.length,0);
 const exact=await readIsolatedSignedCheckpointScope({...options,scope,receipt});
 assert.equal(exact?.status,'EXACT_ISOLATED_SIGNED_CHECKPOINT_SCOPE_VERIFIED');
 assert.equal(exact.shift_id,shift);
 assert.equal(exact.original_work_id,baseline.original_work_id);
 for(const flag of ['execution_authorized','installation_authorized','replay_authorized','production_changed'])
  assert.equal(exact[flag],false);
 assert.equal(call.length,1);
 assert.equal(call[0].opts.method,'GET');
 assert.equal(exact.reviewer_assignment_receipt_sha256,hash('7'));
 for(const assignment of [undefined,{...approved.reviewer_assignment,reviewer_function_id:'software_engineering'},
   {...approved.reviewer_assignment,triage_worker_run_id:id('9')},
   {...approved.reviewer_assignment,investigation_receipt_sha256:hash('0')},
   {...approved.reviewer_assignment,independent_review_recorded:true}]){
  assert.equal(await readIsolatedSignedCheckpointScope({...options,scope,receipt:{...receipt,
    runtime_scope:{...approved,reviewer_assignment:assignment}}}),null);
 }
 const {options:tampered}=args({exports:{...baseline,continuity_revision:4},expectedExport:baseline});
 assert.equal(await readIsolatedSignedCheckpointScope({...tampered,scope,receipt}),null);
 assert.equal(await readIsolatedSignedCheckpointScope({...options,scope,receipt:{...receipt,
  runtime_scope:{...approved,investigation_receipt_sha256:hash('0')}}}),null);
});

test('isolated worker independently reads owner approval and still has no effect before one-use claim',async(t)=>{
 const {options}=args();
 const {default:worker}=await import('../api/reality/governed-employee-shift-worker.js');
 const sha='a'.repeat(40),deployment='dpl_isolatedReviewFixture',nonce=id('e'),plan=hash('9');
 const env={
  ...options.env,REALITY_ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED:'true',
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:'b'.repeat(64),REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,REALITY_SIGNED_WORKER_STABLE_ALIAS:'isolated-test-only.vercel.app',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  VERCEL_GIT_COMMIT_SHA:sha,VERCEL_DEPLOYMENT_ID:deployment
 };
 const prev=Object.fromEntries(Object.keys(env).map(k=>[k,process.env[k]]));
 const prevFetch=globalThis.fetch;
 t.after(()=>{globalThis.fetch=prevFetch;for(const [k,v] of Object.entries(prev)){
  if(v===undefined)delete process.env[k];else process.env[k]=v;
 }});
 Object.assign(process.env,env);
 const headers={
  authorization:'Bearer '+env.REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN,
  'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,'x-reality-governed-plan-fingerprint':plan,
  'x-reality-governed-event-id':event,'x-reality-governed-wake-nonce':nonce,
  'x-reality-governed-wake-kind':'DIAGNOSTIC','x-reality-governed-release-sha':sha
 };
 const receipt={status:'EXACT_PREVIEW_RELEASE_OWNER_APPROVED',target_environment:'ISOLATED_PREVIEW',
  production_change_permitted:false,authority_origin:'EXACT_ISOLATED_OWNER_CHAT_APPROVAL',receipt_sha256:hash('8'),
  approved_at:new Date(Date.now()-1000).toISOString(),expires_at:new Date(Date.now()+60000).toISOString(),
  owner_id:owner,shift_id:shift,release_sha:sha,release_ref:env.VERCEL_GIT_COMMIT_REF,
  scheduled_alias:env.REALITY_SIGNED_WORKER_STABLE_ALIAS,
  capability_key:env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY,
  runtime_scope:{runtime_database_project_ref:project,target_deployment_id:deployment,
   verified_export_sha256:env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256,owner_id:owner,shift_id:shift,event_id:event,nonce,
   plan_fingerprint:plan,execution_wake_claimed:false,replay_authorized:false,installation_authorized:false,
   production_changed:false}};
 for(const [approval,expected] of [
  [receipt,'ISOLATED_CHECKPOINT_APPROVAL_VERIFIED_AWAITING_NATIVE_WAKE_CLAIM'],
  [{...receipt,scheduled_alias:'different-preview.vercel.app'},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,runtime_scope:undefined},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,authority_origin:'OWNER_STANDING_BENCHMARK_DELEGATION'},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,expires_at:new Date(Date.now()-1).toISOString()},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,runtime_scope:{...receipt.runtime_scope,execution_wake_claimed:true}},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,runtime_scope:{...receipt.runtime_scope,runtime_database_project_ref:origin}},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED'],
  [{...receipt,runtime_scope:{...receipt.runtime_scope,nonce:id('f')}},'ISOLATED_CHECKPOINT_OWNER_APPROVAL_UNVERIFIED']
 ]){
  const reads=[];
  globalThis.fetch=async(target,options)=>{
   reads.push({target,options}); return new Response(JSON.stringify(approval));
  };
  let body;
  const res={setHeader(){},status(){return this;},json(v){body=v;return this;}};
  await worker({method:'POST',headers,body:{},query:{}},res);
  assert.equal(body.status,expected);
  assert.equal(body.worker_started,false);
  assert.equal(reads.length,1);
  assert.equal(reads[0].target,url+'/rest/v1/rpc/reality_read_governed_signed_worker_release_approval_v1');
  assert.equal(reads[0].options.headers.authorization,undefined);
 }
});


test('isolated signed review returns the immutable provider observation to Ledger exactly once',async()=>{
 const {options}=args(),reviewEvent=id('e'),worker=id('f'),claimId=id('7');
 const scope={owner_id:owner,shift_id:shift,event_id:reviewEvent};
 const checkpoint={original_work_id:baseline.original_work_id,reviewer_assignment_receipt_sha256:hash('7')};
 const claim={status:'ISOLATED_EXACT_WAKE_DURABLY_CLAIMED',...scope,claim_id:claimId,worker_run_id:worker,
  reviewer_assignment_receipt_sha256:hash('7'),execution_authorized:false};
 const assignment={assignment_receipt_sha256:hash('7'),review_event_id:reviewEvent,reviewer_function_id:'quality_security_reliability',
  owner_id:owner,shift_id:shift,historical_incident_id:baseline.incident_id,
  ...Object.fromEntries(['original_work_id','source_ref','triage_event_id','triage_worker_run_id','continuity_root_id',
   'continuity_head_sha256','continuity_revision','investigation_receipt_sha256'].map(k=>[k,baseline[k]]))};
 const h={...baseline,source_bytes:1024};
 const read={status:'ISOLATED_INDEPENDENT_REVIEW_SCOPE_VERIFIED',...scope,claim_id:claimId,worker_run_id:worker,
  reviewer_assignment:assignment,historical_proof:h,execution_authorized:false};
 const safe={execution_authorized:false,replay_authorized:false,installation_authorized:false,original_job_completed:false,
  production_changed:false,current_execution_target_qualified:false};
 const observed={status:'PINNED_BUILDER_TRIAGE_SOURCE_INDEPENDENTLY_REOBSERVED',...safe,historical_source_verified:true,
  owner_id:h.owner_id,shift_id:shift,original_work_id:h.original_work_id,incident_id:h.incident_id,
  review_event_id:reviewEvent,review_worker_run_id:worker,investigation_receipt_sha256:h.investigation_receipt_sha256,
  pinned_release_sha:h.pinned_release_sha,source_tree_sha:h.source_tree_sha,worker_source_blob_sha:h.worker_source_blob_sha};
 const calls=[];let stored;
 const result=await Universe.runClaimedIsolatedCheckpointReview({db:options.db,env:options.env,scope,claim,checkpoint,
  reobserve:async input=>{assert.equal(input.claim.owner_id,h.owner_id);assert.equal(input.claim.pinned_builder_source_review,h);
   return observed;},
  call:async(_db,name,body)=>{
   assert.equal(name,'reality_record_isolated_checkpoint_review_v1');calls.push(body);
   if(body.p_observation){
    stored={status:'PINNED_HISTORICAL_SOURCE_REOBSERVED',...safe,owner_id:owner,historical_owner_id:h.owner_id,
     shift_id:shift,original_work_id:h.original_work_id,claim_id:claimId,review_event_id:reviewEvent,
     review_worker_run_id:worker,investigation_receipt_sha256:h.investigation_receipt_sha256,
     reviewer_assignment_receipt_sha256:hash('7'),provider_proof_sha256:body.p_observation.provider_proof_sha256,
     independent_review_receipt_sha256:hash('8'),historical_source_verified:true,independent_review_receipt_recorded:true,
     receipt_independently_reread:true};
    throw Error('lost response after commit');
   }return stored??read;
  }});
 assert.equal(result.status,'PINNED_HISTORICAL_SOURCE_REOBSERVED');
 assert.equal(calls.length,3);
 assert.equal(calls.filter(x=>x.p_observation).length,1);
 assert.equal(result.original_job_completed,false);
 const denied=await Universe.runClaimedIsolatedCheckpointReview({db:options.db,env:options.env,scope,claim,checkpoint,
  call:async()=>({...read,historical_proof:{...h,triage_worker_run_id:worker}}),
  reobserve:async()=>assert.fail('historical investigator cannot independently review its own proof')});
 assert.equal(denied.independent_review_receipt_recorded,false);
});

function currentSourceCase({job='a',number=1,head='a',offline=false}={}){
 const workerRunId=id('7'),workerLeaseId=id('8'),sha='b'.repeat(40);
 const env={...args().options.env,...sourceConfig(),VERCEL_GIT_COMMIT_SHA:sha};
 const scope={owner_id:owner,shift_id:shift,event_id:event,worker_run_id:workerRunId,worker_lease_id:workerLeaseId,
  historical_review_worker_run_id:id('9'),historical_review_receipt_sha256:hash('4'),qualifier_receipt_sha256:hash('8'),
  continuity_root_id:id('4'),continuity_revision:3,continuity_head_sha256:hash('4'),original_work_id:'work:'+job.repeat(32),
  source_ref:'https://github.com/example/repo/pull/'+number,target_current_source_head_sha:'a'.repeat(40),
  source_check_only:true,execution_authorized:false,investigation_authorized:false,replay_authorized:false,
  lease_expires_at:new Date(Date.now()+60000).toISOString()};
 const identity={event_id:event,owner_id:owner,shift_id:shift,worker_run_id:workerRunId,
  installation_authorized:false,original_job_completed:false,production_changed:false};
 const calls=[];
 let written;
 const input={env,workerRunId,workerLeaseId,
  claim:{...identity,status:'ISOLATED_CURRENT_SOURCE_CLAIMED',execution_authorized:false,source_check_scope:scope},
  release:{...identity,status:'ISOLATED_CURRENT_SOURCE_RELEASE_WITNESSED',lease_id:workerLeaseId,release_sha:sha,
   approval_receipt_sha256:hash('a'),source_baseline_sha256:env.REALITY_ISOLATED_SOURCE_BASELINE_SHA256},
  delivery:{...identity,kind:'DIAGNOSTIC',release_sha:sha},
  readSource:async(ref,opts)=>{
   assert.equal(ref,scope.source_ref);assert.equal(opts.requireFrozenPrHead,true);calls.push('read');
   if(offline)throw Error('provider unavailable');
   return {source_ref:ref,source_head_sha:head.repeat(40),checked_at:new Date().toISOString(),provider_proof_sha256:hash('3')};
  },
  call:async(_db,rpc,body)=>{
   assert.equal(rpc,'reality_settle_isolated_current_source_verification_v1');
   if(body.p_observation){
    calls.push('write');written=body.p_observation;
    throw Error('response lost after commit');
   }
   calls.push('readback');
   return {...scope,...written,status:'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN',
    receipt_sha256:hash('1'),receipt_independently_reread:true,canonical_source_receipt_recorded:true,
    source_head_matches_qualified_target:written.observed_source_head_sha===scope.target_current_source_head_sha};
  }};
 return {input,calls};
}
test('isolated source observation checks twice and reads back once even after an ambiguous write',async()=>{
 for(const head of ['a','c']){
  const {input,calls}=currentSourceCase({head});
  const receipt=await Universe.completeClaimedHistoricalReviewCurrentSource(input);
  assert.equal(receipt.status,'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN');
  assert.equal(receipt.source_head_matches_qualified_target,head==='a');
  assert.equal(receipt.current_execution_target_qualified,false);
  assert.equal(receipt.original_job_completed,false);
  assert.deepEqual(calls,['read','read','write','readback']);
 }
});
test('invalid source witness cannot read a PR or write a receipt',async()=>{
 for(const mismatch of [{lease_id:id('2')},{event_id:id('3')},{source_baseline_sha256:hash('f')},{release_sha:'c'.repeat(40)}]){
  const {input,calls}=currentSourceCase();
  Object.assign(input.release,mismatch);
  assert.equal((await Universe.completeClaimedHistoricalReviewCurrentSource(input)).status,'SIGNED_CURRENT_SOURCE_CHECK_SCOPE_UNVERIFIED');
  assert.deepEqual(calls,[]);
 }
});
test('unavailable source produces no verdict and another same-shift source can still be verified',async()=>{
 const blocked=currentSourceCase({offline:true}),other=currentSourceCase({job:'b',number:2});
 const [first,second]=await Promise.all([blocked,other].map(x=>Universe.completeClaimedHistoricalReviewCurrentSource(x.input)));
 assert.equal(first.status,'SIGNED_CURRENT_SOURCE_PROVIDER_UNAVAILABLE');
 assert.deepEqual(blocked.calls,['read']);
 assert.equal(second.original_work_id,other.input.claim.source_check_scope.original_work_id);
 assert.equal(second.receipt_independently_reread,true);
});

test('signed preview worker fences source epoch drift and closes verified evidence',async t=>{
 const {default:worker}=await import('../api/reality/governed-employee-shift-worker.js');
 const {input}=currentSourceCase();
 const plan=hash('9'),alias='isolated-test-only.vercel.app';
 const env={...input.env,REALITY_ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED:'true',
  REALITY_ISOLATED_CHECKPOINT_SIGNED_WORKER_ENABLED:'true',REALITY_ISOLATED_CHECKPOINT_PLAN_FINGERPRINT:plan,
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:'b'.repeat(64),REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,REALITY_SIGNED_WORKER_STABLE_ALIAS:alias,
  REALITY_ISOLATED_CHECKPOINT_WORKER_ALIAS:alias,REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'true',
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  VERCEL_DEPLOYMENT_ID:'dpl_isolatedReviewFixture'};
 const prev=Object.fromEntries(Object.keys(env).map(k=>[k,process.env[k]])),prevFetch=globalThis.fetch;
 t.after(()=>{globalThis.fetch=prevFetch;for(const [k,v] of Object.entries(prev)){
  if(v===undefined)delete process.env[k];else process.env[k]=v;
 }});
 Object.assign(process.env,env);
 const headers={authorization:'Bearer '+env.REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN,
  'x-reality-governed-owner-id':owner,'x-reality-governed-shift-id':shift,'x-reality-governed-plan-fingerprint':plan,
  'x-reality-governed-event-id':event,'x-reality-governed-wake-nonce':id('e'),'x-reality-governed-source-check':'1',
  'x-reality-governed-wake-kind':'DIAGNOSTIC','x-reality-governed-release-sha':env.VERCEL_GIT_COMMIT_SHA};
 let heldLease=null,failedSourceVerified=false;
 for(const mode of ['matched','offline','sibling_after_outage','missing_handoff','wrong_receipt','head_drift','title_drift','time_drift','stable_change']){
  const offline=mode==='offline',drift=mode.endsWith('_drift'),changed=mode==='stable_change';
  const sibling=mode==='sibling_after_outage';
  if(sibling)assert.equal(failedSourceVerified,true);
  const currentEvent=sibling?id('3'):event;
  const currentSource=sibling?'https://github.com/example/repo/pull/2':baseline.source_ref;
  const currentWork=sibling?'work:'+'8'.repeat(32):input.claim.source_check_scope.original_work_id;
  let body,lease,scope,receipt,completed=false,providerReads=0;
  const actions=[];
  const reply=data=>Response.json(data);
  const flags={original_job_completed:false,installation_authorized:false,production_changed:false};
  globalThis.fetch=async(target,opts)=>{
   if(target==='https://api.github.com/repos/example/repo/pulls/'+(sibling?'2':'1')){
    actions.push('github');
    if(offline)return new Response('',{status:503});
    const second=++providerReads===2;
    return reply({number:sibling?2:1,html_url:currentSource,base:{repo:{full_name:'example/repo'}},
     head:{sha:(changed||(second&&mode==='head_drift')?'b':'a').repeat(40)},
     updated_at:second&&mode==='time_drift'?'2026-01-01T00:01:00Z':'2026-01-01T00:00:00Z',
     title:second&&mode==='title_drift'?'updated fixture':'fixture',body:null,state:'open'});
   }
   const params=JSON.parse(opts.body);
   const rpc=target.slice((url+'/rest/v1/rpc/reality_').length);
   if(rpc==='claim_governed_shift_worker_run_v1'){
    actions.push('lease');assert.equal(heldLease,null);heldLease=lease=params.p_claim_id;
    return reply({...flags,status:'WAKE_CLAIMED',claim_id:lease});
   }
   if(rpc==='record_signed_worker_actual_run_v1'){
    actions.push(params.p_status);
    if(params.p_status==='COMPLETED')completed=true;
    return reply({...flags,status:'SIGNED_WORKER_RUN_'+params.p_status,run_id:params.p_run_id});
   }
   if(rpc==='claim_isolated_current_source_v1'){
    actions.push('claim');
    assert.equal(heldLease,null);heldLease=lease=params.p_lease_id;
    const worker_run_id=params.p_worker_run_id;
    assert.equal(params.p_event_id,currentEvent);
    scope={...input.claim.source_check_scope,event_id:currentEvent,source_ref:currentSource,
     original_work_id:currentWork,worker_run_id,worker_lease_id:lease};
    return reply({...input.claim,event_id:currentEvent,source_ref:currentSource,original_work_id:currentWork,worker_run_id,source_check_scope:scope,
     release_witness:{...input.release,event_id:currentEvent,worker_run_id,lease_id:lease}});
   }
   if(rpc==='settle_isolated_current_source_verification_v1'){
    actions.push(params.p_observation?'record':completed?'handoff':'reread');
    if(completed){
     if(mode==='missing_handoff')return reply(null);
     return reply({...receipt,event_id:currentEvent,qualification_obligation_independently_reread:true,
      receipt_sha256:mode==='wrong_receipt'?hash('8'):receipt.receipt_sha256,execution_authorized:false});
    }
    if(params.p_observation){
     assert.equal(params.p_observation.status,changed?'SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED':
      'SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED');
     receipt={...scope,...params.p_observation,receipt_sha256:hash('1'),
      status:'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN',canonical_source_receipt_recorded:true,
      source_head_matches_qualified_target:!changed,
      next_qualified_action:changed?'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY':
       'QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC'};
    }
    return reply({...receipt,receipt_independently_reread:!params.p_observation});
   }
   if(rpc==='release_governed_shift_worker_run_v1'&&params.p_claim_id===lease){
    actions.push('release');assert.equal(heldLease,lease);heldLease=null;return reply({...flags,status:'WAKE_RELEASED'});
   }
   actions.push('unexpected '+rpc);throw Error('unregistered RPC');
  };
  await worker({method:'POST',headers:{...headers,'x-reality-governed-event-id':currentEvent,'x-reality-governed-wake-nonce':sibling?id('2'):id('e')},query:{},body:{}},{setHeader(){},status(){return this;},json(v){body=v;}});
  assert.deepEqual(actions,['claim','github',...(offline?['FAILED']:drift?['github','FAILED']:['github','record','reread','COMPLETED','handoff']),'release'],body.status);
  assert.equal(body.status,offline?'SIGNED_CURRENT_SOURCE_PROVIDER_UNAVAILABLE':drift?'SIGNED_CURRENT_SOURCE_EPOCH_UNSTABLE':(mode==='matched'||changed||sibling)?
    'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN':'ISOLATED_SOURCE_QUALIFICATION_HANDOFF_UNVERIFIED_NO_REPLAY');
  assert.equal(body.original_job_completed,false);
  assert.equal(body.installation_authorized,false);
  assert.equal(body.production_changed,false);
  if(offline)failedSourceVerified=true;
  if(sibling){
   assert.equal(body.current_source_receipt.original_work_id,currentWork);
   assert.equal(body.current_source_receipt.shift_id,shift);
   assert.equal(body.current_source_receipt.source_ref,currentSource);
  }
  if(changed){
   assert.equal(body.current_source_receipt.next_qualified_action,'REQUALIFY_EXACT_SOURCE_EVIDENCE_NO_NEW_AUTHORITY');
   assert.equal(body.current_source_receipt.execution_authorized,false);
  }
 }
});
