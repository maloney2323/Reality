import test from 'node:test';
import assert from 'node:assert/strict';
import {generateExactSignedEmployeeTemporalInquiry as run} from '../src/reality-dynamic-employee-inquiry-worker-v1.js';
import {reviewExactEmployeeInquiry} from '../src/reality-model-gateway-v0.1.js';

const owner='11111111-2222-4333-8444-555555555555';
const claimId='22222222-3333-4444-8555-666666666666';
const proof='sha256:'+'a'.repeat(64);

// Authorization and DB adapters are modeled here. This is a bounded adapter
// rehearsal; it is not authentication, a hosted wake, or durable DB proof.
const signedScope=Object.freeze({
 event_id:claimId,owner_id:owner,shift_id:'33333333-4444-4555-8666-777777777777',
 worker_run_id:'44444444-5555-4666-8777-888888888888',original_work_id:'synthetic-work-A',
 employee:'Avery',source_ref:'connector:synthetic-A',continuity_revision:2,
 continuity_head_sha256:proof,source_receipt_sha256:'sha256:'+'b'.repeat(64)
});
const noEffects={execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const leaseId='55555555-6666-4777-8888-999999999999';
function exactRehearsal(){
 const calls=[];
 const lease={...signedScope,...noEffects,claim_id:leaseId,
  status:'EXACT_EMPLOYEE_INQUIRY_LEASED',model_inquiry_authorized:true};
 const snapshot={...lease,status:'EXACT_EMPLOYEE_INQUIRY_EVIDENCE_CURRENT',
  objective:'Deliver the approved notices by Friday.',
  observations:[{...signedScope,observation:'Both batches were accepted; one was prepared manually.'},
   {...signedScope,observation:'The automated batch took half as long to prepare.'}]};
 const answer={mode:'suggest',reason:'The timing difference may reveal an opportunity despite successful delivery.',
  next_step:'Compare whether both batches had the same validation requirements.',evidence_ids:['evidence_1','evidence_2']};
 const args={scope:signedScope,
  claimExact:async scope=>{calls.push('claim');assert.deepEqual(scope,signedScope);return lease},
  readExact:async bound=>{calls.push('read');assert.equal(bound.claim_id,leaseId);return snapshot},
  review:async ({evidence})=>{calls.push('review');assert.equal(evidence.length,3);return answer},
  recordExact:async input=>{calls.push('record');return {...signedScope,...noEffects,
   status:'EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED',claim_id:leaseId,basis_sha256:input.basis_sha256,
   receipt_sha256:proof,mode:input.decision.mode,decision_sha256:input.decision_sha256}}
 };
 return {args,calls,lease,snapshot,answer};
}

test('exact signed inquiry proposes an evidence-linked opportunity even when work did not fail',async()=>{
 const {args,calls}=exactRehearsal();
 const result=await run(args);
 assert.deepEqual(calls,['claim','read','review','read','record']);
 assert.equal(result.status,'EXACT_EMPLOYEE_INQUIRY_PROPOSED');
 assert.equal(result.source_ref,signedScope.source_ref);
 assert.equal(result.independently_verified,false);
 assert.equal(result.execution_authorized,false);
});

test('exact signed inquiry never reviews a different owner, obligation, source, revision, employee or evidence receipt',async()=>{
 for(const key of ['owner_id','original_work_id','source_ref','continuity_revision','employee','source_receipt_sha256']){
  const {args,calls,snapshot}=exactRehearsal();
  snapshot.observations[1][key]='not-the-bound-'+key;
  assert.equal((await run(args)).reason,'EXACT_INQUIRY_EVIDENCE_UNVERIFIED');
  assert.deepEqual(calls,['claim','read']);
 }
});

test('missing, spent or revoked exact claim never falls back to owner discovery',async()=>{
 for(const change of [{status:'SPENT'},{model_inquiry_authorized:false},{worker_run_id:owner}]){
  const {args,calls,lease}=exactRehearsal();
  Object.assign(lease,change);
  assert.equal((await run(args)).reason,'EXACT_ONE_USE_INQUIRY_LEASE_UNVERIFIED');
  assert.deepEqual(calls,['claim']);
 }
});

test('exact inquiry drops a decision when the material evidence changes during review',async()=>{
 const {args,calls,snapshot,answer}=exactRehearsal();
 args.review=async()=>{calls.push('review');snapshot.observations[1].observation='Batch sizes differed substantially.';return answer};
 assert.equal((await run(args)).reason,'INQUIRY_BASIS_CHANGED_DURING_REVIEW');
 assert.deepEqual(calls,['claim','read','review','read']);
});

test('tool-free gateway and exact worker record a defer without inventing another inquiry',async()=>{
 const {args,calls,snapshot}=exactRehearsal();
 snapshot.observations[1].observation='Both batches had equivalent costs and delivery outcomes.';
 const noAction={mode:'defer',reason:'The verified operational comparison gives no reason for another check.',
  next_step:'',evidence_ids:['evidence_2']};
 args.review=async input=>reviewExactEmployeeInquiry({...input,apiKey:'test',model:'gpt-4.1-mini',
  fetchImpl:async (url,request)=>{
   calls.push('review');
   const body=JSON.parse(request.body);
   assert.equal(body.store,false);
   assert.equal(body.tools,undefined);
   assert.equal(request.method,'POST');
   const data=JSON.parse(body.input[1].content);
   assert.deepEqual(data.evidence.map(row=>row.id),['objective','evidence_1','evidence_2']);
   assert.equal(data.evidence[0].owner_id,undefined);
   return new Response(JSON.stringify({status:'completed',output_text:JSON.stringify(noAction),
    output:[{type:'message',content:[{type:'output_text',text:JSON.stringify(noAction)}]}]}));
  }});
 const result=await run(args);
 assert.equal(result.status,'EXACT_EMPLOYEE_INQUIRY_DEFERRED');
 assert.equal(result.decision.next_step,'');
 assert.deepEqual(calls,['claim','read','review','read','record']);
});

test('uncited or broadened model advice cannot be recorded; an unconfirmed write is not a success',async()=>{
 const invalid=exactRehearsal();
 invalid.answer.evidence_ids=['objective','another_obligation'];
 assert.equal((await run(invalid.args)).reason,'ADVISORY_RESULT_NOT_EVIDENCE_BOUND');
 assert.ok(!invalid.calls.includes('record'));
 const uncertain=exactRehearsal();
 let writes=0;
 uncertain.args.recordExact=async()=>{writes++;throw Error('lost response')};
 assert.equal((await run(uncertain.args)).reason,'EXACT_INQUIRY_RESULT_UNCONFIRMED_NO_REPLAY');
 assert.equal(writes,1);
});

const nextRun='66666666-7777-4888-8999-000000000000';

async function simulateInterruptedWrite(){
 const first=exactRehearsal();
 let ledger=null;
 first.args.recordExact=async input=>{
  assert.equal(ledger,null);
  ledger=JSON.stringify({...input,...noEffects,status:'EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED',
   mode:input.decision.mode,receipt_sha256:proof});
  throw Error('reply interrupted after commit');
 };
 assert.equal((await run(first.args)).reason,'EXACT_INQUIRY_RESULT_UNCONFIRMED_NO_REPLAY');
 const saved=JSON.parse(ledger);
 const second=exactRehearsal();
 second.args.scope={...signedScope,worker_run_id:nextRun};
 const readback={...second.args.scope,...noEffects,status:'EXACT_EMPLOYEE_INQUIRY_LEDGER_READBACK',
  model_inquiry_authorized:false,recorded_receipt:saved};
 second.args.claimExact=async scope=>{
  second.calls.push('claim');
  assert.deepEqual(scope,second.args.scope);
  return readback;
 };
 for(const key of ['readExact','review','recordExact'])second.args[key]=async()=>{
  second.calls.push(key);
  throw Error('recovery must not repeat work');
 };
 return {first,second,readback,ledger};
}

test('a different worker recovers an interrupted write from the exact existing receipt',async()=>{
 const {first,second,ledger}=await simulateInterruptedWrite();
 const result=await run(second.args);
 assert.deepEqual(first.calls,['claim','read','review','read']);
 assert.deepEqual(second.calls,['claim']);
 assert.equal(result.status,'EXACT_EMPLOYEE_INQUIRY_PROPOSED');
 assert.equal(result.recovered_from_ledger,true);
 assert.equal(result.receipt_sha256,JSON.parse(ledger).receipt_sha256);
 assert.deepEqual(result.decision,JSON.parse(ledger).decision);
 assert.equal(result.execution_authorized,false);
});

test('recovery rejects another event, stale evidence, altered decisions and unscoped envelopes without retrying',async()=>{
 for(const mutate of [
  r=>{r.recorded_receipt.event_id=nextRun},
  r=>{r.recorded_receipt.continuity_revision++},
  r=>{r.recorded_receipt.source_receipt_sha256=proof},
  r=>{r.recorded_receipt.decision.reason='Edited after the original write.'},
  r=>{r.recorded_receipt.execution_authorized=true},
  r=>{r.worker_run_id=signedScope.worker_run_id},
  r=>{r.model_inquiry_authorized=true}
 ]){
  const {second,readback}=await simulateInterruptedWrite();
  mutate(readback);
  assert.equal((await run(second.args)).reason,'EXACT_INQUIRY_LEDGER_READBACK_UNVERIFIED');
  assert.deepEqual(second.calls,['claim']);
 }
});

test('a disappearing proof gap reaches the bounded OpenAI request without becoming a success or a command',async()=>{
 const {args,calls,snapshot}=exactRehearsal();
 snapshot.observations[0].observation=JSON.stringify({
  kind:'CURRENT_INDEPENDENT_QUALIFIER_OBSERVATION',source:signedScope.source_ref,
  current_qualifier_receipt:'sha256:'+'c'.repeat(64),observed_at:'2026-12-16T16:00:00Z',
  unsatisfied_gates:[],original_final_receipt_verified:false,
  expected_acceptance_contract_sha256:'sha256:'+'d'.repeat(64)
 });
 snapshot.observations[1].observation=JSON.stringify({
  kind:'PAST_SUBSCRIBED_QUALIFIER_EVIDENCE',source:signedScope.source_ref,
  continuity_revision:signedScope.continuity_revision,subscribed_receipt:signedScope.source_receipt_sha256,
  unresolved_gates:['SOURCE_PROOF_GAP'],proves_job_failed:false,proves_job_completed:false
 });
 args.review=async input=>reviewExactEmployeeInquiry({...input,apiKey:'test',model:'gpt-4.1-mini',
  fetchImpl:async (_url,request)=>{
   calls.push('review');
   const data=JSON.parse(JSON.parse(request.body).input[1].content);
   const view=data.universe_ppf;
   assert.deepEqual(view.present.proof_change.no_longer_reported,['SOURCE_PROOF_GAP']);
   assert.equal(view.present.proof_change.outcome_verified,false);
   assert.equal(view.present.proof_change.cause_established,false);
   assert.equal(view.future.exact_acceptance_outcome_verified,false);
   assert.equal(view.execution_authorized,false);
   const answer={mode:'defer',reason:'No additional read is justified by a changed report alone.',
    next_step:'',evidence_ids:['evidence_1','evidence_2']};
   return new Response(JSON.stringify({status:'completed',
    output:[{type:'message',content:[{type:'output_text',text:JSON.stringify(answer)}]}]}));
  }});
 const result=await run(args);
 assert.equal(result.status,'EXACT_EMPLOYEE_INQUIRY_DEFERRED');
 assert.equal(result.independently_verified,false);
 assert.equal(result.execution_authorized,false);
 assert.deepEqual(calls,['claim','read','review','read','record']);
});
