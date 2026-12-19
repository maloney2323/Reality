import test from 'node:test';
import assert from 'node:assert/strict';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';
import {validExactScheduledEvidenceReleaseScope} from '../src/reality-signed-worker-capability-delivery-v1.js';
import {advanceExactQualifiedEmployeeEvidenceJob as advance}
 from '../src/reality-automatic-qualified-evidence-worker-v1.js';

const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const hash=c=>'sha256:'+c.repeat(64);
const assignment={owner_id:id(1),shift_id:id(2),job_id:id(3),event_id:id(4),
 qualification_receipt_sha256:hash('a'),source_ref:'https://github.com/example/repo/issues/7'};
const workerRunId=id(5),leaseId=id(6),claimId=id(7);
const fixture=(overrides={})=>{
 const calls=[],reads=[];
 const result=(scope,status,extra={})=>({...scope,status,
  execution_claim_id:claimId,authorized_evidence_only:true,
  original_customer_job_completed:false,installation_authorized:false,
  production_changed:false,...extra});
 const opts={
  db:{strictSecrets:true,secretKey:'fixture',project:'isolate'},
  env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'isolate'},
  assignment,workerRunId,leaseId,
  fetchImpl:async (url)=>{reads.push(url);return {};},
  readSource:async (ref,{fetchImpl})=>{
   await fetchImpl(ref);
   return {source_ref:ref,provider_proof_sha256:hash('b'),
    checked_at:'2026-12-18T20:00:00Z',provider_updated_at:'2026-12-18T19:00:00Z',
    source_title:'Exact work',source_body:'Existing read-only observation'};
  },
  broker:async (phase,scope,proof)=>{
   calls.push([phase,scope,proof]);
   const op=overrides[phase];
   if(op)return op(scope,result,proof);
   if(phase==='claim')return result(scope,'QUALIFIED_EVIDENCE_JOB_SIGNED_CLAIMED',{
    employee:'Casey',objective:'Gather the exact source evidence',job_type:'CURRENT_SOURCE_EVIDENCE_PACK'});
   if(phase==='read')return result(scope,'EXACT_EVIDENCE_PROVIDER_READ_ALLOWED');
   assert.equal(phase,'record');
   assert.equal(proof.p_job_id,scope.job_id);
   assert.equal(proof.p_worker_run_id,scope.worker_run_id);
   assert.equal(proof.p_execution_claim_id,claimId);
   return result(scope,'EXECUTABLE_SOURCE_EVIDENCE_PACK_SUBMITTED',{
    evidence_deliverable_sha256:hash('c'),execution_worker_run_id:workerRunId,
    independent_verification_required:true});
  }
 };
 return {opts,calls,reads};
};

test('exact work only: same job, receipt, event and lease across the existing evidence executor',async()=>{
 const {opts,calls,reads}=fixture();
 const result=await advance(opts);
 assert.equal(result.status,'EXECUTABLE_SOURCE_EVIDENCE_PACK_SUBMITTED');
 assert.equal(result.job_id,assignment.job_id);
 assert.deepEqual(reads,[assignment.source_ref]);
 assert.deepEqual(calls.map(([phase])=>phase),['claim','read','read','record']);
 for(const [,scope] of calls){
  assert.equal(scope.event_id,assignment.event_id);
  assert.equal(scope.job_id,assignment.job_id);
  assert.equal(scope.qualification_receipt_sha256,assignment.qualification_receipt_sha256);
  assert.equal(scope.lease_id,leaseId);
 }
});

test('a sibling job or changed qualification digest is rejected before any provider read',async()=>{
 for(const extra of [{job_id:id(9)},{qualification_receipt_sha256:hash('d')}]){
  const {opts,calls,reads}=fixture({claim:(scope,result)=>result(scope,
   'QUALIFIED_EVIDENCE_JOB_SIGNED_CLAIMED',extra)});
  await assert.rejects(advance(opts),/EXACT_SIGNED_SCOPE_UNVERIFIED/);
  assert.equal(reads.length,0);
  assert.deepEqual(calls.map(([phase])=>phase),['claim']);
 }
});

test('lost response can return an exact durable receipt without reading or submitting again',async()=>{
 const {opts,calls,reads}=fixture({claim:(scope,result)=>result(scope,
  'EXACT_EVIDENCE_DELIVERABLE_READBACK',{evidence_deliverable_sha256:hash('c'),
   independent_verification_required:true})});
 const reply=await advance(opts);
 assert.equal(reply.readback_only,true);
 assert.equal(reply.job_id,assignment.job_id);
 assert.equal(reply.evidence_deliverable_sha256,hash('c'));
 assert.equal(reads.length,0);
 assert.deepEqual(calls.map(([phase])=>phase),['claim']);
});

test('revocation at the wire boundary blocks the first provider fetch',async()=>{
 let checks=0;
 const {opts,calls,reads}=fixture({read:(scope,result)=>result(scope,
  ++checks===1?'EXACT_EVIDENCE_PROVIDER_READ_ALLOWED':'REVOKED')});
 const reply=await advance(opts);
 assert.equal(reply.actual_evidence_report_submitted,false);
 assert.equal(reads.length,0);
 assert.deepEqual(calls.map(([phase])=>phase),['claim','read','read']);
});

test('revocation after evidence read cannot be returned as successful submission',async()=>{
 const {opts,calls,reads}=fixture({record:(scope,result)=>result(scope,'AUTHORITY_REVOKED')});
 const reply=await advance(opts);
 assert.equal(reply.actual_evidence_report_submitted,false);
 assert.equal(reads.length,1);
 assert.deepEqual(calls.map(([phase])=>phase),['claim','read','read','record']);
});

test('signed worker bridge obtains the job from the event-bound broker, never the delivery headers',async()=>{
 const {deliverCanonicalExactScheduledEvidence,EXACT_SCHEDULED_EVIDENCE}=
  await import('../src/reality-exact-scheduled-evidence-delivery-v1.js');
 const {opts,reads}=fixture();
 const delivery={kind:'RESUME',...assignment,job_id:id(99),nonce:id(8),
  plan_fingerprint:hash('e'),release_sha:'f'.repeat(40)};
 const canonical={status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',
  event_id:delivery.event_id,shift_id:delivery.shift_id,worker_run_id:workerRunId,
  execution_authorized:false,original_job_completed:false,production_changed:false};
 const calls=[];
 const scope={...assignment,worker_run_id:workerRunId,lease_id:leaseId,authorized_evidence_only:true,
  installation_authorized:false,production_changed:false,original_customer_job_completed:false};
 const call=async (_db,rpc,params)=>{
  assert.equal(rpc,'reality_deliver_exact_scheduled_evidence_v1');
  assert.equal(params.p_event_id,assignment.event_id);
  assert.equal(params.p_nonce,delivery.nonce);
  assert.equal(params.p_lease_id,leaseId);
  assert.ok(!Object.hasOwn(params,'p_job_id'));
  calls.push(params.p_phase);
  if(params.p_phase==='describe')return {...scope,status:'EXACT_SCHEDULED_EVIDENCE_DELIVERY_BOUND'};
  return opts.broker(params.p_phase,{...scope,
   ...(params.p_execution_claim_id?{execution_claim_id:params.p_execution_claim_id}:{})},params.p_evidence);
 };
 const args={db:opts.db,delivery,claim:canonical,workerRunId,workerLeaseId:leaseId,
  env:{...opts.env,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:EXACT_SCHEDULED_EVIDENCE},
  readSource:opts.readSource,fetchImpl:opts.fetchImpl,call};
 const result=await deliverCanonicalExactScheduledEvidence(args);
 assert.equal(result.job_id,assignment.job_id);
 assert.equal(result.status,'EXECUTABLE_SOURCE_EVIDENCE_PACK_SUBMITTED');
 assert.deepEqual(reads,[assignment.source_ref]);
 assert.deepEqual(calls,['describe','claim','read','read','record']);
 calls.length=0;
 assert.equal((await deliverCanonicalExactScheduledEvidence({...args,
  claim:{...canonical,event_id:id(99)}})).status,'EXACT_SCHEDULED_EVIDENCE_WITHHELD');
 assert.equal(calls.length,0);
});

test('the existing Auto Trigger canonical verifier accepts only an exact RESUME for scheduled evidence',async()=>{
 const {verifyCanonicalGovernedWakeDelivery}=await import('../src/reality-governed-auto-trigger-v1.0.js');
 const releaseSha='f'.repeat(40);
 const env={REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:assignment.owner_id,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:assignment.shift_id,
  VERCEL_GIT_COMMIT_SHA:releaseSha,
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'};
 const event={...assignment,nonce:id(8),kind:'RESUME',release_sha:releaseSha};
 assert.equal(verifyCanonicalGovernedWakeDelivery(event,env),true);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...event,kind:'START',event_id:event.shift_id},env),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...event,kind:'DIAGNOSTIC'},env),false);
 assert.equal(verifyCanonicalGovernedWakeDelivery({...event,shift_id:id(99)},env),false);
});

test('scheduled release qualification permits only an exact read-only preflight RPC',async()=>{
 const scope={capability_key:'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY',shift_id:id(2),
  scheduled_evidence_job_id:id(3),scheduled_evidence_event_id:id(4),scheduled_evidence_inquiry_claim_id:id(8),
  scheduled_evidence_work_key:'schedule:'+('d'.repeat(64)),scheduled_evidence_qualification_receipt_sha256:hash('a'),
  scheduled_evidence_source_epoch_sha256:hash('c'),scheduled_evidence_read_only:true,
  independent_scheduled_evidence_delivery_ci_verified:true,scheduled_evidence_delivery_ci_run_id:18,gateway_ci_run_id:19,
  child_execution_enabled:false,parent_delivery_enabled:false,production_changed:false};
 assert.equal(validExactScheduledEvidenceReleaseScope(scope),true);
 for(const change of [{scheduled_evidence_job_id:null},{scheduled_evidence_event_id:id(2)},
  {scheduled_evidence_source_epoch_sha256:hash('x')},{scheduled_evidence_delivery_ci_run_id:19},
  {additional_source_authority:'ANY'},{child_execution_enabled:true}])
  assert.equal(validExactScheduledEvidenceReleaseScope({...scope,...change}),false);
 const db={url:'https://fixture.supabase.co',secretKey:'fixture',strictSecrets:true,project:'isolate'};
 const rpc='reality_check_exact_scheduled_evidence_release_scope_v1';
 const args={p_owner:id(1),p_shift:id(2),p_alias:'isolated.example',p_scope:scope};
 let calls=0;
 const fetchImpl=async(url,request)=>{
  calls++;
  assert.equal(url,db.url+'/rest/v1/rpc/'+rpc);
  assert.deepEqual(JSON.parse(request.body),args);
  return {ok:true,json:async()=>({status:'EXACT_SCHEDULED_EVIDENCE_RELEASE_SCOPE_CURRENT_READ_ONLY',execution_authorized:false})};
 };
 assert.equal((await shiftRpc(db,rpc,args,{fetchImpl})).execution_authorized,false);
 await assert.rejects(shiftRpc(db,'reality_activate_arbitrary_scheduled_evidence_v1',args,{fetchImpl}),/SHIFT_RPC_NOT_ALLOWLISTED/);
 assert.equal(calls,1);
});

// The canonical-only policy is part of qualification, not a deployment switch.
test('scheduled evidence qualification withholds noncanonical releases before provider access',async()=>{
 const release=await import('../src/reality-governed-release-independent-qualification-v1.js');
 const qualify=release.qualifyCurrentIsolatedSignedWorkerRelease;
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'EXECUTE_EXACT_SCHEDULED_EVIDENCE_ONLY'};
 const result=await qualify({env,dbProject:'fixture',db:{project:'fixture',strictSecrets:true},
  fetchImpl:async()=>assert.fail('Isolated release tried to access a provider')});
 assert.equal(result.status,'EXACT_SCHEDULED_EVIDENCE_RELEASE_PINS_UNVERIFIED');
});
