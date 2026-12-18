import test from 'node:test';
import assert from 'node:assert/strict';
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
