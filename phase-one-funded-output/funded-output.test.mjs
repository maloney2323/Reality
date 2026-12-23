import test from 'node:test';
import assert from 'node:assert/strict';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {bindFundedWorkAdaptive} from './bind-funded-work-adaptive.mjs';

const moduleUrl=process.env.REALITY_PPF_TEST_TRIGGER?
 pathToFileURL(resolve(process.env.REALITY_PPF_TEST_TRIGGER)):
 new URL('../../../src/reality-governed-auto-trigger-v1.0.js',import.meta.url);
const {stimulateStandaloneUniverse}=await import(moduleUrl.href);
const h=c=>'sha256:'+c.repeat(64);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const at=Date.parse('2026-12-23T05:36:20Z');
const scope={owner_id:id(1),trial_id:id(2),deployment_id:'dpl_TestAdaptiveFixture',approval_receipt_sha256:h('a'),capability:'b'.repeat(64)};
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:scope.owner_id,event_id:id(3),
 source_ref:'provider:reality-employee-work:'+'a'.repeat(64),evidence_receipt_sha256:h('b')};
const base={...delivery,claim_id:id(4),read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false};
const member={status:'EXACT_FUNDED_WORK_MEMBER_CONTINUATION',owner_id:scope.owner_id,event_id:delivery.event_id,
 trial_id:scope.trial_id,evidence_receipt_sha256:delivery.evidence_receipt_sha256,snapshot_sha256:h('c'),claim_id:base.claim_id,
 collective_questions:[{question:'Did the source change?'}],expires_at:new Date(at+50000).toISOString(),
 read_only:true,new_source_access_authorized:false,independently_verified:false,execution_authorized:false};
const option={id:'read_1',owner_id:scope.owner_id,source_ref:delivery.source_ref,read_only:true,exact_read_authorized:true,
 basis_sha256:h('d'),description:'Current exact source revision',max_cost_units:1};
function fixture({choose,withdrawAfterRead=false,unscoped=false,discoveryOnly=false,nativeRecovery=false,loseVerifierWake=false}={}){
 let receipt, selected, fresh=0, revised=0, staged=0, requested=0;
 const row=(r,obs,stamp,proof)=>({owner_id:scope.owner_id,source_ref:delivery.source_ref,source_read_authorized:true,
  observation_receipt_sha256:r,evidence_basis_sha256:proof,known_at:new Date(stamp).toISOString(),observation:obs});
 const run=bindFundedWorkAdaptive({
  stimulate:stimulateStandaloneUniverse,discoveryOnly,apiKey:'test-only',now:()=>at,
  invokePermit:()=>assert.fail('No model I/O in this real-trigger rehearsal'),
  fetchImpl:()=>assert.fail('No network in this real-trigger rehearsal'),
  readFundedClaim:async()=>unscoped?null:nativeRecovery&&receipt?{status:'FUNDED_DISCOVERY_RECOVERED',receipt}:member,
  ledgerPorts:async()=>({
   claimExact:async()=>receipt??{...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
    model_inquiry_authorized:true,follow_up_model_reserved:true},
   readExact:async req=>{
    const snapshot={...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[row(delivery.evidence_receipt_sha256,'Archived issue requires revalidation.',at-5000,h('c'))],
     authorized_read_options:[option]};
    if(!req.evidence_option_id)return snapshot;
    assert.equal(req.evidence_option_sha256,option.basis_sha256);
    if(!selected)return {...base,status:'UNIVERSE_FRESH_READ_REQUIRED'};
    if(withdrawAfterRead)return null;
    return {...snapshot,selected_option_id:option.id,selected_option_sha256:option.basis_sha256,selected_observation:selected};
   },
   readFreshEvidence:async req=>{
    assert.equal(req.evidence_option_id,option.id);fresh++;
    selected=row(h('e'),'Current exact record says the issue is already closed.',at-100,h('f'));
    return h('e');
   },
   admitReasoning:async()=>true,
   recordExact:async req=>(receipt={...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:req.basis_sha256,decision_receipt_sha256:h('9'),decision_sha256:req.decision_sha256,decision:req.decision})
  }),
  selectExisting:async ctx=>{assert.equal(ctx.options[0].id,option.id);return {choice:choose?'read_1':'none'};},
  reviewExisting:async ctx=>{
   revised++;assert.equal(ctx.evidence.length,choose?2:1);
   if(choose)assert.match(ctx.evidence[1].observation,/already closed/);
   return {mode:'defer',reason:'No additional work is justified by this evidence.',next_step:'',
    evidence_ids:[choose?'evidence_2':'evidence_1'],findings:[]};
  },
  reviewDraftExisting:async()=>({status:'RETAIN'}),
  stagePreShiftTarget:discoveryOnly?undefined:async input=>{
   staged++;assert.deepEqual(input,{owner_id:scope.owner_id,event_id:delivery.event_id});
   return choose?{status:'EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED',event_id:delivery.event_id,
    target_event_id:id(7),target_evidence_receipt_sha256:h('7'),verification_pending:true,
    independently_qualified:false,execution_authorized:false}:null;
  },
  requestExistingIndependentReview:discoveryOnly?undefined:async notice=>{requested++;assert.deepEqual(notice,{
   owner_id:scope.owner_id,original_event_id:delivery.event_id,target_observation_id:id(7),target_receipt_sha256:h('7')});
   if(loseVerifierWake&&requested===1)throw Error('VERIFIER_WAKE_UNCONFIRMED');
   return loseVerifierWake?{status:'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED',
    target_observation_id:id(7),target_receipt_sha256:h('7'),execution_authorized:false}:null;}
 });
 return {run:()=>run({scope,delivery}),counts:()=>({fresh,revised,staged,requested})};
}
test('existing trigger acquires only the selected exact read, revises and hands off pending verification',async()=>{
 const f=fixture({choose:true});const result=await f.run();
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(result.independent_verification,'WAITING_FOR_SEPARATE_SOURCE');
 assert.equal(result.independently_verified,false);
 assert.deepEqual(f.counts(),{fresh:1,revised:1,staged:1,requested:1});
 assert.equal((await f.run()).recovered,true);
 assert.equal(f.counts().fresh,1);assert.equal(f.counts().revised,1);
});
test('existing trigger may abstain; a missing grant or withdrawn read never hands work to the verifier',async()=>{
 const f=fixture({choose:false});assert.equal((await f.run()).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(f.counts(),{fresh:0,revised:1,staged:1,requested:0});
 const blocked=fixture({choose:true,withdrawAfterRead:true});
 assert.equal((await blocked.run()).status,'UNIVERSE_WAKE_BASIS_CHANGED');
 assert.deepEqual(blocked.counts(),{fresh:1,revised:0,staged:0,requested:0});
 const no=fixture({choose:true,unscoped:true});assert.equal((await no.run()).status,'FUNDED_WORK_QUESTION_NOT_ADMITTED');
 assert.deepEqual(no.counts(),{fresh:0,revised:0,staged:0,requested:0});
});

test('discovery records a revised advisory without Work, shifts or verifier configuration',async()=>{
 const f=fixture({choose:true,discoveryOnly:true});
 const result=await f.run();
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(result.independently_verified,false);
 assert.equal(result.execution_authorized,false);
 assert.deepEqual(f.counts(),{fresh:1,revised:1,staged:0,requested:0});
 assert.equal((await f.run()).recovered,true);
 assert.deepEqual(f.counts(),{fresh:1,revised:1,staged:0,requested:0});
});


test('native saved-receipt replays only failed verification delivery, not reasoning',async()=>{
 const f=fixture({choose:true,nativeRecovery:true,loseVerifierWake:true});
 await assert.rejects(f.run(),/VERIFIER_WAKE_UNCONFIRMED/);
 const recovered=await f.run();
 assert.equal(recovered.recovered,true);
 assert.equal(recovered.independent_verification,'PENDING_RESULT');
 assert.equal(recovered.independently_verified,false);
 assert.equal(recovered.execution_authorized,false);
 assert.deepEqual(f.counts(),{fresh:1,revised:1,staged:2,requested:2});
});

test('native receipt retries the separate verifier wake without repeating paid reasoning',async()=>{
 const f=fixture({choose:true,nativeRecovery:true,loseVerifierWake:true});
 await assert.rejects(f.run(),/VERIFIER_WAKE_UNCONFIRMED/);
 const next=await f.run();
 assert.equal(next.recovered,true);
 assert.equal(next.independent_verification,'PENDING_RESULT');
 assert.equal(next.independently_verified,false);
 assert.deepEqual(f.counts(),{fresh:1,revised:1,staged:2,requested:2});
});

