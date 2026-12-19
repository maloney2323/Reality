import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindIndependentExternalOutcomeReadback} from '../src/reality-independent-external-outcome-readback-v1.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const hash=c=>'sha256:'+c.repeat(64);
const owner_id=id(1), verifyAt='2026-02-01T10:00:00Z', laterAt='2026-02-02T10:00:00Z';
const o={owner_id,observation_id:id(2),receipt_sha256:hash('a'),source_ref:'provider:warehouse:delivery',
 claim:'An earlier delivery was reported complete ahead of reconciliation.',known_at:'2026-02-01T09:00:00Z',
 source_read_authorized:true};
const exact={owner_id,target_observation_id:o.observation_id,target_receipt_sha256:o.receipt_sha256};
const readOnly={read_only:true,execution_authorized:false};
const target={...exact,...readOnly,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
 target_source_ref:o.source_ref,target_source_system:'warehouse',target_known_at:o.known_at,
 target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(o.claim)).digest('hex')};
const admitted={...exact,...readOnly,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
 source_read_authorized:true,source_system:'auditor',source_ref:'provider:auditor:delivery',
 source_grant_id:id(3),target_claim_sha256:target.target_claim_sha256,expires_at:'2026-03-01T00:00:00Z'};
const wake={owner_id,kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:id(4),
 source_ref:'provider:operations:maintenance',evidence_receipt_sha256:hash('b')};
const base={...wake,...readOnly,installation_authorized:false,external_actions_authorized:false,
 production_changed:false,claim_id:id(5)};

test('exact independent contradiction flows into an unfamiliar later inquiry, not a transferable rule',async()=>{
 let stored, providerReads=0, writes=0;
 const verify=bindIndependentExternalOutcomeReadback({
  ledger:{async query(_,args){
   assert.deepEqual(args,[owner_id,o.observation_id,o.receipt_sha256]);return {rows:[{value:target}]};
  }},now:()=>Date.parse(verifyAt),readCurrentAllowance:async()=>admitted,
  readPriorOutcome:async()=>stored?{...admitted,status:'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   verification_id:stored.verification_id,receipt_sha256:stored.receipt_sha256}:
   {...admitted,status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'},
  sourceReaders:new Map([['auditor',async scope=>{
   providerReads++;
   return {...scope,...readOnly,schema:'reality-independent-outcome-source-readback-v1',source_read_authorized:true,
    verified_at:verifyAt,outcome_check:'CONTRADICTS',source_receipt_sha256:hash('c')};
  }]]),
  async recordUnderAllowance({proof,allowance}){
   writes++;assert.equal(allowance,admitted);
   stored={...proof,schema:'reality-independent-external-outcome-readback-v1',standing:'CURRENT_VERIFIED',
    disposition:'DISPROVEN',verification_id:id(6),receipt_sha256:hash('d'),known_at:verifyAt};
   return {receipt:stored};
  }
 });
 const receipt=await verify(exact);
 assert.equal(receipt.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 assert.equal((await verify(exact)).recovered,true);
 assert.equal(providerReads,1);assert.equal(writes,1);
 for(const scenario of ['current','withheld','withdrawn-before-save']){
  let reads=0,advice=0,judgments=0;
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:cb=>cb},now:()=>Date.parse(laterAt),
   async invokeLedger(phase,request){
    if(phase==='claim')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
    if(phase==='read'){
     reads++;
     return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[{owner_id,source_ref:wake.source_ref,observation_receipt_sha256:wake.evidence_receipt_sha256,
       evidence_basis_sha256:hash('e'),known_at:laterAt,source_read_authorized:true,
       observation:'Maintenance was reported complete; the test result is not available.'}],
      external_experiences:scenario==='withheld'||(scenario==='withdrawn-before-save'&&reads>1)?[]:
       [{observation:o,verification:stored}]};
    }
    assert.equal(phase,'record');advice++;
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,
     decision_receipt_sha256:hash('f'),decision:JSON.parse(request.decision_text)};
   },async review({evidence}){
    judgments++;
    assert.equal(evidence.length,scenario==='withheld'?1:2);
    if(scenario!=='withheld'){
     const prior=JSON.parse(evidence[1].observation);
     assert.equal(prior.verification_receipt_sha256,receipt.receipt_sha256);
     assert.equal(prior.disposition,'DISPROVEN');
     assert.equal(prior.current_applicability_verified,false);
     assert.equal(prior.causal_explanation_verified,false);
     assert.equal(prior.execution_authorized,false);
    }
    // This fixture qualifies the evidence handoff, not model effectiveness.
    return {mode:'defer',reason:'Completion remains unverified.',next_step:'',evidence_ids:['evidence_1']};
   }});
  const result=await handler(wake,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  assert.equal(result.status,scenario==='withdrawn-before-save'?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal(judgments,1);
  assert.equal(advice,scenario==='withdrawn-before-save'?0:1);
  assert.equal(result.execution_authorized,false);
 }
});
