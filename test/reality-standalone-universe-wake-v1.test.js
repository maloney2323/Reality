import test from 'node:test';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {stimulateStandaloneUniverse} from '../src/reality-governed-auto-trigger-v1.0.js';
import {reviewExactEmployeeInquiry} from '../src/reality-model-gateway-v0.1.js';
function modelInquiryOutput({mode,next_step,check_basis,findings,...data}){
 return {...data,materiality:{significance:findings.length?'SUPPORTED_OPERATIONAL_IMPLICATION':'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings},
  check_basis:{...check_basis,mode,next_step}};
}


const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const event='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const claim='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const source='provider:inventory:a17';
const sha=c=>'sha256:'+c.repeat(64);
const when='2026-12-16T13:00:00.000Z';
const flags={read_only:true,execution_authorized:false,external_actions_authorized:false,
 installation_authorized:false,production_changed:false};
const identity={event_id:event,owner_id:owner,kind:'EXTERNAL_BUSINESS_OBSERVATION',
 source_ref:source,evidence_receipt_sha256:sha('a')};
function fixture(){
 let receipt=null,reads=0,calls=0;
 return {
  args:{
   delivery:identity,now:()=>Date.parse(when)+10_000,
   async claimExact(s){
    assert.deepEqual(s,identity);
    return receipt??{...s,...flags,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     claim_id:claim,scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
   },
   async readExact(s){
    reads++;
    return {...s,...flags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[
      {owner_id:owner,source_read_authorized:true,source_ref:source,observation_receipt_sha256:sha('a'),evidence_basis_sha256:sha('1'),
       known_at:when,observation:'Count received: 8.'},
      {owner_id:owner,source_read_authorized:true,source_ref:'provider:receiving:day4',
       observation_receipt_sha256:sha('b'),evidence_basis_sha256:sha('2'),known_at:when,observation:'Delivery manifest: 10.'}
     ]};
   },
   async review({evidence,standalone,universePPF}){
    calls++;
    assert.equal(standalone,true);
    assert.equal(universePPF.course_comparison.existing_objective_required,false);
    assert.equal(evidence.length,2);
    assert.equal(JSON.parse(evidence[1].observation).source_ref,'provider:receiving:day4');
    return {mode:'defer',next_step:'',reason:'Only a difference in these records is established.',
     evidence_ids:['evidence_1','evidence_2']};
   },
   async recordExact(s){
    return receipt={...s,...flags,model_inquiry_authorized:false,
     status:'UNIVERSE_WAKE_DECISION_RECORDED',decision_receipt_sha256:sha('f')};
   }
  },
  counts:()=>({reads,calls})
 };
}
test('ordinary observation requests objective-free judgment and recovers the exact receipt without replay',async()=>{
 const f=fixture();
 const a=await stimulateStandaloneUniverse(f.args);
 assert.equal(a.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(a.execution_authorized,false);
 assert.equal(a.recovered,false);
 const b=await stimulateStandaloneUniverse(f.args);
 assert.equal(b.recovered,true);
 assert.equal(a.decision_receipt_sha256,b.decision_receipt_sha256);
 assert.deepEqual(f.counts(),{reads:2,calls:1});
});
test('grant refusal, forged delivery fields and another owner never reach judgment',async()=>{
 const f=fixture();
 const bad=await stimulateStandaloneUniverse({...f.args,delivery:{...identity,significance:true}});
 assert.equal(bad.status,'UNIVERSE_WAKE_SCOPE_UNVERIFIED');
 const denied=await stimulateStandaloneUniverse({...f.args,claimExact:async()=>({...identity,...flags,model_inquiry_authorized:false})});
 assert.equal(denied.status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 const other=await stimulateStandaloneUniverse({...f.args,readExact:async scope=>{
  const r=await f.args.readExact(scope);r.observations[1].owner_id=event;return r;
 }});
 assert.equal(other.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 assert.equal(f.counts().calls,0);
});
test('a changed second source prevents the previously grounded decision from recording',async()=>{
 const f=fixture();
 let count=0;
 const r=await stimulateStandaloneUniverse({...f.args,readExact:async scope=>{
  const v=await f.args.readExact(scope);
  if(++count===2)v.observations[1].observation_receipt_sha256=sha('d');
  return v;
 },recordExact:async()=>assert.fail('stale decision reached recording')});
 assert.equal(r.status,'UNIVERSE_WAKE_BASIS_CHANGED');
});
test('external changes can reconsider a same-owner advisory without importing old citations or authority',async()=>{
 const f=fixture();
 const prior={owner_id:owner,source_ref:source,read_only:true,execution_authorized:false,
  independently_verified:false,anchor_receipt_sha256:sha('c'),decision_receipt_sha256:sha('d'),
  known_at:'2026-12-15T12:00:00Z',findings:[{kind:'CONDITIONAL_POSSIBILITY',
   finding:'The earlier quantity may suffice.',reconsider_if:'An updated count changes availability.',
   evidence_ids:['evidence_1']}]};
 let rec;
 const opts={...f.args,async readExact(s){
  const saved=await f.args.readExact(s);
  // The earlier raw observation can still be in the history window.
  return {...saved,observations:[saved.observations[0],{...saved.observations[1],
   source_ref:source,known_at:'2026-12-15T10:00:00Z',
   observation_receipt_sha256:prior.anchor_receipt_sha256}],prior_findings:prior};
 },
  async review({evidence,universePPF}){
   const saved=JSON.parse(evidence[2].observation);
   assert.equal(saved.kind,'PRIOR_ADVISORY_FINDINGS_NOT_VERIFIED');
   assert.equal(saved.prior_anchor_receipt_sha256,sha('c'));
   assert.equal(saved.current_applicability_verified,false);
   assert.equal(saved.findings[0].evidence_ids,undefined);
   assert.deepEqual(universePPF.evidence_horizons.past.known_before_anchor,['evidence_2','evidence_3']);
   const comparison=universePPF.present.temporal_relation;
   assert.equal(comparison.status,'SOURCE_EVIDENCE_CHANGED');
   assert.equal(comparison.past.proof_ref,sha('2'));
   assert.equal(comparison.future.reconsider_source_dependent_conclusions,true);
   assert.equal(comparison.change_cause_verified,false);
   return {mode:'defer',reason:'The earlier estimate is not a verified count.',next_step:'',evidence_ids:['evidence_1']};
  },async recordExact(s){rec=s;return f.args.recordExact(s);}};
 assert.equal((await stimulateStandaloneUniverse(opts)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(rec.prior_advisory_receipt_sha256,sha('d'));
 const x=fixture();
 for(const bad of [{owner_id:event},{source_ref:'provider:other'},{independently_verified:true},
  {anchor_receipt_sha256:sha('a')},{known_at:when}]){
   const result=await stimulateStandaloneUniverse({...opts,claimExact:x.args.claimExact,
    readExact:async s=>({...await x.args.readExact(s),prior_findings:{...prior,...bad}}),
    review:async()=>assert.fail('unscoped prior reached reasoning')});
   assert.equal(result.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 }
 let reads=0;
 const changed=await stimulateStandaloneUniverse({...opts,claimExact:x.args.claimExact,async readExact(s){
  return {...await opts.readExact(s),prior_findings:{...prior,decision_receipt_sha256:++reads===1?sha('d'):sha('e')}};
 },recordExact:async()=>assert.fail('changed history reached recording')});
 assert.equal(changed.status,'UNIVERSE_WAKE_BASIS_CHANGED');
});

test('no supplied objective is required only in standalone gateway mode',async()=>{
 const evidence=[{id:'evidence_1',observation:'Ordinary observation'}];
 const fetchImpl=async()=>{throw Error('no transport expected for malformed model request')};
 assert.equal(await reviewExactEmployeeInquiry({evidence,fetchImpl}),null);
 assert.equal(await reviewExactEmployeeInquiry({evidence:[
  {id:'objective',observation:'not a standalone input'},...evidence
 ],standalone:true,fetchImpl}),null);
});

function experience(disposition='DISPROVEN'){
 const claim='The recipient accepted the prior delivery.';
 const target_claim_sha256='sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex');
 const observation={
  owner_id:owner,observation_id:'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  source_ref:'provider:carrier:historic',receipt_sha256:sha('5'),known_at:'2026-12-15T01:00:00Z',
  source_read_authorized:true,claim
 };
 const verification={
  owner_id:owner,verification_id:'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',source_ref:'provider:recipient:historic',
  receipt_sha256:sha('6'),verified_at:'2026-12-15T02:00:00Z',target_observation_id:observation.observation_id,
  target_receipt_sha256:observation.receipt_sha256,target_claim_sha256,source_read_authorized:true,
  schema:'reality-independent-external-outcome-readback-v1',read_only:true,execution_authorized:false,
  standing:'CURRENT_VERIFIED',disposition
 };
 return {observation,verification};
}
test('historical external verification is available in the same objective-free inquiry, not as present truth',async()=>{
 for(const disposition of ['CONFIRMED','DISPROVEN']){
  const f=fixture(),item=experience(disposition);
  const r=await stimulateStandaloneUniverse({...f.args,async readExact(scope){
   return {...await f.args.readExact(scope),external_experiences:[item]};
  },async review({evidence}){
   const prior=JSON.parse(evidence[2].observation);
   assert.equal(prior.disposition,disposition);
   assert.equal(prior.current_applicability_verified,false);
   assert.equal(prior.causal_explanation_verified,false);
   assert.equal(prior.verification_receipt_sha256,item.verification.receipt_sha256);
   return {mode:'defer',next_step:'',reason:'The earlier recipient record does not settle this delivery.',
    evidence_ids:['evidence_1','evidence_3']};
  }});
  assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 }
});
test('unscoped, circular, modified or not-yet-known verification never enters model context',async()=>{
 for(const mutate of [
  item=>{item.verification.owner_id=event;},
  item=>{item.verification.source_ref=item.observation.source_ref;},
  item=>{item.observation.claim='A different claim';},
  item=>{item.verification.verified_at='2026-12-16T14:00:00Z';},
  item=>{item.verification.source_read_authorized=false;},
  item=>{item.verification.standing='SUPERSEDED';}
 ]){
  const f=fixture(),item=experience();
  mutate(item);
  const r=await stimulateStandaloneUniverse({...f.args,async readExact(scope){
   return {...await f.args.readExact(scope),external_experiences:[item]};
  },review:async()=>assert.fail('unqualified history reached the model')});
  assert.equal(r.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 }
});
test('an independently verified late correction revises present understanding without rewriting what was known',async()=>{
 const old=fixture(),item=experience('DISPROVEN');
 item.verification.verified_at='2026-12-16T13:00:01Z';
 item.verification.known_at='2026-12-16T13:00:02Z';
 const held=await stimulateStandaloneUniverse({...old.args,async readExact(scope){
  return {...await old.args.readExact(scope),external_experiences:[item]};
 },review:async()=>assert.fail('the older inquiry must not see a later independent verdict'),
 recordExact:async()=>assert.fail('the old evidence basis must not be rewritten')});
 assert.equal(held.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 // A separately pinned observation made after the correction supplies a
 // new inquiry basis. The old one remains unavailable for this verdict.
 const next=fixture(),nextEvent='dddddddd-dddd-4ddd-8ddd-ddddddddddda';
 const nextReceipt=sha('9'),nextKnown='2026-12-16T13:00:03.000Z';
 const newIdentity={...identity,event_id:nextEvent,evidence_receipt_sha256:nextReceipt};
 let reviewed=false;
 const result=await stimulateStandaloneUniverse({...next.args,delivery:newIdentity,
  async claimExact(scope){
   assert.deepEqual(scope,newIdentity);
   return {...scope,...flags,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',claim_id:claim,
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
  },async readExact(scope){
   const snapshot=await next.args.readExact(scope);
   return {...snapshot,observations:[{...snapshot.observations[0],known_at:nextKnown,
    observation_receipt_sha256:nextReceipt},snapshot.observations[1]],external_experiences:[item]};
  },async review({evidence,universePPF}){
   reviewed=true;
   const historical=JSON.parse(evidence[2].observation);
   assert.equal(historical.known_at,'2026-12-15T01:00:00Z');
   assert.equal(historical.verified_at,item.verification.verified_at);
   assert.equal(historical.verification_known_at,item.verification.known_at);
   assert.equal(historical.causal_explanation_verified,false);
   assert.equal(historical.current_applicability_verified,false);
   const horizon=universePPF.evidence_horizons;
   assert.ok(horizon.past.known_before_anchor.includes('evidence_3'));
   assert.deepEqual(horizon.past.independently_checked_outcomes,[{
    id:'evidence_3',disposition:'DISPROVEN',verified_at:item.verification.verified_at,
    verification_known_at:item.verification.known_at
   }]);
   assert.deepEqual(horizon.present.independent_checks_after_anchor,[]);
   return {mode:'defer',next_step:'',reason:'The independent correction disproves the earlier claim, not the current delivery.',
    evidence_ids:['evidence_1','evidence_3']};
  }});
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(reviewed,true);
});

test('a withdrawn prior verification changes the record basis without overwriting history',async()=>{
 const f=fixture(),item=experience();
 let readCount=0;
 const r=await stimulateStandaloneUniverse({...f.args,async readExact(scope){
  const snapshot=await f.args.readExact(scope);
  return {...snapshot,external_experiences:++readCount===1?[item]:[]};
 },async review(){
  return {mode:'defer',next_step:'',reason:'The historical failure is not proof of current failure.',
   evidence_ids:['evidence_1','evidence_3']};
 },recordExact:async()=>assert.fail('outdated experience reached commit')});
 assert.equal(r.status,'UNIVERSE_WAKE_BASIS_CHANGED');
 assert.equal(item.verification.standing,'CURRENT_VERIFIED');
});

function adaptiveFixture({reserved=true,choice='read_2',stale=false}={}){
 const f=fixture();
 const chosen=[];
 const options=['carrier status','recipient log'].map((description,i)=>({
  owner_id:owner,id:'read_'+(i+1),description,max_cost_units:i+1,
  source_ref:'provider:inventory:option'+(i+1),basis_sha256:sha(String(i+7)),
  read_only:true,exact_read_authorized:true
 }));
 return {chosen,args:{...f.args,
  async claimExact(scope){return {...await f.args.claimExact(scope),follow_up_model_reserved:reserved};},
  async readExact(scope){
   const {evidence_option_id,evidence_option_sha256,...base}=scope;
   const r={...await f.args.readExact(base),authorized_read_options:options};
   if(!evidence_option_id)return r;
   chosen.push(evidence_option_id);
   const exact=options.find(item=>item.id===evidence_option_id);
   assert.equal(evidence_option_sha256,exact.basis_sha256);
   return {...r,selected_option_id:exact.id,selected_option_sha256:exact.basis_sha256,
    selected_observation:{owner_id:owner,source_ref:exact.source_ref,source_read_authorized:true,
     observation_receipt_sha256:stale&&chosen.length===2?sha('d'):sha('e'),evidence_basis_sha256:sha('3'),
     known_at:when,observation:'Recipient confirmed eight units as the consignment total.'}};
  },
  async selectEvidence({evidence,options,universePPF}){
   assert.equal(evidence.length,2);
    assert.equal(universePPF.anchor_id,"evidence_1");
   assert.deepEqual(options.map(({id,max_cost_units})=>[id,max_cost_units]),[['read_1',1],['read_2',2]]);
   assert.ok(options.every(o=>!Object.hasOwn(o,'source_ref')));
   return {choice};
  },
  async review({evidence}){
   if(chosen.length){
    assert.match(evidence[2].observation,/consignment total/);
    return {mode:'defer',next_step:'',reason:'The additional evidence resolves the count uncertainty.',
     evidence_ids:['evidence_1','evidence_3']};
   }
   return f.args.review({evidence,standalone:true,universePPF:{
    course_comparison:{existing_objective_required:false}
   }});
  }
 }};
}
test('Universe weighs two authorized reads, uses the exact selected receipt and rechecks it before recording',async()=>{
 const f=adaptiveFixture();
 const record=f.args.recordExact;
 const r=await stimulateStandaloneUniverse({...f.args,async recordExact(basis){
  assert.equal(basis.evidence_option_id,'read_2');
  assert.equal(basis.evidence_option_sha256,sha('8'));
  return record(basis);
 }});
 assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(f.chosen,['read_2','read_2']);
});
test('a new business observation can reconsider prior advice after an authorized read and independent correction',async()=>{
 const f=adaptiveFixture();
 const prior={owner_id:owner,source_ref:source,read_only:true,execution_authorized:false,
  independently_verified:false,anchor_receipt_sha256:sha('c'),decision_receipt_sha256:sha('d'),
  known_at:'2026-12-15T11:00:00Z',findings:[{kind:'CONDITIONAL_POSSIBILITY',
   finding:'The earlier shipment may have been accepted.',reconsider_if:'An independent recipient record contradicts the report.',
   evidence_ids:['evidence_1']}]};
 let modelCalls=0,stored;
 const args={...f.args,async readExact(scope){
  return {...await f.args.readExact(scope),prior_findings:prior,external_experiences:[experience('DISPROVEN')]};
 },async selectEvidence({evidence,options}){
  assert.deepEqual(evidence.map(e=>e.id),['evidence_1','evidence_2','evidence_3','evidence_4']);
  assert.equal(options.length,2);
  return {choice:'read_2'};
 },async review({evidence,standalone,universePPF}){
  modelCalls++;
  assert.equal(standalone,true);
  assert.equal(universePPF.course_comparison.existing_objective_required,false);
  assert.match(evidence[2].observation,/consignment total/);
  assert.equal(JSON.parse(evidence[3].observation).current_applicability_verified,false);
  assert.equal(JSON.parse(evidence[4].observation).disposition,'DISPROVEN');
  return {mode:'defer',next_step:'',reason:'The current exact read explains the count; the earlier acceptance claim was disproven.',
   evidence_ids:['evidence_1','evidence_3','evidence_5']};
 },async recordExact(s){
  stored=s;
  return f.args.recordExact(s);
 }};
 const first=await stimulateStandaloneUniverse(args);
 assert.equal(first.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(first.execution_authorized,false);
 assert.equal(stored.prior_advisory_receipt_sha256,sha('d'));
 assert.equal(stored.evidence_option_id,'read_2');
 const replay=await stimulateStandaloneUniverse(args);
 assert.equal(replay.recovered,true);
 assert.equal(replay.decision_receipt_sha256,first.decision_receipt_sha256);
 assert.equal(modelCalls,1);
 assert.deepEqual(f.chosen,['read_2','read_2']);
});

test('Universe stops without reading more when no option is worth it, or no model budget is reserved',async()=>{
 for(const config of [{choice:'none'},{reserved:false}]){
  const f=adaptiveFixture(config);
  const r=await stimulateStandaloneUniverse(f.args);
  assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.deepEqual(f.chosen,[]);
 }
});
test('a model cannot name a new endpoint; a stale selected read prevents recording',async()=>{
 const fabricated=adaptiveFixture({choice:'read_99'});
 assert.equal((await stimulateStandaloneUniverse(fabricated.args)).status,'UNIVERSE_FOLLOW_UP_CHOICE_UNVERIFIED');
 assert.deepEqual(fabricated.chosen,[]);
 const stale=adaptiveFixture({stale:true});
 assert.equal((await stimulateStandaloneUniverse({...stale.args,
  recordExact:async()=>assert.fail('stale selected evidence reached record')})).status,'UNIVERSE_WAKE_BASIS_CHANGED');
});

test('objective-free inquiry distinguishes past knowledge, late effective evidence, and reported future dates',async()=>{
 const f=fixture(),past=experience('CONFIRMED');
 past.verification.known_at='2026-12-15T02:00:01Z';
 const result=await stimulateStandaloneUniverse({...f.args,async readExact(scope){
  const r=await f.args.readExact(scope);
  r.observations[1].effective_at='2026-12-14T00:00:00.000Z';
  r.observations.push({...r.observations[1],source_ref:'provider:agreement:7',
   observation_receipt_sha256:sha('7'),effective_at:'2026-12-22T00:00:00.000Z',
   observation:'An agreement lists a future effective date.'});
  return {...r,external_experiences:[past]};
 },async review({universePPF}){
  const h=universePPF.evidence_horizons;
  assert.deepEqual(h.past.known_before_anchor,['evidence_4']);
  assert.deepEqual(h.past.earlier_effective_time,['evidence_2']);
  assert.deepEqual(h.past.independently_checked_outcomes,[{id:'evidence_4',disposition:'CONFIRMED',
   verified_at:'2026-12-15T02:00:00Z',verification_known_at:'2026-12-15T02:00:01Z'}]);
  assert.deepEqual(h.present.known_at_or_after_anchor,['evidence_1','evidence_2','evidence_3']);
  assert.deepEqual(h.present.effective_time_unknown,['evidence_1','evidence_4']);
  assert.deepEqual(h.future.future_effective_claims,['evidence_3']);
  assert.equal(h.future.possibilities_are_conditional,true);
  assert.equal(h.causation_established_by_this_index,false);
  return {mode:'defer',reason:'The earlier record does not establish the outcome of the later agreement.',
   next_step:'',evidence_ids:['evidence_2','evidence_3']};
 }});
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
});

test('time-only wakes use the same evidence horizons and do not equate silence with non-occurrence',async()=>{
 const f=fixture();
 const delivery={...identity,kind:'TEMPORAL_OBSERVATION',source_ref:'supabase:reality_chat_messages:'+claim};
 const result=await stimulateStandaloneUniverse({...f.args,delivery,
  async claimExact(s){return {...s,...flags,claim_id:claim,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
   scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};},
  async readExact(s){
   const temporal={source_id:claim,expectation_id:event,source_head_sha256:sha('1'),
    expectation_receipt_sha256:sha('2'),observation_receipt_sha256:sha('a'),source_current:true,
    due_at:'2026-12-16T12:00:00.000Z',known_at:when};
   return {...s,...flags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
    observations:[{owner_id:owner,source_read_authorized:true,source_ref:delivery.source_ref,
     observation_receipt_sha256:sha('a'),evidence_basis_sha256:sha('1'),known_at:when,temporal}],
    prior_findings:{source_ref:delivery.source_ref,decision_receipt_sha256:sha('d'),
     known_at:'2026-12-16T11:00:00.000Z',findings:[{kind:'CONDITIONAL_POSSIBILITY',
      finding:'A different route may be available.',reconsider_if:'A new report rules out that route.',
      evidence_ids:['evidence_1']}]}};
  },async review({universePPF,evidence}){
   const {present,evidence_horizons:h}=universePPF;
   const earlier=JSON.parse(evidence[1].observation);
   assert.equal(earlier.kind,'PRIOR_ADVISORY_FINDINGS_NOT_VERIFIED');
   assert.equal(earlier.current_applicability_verified,false);
   assert.equal(earlier.decision_receipt_sha256,sha('d'));
   assert.deepEqual(h.past.known_before_anchor,['evidence_2']);
   assert.equal(present.temporal_observation.actual_event_at,null);
   assert.equal(present.temporal_observation.non_occurrence_verified,false);
   assert.deepEqual(h.present.effective_time_unknown,['evidence_1','evidence_2']);
   assert.equal(h.missing_evidence_is_not_non_occurrence,true);
   return {mode:'defer',reason:'The expectation came due, but the outcome is unknown.',next_step:'',evidence_ids:['evidence_1']};
  }});
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
});

test('standalone findings are bound to the selected evidence, recoverable, and never authority',async()=>{
 const finding={kind:'CONDITIONAL_POSSIBILITY',finding:'An alternative may be viable if the second source confirms.',
  reconsider_if:'The independent record shows a different scope.',evidence_ids:['evidence_1','evidence_2']};
 const f=fixture();let recorded,calls=0;
 const args={...f.args,async review(){
  calls++;
  return {mode:'defer',reason:'No authorized comparison is currently available.',next_step:'',
   evidence_ids:['evidence_1'],findings:[finding]};
 },async recordExact(row){
  recorded=await f.args.recordExact(row);
  return recorded;
 }};
 assert.equal((await stimulateStandaloneUniverse(args)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(recorded.decision.findings,[finding]);
 assert.equal(recorded.execution_authorized,false);
 const replay=await stimulateStandaloneUniverse(args);
 assert.equal(replay.recovered,true);
 assert.equal(calls,1);
 for(const invalid of [{...finding,evidence_ids:['evidence_8']},{...finding,execution_authorized:true},
  {...finding,kind:'INDEPENDENTLY_PROVEN_CAUSE'}]){
  const x=fixture();
  const result=await stimulateStandaloneUniverse({...x.args,async review(){
   return {mode:'defer',reason:'Uncertainty remains.',next_step:'',evidence_ids:['evidence_1'],findings:[invalid]};
  },recordExact:async()=>assert.fail('invalid finding reached Ledger')});
  assert.equal(result.status,'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND');
 }
});

test('one Universe inquiry preserves all relevant directions as one evidence-linked assessment',async()=>{
 const f=fixture(),date='2026-12-12T13:00:00Z';
 const observations=[
  {text:'The west room is available this week; the lift inspection is not yet recorded.',known:when,actual:when},
  {text:'Last winter an accessible meeting moved when the lift was closed.',known:date,actual:date},
  {text:'The spring roster may include guests who need step-free access.',known:when,actual:'2027-03-20T13:00:00Z'}
 ];
 const cite=['evidence_1','evidence_2','evidence_3'];
 const modelAnswer={mode:'defer',reason:'Current access and future attendance are not confirmed.',next_step:'',evidence_ids:cite,findings:[
  {kind:'RELATIONSHIP_HYPOTHESIS',finding:'Room availability and accessibility are separate constraints.',
   reconsider_if:'The inspection or venue record resolves step-free access.',evidence_ids:cite,temporal_links:[
    {from:'PAST',to:'PRESENT',assessment:'The past move suggests verifying access separately from booking.',evidence_ids:cite.slice(0,2)},
    {from:'PRESENT',to:'PAST',assessment:'Today’s unrecorded inspection does not explain the earlier closure.',evidence_ids:cite.slice(0,2)},
    {from:'FUTURE',to:'PAST',assessment:'Potential access needs make the earlier move relevant.',evidence_ids:cite.slice(1)}]},
  {kind:'CONDITIONAL_POSSIBILITY',finding:'The west room could host the meeting if accessible.',
   reconsider_if:'The confirmed roster or access route changes.',evidence_ids:cite,temporal_links:[
    {from:'PAST',to:'FUTURE',assessment:'The past move suggests having a fallback room ready.',evidence_ids:cite.slice(1)},
    {from:'PRESENT',to:'FUTURE',assessment:'A booked room alone would not establish an accessible event.',evidence_ids:[cite[0],cite[2]]},
    {from:'FUTURE',to:'PRESENT',assessment:'The prospective roster makes current lift evidence material.',evidence_ids:[cite[0],cite[2]]}]}
 ]};
 let sent,recorded;
 const args={...f.args,async readExact(scope){
  const r=await f.args.readExact(scope);
  return {...r,observations:observations.map(({text,known,actual},i)=>({...r.observations[0],
   source_ref:i===0?source:'provider:facility:'+i,observation_receipt_sha256:sha('abc'[i]),
   evidence_basis_sha256:sha('123'[i]),observation:text,known_at:known,effective_at:actual}))};
 },review:context=>reviewExactEmployeeInquiry({...context,apiKey:'fixture',model:'fixture',fetchImpl:async(_,req)=>{
  sent=JSON.parse(req.body);
  return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(modelInquiryOutput({...modelAnswer,
   check_basis:{value:'NO_MATERIAL_CHANGE',if_confirmed:'',if_not_confirmed:'',evidence_ids:[]}}))})};
 }}),async recordExact(row){recorded=row;return f.args.recordExact(row);}};
 assert.equal((await stimulateStandaloneUniverse(args)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 const input=JSON.parse(sent.input[1].content);
 assert.deepEqual(input.universe_ppf.evidence_horizons.past.known_before_anchor,['evidence_2']);
 assert.deepEqual(input.universe_ppf.evidence_horizons.future.future_effective_claims,['evidence_3']);
 assert.ok(input.evidence.every(e=>!JSON.stringify(e).includes(modelAnswer.findings[0].finding)));
 assert.deepEqual(input.evidence.map(e=>[e.id,e.effective_period,e.knowledge_period]),[
  ['evidence_1','AT_ANCHOR','KNOWN_AT_OR_AFTER_ANCHOR'],
  ['evidence_2','PAST','KNOWN_BEFORE_ANCHOR'],
  ['evidence_3','FUTURE','KNOWN_AT_OR_AFTER_ANCHOR']]);
 assert.equal(input.evidence[1].source.untrusted_observation,observations[1].text);
 const [immaterial,material]=sent.text.format.schema.properties.materiality.anyOf;
 assert.equal(immaterial.properties.findings.maxItems,0);
 assert.equal(material.properties.findings.minItems,1);
 assert.ok(material.properties.findings.items.required.includes('temporal_links'));
 for(const {properties} of material.properties.findings.items.properties.temporal_links.items.anyOf){
  assert.equal(properties.from.enum.length,1);
  assert.deepEqual(properties.to.enum,['PAST','PRESENT','FUTURE'].filter(h=>h!==properties.from.enum[0]));
 }
 assert.deepEqual(Object.keys(sent.text.format.schema.properties),
  ['reason','materiality','check_basis','evidence_ids']);
 assert.match(sent.input[0].content,/not as three summaries/);
 assert.deepEqual(recorded.decision,modelAnswer);
 assert.equal((await stimulateStandaloneUniverse(args)).recovered,true);
});

test('invalid temporal links cannot widen the finding, assert proof, or reach recording',async()=>{
 const f=fixture();
 const valid={from:'PAST',to:'FUTURE',assessment:'The earlier pattern may reappear.',evidence_ids:['evidence_1']};
 for(const temporal_links of [
  [{...valid,to:'PAST'}],[{...valid,from:'UNKNOWN'}],[{...valid,evidence_ids:['evidence_2']}],
  [{...valid,execution_authorized:true}],[{...valid,causation_verified:true}],
  [{...valid,evidence_ids:[]}],[valid,valid]
 ]){
  const r=await stimulateStandaloneUniverse({...f.args,review:async()=>({
   mode:'defer',reason:'Material uncertainty.',next_step:'',evidence_ids:['evidence_1'],
   findings:[{kind:'RELATIONSHIP_HYPOTHESIS',finding:'Provisional connection.',
    reconsider_if:'Evidence changes.',evidence_ids:['evidence_1'],temporal_links}]
  }),recordExact:async()=>assert.fail('invalid temporal link reached the Ledger')});
  assert.equal(r.status,'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND');
 }
});

test('no meaningful relationship produces no temporal link, even with multiple dated records',async()=>{
 const f=fixture();
 const response={mode:'defer',reason:'The two records do not establish a material temporal relationship.',
  next_step:'',evidence_ids:['evidence_1','evidence_2'],findings:[]};
 let decision;
 const result=await stimulateStandaloneUniverse({...f.args,
  review:async()=>response,
  async recordExact(row){decision=row.decision;return f.args.recordExact(row);}
 });
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(decision.findings,[]);
});

test('reconsideration can correct an advisory citation once under the same scoped evidence',async()=>{
 const f=fixture();
 let reviewed=0,claimed=0;
 const r=await stimulateStandaloneUniverse({...f.args,
  async claimReconsideration(s){
   claimed++;
   assert.equal(s.claim_id,claim);
   assert.match(s.basis_sha256,/^sha256:[0-9a-f]{64}$/);
   return {...s,...flags,model_inquiry_authorized:true,status:'UNIVERSE_RECONSIDERATION_CLAIMED'};
  },
  async review(input){
   if(++reviewed===1)return {mode:'defer',reason:'Counts differ.',next_step:'',evidence_ids:['evidence_9']};
   assert.equal(input.reconsideration.deficiency,'UNKNOWN_EVIDENCE_REFERENCE');
   assert.equal(input.evidence.length,2);
   return f.args.review(input);
  }
 });
 assert.equal(r.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(r.execution_authorized,false);
 assert.equal((await stimulateStandaloneUniverse(f.args)).recovered,true);
 assert.deepEqual([reviewed,claimed],[2,1]);
});
test('no correction without a matching allowance, no third try and no write on changed evidence',async()=>{
 for(const variant of ['no-claim','foreign','second-invalid','changed-before','changed-after']){
  const f=fixture();
  let reads=0,reviewed=0,claimed=0;
  const r=await stimulateStandaloneUniverse({...f.args,
   claimReconsideration:variant==='no-claim'?undefined:async s=>{
    claimed++;
    return {...s,...flags,owner_id:variant==='foreign'?event:owner,
     status:'UNIVERSE_RECONSIDERATION_CLAIMED',model_inquiry_authorized:true};
   },
   async readExact(s){
    const result=await f.args.readExact(s);
    if(++reads===(variant==='changed-before'?2:variant==='changed-after'?3:99))
     result.observations[1].evidence_basis_sha256=sha('f');
    return result;
   },
   async review(){
    const invalid=++reviewed===1||variant==='second-invalid';
    return {mode:'defer',reason:'Counts differ.',next_step:'',evidence_ids:[invalid?'evidence_9':'evidence_1']};
   },
   recordExact:async()=>assert.fail('rejected or stale decision reached recording')
  });
  assert.equal(r.status,variant.startsWith('changed-')?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND');
  assert.equal(reviewed,['second-invalid','changed-after'].includes(variant)?2:1);
  assert.equal(claimed,['no-claim','changed-before'].includes(variant)?0:1);
 }
});

test('model gateway preserves nested citation provenance without inventing or dropping IDs',async()=>{
 const evidence=Array.from({length:5},(_,i)=>({id:'evidence_'+(i+1),observation:'Record '+i}));
 for(const ids of [['evidence_2'],['evidence_9'],['evidence_2','evidence_3','evidence_4','evidence_5']]){
  const answer={check_basis:{value:'NO_MATERIAL_CHANGE',if_confirmed:'',if_not_confirmed:'',evidence_ids:[]},
   mode:'defer',reason:'Scoped hypothesis.',next_step:'',evidence_ids:['evidence_1'],
   findings:[{kind:'RELATIONSHIP_HYPOTHESIS',finding:'Two records may be related.',reconsider_if:'Another result arrives.',
    evidence_ids:['evidence_1'],temporal_links:[{from:'PAST',to:'PRESENT',assessment:'Previous result may matter.',evidence_ids:ids}]}]};
  const out=await reviewExactEmployeeInquiry({evidence,standalone:true,apiKey:'fixture',
   fetchImpl:async(_url,{body})=>{
    assert.equal(JSON.parse(body).text.format.schema.properties.reason.maxLength,440);
    const [stop,investigate]=JSON.parse(body).text.format.schema.properties.check_basis.anyOf;
    assert.deepEqual(stop.properties.value.enum,['NO_MATERIAL_CHANGE']);
    assert.deepEqual(stop.properties.if_confirmed.enum,['']);
    assert.deepEqual(stop.properties.if_not_confirmed.enum,['']);
    assert.deepEqual(stop.properties.next_step.enum,['']);
    assert.deepEqual(stop.properties.mode.enum,['defer']);
    assert.deepEqual(investigate.properties.value.enum,['MATERIAL_DECISION_CHANGE']);
    assert.equal(investigate.properties.if_confirmed.minLength,1);
    assert.equal(investigate.properties.next_step.minLength,1);
    assert.deepEqual(investigate.properties.mode.enum,['suggest']);
    assert.equal(investigate.properties.evidence_ids.minItems,1);
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(modelInquiryOutput(answer))})};
   }});
  assert.deepEqual(out.findings[0].evidence_ids,ids.length===1&&ids[0]==='evidence_2'?
   ['evidence_1','evidence_2']:['evidence_1']);
  assert.deepEqual(out.findings[0].temporal_links[0].evidence_ids,ids);
 }
});

test('standalone next reads require a distinct evidence-bound decision fork',async()=>{
 const evidence=[{id:'evidence_1',observation:'A verified current route covers this delivery.'}];
 for(const [value,yes,no,ids,allowed] of [
  ['NO_MATERIAL_CHANGE','','',[],false],
  ['MATERIAL_DECISION_CHANGE','Keep route','Keep route',['evidence_1'],false],
  ['MATERIAL_DECISION_CHANGE','Consider alternate route','Keep route',['evidence_9'],false],
  ['MATERIAL_DECISION_CHANGE','Consider alternate route','Keep route',['evidence_1'],true]
 ]){
  const generated={check_basis:{value,if_confirmed:yes,if_not_confirmed:no,evidence_ids:ids},
   mode:'suggest',reason:'An advisory assessment.',next_step:'Check the stated route constraint.',
   evidence_ids:['evidence_1'],findings:[]};
  const result=await reviewExactEmployeeInquiry({evidence,standalone:true,apiKey:'fixture',
   fetchImpl:async()=>({ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(modelInquiryOutput(generated))})})});
  assert.equal(Object.hasOwn(result,'check_basis'),!allowed);
 }
});

test('no-read decisions may cite why inquiry would not change anything',async()=>{
 const evidence=[{id:'evidence_1',observation:'The booked slot is covered by confirmed capacity.'}];
 const answer={check_basis:{value:'NO_MATERIAL_CHANGE',if_confirmed:'',if_not_confirmed:'',
  evidence_ids:['evidence_1']},mode:'defer',reason:'The existing commitment is covered.',next_step:'',
  evidence_ids:['evidence_1'],findings:[]};
 const out=await reviewExactEmployeeInquiry({evidence,standalone:true,apiKey:'fixture',
  fetchImpl:async()=>({ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(modelInquiryOutput(answer))})})});
 assert.equal(out.mode,'defer');
 assert.equal(Object.hasOwn(out,'check_basis'),false);
 assert.deepEqual(out.evidence_ids,['evidence_1']);
});


test('a contradictory no-read response cannot become a standalone finding receipt',async()=>{
 const evidence=[{id:'evidence_1',observation:'The documented prerequisite is already satisfied.'}];
 const answer=modelInquiryOutput({mode:'defer',next_step:'Recheck the known prerequisite.',
  check_basis:{value:'NO_MATERIAL_CHANGE',if_confirmed:'',if_not_confirmed:'',evidence_ids:['evidence_1']},
  reason:'The prerequisite is already met.',evidence_ids:['evidence_1'],findings:[]});
 const r=await reviewExactEmployeeInquiry({evidence,standalone:true,apiKey:'fixture',
  fetchImpl:async()=>({ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answer)})})});
 assert.equal(Object.hasOwn(r,'mode'),false);
 assert.ok(Object.hasOwn(r,'check_basis'));
});

test('an exact current offer can record an advisory forecast without adding execution authority',async()=>{
 const {args}=fixture(), read=args.readExact, reason=args.review;
 const forecast={success_probability:.36,expected_from:'2026-12-16T14:00:00Z',
  expected_by:'2026-12-16T16:00:00Z',decision_before:'2026-12-16T13:30:00Z',
  decision_value:'Decide whether to check a shortage before the shift closes.',
  rationale:'The observed count trails the manifest by two.',
  causal_assumptions:['A late pallet is still possible.'],reconsider_when:['The next count arrives.']};
 const offer={offer_ref:sha('e'),evidence_id:'evidence_1',outcome_claim:'Count received: 8.',
  available_until:'2026-12-16T17:00:00Z',execution_authorized:false};
 let writes=0;
 const result=await stimulateStandaloneUniverse({...args,
  readExact:async s=>({...await read(s),forecast_offer:offer}),
  review:async context=>{assert.deepEqual(context.forecastOffer,offer);return {...await reason(context),forecast}},
  recordExact:async packet=>{writes++;assert.deepEqual(packet.forecast_proposal,{...forecast,offer_ref:offer.offer_ref});
   assert.equal(Object.hasOwn(packet.decision,'forecast'),false);return {...await args.recordExact(packet),forecast_id:claim};}
 });
 assert.equal(writes,1);assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(result.execution_authorized,false);
});
test('an unoffered or malformed model forecast cannot reach the decision writer',async()=>{
 for(const projection of ['none','invalid']){
  const {args}=fixture(), read=args.readExact, reason=args.review;
  const offer={offer_ref:sha('e'),evidence_id:'evidence_1',outcome_claim:'Count received: 8.',
   available_until:'2026-12-16T17:00:00Z',execution_authorized:false};
  const result=await stimulateStandaloneUniverse({...args,
   readExact:async s=>({...await read(s),...(projection==='invalid'?{forecast_offer:offer}:{})}),
   review:async context=>({...await reason(context),forecast:projection==='invalid'?'not a forecast':{success_probability:.5}}),
   recordExact:async()=>assert.fail('unsupported forecast reached Ledger')
  });
  assert.equal(result.status,'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND');
 }
});
