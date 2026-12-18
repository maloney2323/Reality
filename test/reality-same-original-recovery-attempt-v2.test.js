import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync,writeFileSync} from 'node:fs';
import {continueSameOriginalRecoveryAfterVerifiedFailure}
 from '../src/reality-governed-auto-trigger-v1.0.js';
const shift='9460cfff-937a-4105-9093-2e41ab39a950';
const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const work='work:'+'a'.repeat(32);
const attempt='c023999f-1122-4333-8444-555555555555';
const request='c023999f-1122-4333-8444-555555555556';
const digest='sha256:'+'e'.repeat(64);
const failed='a'.repeat(40);
const commit='c'.repeat(40);
const runId=43597941179;
const target='src/reality-riley-service-original-runtime-v1.js';
const find='export function existingRepairHandoff() { return false; }';
const replace='export function existingRepairHandoff() { return true; }';
const bytes=Buffer.from('export const original=true;\n'+find+'\n'+'a'.repeat(450));
const blob=b=>createHash('sha1').update('blob '+b.length+'\0').update(b).digest('hex');
const hash=b=>'sha256:'+createHash('sha256').update(b).digest('hex');
const db={strictSecrets:true,project:'hvkfreoagbrphwghjajw'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw',
 VERCEL_GIT_COMMIT_SHA:commit,REALITY_OPENAI_MODEL:'gpt-5.4',
 REALITY_STANDALONE_OPENAI_API_KEY:'test-only-isolated-model-credential'};
function setup({duplicate=false,badRun=false,badSource=false,badModel=false,
  candidateBytes=bytes,patchFind=find,patchReplace=replace,observedRunId=runId,observedCommit=failed}={}){
 const calls=[],http=[];let models=0;
 const claim={status:'SAME_ORIGINAL_RECOVERY_MODEL_LEASED',
  shift_id:shift,owner_id:owner,original_work_id:work,
  attempt_id:attempt,attempt_number:2,request_id:request,
  source_ref:'https://github.com/maloney2323/Reality/issues/87',
  source_path:badSource?'src/different-source.js':target,
  source_proof_sha256:digest,failed_candidate_sha256:digest,
  failed_run_id:runId,failed_commit_sha:failed,
  model_invocation_authorized:true,new_shift_started:false,
  original_job_completed:false,installation_authorized:false,
  production_changed:false};
 const callRpc=async(_db,name,args)=>{
  calls.push({name,args});
  if(name==='reality_claim_same_original_recovery_attempt_v2')
   return duplicate?{status:'EXISTING_SAME_ORIGINAL_RECOVERY_NO_REPLAY',
    attempt_id:attempt,attempt_number:2,phase:'MODEL_PATCH_RECORDED',
    original_work_id:work,shift_id:shift,model_invocation_authorized:false,
    installation_authorized:false,original_job_completed:false,
    production_changed:false}:claim;
  if(name==='reality_record_same_original_recovery_patch_v2')
   return {status:'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED',
    original_work_id:work,shift_id:shift,attempt_id:attempt,
    attempt_number:2,model_response_id:args.p_model_response_id,
    proposed_sha256:args.p_proposed_sha256,independent_tests_passed:false,
    new_shift_started:false,original_job_completed:false,
    installation_authorized:false,production_changed:false};
  if(name==='reality_mark_same_original_recovery_uncertain_v2')
   return {status:'RECOVERY_PROVIDER_UNVERIFIED_NO_AUTOMATIC_REPLAY'};
  throw Error('UNEXPECTED_RPC');
 };
 const fetchImpl=async(url,options)=>{
  http.push({url,options});
  if(url.includes('/actions/runs/'))
   return {ok:true,json:async()=>({
    id:observedRunId,head_sha:badRun?'f'.repeat(40):observedCommit,
    status:'completed',conclusion:'failure',
    name:'Reality — Isolated governed OpenAI gateway proof',
    html_url:'https://github.com/maloney2323/Reality/actions/runs/'+observedRunId,
    head_repository:{full_name:'maloney2323/Reality'}})};
  if(url.includes('/contents/'))
   return {ok:true,json:async()=>({
    path:target,encoding:'base64',content:candidateBytes.toString('base64'),
    size:candidateBytes.length,sha:blob(candidateBytes)})};
  if(url==='https://api.openai.com/v1/responses'){
   models++;
   assert.equal(options.method,'POST');
   assert.equal(options.headers['x-client-request-id'],request);
   const body=JSON.parse(options.body);
   assert.equal(body.store,false);
   assert.equal(body.text.format.strict,true);
   return {ok:!badModel,json:async()=>({
    status:'completed',id:'resp_same_original_recovery_0001',
    output:[{content:[{type:'output_text',text:JSON.stringify({
     find:patchFind,replace:patchReplace,reason:'Correct independently observed handoff failure'
    })}]}],usage:{output_tokens:251}
   })};
  }
  throw Error('UNEXPECTED_REMOTE_READ');
 };
 return {callRpc,fetchImpl,calls,http,get models(){return models}};
}
test('Universe exact recovery rejects unsigned and mismatched claims without invoking a model',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:'https://github.com/maloney2323/Reality/issues/87',source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 for(const mismatch of [null,{original_work_id:'work:'+'f'.repeat(32)},
  {source_ref:scope.source_ref+'0'},{continuity_revision:1},{lease_id:owner},{}]){
  const f=setup(),calls=[];
  const result=await Universe.prepareExactSameOriginalRecovery({
   scope:mismatch===null?null:scope,db,env,fetchImpl:f.fetchImpl,callRpc:async(_db,name,args)=>{
    calls.push({name,args});
    assert.deepEqual([args.p_event_id,args.p_worker_run_id,args.p_lease_id],[attempt,request,shift]);
    if(name==='reality_claim_exact_same_original_recovery_v2'){
     const pinned=await f.callRpc(_db,'reality_claim_same_original_recovery_attempt_v2',{});
     return {...pinned,...scope,canonical_recovery_event_id:attempt,running_release_sha:commit,...mismatch};
    }
    assert.equal(name,'reality_record_exact_same_original_recovery_patch_v2');
    return f.callRpc(_db,'reality_record_same_original_recovery_patch_v2',args);
   }});
  if(mismatch&&Object.keys(mismatch).length===0){
   assert.equal(result.status,'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');
   assert.equal(f.models,1);
   assert.equal(calls.length,2);
  }else{
   assert.equal(f.http.length,0);
   assert.equal(calls.length,mismatch===null?0:1);
   assert.equal(f.models,0);
  }
 }
});

test('Universe exact recovery wake requires the canonical claim, observed release and current guard',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:'https://github.com/maloney2323/Reality/issues/87',source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 const claim={exact_recovery_scope:scope,event_id:attempt,shift_id:shift,worker_run_id:request,
  status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',execution_authorized:false,original_job_completed:false,production_changed:false};
 const delivery={kind:'RESUME',event_id:attempt,owner_id:owner,shift_id:shift,release_sha:commit};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:request,shift_id:shift,release_sha:commit,release_activated:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:shift,
  continuity_root_id:owner,continuity_head_sha256:digest,revision:2,execution_authorized:false,original_job_completed:false};
 for(const change of [{claim:null},{delivery:{...delivery,kind:'START'}},{release:{...release,release_sha:failed}},
  {delivery:{...delivery,release_sha:failed},release:{...release,release_sha:failed}},
  {guard:{...guard,revision:3}},{leaseId:owner},{}]){
  const f=setup();let calls=0;
  const proof=await Universe.runClaimedRecoveryWake({db,claim,delivery,release,guard,runId:request,leaseId:shift,
   env:{...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
    REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'},
   fetchImpl:f.fetchImpl,callRpc:async(_db,name,args)=>{
    calls++;
    if(name==='reality_claim_exact_same_original_recovery_v2')
     return {...await f.callRpc(_db,'reality_claim_same_original_recovery_attempt_v2',{}),
      ...scope,canonical_recovery_event_id:attempt,running_release_sha:commit};
    assert.equal(name,'reality_record_exact_same_original_recovery_patch_v2');
    return f.callRpc(_db,'reality_record_same_original_recovery_patch_v2',args);
   },...change});
  if(Object.keys(change).length){
   assert.equal(proof.status,'EXACT_SAME_ORIGINAL_RECOVERY_WAKE_UNVERIFIED');assert.equal(calls,0);assert.equal(f.models,0);
  }else{
   assert.equal(proof.status,'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');assert.equal(calls,2);assert.equal(f.models,1);
   assert.equal(proof.original_job_completed,false);assert.equal(proof.installation_authorized,false);
  }
 }
});

test('Universe exact recovery reaches both database RPCs through the real shift transport',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const receiptPath=process.env.REALITY_ISOLATED_RED_FIXTURE;
 const redBytes=receiptPath?readFileSync(receiptPath):null;
 const red=redBytes?JSON.parse(redBytes):null;
 if(red){
  assert.equal(red.fixture_only,true);
  assert.equal(red.exit_code,1);
  assert.equal(red.workflow_run_id,process.env.GITHUB_RUN_ID);
  assert.equal(red.release_sha,process.env.EXPECTED_FIXTURE_HEAD);
  assert.equal(red.tap_sha256,hash(red.tap));
  assert.match(red.tap,/EXACT_PREPARED_CI_INTENTIONAL_RED/);
 }
 const scopedWork=red?.claim.original_work_id??work,scopedShift=red?.claim.shift_id??shift;
 const candidateBytes=red?readFileSync(new URL('./fixtures/reality-exact-prepared-ci-candidate.mjs',import.meta.url)):bytes;
 const patchFind=red?"export const realityFixtureState = 'unrefined';":find;
 const patchReplace=red?"export const realityFixtureState = 'refined';":replace;
 const expectedProposal=hash(Buffer.from(candidateBytes.toString().replace(patchFind,patchReplace)));
 if(red){
  assert.equal(red.candidate_sha256,hash(candidateBytes));
  assert.equal(red.claim.target_source_blob_sha,blob(candidateBytes));
 }
 const f=setup({candidateBytes,patchFind,patchReplace}),calls=[];
 let saved=false,modelClaimed=false,recordedEdit=null;
 const service={...db,url:'https://'+db.project+'.supabase.co',secretKey:'synthetic-recovery-fixture-service-key'};
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:scopedShift,
  original_work_id:scopedWork,source_ref:red?'https://github.com/maloney2323/Reality/pull/901':'https://github.com/maloney2323/Reality/issues/87',
  source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:redBytes?hash(redBytes):digest};
 const claim={exact_recovery_scope:scope,event_id:attempt,shift_id:scopedShift,worker_run_id:request,
  status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',execution_authorized:false,original_job_completed:false,production_changed:false};
 const delivery={kind:'RESUME',event_id:attempt,owner_id:owner,shift_id:scopedShift,release_sha:commit};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:request,shift_id:scopedShift,release_sha:commit,release_activated:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:owner,shift_id:scopedShift,
  continuity_root_id:owner,continuity_head_sha256:digest,revision:2,execution_authorized:false,original_job_completed:false};
 const transport=async(url,options)=>{
  if(red&&url.includes('/contents/')){
   assert.equal(url,'https://api.github.com/repos/maloney2323/Reality/contents/'+red.claim.target_source_path+'?ref='+red.release_sha);
   return Response.json({path:red.claim.target_source_path,encoding:'base64',content:candidateBytes.toString('base64'),
    size:candidateBytes.length,sha:blob(candidateBytes)});
  }
  if(red&&url==='https://api.openai.com/v1/responses')assert.equal(modelClaimed,true);
  if(red&&url.includes('/actions/runs/'))assert.fail('private verdict must not be qualified as a GitHub run');
  if(!url.startsWith(service.url+'/rest/v1/rpc/'))return f.fetchImpl(url,options);
  const name=url.split('/').at(-1),args=JSON.parse(options.body);
  calls.push(name);
  assert.equal(options.headers.authorization,'Bearer '+service.secretKey);
  assert.deepEqual([args.p_event_id,args.p_worker_run_id,args.p_lease_id],[attempt,request,shift]);
  if(name==='reality_claim_exact_same_original_recovery_v2'){
   if(saved)return Response.json({status:'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED',
    model_invocation_authorized:false,installation_authorized:false,
    original_job_completed:false,production_changed:false});
   if(red){
    const evidence={schema:'reality-verified-recovery-failure-v1',provider:'PRIVATE_FROZEN_CI',result:'FAILED',
     read_only:true,execution_authorized:false,owner_id:scope.owner_id,shift_id:scope.shift_id,original_work_id:scope.original_work_id,
     source_ref:scope.source_ref,source_proof_sha256:scope.source_proof_sha256,evidence_sha256:scope.failed_recovery_evidence_sha256,
     tested_commit_sha:red.release_sha,tested_subject_sha256:red.claim.approved_runnable_artifact_sha256,
     tested_subject_kind:'APPROVED_RUNNABLE_ARTIFACT',
     editable_source:{commit_sha:red.release_sha,path:red.claim.target_source_path,blob_sha:red.claim.target_source_blob_sha,
      frozen_test_source_sha256:red.executed_test_sha256},
     provider_receipt:{approval_request_id:red.claim.approval_request_id,dispatch_claim_id:red.claim.dispatch_claim_id,
      preparation_receipt_sha256:red.claim.preparation_receipt_sha256,
      frozen_test_source_sha256:red.claim.frozen_test_source_sha256,
      assertion_receipt_sha256:hash(redBytes)}};
    if(args.p_attempt_id){
     assert.equal(args.p_attempt_id,attempt);
     assert.equal(modelClaimed,false);modelClaimed=true;
     return Response.json({status:'SAME_ORIGINAL_PRIVATE_MODEL_INVOCATION_CLAIMED_ONCE',
      attempt_id:attempt,request_id:request,canonical_recovery_event_id:scope.event_id,failure_evidence:evidence,
      model_invocation_authorized:true,installation_authorized:false,original_job_completed:false,production_changed:false});
    }
    return Response.json({status:'SAME_ORIGINAL_PRIVATE_RECOVERY_ATTEMPT_RESERVED',attempt_id:attempt,request_id:request,
     attempt_number:2,canonical_recovery_event_id:scope.event_id,original_work_id:scope.original_work_id,failure_evidence:evidence,
     dispatch_authorized:false,model_invocation_authorized:false,installation_authorized:false,
     original_job_completed:false,production_changed:false});
   }
   return Response.json({...await f.callRpc(service,'reality_claim_same_original_recovery_attempt_v2',{}),
    ...scope,canonical_recovery_event_id:attempt,running_release_sha:commit});
  }
  assert.equal(name,'reality_record_exact_same_original_recovery_patch_v2');
  assert.equal(args.p_attempt_id,attempt);
  assert.equal(args.p_proposed_sha256,expectedProposal);
  if(red){
   assert.equal(modelClaimed,true);assert.equal(args.p_base_sha,red.release_sha);
   assert.equal(args.p_blob_sha,red.claim.target_source_blob_sha);
   recordedEdit={find:args.p_find,replace:args.p_replace};
  }
  const recorded=await f.callRpc(service,'reality_record_same_original_recovery_patch_v2',args);
  saved=true;
  return Response.json({...recorded,original_work_id:scopedWork,shift_id:scopedShift});
 };
 const runtime={db:service,claim,delivery,release,guard,runId:request,leaseId:shift,
  env:{...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'},fetchImpl:transport};
 const unsigned=await Universe.runClaimedRecoveryWake({...runtime,guard:{...guard,revision:3}});
 assert.equal(unsigned.status,'EXACT_SAME_ORIGINAL_RECOVERY_WAKE_UNVERIFIED');
 assert.deepEqual(calls,[]);
 assert.equal(f.models,0);
 const proof=await Universe.runClaimedRecoveryWake(runtime);
 assert.equal(proof.status,'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');
 assert.equal(proof.original_work_id,scopedWork);
 assert.equal(proof.installation_authorized,false);
 assert.equal(proof.original_job_completed,false);
 assert.equal(f.models,1);
 assert.deepEqual(calls,red?['reality_claim_exact_same_original_recovery_v2','reality_claim_exact_same_original_recovery_v2',
  'reality_record_exact_same_original_recovery_patch_v2']:['reality_claim_exact_same_original_recovery_v2','reality_record_exact_same_original_recovery_patch_v2']);
 const duplicate=await Universe.runClaimedRecoveryWake(runtime);
 assert.equal(duplicate.status,'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED');
 assert.equal(f.models,1);
 assert.equal(calls.filter(name=>name==='reality_record_exact_same_original_recovery_patch_v2').length,1);
 if(red){
  assert.equal(proof.shift_id,scopedShift);
  assert.equal(proof.verified_failure_basis.assertion_receipt_sha256,hash(redBytes));
  assert.equal(proof.verified_failure_basis.root_cause_verified,false);
  assert.equal(proof.attempt_number,2);
  assert.equal(proof.proposed_sha256,expectedProposal);
  writeFileSync(process.env.REALITY_ISOLATED_REFINEMENT_RECEIPT,JSON.stringify({
   schema:'reality-isolated-refinement-handoff-v1',source_red_receipt_sha256:hash(redBytes),
   original_work_id:scopedWork,shift_id:scopedShift,attempt_number:proof.attempt_number,
   proposed_sha256:proof.proposed_sha256,provider:'PRIVATE_FROZEN_CI',edit:recordedEdit
  })+'\n',{flag:'wx',mode:0o600});
  console.log('EXACT_PREPARED_CI_FIXTURE_REFINEMENT_PATCH_RECORDED',scopedWork,expectedProposal);
 }
});

test('the existing governor records a NEW typed repair attempt on the SAME original after independent CI failure',async()=>{
 const r=setup();
 const proof=await continueSameOriginalRecoveryAfterVerifiedFailure({
  db,env,fetchImpl:r.fetchImpl,callRpc:r.callRpc
 });
 assert.equal(proof.status,'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');
 assert.equal(proof.original_work_id,work);
 assert.equal(proof.attempt_id,attempt);
 assert.equal(proof.attempt_number,2);
 assert.equal(proof.new_shift_started,false);
 assert.equal(proof.installation_authorized,false);
 assert.equal(proof.original_job_completed,false);
 assert.equal(proof.independent_tests_passed,false);
 assert.equal(proof.next_governed_action,'STAGE_AND_INDEPENDENTLY_TEST_SAME_ORIGINAL_PATCH');
 assert.equal(r.models,1);
 const patch=r.calls.find(x=>x.name==='reality_record_same_original_recovery_patch_v2');
 assert.equal(patch.args.p_attempt_id,attempt);
 assert.equal(patch.args.p_request_id,request);
 assert.equal(patch.args.p_proposed_sha256,hash(Buffer.from(bytes.toString('utf8').replace(find,replace))));
 assert.equal(patch.args.p_source_path,target);
 assert.equal(r.calls.some(x=>/authorize|install|settle/.test(x.name)),false);
});
test('repeat scheduled wakes reuse the recorded attempt and never call a model again',async()=>{
 const r=setup({duplicate:true});
 const proof=await continueSameOriginalRecoveryAfterVerifiedFailure({
  db,env,fetchImpl:r.fetchImpl,callRpc:r.callRpc
 });
 assert.equal(proof.status,'EXISTING_SAME_ORIGINAL_RECOVERY_NO_REPLAY');
 assert.equal(proof.phase,'MODEL_PATCH_RECORDED');
 assert.equal(r.models,0);
 assert.equal(r.http.length,0);
 assert.equal(r.calls.length,1);
});
test('tampered GitHub negative proof cannot authorize any model edit',async()=>{
 const r=setup({badRun:true});
 const proof=await continueSameOriginalRecoveryAfterVerifiedFailure({
  db,env,fetchImpl:r.fetchImpl,callRpc:r.callRpc
 });
 assert.equal(proof.status,'RECOVERY_PROVIDER_OR_EVIDENCE_UNVERIFIED_NO_REPLAY');
 assert.equal(r.models,0);
 assert.equal(r.calls.some(x=>x.name==='reality_record_same_original_recovery_patch_v2'),false);
 const uncertain=r.calls.find(x=>x.name==='reality_mark_same_original_recovery_uncertain_v2');
 assert.equal(uncertain.args.p_attempt_id,attempt);
 assert.match(uncertain.args.p_reason,/^RECOVERY_INDEPENDENT_NEGATIVE_PROOF_UNVERIFIED$/);
});
test('the service rejects a source path not bound to existing Riley original without calling OpenAI',async()=>{
 const r=setup({badSource:true});
 const proof=await continueSameOriginalRecoveryAfterVerifiedFailure({
  db,env,fetchImpl:r.fetchImpl,callRpc:r.callRpc
 });
 assert.equal(proof.status,'RECOVERY_CLAIM_SCOPE_OR_SOURCE_UNVERIFIED');
 assert.equal(r.models,0);
 assert.equal(r.http.length,0);
});
test('missing preview model credential cannot mint a patch or authorize installation',async()=>{
 const r=setup();
 const proof=await continueSameOriginalRecoveryAfterVerifiedFailure({
  db,env:{...env,REALITY_STANDALONE_OPENAI_API_KEY:''},
  fetchImpl:r.fetchImpl,callRpc:r.callRpc
 });
 assert.equal(proof.status,'RECOVERY_PROVIDER_OR_EVIDENCE_UNVERIFIED_NO_REPLAY');
 assert.equal(r.models,0);
 assert.equal(r.calls.some(x=>x.name==='reality_record_same_original_recovery_patch_v2'),false);
});
test('isolated retry ledger retains old failure, strict service gates and no duplicated owner authority',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261114_same_original_evidence_backed_recovery_attempts_v2.sql',
  import.meta.url),'utf8');
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const governor=readFileSync(new URL(
  '../src/reality-governed-auto-trigger-v1.0.js',import.meta.url),'utf8');
 assert.match(sql,/riley_auto_corrective_ci_proofs_v1/);
 assert.match(sql,/riley_same_original_recovery_attempts_v2/);
 assert.match(sql,/reality_read_current_shift_execution_graph_v1/);
 assert.match(sql,/pg_advisory_xact_lock/);
 assert.match(sql,/original_settlement_receipt_ref IS NULL/);
 assert.match(sql,/ON CONFLICT DO NOTHING/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.doesNotMatch(sql,/DELETE FROM reality_internal|DROP TABLE/i);
 assert.doesNotMatch(sql,/grant execute[^;]*to authenticated/gi);
 assert.doesNotMatch(sql,/issues\/185|issues\/263|9460cfff-937a/i);
 assert.match(governor,/continueSameOriginalRecoveryAfterVerifiedFailure/);
 // The live shared worker must call the exact Universe entry point. The
 // behavioral matrix above executes that adapter against the RPC and model
 // transports and checks that an unbound release cannot consume a claim.
 assert.match(worker,/await Universe\.runClaimedRecoveryWake\(exact\)/);
 assert.doesNotMatch(worker,/continueSameOriginalRecoveryAfterVerifiedFailure\(/);
 const adapter=worker.indexOf('await Universe.runClaimedRecoveryWake(exact)');
 const completion=worker.indexOf("'WAKE_COMPLETED'",adapter);
 assert.ok(adapter>=0&&completion>adapter);
 assert.match(worker.slice(adapter,completion),/draft\.status!==['"]SAME_ORIGINAL_RECOVERY_PATCH_RECORDED['"]/);
});

test('exact recovery without a configured OpenAI credential consumes no bounded attempt',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:'https://github.com/maloney2323/Reality/issues/87',source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 const result=await Universe.prepareExactSameOriginalRecovery({scope,db,
  env:{...env,OPENAI_API_KEY:'',REALITY_STANDALONE_OPENAI_API_KEY:' '.repeat(40)},
  fetchImpl:()=>assert.fail('no provider request without credentials'),
  callRpc:()=>assert.fail('no claim or write before credential configuration')});
 assert.equal(result.status,'RECOVERY_PREVIEW_MODEL_CONFIGURATION_UNVERIFIED_NO_ATTEMPT');
 assert.equal(result.original_job_completed,false);
 assert.equal(result.installation_authorized,false);
});

test('an uncertain OpenAI invocation is marked once and a repeated exact wake does not invoke again',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:'https://github.com/maloney2323/Reality/issues/87',source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 const f=setup(),actions=[];
 let leased=false,posts=0;
 const opts={scope,db,env,
  fetchImpl:async(url,options)=>{
   if(url==='https://api.openai.com/v1/responses'){
    posts++;assert.equal(leased,true);throw Error('lost response');
   }
   return f.fetchImpl(url,options);
  },
  callRpc:async(_db,name,args)=>{
   actions.push(name);
   if(name==='reality_claim_exact_same_original_recovery_v2'){
    assert.equal(args.p_event_id,scope.event_id);
    if(leased)return {status:'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED',
     model_invocation_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false};
    leased=true;
    return {...await f.callRpc(db,'reality_claim_same_original_recovery_attempt_v2',{}),
     ...scope,canonical_recovery_event_id:attempt,running_release_sha:commit};
   }
   assert.equal(name,'reality_mark_same_original_recovery_uncertain_v2');
   assert.equal(args.p_attempt_id,attempt);
   assert.equal(args.p_request_id,request);
   return f.callRpc(db,name,args);
  }};
 assert.equal((await Universe.prepareExactSameOriginalRecovery(opts)).status,'RECOVERY_PROVIDER_OR_EVIDENCE_UNVERIFIED_NO_REPLAY');
 assert.equal((await Universe.prepareExactSameOriginalRecovery(opts)).status,'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED');
 assert.equal(posts,1);
 assert.deepEqual(actions,['reality_claim_exact_same_original_recovery_v2',
  'reality_mark_same_original_recovery_uncertain_v2','reality_claim_exact_same_original_recovery_v2']);
});

test('the existing builder consumes a private attempt only after a fresh one-use claim',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const sourcePath='src/reality-runtime.js',sourceRef='https://github.com/maloney2323/Reality/pull/901';
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:sourceRef,source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 const editable={commit_sha:failed,path:sourcePath,blob_sha:blob(bytes),frozen_test_source_sha256:digest};
 const evidence={schema:'reality-verified-recovery-failure-v1',provider:'PRIVATE_FROZEN_CI',result:'FAILED',
  read_only:true,execution_authorized:false,owner_id:owner,shift_id:shift,original_work_id:work,
  source_ref:sourceRef,source_proof_sha256:digest,evidence_sha256:digest,tested_commit_sha:failed,
  tested_subject_sha256:hash(JSON.stringify(['exact-prepared-ci-input-v1',failed,sourcePath,editable.blob_sha,digest])),
  tested_subject_kind:'APPROVED_RUNNABLE_ARTIFACT',editable_source:editable,
  provider_receipt:{approval_request_id:owner,dispatch_claim_id:shift,preparation_receipt_sha256:digest,
   frozen_test_source_sha256:digest,assertion_receipt_sha256:digest}};
 const reservation={status:'SAME_ORIGINAL_PRIVATE_RECOVERY_ATTEMPT_RESERVED',attempt_id:attempt,
  request_id:request,canonical_recovery_event_id:attempt,original_work_id:work,attempt_number:2,
  model_invocation_authorized:false,dispatch_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false,failure_evidence:evidence};
 for(const scenario of ['verified','changed-source','expired-claim','indeterminate','rebound-claim','unbound-verdict']){
  const calls=[];const fixture=setup();
  const result=await Universe.prepareExactSameOriginalRecovery({scope,db,env,fetchImpl:async(url,opts)=>{
   if(url.includes('/contents/')){
    calls.push('source');
    assert.equal(url,'https://api.github.com/repos/maloney2323/Reality/contents/'+sourcePath+'?ref='+failed);
    const actual=scenario==='changed-source'?Buffer.from(bytes.toString()+' '):bytes;
    return {ok:true,json:async()=>({path:sourcePath,encoding:'base64',content:actual.toString('base64'),size:actual.length,sha:blob(actual)})};
   }
   assert.equal(url,'https://api.openai.com/v1/responses');
   calls.push('openai');
   const prompt=JSON.parse(opts.body).input[1].content[0].text;
   assert.match(prompt,/FROZEN_ASSERTION_REPRODUCED_FOR_EXACT_TESTED_SUBJECT/);
   assert.ok(prompt.includes(evidence.tested_subject_sha256));
   assert.ok(prompt.includes(evidence.provider_receipt.preparation_receipt_sha256));
   assert.match(prompt,/"root_cause_verified":false/);
   return fixture.fetchImpl(url,opts);
  },callRpc:async(_db,name,args)=>{
   if(name==='reality_claim_exact_same_original_recovery_v2'){
    if(!args.p_attempt_id){
     calls.push('reserve');
     if(scenario==='indeterminate')return {...reservation,failure_evidence:{...evidence,result:'INDETERMINATE'}};
     if(scenario==='unbound-verdict')return {...reservation,failure_evidence:{...evidence,
      provider_receipt:{...evidence.provider_receipt,assertion_receipt_sha256:hash('other assertion')}}};
     return reservation;
    }
    calls.push('claim');
    const current=scenario==='rebound-claim'?{...evidence,provider_receipt:{...evidence.provider_receipt,
     preparation_receipt_sha256:hash('different preparation')}}:evidence;
    return scenario==='expired-claim'?null:{...reservation,failure_evidence:current,
     status:'SAME_ORIGINAL_PRIVATE_MODEL_INVOCATION_CLAIMED_ONCE',model_invocation_authorized:true};
   }
   if(name==='reality_mark_same_original_recovery_uncertain_v2'){calls.push('hold');return {};}
   assert.equal(name,'reality_record_exact_same_original_recovery_patch_v2');
   calls.push('draft');assert.equal(args.p_source_path,sourcePath);assert.equal(args.p_base_sha,failed);
   assert.equal(args.p_blob_sha,editable.blob_sha);
   return fixture.callRpc(db,'reality_record_same_original_recovery_patch_v2',args);
  }});
  assert.deepEqual(calls,scenario==='verified'?['reserve','source','claim','openai','draft']:
   scenario==='changed-source'?['reserve','source','hold']:
   ['indeterminate','unbound-verdict'].includes(scenario)?['reserve']:['reserve','source','claim']);
  assert.equal(result.installation_authorized,false);
  assert.equal(result.independent_tests_passed,false);
  if(scenario==='verified'){
   assert.equal(result.status,'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');
   assert.equal(result.verified_failure_basis.assertion_receipt_sha256,digest);
   assert.match(result.verified_failure_basis.evidence_fingerprint_sha256,/^sha256:[a-f0-9]{64}$/);
  }else assert.equal(result.verified_failure_basis,undefined);
 }
});

test('the signed same-original lane reads a lost patch receipt without a second save or model call',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={event_id:attempt,worker_run_id:request,lease_id:shift,owner_id:owner,shift_id:shift,
  original_work_id:work,source_ref:'https://github.com/maloney2323/Reality/issues/87',source_proof_sha256:digest,
  continuity_root_id:owner,continuity_head_sha256:digest,continuity_revision:2,failed_recovery_evidence_sha256:digest};
 for(const mismatch of [null,{owner_id:request},
  {original_work_id:'work:'+'f'.repeat(32)},{proposed_sha256:'sha256:'+'a'.repeat(64)}]){
  const f=setup(),calls=[];let saved=null;
  const run={
   db,claim:{...scope,exact_recovery_scope:scope,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',
    execution_authorized:false,original_job_completed:false,production_changed:false},
   delivery:{...scope,kind:'RESUME',release_sha:commit},
   release:{...scope,status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',release_sha:commit,release_activated:false},
   guard:{...scope,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',revision:2,
    execution_authorized:false,original_job_completed:false},
   runId:request,leaseId:shift,env:{...env,
    REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
    REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'},
   fetchImpl:f.fetchImpl,callRpc:async(_db,name,args)=>{
    calls.push(name);
    assert.deepEqual([args.p_event_id,args.p_worker_run_id,args.p_lease_id],[attempt,request,shift]);
    if(name==='reality_claim_exact_same_original_recovery_v2'){
     if(saved)return {status:'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED',model_invocation_authorized:false,
      installation_authorized:false,original_job_completed:false,production_changed:false};
     return {...await f.callRpc(_db,'reality_claim_same_original_recovery_attempt_v2',{}),
      ...scope,canonical_recovery_event_id:attempt,running_release_sha:commit};
    }
    if(name==='reality_record_exact_same_original_recovery_patch_v2'){
     assert.equal(saved,null);
     saved=await f.callRpc(_db,'reality_record_same_original_recovery_patch_v2',args);
     throw Error('LOST_COMMITTED_REPLY');
    }
    assert.equal(name,'reality_read_exact_same_original_recovery_patch_v2');
    assert.deepEqual(Object.keys(args).sort(),
     ['p_attempt_id','p_event_id','p_lease_id','p_request_id','p_worker_run_id']);
    assert.equal(args.p_attempt_id,attempt);
    assert.equal(args.p_request_id,request);
    return {...saved,owner_id:owner,source_ref:scope.source_ref,source_proof_sha256:digest,
     failed_recovery_evidence_sha256:digest,canonical_recovery_event_id:attempt,
     running_release_sha:commit,read_only:true,model_invocation_authorized:false,...mismatch};
   }
  };
  const result=await Universe.runClaimedRecoveryWake(run);
  assert.equal(result.status,mismatch?'RECOVERY_PATCH_READBACK_PENDING_NO_REPLAY':'SAME_ORIGINAL_RECOVERY_PATCH_RECORDED');
  assert.equal(result.durable_patch_reobserved_after_lost_reply,mismatch?undefined:true);
  assert.equal(result.installation_authorized,false);
  assert.equal(result.original_job_completed,false);
  assert.deepEqual(calls,[
   'reality_claim_exact_same_original_recovery_v2','reality_record_exact_same_original_recovery_patch_v2',
   'reality_read_exact_same_original_recovery_patch_v2']);
  assert.equal((await Universe.runClaimedRecoveryWake(run)).status,'EXACT_SAME_ORIGINAL_RECOVERY_EVENT_ALREADY_USED');
  assert.equal(f.models,1);
  assert.equal(calls.filter(x=>x==='reality_record_exact_same_original_recovery_patch_v2').length,1);
 }
});
