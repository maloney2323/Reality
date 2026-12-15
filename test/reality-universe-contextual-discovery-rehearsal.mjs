import assert from 'node:assert/strict';
import {createUniverseSnapshot, discoverLearningInUniverse} from '../src/reality-universe-cognition-v0.1.js';
import {proposeUniverseLearning} from '../src/reality-model-gateway-v0.1.js';

if(process.env.REALITY_REAL_CONTEXTUAL_DISCOVERY!=='1')process.exit(0);
assert.ok(process.env.OPENAI_API_KEY,'Requires existing isolated CI credential');
const model='gpt-4.1-mini-2025-04-14';
const time='2026-10-24T00:00:00Z', later='2026-10-25T00:00:00Z';
const scope={worldId:'workspace:test',continuityRootId:'continuity:test',worldlineId:'branch:test'};
const row=(id,claim,assertion_time=time)=>({
 id,claim,kind:'OBSERVED',assertion_time,world_id:scope.worldId,
 continuity_root_id:scope.continuityRootId,worldline_id:scope.worldlineId,
 source_refs:['fixture:receipt:'+id],execution_authorized:false,
});
const fixtures=[
 {id:'routine-or-informative', objective:'Owner’s objective: pick a route for tomorrow’s temperature-controlled collection. It must reach the lab by 09:00. Both routes are already authorized.',
  rows:[row('arrive','At 08:54 the signed lab log records route East delivering today’s collection within the temperature limit.'),
    row('notice','The break-room announcement was posted at 07:00.')],
  frames:[
    {expect:['The schedule estimates East should arrive at 08:50 to 08:58.'],
     past:['East arrived before 09:00 on each of the last 12 comparable runs. The temperature limits were met each time.']},
    {expect:['The current schedule still estimates East will arrive at 09:18 because it was calculated before the bridge reopened.'],
     past:['East arrived after 09:00 on every comparable run during the bridge closure. The transport bulletin confirms that the same bridge reopened this morning. Other route conditions are unchanged.']},
  ]},
 {id:'coincidence-or-mechanism', objective:'Owner’s objective: choose what evidence to collect before replacing equipment to prevent interrupted interpretation sessions.',
  rows:[row('pause','Session B was interrupted from 14:10 to 14:18. The front desk issued two charging adapters at 14:12.'),
    row('status','The interview room reservation stayed active throughout.')],
  frames:[
    {past:['The two adapters were issued to the lobby events team. Neither adapter was connected to a device used in Session B.'],
     unknown:['The session log does not establish what caused the interruption.']},
    {past:['In two independently logged earlier sessions on the same handset, loss of battery power caused the call to drop and a connected adapter allowed the handset to restart.',
       'The handset telemetry for Session B reports a battery shutdown at 14:10. The equipment record ties one issued adapter to that exact handset, which restarted at 14:17.']},
  ]},
 {id:'late-evidence',objective:'Owner’s objective: select which records should govern fee exceptions for future community workshop registrations.',
  rows:[row('early','On October 24 the organizer attempted to apply an early-bird fee to registration 419, but the billing record used the standard fee. The application timestamp is missing from the imported record.')],
  frames:[
    {at:time,expect:['The signed schedule grants the early-bird rate to applications received before midnight October 23.'],
     unknown:['The organizer has not seen the authoritative submission timestamp.']},
    {at:later,expect:['The signed schedule grants the early-bird rate to applications received before midnight October 23.'],
     past:['On October 25 the signed archive restored the exact submission receipt: registration 419 arrived at 23:41 on October 23. The procedure log confirms billing used import time, not receipt time.']},
  ]},
 {id:'value-without-failure',objective:'Owner’s objective: decide how to increase the number of approved exhibit records before opening, without reducing accuracy.',
  rows:[row('method','Two teams processed the same 40 exhibit records. Both met the acceptance standard. Team Birch entered entries by hand in 62 minutes. Team Elm used the approved batch import with a review pass in 23 minutes.'),
   row('snacks','Team Elm ordered coffee during the same hour.')],
  frames:[
    {past:['Independent activity logs show both processing teams have spare capacity, while every approved record must wait two days for the same mandatory conservation review. Entering records faster cannot make more rows ready for that review.']},
    {past:['The independent review log shows no conservation queue and no change to its review time. Entry shifts are at capacity, and the pending records are blocked only at entry.']},
  ]},
];

async function run(rows,objective,frame){
 const at=frame?.at??time;
 const refs=frame?{current_objective:['objective']}:null;
 const sourceRows=[...rows,...(frame?[row('objective',objective)]:[])];
 const keys={expect:'prior_expectations',past:'prior_experience',limits:'current_constraints',unknown:'open_uncertainties'};
 for(const [key,role] of Object.entries(keys)){
  if(!frame?.[key]?.length)continue;
  refs[role]=frame[key].map((value,i)=>{
   const id=key+'-'+i;
   sourceRows.push(row(id,value,key==='past'&&at===later?later:time));
   return id;
  });
 }
 const snapshot=createUniverseSnapshot({...scope,evidence:sourceRows});
 let captured;
 let providerShape;
 const out=await discoverLearningInUniverse({snapshot,asOf:at,decisionContextRefs:refs,reasoner:{reason:ctx=>{
  captured=ctx;
  return proposeUniverseLearning({...ctx,model,fetchImpl:async (url,options)=>{
   const req=JSON.parse(options.body);
   providerShape={...req,input:req.input.slice(0,1)};
   const started=Date.now();
   try{
    const response=await fetch(url,options);
    const copy=await response.clone().json().catch(()=>null);
    console.log(JSON.stringify({provider_status:response.status,response_status:copy?.status??null,
     error_code:copy?.error?.code??null,elapsed_ms:Date.now()-started}));
    return response;
   }catch(e){
    console.log(JSON.stringify({transport_error:e.name,elapsed_ms:Date.now()-started}));
    throw e;
   }
  }});
 }}});
 assert.ok(['PROVISIONAL_LEARNING_PROPOSED','NO_LEARNING_PROPOSED'].includes(out.status),out.status);
 assert.equal(out.execution_authorized,false);
 assert.equal(out.learning_persisted,false);
 assert.ok(out.candidates.every(x=>x.provenance.model_id===model&&x.independently_verified===false));
 return {out,captured,providerShape};
}
for(const {id,rows,objective,frames} of fixtures){
 const results=await Promise.all([null,...frames].map(frame=>run(rows,objective,frame)));
 for(const x of results.slice(1)){
  assert.deepEqual(x.captured.observations,results[0].captured.observations);
  assert.deepEqual(x.providerShape,results[0].providerShape);
 }
 console.log(JSON.stringify({case:id,lanes:['focal_only','context_a','context_b'].map((lane,i)=>({
  lane,...results[i].out})),synthetic_only:true,frozen_benchmark_executed:false}));
}
