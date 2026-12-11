import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';

const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const digest=s=>'sha256:'+s.repeat(64);
const commit='a'.repeat(40);
const db={project:'isolated-test',url:'https://isolated.invalid',strictSecrets:true,secretKey:'inert-fixture-key-not-credential'};
const rpc=['read_general_original_postinstall_scope_v1','read_exact_general_original_final_receipt_v1',
 'reconcile_exact_general_original_universe_return_v1','read_signed_original_worker_continuity_return_v1',
 'read_general_original_install_scope_v1'].map(s=>'reality_'+s);
const installer='reality-governed-general-original-installer-v1';
const verifier='reality-governed-general-original-postinstall-verifier-v1';

function fixture({lostWrite=true,proofPatch={},ownerMismatch=false,oldLease=false,absent=false,uncertainInstall=false,lostInstallReply=false,installPatch={},installReadbackPatch={}}={}){
 const identity={owner_id:id(1),shift_id:id(2),original_work_id:'work:'+'b'.repeat(32),source_ref:'git:isolated/repository'};
 const other='work:'+'c'.repeat(32);
 const continuity={continuity_root_id:id(3),continuity_head_sha256:digest('d'),continuity_revision:7};
 const markers={original_job_completed:false,production_changed:false,execution_authorized:false};
 const guard={...identity,...continuity,revision:7,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',...markers};
 const receipt={...identity,...markers,original_job_completed:true,read_only:true,continuity_return_committed:false,
  status:'EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN',final_receipt_id:id(9),final_receipt_sha256:digest('e')};
 const returned={...receipt,continuity_root_id:id(3),status:'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED',
  continuity_return_committed:true,universe_return_event_id:id(10),new_authority_granted:false,new_effect_executed:false};
 const calls=[];let installed=false,settled=false,canonical=false;
 const response=body=>new Response(JSON.stringify(body));
 function input(stage){
  const install=stage==='INSTALL', run=id(install?11:21), event=id(install?12:22),lease=id(install?13:23);
  const scope={...identity,...continuity,stage,event_id:event,worker_run_id:run,lease_id:lease};
  const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
   REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,VERCEL_GIT_COMMIT_SHA:commit,
   REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:install?'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL':'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL'};
  const wake={p_event_id:event,p_worker_run_id:run,p_lease_id:lease};
  return {db,env,guard,runId:run,leaseId:oldLease?id(99):lease,
   delivery:{...identity,kind:'RESUME',event_id:event,release_sha:commit},
   claim:{...markers,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,worker_run_id:run,exact_original_delivery_scope:scope},
   release:{status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:id(2),release_sha:commit,release_activated:false},
   fetchImpl:async(url,opts)=>{
    const name=url.split('/').at(-1), body=JSON.parse(opts.body);
    assert.equal(new URL(url).origin,db.url);
    assert.deepEqual(Object.fromEntries(Object.keys(wake).map(k=>[k,(body.wake??body)[k]])),wake);
    calls.push(name);
    if(name===rpc[4]){
     assert.equal(stage,'INSTALL');
     return response({...identity,status:'GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE',phase:'OWNER_APPROVED',
      approval_receipt_id:id(31),attempt_id:id(32),installation_authorized:true,
      source_installed:false,original_job_completed:false,production_changed:false,...installPatch,
      ...(installed?{phase:'SOURCE_INSTALLED',source_installed:true,installed_commit_sha:commit,...installReadbackPatch}:{})});
    }
    if(name===installer){assert.equal(stage,'INSTALL'); assert.equal(installed,false);
     if(uncertainInstall)return response({...identity,...markers,status:'GENERAL_INSTALL_FENCED_EFFECT_UNCERTAIN_NO_SECOND_WRITE',
      source_installed:false,installation_authorized:false});
     installed=true;
     if(lostInstallReply)throw Error('isolated lost installer response');
     return response({...identity,...markers,status:'GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',source_installed:true,installed_commit_sha:commit});}
    assert.equal(stage,'SETTLE');
    if(name===rpc[0])return response({...identity,...markers,status:'GENERAL_POSTINSTALL_EXACT_ORIGINAL_PROVIDER_VERIFICATION_ELIGIBLE',...(ownerMismatch?{original_work_id:other}:{})});
    if(name===verifier){assert.equal(installed,true);assert.equal(settled,false);settled=true;
     return response({...receipt,status:'GENERAL_ORIGINAL_INDEPENDENTLY_SETTLED_WITH_FINAL_RECEIPT',
      installed_commit_sha:commit,roi_status:'NOT_MEASURED',no_third_confirmation:true});}
    if(name===rpc[1]){assert.equal(settled,true); assert.equal(body.p_evidence_sha256,receipt.final_receipt_sha256);return response(receipt);}
    if(name===rpc[2]){assert.equal(canonical,false);assert.equal(body.p_receipt_id,receipt.final_receipt_id);
     canonical=!absent;if(lostWrite)throw Error('isolated lost response');return response(returned);}
    assert.equal(name,rpc[3]);assert.equal(body.p_receipt_sha256,receipt.final_receipt_sha256);
    return response(canonical?{...returned,status:'VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION',
     worker_event_id:event,worker_run_id:run,continuity_revision:8,continuity_head_sha256:digest('f'),
     next_action:'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY',replay_authorized:false,...proofPatch}:null);
   }};
 }
 return {input,calls,receipt};
}
test('exact signed installation and separate settlement preserve the shift when the return write reply is lost',async()=>{
 const f=fixture();
 const install=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
 assert.equal(install.source_installed,true);assert.equal(install.original_job_completed,false);
 const input=f.input('SETTLE');
 const result=await Universe.runClaimedOriginalDeliveryWake(input);
 assert.equal(result.status,'EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT');
 assert.equal(result.new_effect_executed,false);
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(result),true);
 const terminal=await Universe.verifySignedOriginalWorkerContinuityReturn({...input,result});
 assert.equal(terminal.proof.shift_id,install.shift_id);
 assert.equal(terminal.proof.original_work_id,install.original_work_id);
 assert.equal(terminal.operational_trigger_signal.decision.next_action,'RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY');
 assert.equal(terminal.operational_trigger_signal.execution_authorized,false);
 assert.deepEqual(f.calls,[rpc[4],installer,rpc[4],rpc[0],verifier,rpc[1],rpc[2],rpc[3],rpc[3]]);
});
test('a missing or foreign canonical readback cannot acknowledge an uncertain return',async()=>{
 for(const options of [{absent:true},{proofPatch:{original_work_id:'work:'+'c'.repeat(32)}},{proofPatch:{worker_run_id:id(11)}},{proofPatch:{universe_return_event_id:null}}]){
  const f=fixture(options);
  await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
  const result=await Universe.runClaimedOriginalDeliveryWake(f.input('SETTLE'));
  assert.equal(result.status,'EXACT_GENERAL_ORIGINAL_RETURN_NOT_VERIFIED');
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(result),false);
  assert.deepEqual(f.calls,[rpc[4],installer,rpc[4],rpc[0],verifier,rpc[1],rpc[2],rpc[3]]);
 }
});
test('a stale lease or a different original stops before settlement provider work',async()=>{
 const stale=fixture({oldLease:true});
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(await Universe.runClaimedOriginalDeliveryWake(stale.input('SETTLE'))),false);
 assert.deepEqual(stale.calls,[]);
 const mismatch=fixture({ownerMismatch:true});
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(await Universe.runClaimedOriginalDeliveryWake(mismatch.input('SETTLE'))),false);
 assert.deepEqual(mismatch.calls,[rpc[0]]);
 assert.equal(await Universe.verifySignedOriginalWorkerContinuityReturn({...mismatch.input('SETTLE'),
  result:mismatch.receipt,readbackAfterUncertainWrite:true}),null);
 assert.deepEqual(mismatch.calls,[rpc[0]]);
});
test('ordinary acknowledged return still requires independent canonical proof',async()=>{
 const f=fixture({lostWrite:false,proofPatch:{final_receipt_sha256:digest('1')}});
 await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
 const input=f.input('SETTLE');
 const result=await Universe.runClaimedOriginalDeliveryWake(input);
 assert.equal(result.status,'EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED');
 assert.equal(await Universe.verifySignedOriginalWorkerContinuityReturn({...input,result}),null);
 assert.deepEqual(f.calls,[rpc[4],installer,rpc[4],rpc[0],verifier,rpc[1],rpc[2],rpc[3]]);
});

test('an uncertain fenced install does not trigger settlement or retry the provider write',async()=>{
 const f=fixture({uncertainInstall:true});
 const input=f.input('INSTALL');
 const result=await Universe.runClaimedOriginalDeliveryWake(input);
 assert.equal(result.status,'GENERAL_INSTALL_FENCED_EFFECT_UNCERTAIN_NO_SECOND_WRITE');
 assert.equal(result.source_installed,false);
 assert.equal(result.original_job_completed,false);
 assert.equal(result.installation_authorized,false);
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(result),false);
 assert.equal(await Universe.verifySignedOriginalWorkerContinuityReturn({...input,result}),null);
 assert.deepEqual(f.calls,[rpc[4],installer]);
});

test('the signed install wake refuses provider work without its exact current owner approval receipt',async()=>{
 for(const installPatch of [{installation_authorized:false},{status:'GENERAL_INSTALL_AWAITING_EXACT_OWNER_APPROVAL'},
  {approval_receipt_id:null},{original_work_id:'work:'+'c'.repeat(32)},{phase:'SETTLED'},{production_changed:true}]){
  const f=fixture({installPatch});
  const result=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
  assert.equal(result.status,'EXACT_OWNER_APPROVED_ORIGINAL_DELIVERY_UNVERIFIED');
  assert.equal(result.original_job_completed,false);
  assert.deepEqual(f.calls,[rpc[4]]);
 }
});

test('a lost installation response is independently recovered into same-original settlement without a second provider write',async()=>{
 const f=fixture({lostInstallReply:true,lostWrite:false});
 const install=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
 assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(install),true);
 assert.equal(install.durable_installation_reobserved,true);
 assert.equal(install.replay_authorized,false);
 assert.deepEqual(f.calls,[rpc[4],installer,rpc[4]]);
 const next=f.input('SETTLE');
 const outcome=await Universe.runClaimedOriginalDeliveryWake(next);
 const terminal=await Universe.verifySignedOriginalWorkerContinuityReturn({...next,result:outcome});
 assert.equal(terminal.proof.original_work_id,install.original_work_id);
 assert.equal(terminal.proof.shift_id,install.shift_id);
 assert.equal(f.calls.filter(x=>x===installer).length,1);
});
test('a lost installation response cannot advance from an intent fence or a different approval',async()=>{
 for(const installReadbackPatch of [{phase:'INSTALL_INTENT_FENCED'},{attempt_id:id(99)},
  {approval_receipt_id:id(98)},{source_installed:false},{installed_commit_sha:null}]){
  const f=fixture({lostInstallReply:true,installReadbackPatch});
  const result=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(result),false);
  assert.equal(result.status,'GENERAL_INSTALL_PRIVILEGED_PROVIDER_UNVERIFIED');
  assert.deepEqual(f.calls,[rpc[4],installer,rpc[4]]);
 }
});

test('a successful installer response does not prove installation without the exact independent ledger read',async()=>{
 for(const installReadbackPatch of [{phase:'INSTALL_INTENT_FENCED'},{attempt_id:id(99)},
  {approval_receipt_id:id(98)},{source_installed:false},{installed_commit_sha:'b'.repeat(40)}]){
  const f=fixture({installReadbackPatch});
  const receipt=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
  assert.equal(receipt.status,'EXACT_SIGNED_INSTALLATION_LEDGER_READBACK_UNVERIFIED_NO_REPLAY');
  assert.equal(receipt.installation_authorized,false);
  assert.equal(receipt.original_job_completed,false);
  assert.equal(Universe.isVerifiedOriginalDeliveryWakeResult(receipt),false);
  assert.deepEqual(f.calls,[rpc[4],installer,rpc[4]]);
 }
});

test('a lost closeout read is recovered using the same leased receipt without repeating settlement or granting authority',async()=>{
 const f=fixture({lostWrite:false});
 const installed=await Universe.runClaimedOriginalDeliveryWake(f.input('INSTALL'));
 assert.equal(installed.durable_installation_reobserved,true);
 const input=f.input('SETTLE'),result=await Universe.runClaimedOriginalDeliveryWake(input);
 let reads=0;const requests=[];
 const proof=await Universe.verifySignedOriginalWorkerContinuityReturn({...input,result,fetchImpl:async(url,opts)=>{
  requests.push(JSON.parse(opts.body));
  if(++reads===1)throw new DOMException('isolated lost read response','TimeoutError');
  return input.fetchImpl(url,opts);
 }});
 assert.equal(reads,2);assert.deepEqual(requests[0],requests[1]);
 assert.equal(proof.proof.original_work_id,installed.original_work_id);
 assert.equal(proof.proof.shift_id,installed.shift_id);
 assert.equal(proof.operational_trigger_signal.execution_authorized,false);
 assert.equal(f.calls.filter(x=>x===installer).length,1);
 assert.equal(f.calls.filter(x=>x===verifier).length,1);
 assert.equal(f.calls.filter(x=>x===rpc[2]).length,1);
});
