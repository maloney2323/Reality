import {Universe} from '../src/reality-universe-interface-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {advanceOneShiftContinuityIndependentReview}
 from '../src/reality-shift-continuity-independent-review-v1.js';
const owner='11111111-2222-4333-8444-555555555555';
const shift='22222222-3333-4444-8555-666666666666';
const incident='33333333-4444-4555-8666-777777777777';
const job='44444444-5555-4666-8777-888888888888';
const run='55555555-6666-4777-8888-999999999999';
const claimId='66666666-7777-4888-8999-aaaaaaaaaaaa';
const hash=x=>'sha256:'+x.repeat(64);
const ref='https://github.com/maloney2323/Reality/pull/308';
const db={strictSecrets:true,secretKey:'fixture',project:'sandbox'};
const env={VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'sandbox'};
const claim={status:'SIGNED_CONTINUITY_REVIEW_CLAIMED',
 incident_id:incident,owner_id:owner,shift_id:shift,job_id:job,
 claim_id:claimId,worker_run_id:run,reviewer:'Quinn',
 reviewer_function_id:'quality_security_reliability',
 source_ref:ref,previously_reviewed_sha256:hash('a'),
 investigation_receipt_sha256:hash('b'),installation_authorized:false,
 original_job_completed:false,production_changed:false};
const rolesBuilder=()=>({roles:[
 {employee_name:'Quinn',function_id:'quality_security_reliability'}
]});
const readSource=async()=>({
 source_ref:ref,provider_proof_sha256:hash('c'),
 checked_at:'2026-11-17T19:00:00.000Z'
});
function setup({claimResult=claim,recStatus='SOURCE_CHANGED_NEEDS_FROZEN_TEST'}={}){
 const calls=[];
 const call=async(_db,method,args)=>{
  calls.push({method,args});
  if(method==='reality_claim_shift_continuity_independent_review_v1')
   return claimResult;
  if(method==='reality_record_shift_continuity_independent_review_v1')
   return {status:recStatus,incident_id:incident,job_id:job,
    reviewer:'Quinn',independent_review_receipt_sha256:hash('d'),
    next_action:'INDEPENDENT_FROZEN_REPRODUCTION_OR_NEW_SOURCE_EPOCH_REQUIRED',
    original_job_completed:false,repair_executed:false,
    installation_authorized:false,production_changed:false};
  throw Error('FORBIDDEN_METHOD '+method);
 };
 return {call,calls};
}
test('signed reviewer independently re-reads provider twice and records conservative mismatch',async()=>{
 const f=setup();let reads=0;
 const x=await advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,call:f.call,
  rolesBuilder,readSource:async()=>{reads++;return readSource()},
  fetchImpl:async()=>{throw Error('FORBIDDEN')},
 });
 assert.equal(reads,2);
 assert.equal(x.status,'SOURCE_CHANGED_NEEDS_FROZEN_TEST');
 assert.equal(x.independent_source_reobservation_completed,true);
 assert.equal(x.independent_repair_test_completed,false);
 assert.equal(x.original_job_completed,false);
 assert.equal(x.installation_authorized,false);
 assert.equal(f.calls[1].method,
  'reality_record_shift_continuity_independent_review_v1');
 assert.equal(f.calls[1].args.p_provider_sha256,hash('c'));
});
test('even matching current provider proof is not customer settlement or repair',async()=>{
 const f=setup({recStatus:'SOURCE_MATCHED_NEEDS_FROZEN_TEST'});
 const x=await advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,call:f.call,
  rolesBuilder,readSource:async()=>({...await readSource(),
   provider_proof_sha256:hash('a')}),
  fetchImpl:async()=>{throw Error('FORBIDDEN')}
 });
 assert.equal(x.status,'SOURCE_MATCHED_NEEDS_FROZEN_TEST');
 assert.equal(x.repair_executed,false);
 assert.equal(x.original_job_completed,false);
 assert.equal(x.independent_repair_test_completed,false);
});
test('provider unavailability is a blocker, never a synthetic receipt',async()=>{
 const f=setup();
 const x=await advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,call:f.call,
  rolesBuilder,readSource:async()=>{throw Error('PROVIDER_DOWN')},
  fetchImpl:async()=>{throw Error('FORBIDDEN')}
 });
 assert.equal(x.status,'INDEPENDENT_REVIEW_PROVIDER_UNAVAILABLE');
 assert.equal(f.calls.length,1);
 assert.equal(x.original_job_completed,false);
});
test('source changes between signed reads cannot be accepted',async()=>{
 const f=setup();let idx=0;
 const x=await advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,call:f.call,
  rolesBuilder,readSource:async()=>({...await readSource(),
   provider_proof_sha256:hash(++idx===1?'c':'e')}),
  fetchImpl:async()=>{throw Error('FORBIDDEN')}
 });
 assert.equal(x.status,'SOURCE_CHANGED_DURING_INDEPENDENT_REOBSERVATION');
 assert.equal(f.calls.length,1);
});
test('unauthorized and forged review cannot write to the owner ledger',async()=>{
 const f=setup({claimResult:{...claim,original_job_completed:true}});
 await assert.rejects(advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,call:f.call,
  rolesBuilder,readSource,fetchImpl:async()=>{throw Error('FORBIDDEN')}
 }),/CONTINUITY_INDEPENDENT_REVIEW_EXACT_REVIEW_CLAIM_UNVERIFIED/);
 assert.equal(f.calls.length,1);
});
test('SQL review requires signed worker and prevents false original settlement',()=>{
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261117_shift_continuity_independent_review_v6.sql',
  import.meta.url),'utf8');
 assert.match(sql,/join reality_internal.signed_worker_actual_runs_v1 run/);
 assert.match(sql,/run.started_at>inc.investigated_at/);
 assert.match(sql,/for update of inc skip locked/);
 assert.match(sql,/not exists\(select 1 from reality_internal.shift_continuity_independent_reviews_v1/);
 assert.match(sql,/previously_reviewed_sha256=p_provider_sha256/);
 assert.match(sql,/original_job_completed boolean not null default false/);
 assert.doesNotMatch(sql,/cron\.schedule\(/);
 assert.match(sql,/jobname='reality-governed-wake-watchdog-v1'/);
 assert.match(sql,/reconcile_stale_continuity_reviews_v1/);
 assert.doesNotMatch(sql,/grant execute[^;]*to (anon|authenticated)/is);
});

test('direct original investigation is independently reviewed without an evidence-job identity or replay authority',async()=>{
 const event='77777777-8888-4999-aaaa-bbbbbbbbbbbb';
 const previousRun='88888888-9999-4aaa-bbbb-cccccccccccc';
 const work='work:'+'1'.repeat(32),head=hash('2'),sourceHead='3'.repeat(40);
 const directClaim={...claim,status:'SIGNED_CONTINUITY_ORIGINAL_REVIEW_CLAIMED',job_id:null,
  event_id:event,investigation_worker_run_id:previousRun,original_work_id:work,continuity_head_sha256:head,
  continuity_revision:3,frozen_source_head_sha:sourceHead,execution_authorized:false,replay_authorized:false};
 const verdict={status:'SOURCE_MATCHED_NEEDS_FROZEN_TEST',incident_id:incident,job_id:null,reviewer:'Quinn',
  original_work_id:work,continuity_head_sha256:head,review_event_id:event,review_worker_run_id:run,
  investigation_worker_run_id:previousRun,investigation_receipt_sha256:hash('b'),frozen_source_head_sha:sourceHead,
  observed_source_head_sha:sourceHead,provider_proof_sha256:hash('c'),recommendation_disposition:'ADVISORY_ONLY_NO_AUTHORITY_OR_REPLAY',
  previous_attempt_budget_preserved:true,new_attempt_authorized:false,replay_authorized:false,execution_authorized:false,
  root_cause_verified:false,independent_review_receipt_sha256:hash('d'),original_job_completed:false,
  repair_executed:false,installation_authorized:false,production_changed:false,
  next_action:'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY'};
 const calls=[];let reads=0;
 const invoke=async(options={})=>advanceOneShiftContinuityIndependentReview({
  db,env,shiftId:shift,workerRunId:run,reviewEventId:event,rolesBuilder,
  readSource:async(_ref,opts)=>{assert.equal(opts.requireFrozenPrHead,true);reads++;
   return {...await readSource(),source_head_sha:sourceHead};},
  fetchImpl:async()=>{throw Error('UNEXPECTED_FETCH')},
  call:async(_db,method,args)=>{calls.push({method,args});
   if(method==='reality_claim_shift_continuity_independent_review_v1')return options.claim||directClaim;
   assert.equal(method,'reality_record_shift_continuity_independent_review_v1');
   assert.equal(args.p_event_id,event);assert.equal(args.p_source_head_sha,sourceHead);return options.verdict||verdict;}
 });
 const r=await invoke();
 assert.equal(reads,2);assert.equal(calls[0].args.p_event_id,event);
 assert.equal(r.original_work_id,work);assert.equal(r.job_id,null);assert.equal(r.root_cause_verified,false);
 assert.equal(r.replay_authorized,false);assert.equal(r.new_attempt_authorized,false);assert.equal(r.independent_repair_test_completed,false);
 await assert.rejects(invoke({claim:{...directClaim,investigation_worker_run_id:run}}),/EXACT_REVIEW_CLAIM_UNVERIFIED/);
 await assert.rejects(invoke({verdict:{...verdict,replay_authorized:true}}),/INDEPENDENT_REVIEW_RECEIPT_UNVERIFIED/);
});

test('signed pinned triage review reads exact historical provider bytes and never the current PR',async()=>{
 const reviewEventId='12345678-2222-4333-8444-555555555555',triageEvent='12345678-3333-4333-8444-555555555555';
 const priorRun='12345678-4444-4333-8444-555555555555',root='12345678-5555-4333-8444-555555555555';
 const pinned='1'.repeat(40),tree='2'.repeat(40),original='work:'+'3'.repeat(32);
 const bytes=Buffer.from('historical source fixture\n'.repeat(64));
 const blob=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
 const pinnedScope={receipt_rechecked_in_ledger:true,owner_id:owner,shift_id:shift,incident_id:incident,
  original_work_id:original,source_ref:ref,continuity_root_id:root,continuity_head_sha256:hash('e'),continuity_revision:22,
  investigation_receipt_sha256:claim.investigation_receipt_sha256,triage_worker_run_id:priorRun,triage_event_id:triageEvent,
  pinned_release_sha:pinned,source_tree_sha:tree,worker_source_blob_sha:blob,source_bytes:bytes.length};
 const historical={...claim,status:'SIGNED_CONTINUITY_PINNED_BUILDER_REVIEW_CLAIMED',event_id:reviewEventId,job_id:null,
  original_work_id:original,continuity_root_id:root,continuity_head_sha256:hash('e'),continuity_revision:22,
  investigation_worker_run_id:priorRun,execution_authorized:false,replay_authorized:false,pinned_builder_source_review:pinnedScope};
 const paths=['/git/commits/'+pinned,'/git/trees/'+tree+'?recursive=1','/git/blobs/'+blob];
 const invoke=async({claimResult=historical,blobBytes=bytes,ledgerScope=pinnedScope,recordLost=false}={})=>{
  const calls=[];
  const rpc=[];
  const result=await advanceOneShiftContinuityIndependentReview({db,env,shiftId:shift,workerRunId:run,reviewEventId,
   rolesBuilder,call:async(_db,name,args)=>{
    rpc.push(name);
    if(name==='reality_claim_shift_continuity_independent_review_v1')return claimResult;
    if(name==='reality_record_shift_continuity_independent_review_v1'){
     assert.equal(args.p_event_id,reviewEventId);
     assert.equal(args.p_source_head_sha,pinned);
     assert.equal(args.p_provider_sha256,'sha256:'+createHash('sha256').update([
      'PINNED_BUILDER_TRIAGE_SOURCE_V1',reviewEventId,run,historical.investigation_receipt_sha256,
      pinned,tree,blob,bytes.length].join('|')).digest('hex'));
     if(recordLost)throw Error('ack lost');
     return {...pinnedScope,status:'PINNED_HISTORICAL_SOURCE_REOBSERVED',review_event_id:reviewEventId,
      review_worker_run_id:run,claim_id:claim.claim_id,provider_proof_sha256:args.p_provider_sha256,
      independent_review_receipt_sha256:hash('f'),independent_review_receipt_recorded:true,
      execution_authorized:false,replay_authorized:false,installation_authorized:false,
      original_job_completed:false,production_changed:false,historical_source_verified:true,current_execution_target_qualified:false};
    }
    assert.equal(name,'reality_read_pinned_builder_triage_review_evidence_v1');
    assert.deepEqual(args,{p_triage_event_id:triageEvent,p_investigation_receipt_sha256:historical.investigation_receipt_sha256,
     p_review_event_id:reviewEventId,p_review_worker_run_id:run});
    return {...ledgerScope,status:'EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY',review_authorized_by_reader:false,
     read_only:true,execution_authorized:false,replay_authorized:false,original_job_completed:false,
     installation_authorized:false,production_changed:false};
   },readSource:async()=>{assert.fail('historical review must never read current PR metadata');},
   fetchImpl:async(url,opts)=>{
    assert.equal(opts.method,'GET');assert.equal(opts.redirect,'error');
    const base='https://api.github.com/repos/maloney2323/Reality';
    assert.ok(url.startsWith(base));
    calls.push(url.slice(base.length));
    const data=calls.length===1?{sha:pinned,tree:{sha:tree}}:calls.length===2?
     {sha:tree,truncated:false,tree:[{type:'blob',path:'api/reality/governed-employee-shift-worker.js',sha:blob,size:bytes.length}]}:
     {sha:blob,encoding:'base64',size:bytes.length,content:blobBytes.toString('base64')};
    return Response.json(data);
   }});
  assert.deepEqual(rpc.slice(0,2),['reality_claim_shift_continuity_independent_review_v1','reality_read_pinned_builder_triage_review_evidence_v1']);
  return {calls,result,rpc};
 };
 const good=await invoke();
 assert.deepEqual(good.calls,paths);
 assert.equal(good.result.status,'PINNED_HISTORICAL_SOURCE_REOBSERVED');
 assert.equal(good.result.historical_source_verified,true);
 assert.equal(good.result.current_execution_target_qualified,false);
 assert.equal(good.result.independent_review_receipt_recorded,true);
 assert.equal(good.result.execution_authorized,false);
 assert.equal(good.rpc.at(-1),'reality_record_shift_continuity_independent_review_v1');
 const lost=await invoke({recordLost:true});
 assert.equal(lost.result.status,'PINNED_TRIAGE_REVIEW_WRITE_UNCONFIRMED_NO_REPLAY');
 assert.equal(lost.rpc.length,3);
 const bad=await invoke({blobBytes:Buffer.alloc(bytes.length,65)});
 assert.equal(bad.rpc.length,2);
 assert.equal(bad.result.status,'PINNED_BUILDER_TRIAGE_SOURCE_UNVERIFIED');
 const wrong=await invoke({ledgerScope:{...pinnedScope,investigation_receipt_sha256:hash('c')}});
 assert.deepEqual(wrong.calls,[]);
 assert.equal(wrong.result.status,'PINNED_BUILDER_TRIAGE_SOURCE_UNVERIFIED');
});

test('a claimed current-source check reuses the two provider reads without replaying historical review',async()=>{
 const id=c=>c.repeat(8)+'-'+c.repeat(4)+'-4'+c.repeat(3)+'-8'+c.repeat(3)+'-'+c.repeat(12);
 const seal=c=>'sha256:'+c.repeat(64), releaseSha='a'.repeat(40),currentHead='b'.repeat(40);
 const tick=Date.parse('2026-12-09T10:00:00Z');
 const target={event_id:id('1'),owner_id:id('2'),shift_id:id('3'),continuity_root_id:id('4'),
  historical_review_worker_run_id:id('5'),worker_run_id:id('6'),worker_lease_id:id('7'),
  lease_expires_at:new Date(tick+60000).toISOString(),source_ref:'https://github.com/example/repo/pull/8',
  original_work_id:'work:'+'c'.repeat(32),historical_review_receipt_sha256:seal('d'),qualifier_receipt_sha256:seal('e'),
  continuity_head_sha256:seal('f'),continuity_revision:2,target_current_source_head_sha:currentHead,
  source_check_only:true,investigation_authorized:false,execution_authorized:false,replay_authorized:false};
 const input={claim:{status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:target.event_id,
  worker_run_id:target.worker_run_id,shift_id:target.shift_id,execution_authorized:false,original_job_completed:false,
  production_changed:false,source_check_scope:target},
  delivery:{kind:'DIAGNOSTIC',release_sha:releaseSha,event_id:target.event_id,owner_id:target.owner_id,shift_id:target.shift_id},
  release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:target.worker_run_id,
   shift_id:target.shift_id,release_sha:releaseSha,original_job_completed:false,production_changed:false},
  workerRunId:target.worker_run_id,workerLeaseId:target.worker_lease_id,
  env:{VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',VERCEL_GIT_COMMIT_SHA:releaseSha},
  now:()=>tick};
 for(const mode of ['stable','changed','moving','wrong_lease','same_reviewer','replay','stale_observation','expired']){
  let reads=0;
  const scope={...target,...(mode==='same_reviewer'?{historical_review_worker_run_id:target.worker_run_id}:{}),
   ...(mode==='replay'?{replay_authorized:true}:{}),...(mode==='expired'?{lease_expires_at:new Date(tick-1).toISOString()}:{})};
  const out=await Universe.observeClaimedHistoricalReviewCurrentSource({...input,
   claim:{...input.claim,source_check_scope:scope},workerLeaseId:mode==='wrong_lease'?id('8'):target.worker_lease_id,
   readSource:async(ref,opts)=>{
    reads++;
    assert.equal(ref,target.source_ref);
    assert.equal(opts.requireFrozenPrHead,true);
    return {source_ref:ref,source_head_sha:mode==='changed'||(mode==='moving'&&reads===2)?'c'.repeat(40):currentHead,
     provider_proof_sha256:seal('1'),checked_at:new Date(tick-(mode==='stale_observation'?300000:0)).toISOString()};
   }});
  if(mode==='stable'||mode==='changed'){
   assert.equal(out.status,mode==='stable'?'SIGNED_CURRENT_SOURCE_MATCHED_RECEIPT_REQUIRED':'SIGNED_CURRENT_SOURCE_CHANGED_RECEIPT_REQUIRED');
   assert.equal(out.continuity_revision,2);
   assert.equal(out.historical_review_receipt_sha256,target.historical_review_receipt_sha256);
   assert.equal(out.independent_source_observation_completed,true);
  }else assert.equal(out.independent_source_observation_completed,false,mode);
  assert.equal(reads,['stable','changed','moving','stale_observation'].includes(mode)?2:0,mode);
  assert.equal(out.investigation_authorized,false);
  assert.equal(out.replay_authorized,false);
  assert.equal(out.canonical_source_receipt_recorded,false);
  assert.equal(out.current_execution_target_qualified,false);
 }
 for(const mode of ['good','write_timeout_recovered','missing_readback','different_receipt','different_target','false_match']){
  const calls=[];let written;
  const out=await Universe.completeClaimedHistoricalReviewCurrentSource({...input,
   readSource:async ref=>({source_ref:ref,source_head_sha:currentHead,provider_proof_sha256:seal('1'),checked_at:new Date(tick).toISOString()}),
   call:async (_db,rpc,args)=>{
    assert.equal(rpc,'reality_settle_exact_current_source_verification_v1');
    calls.push(args);
    if(args.p_observation){
     written=args.p_observation;
     if(mode==='write_timeout_recovered')throw Error('commit response unavailable');
     return {status:'WRITE_RESPONSE_IS_NOT_READBACK'};
    }
    if(mode==='missing_readback')return null;
    return {...target, ...written,event_id:target.event_id,worker_lease_id:target.worker_lease_id,
     status:'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN',receipt_sha256:seal('2'),
     canonical_source_receipt_recorded:true,receipt_independently_reread:true,
     target_current_source_head_sha:mode==='different_target'?'0'.repeat(40):target.target_current_source_head_sha,
     source_head_matches_qualified_target:mode==='false_match'?
      written.observed_source_head_sha!==target.target_current_source_head_sha:
      written.observed_source_head_sha===target.target_current_source_head_sha,
     historical_review_receipt_sha256:mode==='different_receipt'?seal('0'):target.historical_review_receipt_sha256};
   }});
  assert.equal(calls.length,2);assert.ok(calls[0].p_observation);assert.equal(calls[1].p_observation,undefined);
  assert.equal(out.status,['good','write_timeout_recovered'].includes(mode)?'EXACT_CURRENT_SOURCE_EVIDENCE_RECORDED_ORIGINAL_OPEN':
   'CURRENT_SOURCE_VERIFICATION_RECEIPT_UNCONFIRMED_NO_REPLAY');
  assert.equal(out.current_execution_target_qualified,false);
 }

});

test('signed saved investigation receipt returns to exactly its original and does not settle the job',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const owner='11111111-1111-4111-8111-111111111111',shift='22222222-2222-4222-8222-222222222222';
 const event='33333333-3333-4333-8333-333333333333',run='44444444-4444-4444-8444-444444444444';
 const digest='sha256:'+'1'.repeat(64);
 const scope={owner_id:owner,shift_id:shift,original_work_id:'work:'+'4'.repeat(32),source_ref:'issue:fixture',
  investigation_receipt_sha256:digest};
 const claim={...scope,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,worker_run_id:run,
  pinned_builder_review_only:true,maintenance_diagnostic_review:true,independent_review_only:true,
  production_changed:false,execution_authorized:false};
 const delivery={owner_id:owner,shift_id:shift,event_id:event};
 const review={...scope,status:'PINNED_HISTORICAL_SOURCE_REOBSERVED',review_worker_run_id:run,
  review_event_id:event,independent_review_receipt_sha256:digest,independent_review_receipt_recorded:true,
  historical_source_verified:true,current_execution_target_qualified:false,original_job_completed:false,
  execution_authorized:false,replay_authorized:false,installation_authorized:false,production_changed:false};
 const project=(r=review,d=delivery)=>Universe.projectClaimedInvestigationReviewReturn({claim,delivery:d,review:r});
 const actual=project();
 assert.equal(actual.safeResult,review.status);
 assert.equal(actual.body.independent_review.original_job_completed,false);
 assert.equal(actual.body.maintenance_review_progress.next_qualified_action,'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW');
 assert.equal(actual.body.maintenance_review_progress.current_source_checked,false);
 for(const result of [project({...review,original_work_id:'work:'+'0'.repeat(32)}),
  project({...review,investigation_receipt_sha256:'sha256:'+'0'.repeat(64)}),
  project({...review,review_worker_run_id:event}),project(review,{...delivery,shift_id:owner}),
  project({...review,independent_review_receipt_recorded:false}),project({...review,installation_authorized:true})]){
  assert.equal(result.safeResult,'PINNED_REVIEW_RECEIPT_SCOPE_UNVERIFIED_NO_REPLAY');
  assert.equal(result.body.independent_review,undefined);
 }
});
