import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {parseExactGeneralOriginalDeliveryBody} from '../supabase/functions/_shared/reality-exact-original-delivery-v1.mjs';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash='sha256:'+'f'.repeat(64), commit='a'.repeat(40), work='work:'+'b'.repeat(32);
const origSource='https://github.com/maloney2323/Reality/issues/2001';
const db={strictSecrets:true,project:'benchmark-fixture',url:'https://benchmark-fixture.supabase.co',secretKey:'synthetic-independent-test-key'};
function fixture(stage){
 const scope={stage,event_id:id(1),worker_run_id:id(2),lease_id:id(3),owner_id:id(4),shift_id:id(5),
  original_work_id:work,source_ref:origSource,continuity_root_id:id(6),continuity_head_sha256:hash,continuity_revision:7};
 const claim={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',execution_authorized:false,production_changed:false,
  event_id:id(1),worker_run_id:id(2),exact_original_delivery_scope:scope};
 const delivery={kind:'RESUME',event_id:id(1),owner_id:id(4),shift_id:id(5),release_sha:commit};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:id(2),shift_id:id(5),release_sha:commit,release_activated:false};
 const guard={status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',owner_id:id(4),shift_id:id(5),
  continuity_root_id:id(6),continuity_head_sha256:hash,revision:7,execution_authorized:false};
 const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,VERCEL_GIT_COMMIT_SHA:commit,
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:
   stage==='INSTALL'?'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL':'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'};
 return {scope,claim,delivery,release,guard,env,stage,db};
}
const exactArgs={p_event_id:id(1),p_worker_run_id:id(2),p_lease_id:id(3)};
const approvalScope=async(_db,name,args)=>{
 assert.equal(name,'reality_read_general_original_install_scope_v1');
 assert.deepEqual(args,exactArgs);
 return {status:'GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE',phase:'OWNER_APPROVED',
  owner_id:id(4),shift_id:id(5),original_work_id:work,approval_receipt_id:id(31),attempt_id:id(32),
  installation_authorized:true,source_installed:false,original_job_completed:false,production_changed:false};
};
test('exact installer reuses the native bridge and refuses unsigned or stale delivery before reaching it',async()=>{
 const f=fixture('INSTALL');let calls=0;
 const fetchImpl=async (url,opts)=>{
  calls++;
  assert.match(url,/general-original-installer-v1$/);
  const action='execute_exact_signed_owner_approved_original_install';
  assert.deepEqual(parseExactGeneralOriginalDeliveryBody(opts.body,action),exactArgs);
  assert.equal(parseExactGeneralOriginalDeliveryBody(opts.body.replace('"wake"','"unsigned"'),action),null);
  return {ok:true,json:async()=>({status:'GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',
   original_work_id:work,shift_id:id(5),installed_commit_sha:commit,source_installed:true,original_job_completed:false,production_changed:false})};
 };
 for(const patch of [{claim:null},{release:{...f.release,release_sha:'d'.repeat(40)}},{guard:{...f.guard,revision:8}},
  {claim:{...f.claim,exact_original_delivery_scope:{...f.scope,lease_id:null}}}]){
  assert.equal((await Universe.deliverExactOwnerApprovedOriginal({...f,fetchImpl,...patch})).original_job_completed,false);
 }
 assert.equal(calls,0);
 const output=await Universe.deliverExactOwnerApprovedOriginal({...f,fetchImpl});
 assert.equal(calls,1);assert.equal(output.source_installed,true);assert.equal(output.original_job_completed,false);
});
test('exact settlement independently re-reads the final receipt, never claims it was returned into Continuity',async()=>{
 const f=fixture('SETTLE');let reads=0;
 const fetchImpl=async (_url,opts)=>{
  assert.deepEqual(parseExactGeneralOriginalDeliveryBody(opts.body,'verify_and_settle_exact_signed_owner_approved_original'),exactArgs);
  return {ok:true,json:async()=>({status:'GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT',
   original_work_id:work,shift_id:id(5),installed_commit_sha:commit,final_receipt_id:id(9),final_receipt_sha256:hash,
   original_job_completed:true,production_changed:false,roi_status:'NOT_MEASURED',no_third_confirmation:true})};
 };
 const read={status:'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',owner_id:id(4),shift_id:id(5),original_work_id:work,
  source_ref:origSource,final_receipt_id:id(9),final_receipt_sha256:hash,original_job_completed:true,read_only:true,
  continuity_return_committed:false,execution_authorized:false,production_changed:false};
 const run=(result)=>Universe.deliverExactOwnerApprovedOriginal({...f,fetchImpl,call:async(_db,name,args)=>{
  reads++;assert.equal(name,'reality_read_exact_general_original_final_receipt_v1');
  assert.deepEqual(args,{...exactArgs,p_receipt_id:id(9),p_evidence_sha256:hash});return result;
 }});
 assert.equal((await run({...read,original_work_id:'work:'+'c'.repeat(32)})).original_job_completed,false);
 assert.equal((await run({...read,continuity_return_committed:true})).original_job_completed,false);
 const proof=await run(read);assert.equal(proof.original_job_completed,true);assert.equal(proof.continuity_return_committed,false);
 const unconfirmed=await Universe.deliverExactOwnerApprovedOriginal({...f,
  fetchImpl:async()=>({ok:true,json:async()=>({status:'GENERAL_POSTINSTALL_ALREADY_SETTLED',
   original_work_id:work,final_receipt_id:id(9),original_job_completed:true,production_changed:false})}),
  call:async()=>{throw Error('must not trust incomplete receipt');}});
 assert.equal(unconfirmed.original_job_completed,false);
 assert.equal(reads,3);
});

test('a settled exact original returns its stored receipt with no installer or provider call',async()=>{
 const f=fixture('SETTLE');const calls=[];
 const fId=id(9),wId=id(10);
 const evidence={status:'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',owner_id:id(4),shift_id:id(5),
  original_work_id:work,source_ref:origSource,final_receipt_id:fId,final_receipt_sha256:hash,
  original_job_completed:true,read_only:true,continuity_return_committed:false,execution_authorized:false,production_changed:false};
 const settled={status:'GENERAL_POSTINSTALL_ALREADY_SETTLED',original_job_completed:true,original_work_id:work,final_receipt_id:fId,production_changed:false};
 const returned={...evidence,status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',continuity_return_committed:true,
  universe_return_event_id:wId,continuity_root_id:id(6),new_effect_executed:false,new_authority_granted:false};
 const run=(leaseId=id(3))=>Universe.runClaimedOriginalDeliveryWake({...f,leaseId,runId:id(2),
  fetchImpl:async()=>{assert.fail('settled work must not call the provider');},call:async(_db,name,args)=>{
   calls.push(name);
   if(name==='reality_read_general_original_postinstall_scope_v1'){assert.deepEqual(args,exactArgs);return settled;}
   if(name==='reality_read_exact_general_original_final_receipt_v1'){
    assert.deepEqual(args,{...exactArgs,p_receipt_id:fId,p_evidence_sha256:null});return evidence;
   }
   assert.equal(name,'reality_reconcile_exact_general_original_universe_return_v1');
   assert.deepEqual(args,{...exactArgs,p_receipt_id:fId,p_evidence_sha256:hash});return returned;
  }});
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(await run(id(11))),false);assert.equal(calls.length,0);
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(await run()),true);
 assert.deepEqual(calls,['reality_read_general_original_postinstall_scope_v1','reality_read_exact_general_original_final_receipt_v1',
  'reality_reconcile_exact_general_original_universe_return_v1']);
});

test('signed settlement cannot acknowledge completion until the same receipt is independently re-read from Continuity',async()=>{
 const f=fixture('SETTLE'),event=id(11),receipt=id(9),head='sha256:'+'e'.repeat(64);
 const result={status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',owner_id:f.scope.owner_id,
  shift_id:f.scope.shift_id,source_ref:origSource,original_work_id:work,continuity_root_id:f.scope.continuity_root_id,
  original_job_completed:true,continuity_return_committed:true,final_receipt_id:receipt,final_receipt_sha256:hash,
  universe_return_event_id:event,new_authority_granted:false,new_effect_executed:false,execution_authorized:false,production_changed:false};
 const proof={status:'VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
  worker_event_id:f.scope.event_id,worker_run_id:f.scope.worker_run_id,owner_id:f.scope.owner_id,shift_id:f.scope.shift_id,
  original_work_id:work,source_ref:origSource,continuity_root_id:f.scope.continuity_root_id,continuity_head_sha256:head,
  continuity_revision:8,final_receipt_id:receipt,final_receipt_sha256:hash,universe_return_event_id:event,
  next_action:'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY',read_only:true,execution_authorized:false,
  replay_authorized:false,production_changed:false};
 const calls=[];
 const verify=(value,overrides={})=>Universe.verifySignedOriginalWorkerContinuityReturn({
  ...f,result,runId:f.scope.worker_run_id,leaseId:f.scope.lease_id,...overrides,
  fetchImpl:async(url,req)=>{
   assert.match(url,/reality_read_signed_original_worker_continuity_return_v1$/);
   const body=JSON.parse(req.body);
   assert.deepEqual(body,{...exactArgs,p_receipt_id:receipt,p_receipt_sha256:hash});
   calls.push(body);return Response.json(value);
  }});
 assert.equal(await verify(proof,{leaseId:id(99)}),null);
 assert.equal(calls.length,0);
 for(const invalid of [null,{...proof,continuity_revision:6},{...proof,continuity_revision:7},
  {...proof,universe_return_event_id:id(99)},{...proof,worker_run_id:id(99)},
  {...proof,continuity_root_id:id(99)},{...proof,replay_authorized:true}])
  assert.equal(await verify(invalid),null);
 const read=await verify(proof);
 assert.equal(read.proof.final_receipt_id,receipt);
 assert.equal(read.operational_trigger_signal.input.scope.original_work_id,work);
 assert.equal(read.operational_trigger_signal.execution_authorized,false);
 assert.equal(read.operational_trigger_signal.replay_authorized,false);
});

test('the signed worker original route does not accept model-selected, foreign, or stale delivery as a fallback',async()=>{
 const f=fixture('INSTALL');
 const runId=id(2),leaseId=id(3);
 let seen=0;
 const fetchImpl=async(url,opts)=>{
  seen++;
  assert.match(url,/general-original-installer-v1$/);
  assert.deepEqual(parseExactGeneralOriginalDeliveryBody(opts.body,'execute_exact_signed_owner_approved_original_install'),exactArgs);
  return {ok:true,json:async()=>({status:'GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',
   original_work_id:work,shift_id:id(5),installed_commit_sha:commit,source_installed:true,original_job_completed:false,production_changed:false})};
 };
 const run=(delta={})=>Universe.runClaimedOriginalDeliveryWake({...f,runId,leaseId,fetchImpl,
  call:async(...args)=>({...await approvalScope(...args),...(seen?{phase:'SOURCE_INSTALLED',
    source_installed:true,installed_commit_sha:commit}:{})}),...delta});
 for(const delta of [
  {claim:{...f.claim,exact_original_delivery_scope:undefined,model_selected_work_id:work}},
  {claim:{...f.claim,exact_original_delivery_scope:{...f.scope,source_ref:'https://github.com/maloney2323/Reality/issues/2002',event_id:id(8)}}},
  {runId:id(8)},{leaseId:id(8)},{delivery:{...f.delivery,shift_id:id(8)}},
  {guard:{...f.guard,continuity_head_sha256:'sha256:'+'e'.repeat(64)}},
  {env:{...f.env,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'}}
 ]){
  const denied=await run(delta);
  assert.equal(denied.original_job_completed,false);
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(denied),false);
 }
 assert.equal(seen,0);
 const result=await run();
 assert.equal(seen,1);
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(result),true);
 assert.equal(result.original_job_completed,false);
});

test('the same signed installation wake may observe a durable install without treating it as settlement or replay',async()=>{
 const f=fixture('INSTALL');
 const held={status:'GENERAL_INSTALL_SOURCE_ALREADY_INSTALLED_POSTINSTALL_MONITORING',
  original_work_id:work,shift_id:id(5),installed_commit_sha:commit,source_installed:true,
  original_job_completed:false,production_changed:false,installation_authorized:false,
  durable_installation_reobserved:true,provider_write_attempted:false,replay_authorized:false};
 const route=async reply=>Universe.runClaimedOriginalDeliveryWake({...f,runId:id(2),leaseId:id(3),
  call:async(...args)=>({...await approvalScope(...args),phase:'SOURCE_INSTALLED',
   source_installed:true,installed_commit_sha:commit}),fetchImpl:async(url,opts)=>{
  assert.match(url,/general-original-installer-v1$/);
  assert.deepEqual(parseExactGeneralOriginalDeliveryBody(opts.body,'execute_exact_signed_owner_approved_original_install'),exactArgs);
  return {ok:true,json:async()=>reply};
 }});
 const prior=await route(held);
 assert.equal(prior.status,'EXACT_SIGNED_ORIGINAL_INSTALL_ALREADY_RECORDED_NO_REPLAY');
 assert.equal(prior.next_gate,'INDEPENDENT_SAME_ORIGINAL_POSTINSTALL_CI_AND_DEPLOYMENT_RECEIPTS');
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(prior),true);
 assert.equal(prior.original_job_completed,false);
 for(const invalid of [{shift_id:id(12)},{durable_installation_reobserved:false},{provider_write_attempted:true},
  {replay_authorized:true},{installation_authorized:true},{installed_commit_sha:null}]){
  const x=await route({...held,...invalid});
  assert.equal(x.status,'EXACT_SIGNED_ALREADY_INSTALLED_READBACK_UNVERIFIED_NO_REPLAY');
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(x),false);
 }
});

test('the exact install-to-settle lane rejects cross-shift installs and incomplete fresh settlement',async()=>{
 const install=fixture('INSTALL'), settle=fixture('SETTLE');
 const invoke=(f,more)=>Universe.runClaimedOriginalDeliveryWake({...f,runId:id(2),leaseId:id(3),call:approvalScope,...more});
 const installed={status:'GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',
  original_work_id:work,shift_id:id(5),installed_commit_sha:commit,source_installed:true,
  original_job_completed:false,production_changed:false};
 for(const patch of [{shift_id:id(99)},{shift_id:undefined}]){
  const out=await invoke(install,{fetchImpl:async()=>({ok:true,json:async()=>({...installed,...patch})})});
  assert.equal(out.source_installed,false);
  assert.equal(out.status,'EXACT_SIGNED_ORIGINAL_INSTALL_RECEIPT_MISMATCH');
 }
 const eligible={status:'GENERAL_POSTINSTALL_EXACT_ORIGINAL_PROVIDER_VERIFICATION_ELIGIBLE',
  owner_id:id(4),shift_id:id(5),original_work_id:work,source_ref:origSource,
  original_job_completed:false,production_changed:false};
 const fresh={status:'GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT',
  original_work_id:work,shift_id:id(5),installed_commit_sha:commit,final_receipt_id:id(9),
  final_receipt_sha256:hash,original_job_completed:true,production_changed:false,
  roi_status:'NOT_MEASURED',no_third_confirmation:true};
 const observed={status:'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',
  owner_id:id(4),shift_id:id(5),original_work_id:work,source_ref:origSource,final_receipt_id:id(9),
  final_receipt_sha256:hash,original_job_completed:true,read_only:true,continuity_return_committed:false,
  execution_authorized:false,production_changed:false};
 const returned={...observed,status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',continuity_return_committed:true,
  universe_return_event_id:id(10),continuity_root_id:id(6),new_effect_executed:false,new_authority_granted:false};
 const lookup='reality_read_general_original_postinstall_scope_v1',
  read='reality_read_exact_general_original_final_receipt_v1',
  advance='reality_reconcile_exact_general_original_universe_return_v1';
 let calls=[];
 const run=(preflight,provider)=>invoke(settle,{
  call:async(_db,name,args)=>{
   calls.push(name);
   if(name===lookup){assert.deepEqual(args,exactArgs);return preflight;}
   assert.deepEqual(args,{...exactArgs,p_receipt_id:id(9),p_evidence_sha256:hash});
   if(name===read)return observed;
   if(name===advance)return returned;
   assert.fail('unexpected RPC '+name);
  },
  fetchImpl:async(url,opts)=>{
   calls.push('provider verification');
   assert.match(url,/general-original-postinstall-verifier-v1$/);
   assert.deepEqual(parseExactGeneralOriginalDeliveryBody(opts.body,'verify_and_settle_exact_signed_owner_approved_original'),exactArgs);
   return {ok:true,json:async()=>provider};
  }
 });
 for(const patch of [{owner_id:id(99)},{shift_id:id(99)},{source_ref:origSource+'-other'},
  {original_job_completed:true},{production_changed:true}]){
  calls=[];
  assert.equal((await run({...eligible,...patch},fresh)).original_job_completed,false);
  assert.deepEqual(calls,[lookup]);
 }
 for(const patch of [{shift_id:undefined},{final_receipt_sha256:undefined},{final_receipt_sha256:'unverified'}]){
  calls=[];
  assert.equal((await run(eligible,{...fresh,...patch})).original_job_completed,false);
  assert.deepEqual(calls,[lookup,'provider verification']);
 }
 calls=[];
 const out=await run(eligible,fresh);
 assert.equal(out.continuity_return_committed,true);
 assert.deepEqual(calls,[lookup,'provider verification',read,advance]);
});

test('current signed install wake cannot use acceptance-push evidence as the separate owner approval',async()=>{
 const f=fixture('INSTALL'),calls=[];
 const providerProof={
  status:'GENERALIZED_PREVIEW_AUTO_DEPLOY_GITHUB_VERCEL_STATUS_VERIFIED',
  owner_id:id(4),shift_id:id(5),original_work_id:work,attempt_id:id(32),
  preview_auto_deploy_verified:true,isolated_github_write_verified:true,
  installation_authorized:false,source_installed:false,
  original_job_completed:false,production_changed:false
 };
 const invoke=proof=>Universe.runClaimedOriginalDeliveryWake({...f,runId:id(2),leaseId:id(3),
  call:async(_db,name,args)=>{calls.push(name);assert.deepEqual(args,exactArgs);return proof},
  fetchImpl:async()=>{calls.push('provider');assert.fail('no owner approval; no provider invocation')}
 });
 for(const proof of [providerProof,{...providerProof,status:'GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE',
  phase:'OWNER_APPROVED',installation_authorized:true,approval_receipt_id:null}]){
  calls.length=0;
  const result=await invoke(proof);
  assert.notEqual(result.source_installed,true);
  assert.equal(result.original_job_completed,false);
  assert.deepEqual(calls,['reality_read_general_original_install_scope_v1']);
 }
});

test('lost postinstall verifier reply re-observes one exact settlement and returns it without a second dispatch',async()=>{
 const f=fixture('SETTLE');
 const lookup='reality_read_general_original_postinstall_scope_v1';
 const read='reality_read_exact_general_original_final_receipt_v1';
 const advance='reality_reconcile_exact_general_original_universe_return_v1';
 const eligible={status:'GENERAL_POSTINSTALL_EXACT_ORIGINAL_PROVIDER_VERIFICATION_ELIGIBLE',
  owner_id:f.scope.owner_id,shift_id:f.scope.shift_id,original_work_id:work,source_ref:origSource,
  original_job_completed:false,production_changed:false};
 const settled={status:'GENERAL_POSTINSTALL_ALREADY_SETTLED',final_receipt_id:id(9),
  original_work_id:work,original_job_completed:true,production_changed:false};
 const observed={status:'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',
  owner_id:f.scope.owner_id,shift_id:f.scope.shift_id,source_ref:origSource,original_work_id:work,
  final_receipt_id:id(9),final_receipt_sha256:hash,original_job_completed:true,production_changed:false,
  read_only:true,execution_authorized:false,continuity_return_committed:false};
 const returned={...observed,status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',continuity_return_committed:true,
  continuity_root_id:f.scope.continuity_root_id,universe_return_event_id:id(10),
  new_effect_executed:false,new_authority_granted:false};
 let calls;
 const run=async (after,receipt=observed)=>{
  calls=[];let scopeReads=0;
  return Universe.runClaimedOriginalDeliveryWake({...f,leaseId:id(3),runId:id(2),
   fetchImpl:async(url,req)=>{
    calls.push('verify');
    assert.match(url,/general-original-postinstall-verifier-v1$/);
    assert.deepEqual(parseExactGeneralOriginalDeliveryBody(req.body,
     'verify_and_settle_exact_signed_owner_approved_original'),exactArgs);
    throw Error('transport closed without reply');
   },
   call:async(_db,name,args)=>{
    calls.push(name);
    if(name===lookup){
     assert.deepEqual(args,exactArgs);
     return ++scopeReads===1?eligible:after();
    }
    if(name===read){
     assert.deepEqual(args,{...exactArgs,p_receipt_id:id(9),p_evidence_sha256:null});
     return receipt;
    }
    assert.equal(name,advance);
    assert.deepEqual(args,{...exactArgs,p_receipt_id:id(9),p_evidence_sha256:hash});
    return returned;
   }});
 };
 for(const after of [()=>eligible,()=>{throw Error('ledger unavailable');},
  ()=>({...settled,final_receipt_id:'invalid'}),()=>({...settled,original_work_id:'work:'+'c'.repeat(32)})]){
  const pending=await run(after);
  assert.equal(pending.original_job_completed,false);
  assert.equal(pending.continuity_return_committed,false);
  assert.deepEqual(calls,[lookup,'verify',lookup]);
 }
 for(const mismatch of [{owner_id:id(99)},{shift_id:id(99)},{source_ref:origSource+'-different'},
  {final_receipt_id:id(99)},{final_receipt_sha256:'unverified'}]){
  const pending=await run(()=>settled,{...observed,...mismatch});
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(pending),false);
  assert.deepEqual(calls,[lookup,'verify',lookup,read]);
 }
 const completed=await run(()=>settled);
 assert.deepEqual(calls,[lookup,'verify',lookup,read,advance]);
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(completed),true);
 assert.equal(completed.final_receipt_id,id(9));
 assert.equal(completed.new_effect_executed,false);
 assert.equal(completed.new_authority_granted,false);
});
