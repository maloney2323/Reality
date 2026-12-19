import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {queueGovernedStandingScheduleCommit} from '../src/reality-governed-auto-trigger-v1.0.js';
import {bindExternalUniverseEvidenceQueue} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,bindCalendarUniverseInquiry} from '../src/reality-calendar-evidence-queue-binding-v1.js';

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

test('external queue uses scoped follow-up or abstains without a prompt, objective, or shift',async()=>{
 const option={id:'read_1',owner_id:delivery.owner_id,source_ref:delivery.source_ref,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('e'),description:'Earlier version',max_cost_units:1};
 const makeRow=(observation,ref)=>({owner_id:delivery.owner_id,source_ref:delivery.source_ref,
  source_read_authorized:true,observation_receipt_sha256:ref,evidence_basis_sha256:sha('c'),known_at:at,observation});
 for(const take of [true,false]){
  const selectedRequests=[];
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   async invokeLedger(phase,request){
    assert.equal('shift_id' in request,false);
    if(phase==='claim')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:true};
    if(phase==='read'){
     const basis={...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[makeRow('Updated installation window',delivery.evidence_receipt_sha256)],authorized_read_options:[option]};
     if(!request.evidence_option_id)return basis;
     selectedRequests.push(request.evidence_option_id);
     assert.equal(request.evidence_option_sha256,option.basis_sha256);
     return {...basis,selected_option_id:option.id,selected_option_sha256:option.basis_sha256,
      selected_observation:makeRow('Original availability',sha('f'))};
    }
    assert.equal(request.evidence_option_id,take?'read_1':undefined);
    return {...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('a'),
     decision:JSON.parse(request.decision_text)};
   },async selectEvidence({evidence,options}){
    assert.equal(evidence.length,1);
    assert.deepEqual(options,[{id:'read_1',description:'Earlier version',max_cost_units:1}]);
    return {choice:take?'read_1':'none'};
   },async review({evidence,objective}){
    assert.equal(objective,undefined);
    assert.equal(evidence.length,take?2:1);
    if(take)assert.match(evidence[1].observation,/Original availability/);
    return {mode:'defer',reason:'No immediate action is supported.',next_step:'',evidence_ids:['evidence_1']};
   }});
  assert.equal((await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.deepEqual(selectedRequests,take?['read_1','read_1']:[]);
 }
});

test('a business wake uses fresh Calendar evidence and independent learning in the same inquiry',async()=>{
 const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
 const connection_id=uuid(8),channel_id=uuid(9),channel_revision=sha('0'),read_id=uuid(10);
 const event='work-event-1';
 const scope={...delivery,source_ref:'provider:google-calendar:'+hash([delivery.owner_id,connection_id,event]).slice(7)};
 const base={...common,...scope};
 const option={id:'read_1',owner_id:scope.owner_id,source_ref:scope.source_ref,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('e'),description:'Get current status',max_cost_units:1};
 const original={owner_id:scope.owner_id,source_ref:scope.source_ref,known_at:at,
  source_read_authorized:true,observation_receipt_sha256:scope.evidence_receipt_sha256,
  evidence_basis_sha256:sha('c'),observation:'The upcoming handover is scheduled.'};
 const claim='The old handover was completed.';
 const external_experiences=[{observation:{owner_id:scope.owner_id,source_ref:'provider:prior-event',
  observation_id:uuid(11),receipt_sha256:sha('4'),claim,known_at:'2026-03-01T00:00:00Z',
  source_read_authorized:true},verification:{owner_id:scope.owner_id,source_ref:'independent:receipt-register',
  verification_id:uuid(12),receipt_sha256:sha('5'),target_observation_id:uuid(11),target_receipt_sha256:sha('4'),
  target_claim_sha256:hash(claim),verified_at:'2026-03-01T00:00:01Z',schema:'reality-independent-external-outcome-readback-v1',
  standing:'CURRENT_VERIFIED',source_read_authorized:true,read_only:true,execution_authorized:false,disposition:'DISPROVEN'}}];
 for(const [take,withdraw] of [[true,false],[false,false],[true,true]]){
  let saved=null,fetches=0,recorded=0,reads=0;
  const now=()=>Date.parse(at)+500;
  const calendar=bindCalendarUniverseInquiry({now,
   async invokeLedger(phase,request){
    if(phase==='claim'){
     assert.equal(request.fresh_calendar_available,true);
     return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
      model_inquiry_authorized:true,follow_up_model_reserved:true};
    }
    if(phase==='read'){
     reads++;
     const snapshot={...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[original],authorized_read_options:[option],external_experiences:withdraw&&reads>=4?[]:external_experiences};
     if(!request.evidence_option_id)return snapshot;
     if(!saved)return {...base,status:'UNIVERSE_FRESH_READ_REQUIRED'};
     return {...snapshot,selected_option_id:'read_1',selected_option_sha256:option.basis_sha256,selected_observation:saved};
    }
    const op={...request,...base,connection_id,channel_id,channel_revision,read_id};
    if(phase==='fresh_reserve')return {...op,status:'CALENDAR_EXACT_READ_RESERVED'};
    if(phase==='fresh_current')return {...op,status:'CALENDAR_EXACT_READ_CURRENT'};
    if(phase==='fresh_access')return {...op,status:'CALENDAR_EXACT_PRIVATE_LOCATOR',provider_event_id:event};
    if(phase==='fresh_commit'){
     saved={...request.observation,source_read_authorized:true,observation_receipt_sha256:sha('6'),
      evidence_basis_sha256:request.observation.provider_revision_sha256};
     return {...op,status:'CALENDAR_EXACT_READ_RECORDED',observation_receipt_sha256:sha('6'),
      provider_revision_sha256:saved.evidence_basis_sha256};
    }
    assert.equal(phase,'record');recorded++;
    assert.equal(request.evidence_option_id,take?'read_1':undefined);
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),
     decision:JSON.parse(request.decision_text)};
   },async readScopedProviderAccess(op,locator){
    assert.equal(locator,event);
    return {...op,read_only:true,execution_authorized:false,external_actions_authorized:false,
     installation_authorized:false,production_changed:false,status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',
     provider_event_id:locator,calendar_id:'test@example.test',access_token:'fixture-only',
     scope:'https://www.googleapis.com/auth/calendar.events.readonly'};
   },async fetchImpl(url){
    fetches++;assert.match(url,/work-event-1/);
    return {ok:true,json:async()=>({id:event,etag:'rev-1',status:'confirmed',summary:'Handover moved to Thursday'})};
   }});
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now,...calendar,
   async selectEvidence({options,evidence}){
    assert.equal(options[0].id,'read_1');assert.equal(evidence.length,2);
    return {choice:take?'read_1':'none'};
   },async review({evidence,objective}){
    assert.equal(objective,undefined);
    assert.match(evidence.at(-1).observation,/DISPROVEN/);
    assert.doesNotMatch(JSON.stringify(evidence),/fixture-only|work-event-1/);
    if(take)assert.match(evidence[1].observation,/Handover moved to Thursday/);
    return {mode:'defer',reason:'The schedule is not independent proof of completion.',next_step:'',
     evidence_ids:evidence.map(x=>x.id)};
   }});
   const result=await handler(scope,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
   assert.equal(result.status,withdraw?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_RECORDED');
   assert.equal(fetches,take?1:0);assert.equal(recorded,withdraw?0:1);
 }
});


test('the already durable original notice retries the exact standing intent if its first publication never lands',async()=>{
 const original={...delivery,source_ref:'provider:inventory:receiving'};
 const identity={owner_id:delivery.owner_id,claim_id:uuid(3),evidence_fingerprint:'c'.repeat(64),intent_id:uuid(4)};
 const binding={status:'EXACT_STANDING_SCHEDULE_PARENT_BOUND',...identity,
  parent_event_id:original.event_id,parent_evidence_receipt_sha256:original.evidence_receipt_sha256,
  original_job_created:false,verified_current_gap:false,execution_authorized:false,installation_authorized:false,
  production_changed:false};
 const sent=[];let parentReads=0, claims=0;let result=null;
 const callback=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn,
  async send(topic,notice,options){sent.push({topic,notice,options});
   if(sent.length===1)throw Error('FIRST_SUBMISSION_NEVER_ACCEPTED');
   if(sent.length===2)return {};
   return {messageId:'confirmed'};}},
  invokeLedger:async phase=>{assert.equal(phase,'claim');claims++;return null;},
  standingInquiry:{readOriginalParent:async scope=>{parentReads++;assert.deepEqual(scope,original);return result;}},
  review:async()=>assert.fail('No model is called to replay the standing proposal')});
 const topic={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 await assert.rejects(queueGovernedStandingScheduleCommit({
  proposal:{p_owner_id:identity.owner_id,p_claim_id:identity.claim_id,p_evidence_fingerprint:identity.evidence_fingerprint},
  invokeIntent:async()=>assert.fail('No legacy stage before exact parent binding'),
  stageOriginalParent:async proposal=>{assert.equal(proposal.p_claim_id,identity.claim_id);result=binding;return binding;},
  publish:async(notice,options)=>{assert.equal(result,binding);sent.push({topic:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options});
   throw Error('FIRST_SUBMISSION_NEVER_ACCEPTED');}
 }),/FIRST_SUBMISSION_NEVER_ACCEPTED/);
 await assert.rejects(callback(original,topic),/PUBLICATION_UNCONFIRMED/);
 // Probe or recover the primary discovery before each optional publication;
 // this fixture denies fresh work so those probes cannot reason again.
 assert.equal(claims,1);
 await callback(original,topic);
 assert.equal(parentReads,2);
 assert.equal(sent.length,3);
 assert.deepEqual(sent[0],sent[1]);assert.deepEqual(sent[1],sent[2]);
 assert.equal(sent[2].options.idempotencyKey,'standing-schedule:'+identity.intent_id);
 assert.deepEqual(Object.fromEntries(Object.entries(sent[2].notice).filter(([k])=>k!=='kind')),identity);
 result={...binding,parent_evidence_receipt_sha256:sha('d')};
 await assert.rejects(callback(original,topic),/PARENT_UNCONFIRMED/);
 result=null;
 await callback(original,topic);
 await callback(original,{topicName:'untrusted'});
 assert.equal(claims,4);assert.equal(parentReads,4);assert.equal(sent.length,3);
 // The transaction can commit even if its response is lost. The parent
 // redelivery sees the linked intent and never calls the proposal writer.
 await assert.rejects(queueGovernedStandingScheduleCommit({
  proposal:{p_owner_id:identity.owner_id,p_claim_id:identity.claim_id,p_evidence_fingerprint:identity.evidence_fingerprint},
  stageOriginalParent:async()=>{result=binding;throw Error('ATOMIC_STAGE_ACK_LOST');},
  publish:async()=>assert.fail('No first send without an acknowledged exact write')
 }),/ATOMIC_STAGE_ACK_LOST/);
 await callback(original,topic);
 assert.equal(parentReads,5);assert.equal(sent.length,4);
 assert.deepEqual(sent[3],sent[0]);
});

test('ordinary discovery is durable before optional verifier and standing failures; redelivery does not reason again',async()=>{
 const notice={...delivery,source_ref:'provider:fixture-business:independent-observation'};
 const base={...common,...notice};
 const events=[],meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 let durable=null,reviews=0,verifierFailures=1,standingFailures=1;
 const cb=bindExternalUniverseEvidenceQueue({
  queue:{handleNodeCallback:callback=>callback,async send(topic,body){
   assert.equal(topic,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
   assert.equal(body.kind,'VERIFIER_RECHECK_CANDIDATE');
   assert.equal(durable?.status,'UNIVERSE_WAKE_DECISION_RECORDED');events.push('optional-verifier');
   if(verifierFailures-->0)throw Error('fixture verifier publish interruption');
   return {messageId:'verifier-delivery'};
  }},
  judgeVerifierRecheck:()=>assert.fail('the original observation must not judge verifier work'),
  standingInquiry:{readOriginalParent:async()=>null,async produceForOriginalParent(){
   assert.equal(durable?.status,'UNIVERSE_WAKE_DECISION_RECORDED');events.push('optional-standing');
   if(standingFailures-->0)throw Error('fixture standing publish interruption');
  }},
  now:()=>Date.parse(at),
  async invokeLedger(phase,q){
   assert.equal(q.owner_id,notice.owner_id);
   if(phase==='claim'){events.push(durable?'recover':'claim');return durable??{...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:false};}
   if(phase==='read')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,observations:[{
    owner_id:notice.owner_id,source_ref:notice.source_ref,source_read_authorized:true,
    observation_receipt_sha256:notice.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),known_at:at,
    observation:'The published packing schedule moved; customer impact is unknown.'}]};
   if(phase==='recheck_ready')return {status:'VERIFIER_RECHECK_DELIVERIES_READY',execution_authorized:false,verdict_receipts:[sha('7')]};
   assert.equal(phase,'record');events.push('record');
   durable={...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:q.basis_sha256,decision_sha256:q.decision_sha256,decision_receipt_sha256:sha('e'),
    decision:JSON.parse(q.decision_text)};
   return durable;
  },
  async review(input){
   assert.equal(Object.hasOwn(input,'objective'),false);assert.equal(Object.hasOwn(input,'forecastOffer'),false);
   reviews++;return {mode:'defer',reason:'The impact remains unknown.',next_step:'',evidence_ids:['evidence_1']};
  }});
 await assert.rejects(cb(notice,meta),/fixture verifier publish/);
 assert.deepEqual(events,['claim','record','optional-verifier','optional-standing']);
 const after=await cb(notice,meta);
 assert.equal(after.recovered,true);assert.equal(after.decision_receipt_sha256,sha('e'));
 assert.equal(after.execution_authorized,false);assert.equal(reviews,1);
 assert.deepEqual(events.slice(4),['recover','optional-verifier','optional-standing']);
});

test('local admitted observations and independent lessons remain distinct across contradiction and withdrawal',async()=>{
 const notice={...delivery,source_ref:'provider:operations:handover'};
 const base={...common,...notice};
 const row=(source_ref,observation,receipt,known_at)=>({owner_id:notice.owner_id,source_ref,observation,known_at,
  source_read_authorized:true,observation_receipt_sha256:receipt,evidence_basis_sha256:sha('a')});
 const anchor=row(notice.source_ref,'The new handover was reported as complete.',notice.evidence_receipt_sha256,at);
 const companion=row('provider:warehouse:handover','The local work record reports missing inventory.',sha('c'),'2026-03-01T10:00:00.000Z');
 const claim='An earlier handover completed without a stock check.';
 const learned={observation:{owner_id:notice.owner_id,source_ref:'provider:operations:historical',
  observation_id:uuid(62),receipt_sha256:sha('4'),claim,known_at:'2026-02-28T00:00:00.000Z',
  source_read_authorized:true},verification:{owner_id:notice.owner_id,source_ref:'provider:auditor:historical',
  verification_id:uuid(63),receipt_sha256:sha('5'),target_observation_id:uuid(62),target_receipt_sha256:sha('4'),
  target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex'),
  verified_at:'2026-02-28T00:01:00.000Z',known_at:'2026-02-28T00:04:00.000Z',schema:'reality-independent-external-outcome-readback-v1',
  standing:'CURRENT_VERIFIED',source_read_authorized:true,read_only:true,execution_authorized:false,disposition:'DISPROVEN'}};
 for(const withdrawn of ['none','local-admission','verification']){
  let reads=0,records=0,reviews=0;
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   async invokeLedger(phase,request){
    if(phase==='claim')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:false};
    if(phase==='read'){
     const initial=++reads===1;
     return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:initial||withdrawn!=='local-admission'?[anchor,companion]:[anchor],
      external_experiences:initial||withdrawn!=='verification'?[learned]:[]};
    }
    assert.equal(phase,'record');records++;
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),
     decision:JSON.parse(request.decision_text)};
   },async review({evidence,universePPF}){
    reviews++;
    assert.equal(evidence.length,3);
    const [reported,related,history]=evidence.map(x=>JSON.parse(x.observation));
    assert.match(reported.untrusted_observation,/reported as complete/);
    assert.match(related.untrusted_observation,/missing inventory/);
    assert.equal(related.kind,undefined);
    assert.equal(history.kind,'INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME');
    assert.equal(history.disposition,'DISPROVEN');
    assert.equal(history.current_applicability_verified,false);
    assert.deepEqual(universePPF.evidence_horizons.past.independently_checked_outcomes,[{id:'evidence_3',
     disposition:'DISPROVEN',verified_at:'2026-02-28T00:01:00.000Z',verification_known_at:'2026-02-28T00:04:00.000Z'}]);
    return {mode:'defer',reason:'The conflicting current reports do not establish completion.',next_step:'',
     evidence_ids:evidence.map(x=>x.id)};
   }});
  const result=await handler(notice,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  assert.equal(reviews,1,withdrawn);
  assert.equal(records,withdrawn==='none'?1:0,withdrawn);
  assert.equal(result.status,withdrawn==='none'?'UNIVERSE_WAKE_DECISION_RECORDED':'UNIVERSE_WAKE_BASIS_CHANGED',withdrawn);
  assert.equal(result.execution_authorized,false);
 }
});

test('one substantive objection can revise an exact draft only with a separate current exact allowance',async()=>{
 for(const scenario of ['retain','revise','unbound','no allowance','revoked','withdrawn after revision','unresolved']){
  const draft={mode:'defer',reason:'The currently observed timing leaves dispatch uncertain.',
   next_step:'',evidence_ids:['evidence_1']};
  const revised={...draft,reason:'The recorded move is known; dispatch completion remains unverified.'};
  let prepared=0,revisionClaims=0,judgments=0,records=0,active=true;
  const objection={status:'OBJECT',finding_index:null,objection:'A changed installation time does not prove dispatch completion.',
   evidence_ids:[scenario==='unbound'?'invented_evidence':'evidence_1']};
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   draftReview:{
    review:async ({proposal,evidence})=>{
     assert.equal(evidence.length,1);judgments++;
     if(scenario==='retain'||(prepared===2&&['revise','withdrawn after revision'].includes(scenario))){
      assert.equal(proposal.reason,(prepared===2?revised:draft).reason);return {status:'RETAIN'};
     }
     return objection;
    },
    current:async()=>!(scenario==='withdrawn after revision'&&prepared===2),
    claim:async request=>{
     revisionClaims++;
     assert.match(request.objection_sha256,/^sha256:[a-f0-9]{64}$/);
     if(scenario==='no allowance')return null;
     if(scenario==='revoked')active=false;
     return {...common, status:'UNIVERSE_RECONSIDERATION_CLAIMED',
      model_inquiry_authorized:true,basis_sha256:request.basis_sha256,rejection_sha256:request.rejection_sha256,
      objection_sha256:request.objection_sha256,reconsideration_receipt_sha256:sha('a'),expires_at:'2026-03-02T00:05:00.000Z'};
    }
   },
   async invokeLedger(phase,request){
    if(phase==='claim')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
    if(phase==='read')return active?{...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[{owner_id:delivery.owner_id,source_ref:delivery.source_ref,source_read_authorized:true,
      observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),known_at:at,
      effective_at:'2026-03-03T14:00:00.000Z',observation:'Installation moved to Tuesday.'}]}:null;
    assert.equal(phase,'record');records++;
    const decision=JSON.parse(request.decision_text);
    assert.equal(decision.reason,(scenario==='revise'?revised:draft).reason);
    if(scenario==='revise')assert.equal(request.draft_reconsideration.receipt_sha256,sha('a'));
    else assert.equal(request.draft_reconsideration,undefined);
    return {...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),decision,
     ...(request.draft_reconsideration?{reconsideration_receipt_sha256:request.draft_reconsideration.receipt_sha256}:{})};
   },
   async review({reconsideration}){
    prepared++;
    if(!reconsideration)return draft;
    assert.equal(prepared,2);
    assert.equal(reconsideration.deficiency,'SUBSTANTIVE_EVIDENCE_OBJECTION');
    assert.deepEqual(reconsideration.evidence_ids,['evidence_1']);
    assert.equal(JSON.parse(reconsideration.rejected_answer).reason,draft.reason);
    return revised;
   }
  });
  const result=await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  const statuses={retain:'UNIVERSE_WAKE_DECISION_RECORDED',revise:'UNIVERSE_WAKE_DECISION_RECORDED',
   unbound:'UNIVERSE_DRAFT_REVIEW_UNAVAILABLE','no allowance':'UNIVERSE_DRAFT_REVISION_NOT_AUTHORIZED',
   revoked:'UNIVERSE_WAKE_BASIS_CHANGED','withdrawn after revision':'UNIVERSE_WAKE_BASIS_CHANGED',unresolved:'UNIVERSE_DRAFT_REVIEW_UNCERTAIN'};
  assert.equal(result.status,statuses[scenario],scenario);
  assert.equal(records,Number(['retain','revise'].includes(scenario)),scenario);
  assert.equal(prepared,['revise','unresolved','withdrawn after revision'].includes(scenario)?2:1,scenario);
  assert.equal(judgments,prepared,scenario);
  assert.equal(revisionClaims,Number(!['retain','unbound'].includes(scenario)),scenario);
 }
});
