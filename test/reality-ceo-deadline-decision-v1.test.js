import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExecutiveDeadlineDecision} from '../src/reality-ceo-deadline-decision-v1.js';
const id=n=>n.repeat(8)+'-'+n.repeat(4)+'-4'+n.repeat(3)+'-8'+n.repeat(3)+'-'+n.repeat(12);
const owner=id('a'),shift=id('b'),expectation=id('c'),grant=id('d'),goal='user-goal:'+'e'.repeat(32),goalReceipt=id('f');
const receipt='sha256:'+'a'.repeat(64);
const event={status:'CEO_DEADLINE_REVIEW_EVIDENCE_READY',owner_id:owner,shift_id:shift,expectation_id:expectation,
 observation_sha256:receipt,read_only:true,execution_authorized:false,model_inquiry_authorized:false};
const basis={...event,evidence:{checkpoint_kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE',checkpoint_due:true,
 non_occurrence_verified:false,execution_authorized:false,retry_authorized:false,receipt_sha256:receipt,
 status:'INDEPENDENT_VERIFIER_UNAVAILABLE',recorded_observation_status:'INDEPENDENT_VERIFIER_UNAVAILABLE',
 due_at:'2026-12-15T19:30:00Z',checkpoint_observed_at:'2026-12-15T19:30:07Z'}};
const mission={status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',owner_id:owner,
 execution_authorized:false,goal_mutation_authorized:false,goal_outcome_verified:false,
 mission:{goal_id:goal,goal_transition_receipt_id:goalReceipt,goal_revision:4,
 source_ref:'private-ref-not-for-model',title:'Get the first pilot ready',user_confirmed:true}};
function fixture({allowed=true,changeMission=false,stale=false,loseResponse=false,beforeReviewReturn=async()=>{},claimedBasis=basis,makeDecision=()=>({choice:'defer',reason:'Wait for independent evidence.'})}={}){
 let claims=0,decisions=0,models=0,reads=0,decision,currentMission=mission;
 const ledger={async query(sql,args){
  assert.deepEqual(args.slice(0,4),[owner,shift,expectation,receipt]);
  let value=null;
  if(sql.includes('claim_exact')){
   if(decision)value={status:'CEO_DECISION_ALREADY_RECORDED',decision,observation_sha256:receipt,
    model_inquiry_authorized:false,execution_authorized:false};
   else if(allowed&&claims++===0)value={status:'EXACT_CEO_DEADLINE_REVIEW_CLAIMED',claim_id:grant,basis:claimedBasis,
    observation_sha256:receipt,model_inquiry_authorized:true,execution_authorized:false};
  }else{
   assert.equal(args[4],grant);decisions++;
   if(!stale){
    decision=JSON.parse(args[5]);
    if(loseResponse)throw Error('committed, response lost');
    value={status:'CEO_DECISION_RECORDED',observation_sha256:receipt,decision,
     model_inquiry_authorized:false,execution_authorized:false};
   }
  }
  return {rows:[{value}]};
 }};
 const run=bindExecutiveDeadlineDecision({ledger,readMission:async()=>++reads>1&&changeMission?
  {...mission,mission:{...mission.mission,goal_revision:5}}:currentMission,review:async context=>{
   models++;assert.equal(context.objective,mission.mission.title);
   assert.equal(context.present.choices[0].non_occurrence_verified,false);
   assert.ok(!JSON.stringify(context).includes('private-ref-not-for-model'));
   await beforeReviewReturn();
   return makeDecision(context);
  }});
 return {run,counts:()=>[models,decisions],changeConfirmedMission:m=>{currentMission=m;}};
}
test('an evidence event or claimed execution authority cannot fund CEO reasoning',async()=>{
 const f=fixture({allowed:false});
 assert.equal(await f.run({...event,execution_authorized:true}),null);
 assert.equal(await f.run(event),null);
 assert.deepEqual(f.counts(),[0,0]);
});
test('committed CEO decision is recovered after response loss without another model call or write',async()=>{
 const f=fixture({loseResponse:true});
 await assert.rejects(f.run(event),/response lost/);
 const recovered=await f.run(event);
 assert.equal(recovered.status,'CEO_DECISION_ALREADY_RECORDED');
 assert.equal(recovered.decision.disposition,'DEFER');
 assert.equal(recovered.execution_authorized,false);
 assert.deepEqual(f.counts(),[1,1]);
});
test('changed owner objective or stale evidence cannot publish the old decision',async()=>{
 const moved=fixture({changeMission:true}), stale=fixture({stale:true});
 assert.equal(await moved.run(event),null);
 assert.deepEqual(moved.counts(),[1,0]);
 assert.equal(await stale.run(event),null);
 assert.deepEqual(stale.counts(),[1,1]);
});

test('concurrent delivery cannot call the model or overwrite an in-flight executive decision',async()=>{
 let entered,release;
 const reviewing=new Promise(resolve=>{entered=resolve;});
 const holdReview=new Promise(resolve=>{release=resolve;});
 const f=fixture({beforeReviewReturn:async()=>{entered();await holdReview;}});
 const original=f.run(event);
 try {
  await reviewing;
  assert.equal(await f.run(event),null);
  assert.deepEqual(f.counts(),[1,0]);
 } finally { release(); }
 const committed=await original;
 assert.equal(committed.status,'CEO_DECISION_RECORDED');
 assert.equal(committed.execution_authorized,false);
 const recovered=await f.run(event);
 assert.equal(recovered.status,'CEO_DECISION_ALREADY_RECORDED');
 assert.deepEqual(recovered.decision,committed.decision);
 assert.deepEqual(f.counts(),[1,1]);
});

test('a recovered decision stays historical if the confirmed objective changes after commitment',async()=>{
 const f=fixture();
 const committed=await f.run(event);
 assert.equal(committed.status,'CEO_DECISION_RECORDED');
 for(const updates of [
  {goal_revision:5,goal_transition_receipt_id:id('9'),title:'Qualify onboarding instead'},
  {goal_transition_receipt_id:id('9')},
  {goal_revision:5}
 ]){
  f.changeConfirmedMission({...mission,mission:{...mission.mission,...updates}});
  assert.equal(await f.run(event),null);
  assert.deepEqual(f.counts(),[1,1]);
 }
 assert.equal(committed.decision.mission_revision,4);
 assert.equal(committed.decision.mission_receipt_id,goalReceipt);
});

test('CEO gets original deadline observation and fresh read as separate evidence',async()=>{
 const contexts=[];
 const decide=context=>{
  contexts.push(context);
  return context.present.choices[0].current_state==='INDEPENDENT_VERIFIER_UNAVAILABLE'?
   {choice:'defer',reason:'The independent verifier is unavailable.'}:
   {choice:'w1',reason:'Check the independent outcome now that evidence is accessible.'};
 };
 const unchanged=fixture({makeDecision:decide});
 const changed=fixture({makeDecision:decide,claimedBasis:{...basis,evidence:{...basis.evidence,
  status:'DEADLINE_DUE_OUTCOME_UNVERIFIED',source_ref:'private-evidence-source',expectation_receipt_sha256:receipt}}});
 assert.equal((await unchanged.run(event)).decision.disposition,'DEFER');
 const recorded=await changed.run(event);
 assert.equal(recorded.decision.disposition,'REVIEW_EXPECTATION');
 assert.equal(recorded.execution_authorized,false);
 assert.deepEqual(contexts[0].past,contexts[1].past);
 assert.deepEqual(contexts[1].past.at_checkpoint,{observed_at:'2026-12-15T19:30:07Z',
  observed_status:'INDEPENDENT_VERIFIER_UNAVAILABLE',non_occurrence_verified:false});
 assert.equal(contexts[1].present.choices[0].current_state,'DEADLINE_DUE_OUTCOME_UNVERIFIED');
 assert.ok(!JSON.stringify(contexts[1]).includes(receipt));
 assert.ok(!JSON.stringify(contexts[1]).includes('private-evidence-source'));
});

test('missing or premature historical observation cannot reach CEO reasoning',async()=>{
 for(const edits of [{recorded_observation_status:null},{checkpoint_observed_at:null},
  {checkpoint_observed_at:'2026-12-15T19:29:59Z'},
  {recorded_observation_status:'INDEPENDENT_OUTCOME_VERIFIED'}]){
  const f=fixture({claimedBasis:{...basis,evidence:{...basis.evidence,...edits}}});
  assert.equal(await f.run(event),null);
  assert.deepEqual(f.counts(),[0,0]);
 }
});

test('an absent, unconfirmed, or wrongly scoped mission cannot purchase a CEO review',async()=>{
 for(const candidate of [
  null,
  {...mission,owner_id:id('9')},
  {...mission,mission:{...mission.mission,user_confirmed:false}},
  {...mission,mission:{...mission.mission,goal_id:id('e')}},
  {...mission,mission:{...mission.mission,goal_transition_receipt_id:goal}}
 ]){
  const f=fixture();
  f.changeConfirmedMission(candidate);
  assert.equal(await f.run(event),null);
  assert.deepEqual(f.counts(),[0,0]);
  // Correcting the input must still leave the original one-use review available.
  f.changeConfirmedMission(mission);
  assert.equal((await f.run(event)).status,'CEO_DECISION_RECORDED');
  assert.deepEqual(f.counts(),[1,1]);
 }
});
