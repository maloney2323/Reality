import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindExternalUniverseEvidenceQueue} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-calendar-evidence-queue-binding-v1.js';

const uuid=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const at='2026-03-02T00:00:00.000Z';
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:uuid(1),owner_id:uuid(2),
 source_ref:'provider:google-calendar:'+'a'.repeat(64),evidence_receipt_sha256:sha('b')};
const common={...delivery,read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false,claim_id:uuid(3)};

test('queue binds an external observation to existing reasoning and recovers its exact saved advisory',async()=>{
 const calls=[];
 let receipt;
 const queue={handleNodeCallback:fn=>fn};
 const review=async input=>{
  assert.equal(input.standalone,true);
  assert.equal(input.evidence.length,1);
  assert.match(input.evidence[0].observation,/Installation moved/);
  assert.equal('objective' in input,false);
  calls.push('review');
  return {mode:'defer',reason:'The move is recorded, and the evidence does not establish further work.',
   next_step:'',evidence_ids:['evidence_1']};
 };
 const invokeLedger=async(phase,request)=>{
  calls.push(phase);
  assert.equal(request.owner_id,delivery.owner_id);
  assert.equal(request.evidence_receipt_sha256,delivery.evidence_receipt_sha256);
  if(phase==='claim')return receipt??{...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
   scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
  assert.equal(request.claim_id,common.claim_id);
  if(phase==='read')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
   observations:[{owner_id:delivery.owner_id,source_ref:delivery.source_ref,
    source_read_authorized:true,observation_receipt_sha256:delivery.evidence_receipt_sha256,
    evidence_basis_sha256:sha('c'),known_at:at,effective_at:'2026-03-03T14:00:00.000Z',observation:'Installation moved to Tuesday.'}]};
  const expected='sha256:'+createHash('sha256').update(request.decision_text).digest('hex');
  assert.equal(request.decision_sha256,expected);
  receipt={...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
   basis_sha256:request.basis_sha256,decision_sha256:expected,decision_receipt_sha256:sha('d'),
   decision:JSON.parse(request.decision_text)};
  return receipt;
 };
 const handler=bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,now:()=>Date.parse(at)});
 assert.equal((await handler(delivery,{topicName:'wrong'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 const result=await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(result.execution_authorized,false);
 assert.equal(result.recovered,false);
 assert.equal((await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).recovered,true);
 assert.deepEqual(calls,['claim','read','review','read','record','claim']);
});
