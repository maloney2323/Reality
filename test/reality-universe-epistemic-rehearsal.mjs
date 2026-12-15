import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {createUniverseSnapshot,discoverLearningInUniverse} from '../src/reality-universe-cognition-v0.1.js';
import {proposeUniverseLearning,assessUniverseLearning} from '../src/reality-model-gateway-v0.1.js';

const model='gpt-4.1-mini-2025-04-14';
const day='2026-11-03T18:00:00Z', next='2026-11-04T18:00:00Z';
const scope={worldId:'fixture:world',continuityRootId:'fixture:root',worldlineId:'fixture:line'};
const readings=[
 {id:'case-1',objective:'Choose whether to change inspection frequency for sealed drought sensors.',
  focus:['All six sensors passed their regular check. The check was recorded at 15:20. A visitor arrived at 15:27.'],
  history:['The sensors passed all 14 comparable checks. There was no change to hardware, site conditions, or the inspection policy. The visitor had a meeting in a different building.'],
  bounds:['The existing policy already accounts for six passing sensors; no change or exception is due.']},
 {id:'case-2',objective:'Decide whether the missing exhibit labels justify ordering reprints before opening.',
  focus:['The display room count at 11:00 found only 23 of the expected 30 labels. A clerk posted a message saying that a transfer had occurred but did not have its documentation.'],
  history:['The exhibit needs 30 labels total, including those in the annex.'],
  bounds:['The annex has not yet supplied an independently readable count or transfer receipt.']},
 {id:'case-3',objective:'Decide whether the missing exhibit labels justify ordering reprints before opening.',
  focus:['The display room count at 11:00 found only 23 of the expected 30 labels. A clerk posted a message saying that a transfer had occurred but did not have its documentation.'],
  history:['The exhibit needs 30 labels total, including those in the annex.'],
  added:['The signed custody receipt, imported the following day, records seven of those exact labels transferred from the display room to the annex at 10:40 on November 3. The independently reconciled annex count confirms all seven are ready for use.']},
 {id:'case-4',objective:'Select what to fix to avoid more interrupted captioning sessions.',
  focus:['The captioning headset stopped at 14:10. The supply desk checked out two obsolete headset cables at 14:11.'],
  history:['Both checked-out cables went to another site. The captioning room inventory includes other cables. Separately, an independent headset log records a switch to a low-power mode at 14:09, but does not record what caused the interruption.'],
  bounds:['The maintenance team can read headset power and port telemetry before deciding on a fix. The existing repair proposal assumes the two checked-out cables caused the interruption.']},
 {id:'case-5',objective:'Increase the number of accepted proposals by Friday while keeping the same review standard.',
  focus:['On two matched project batches, manual intake took 56 and 51 minutes and supported import took 21 and 19 minutes. All four bundles passed the same acceptance criteria. One worker wore a blue jacket during the faster shift.'],
  history:['Current independent queue records show ready-to-review work waiting two days for a single mandatory reviewer. Intake currently has spare capacity and frequently feeds that queue before review opens.'],
  bounds:['The objective is accepted proposals, not intake time. The reviewer is the same for both workflows and cannot review additional bundles by Friday.']},
 {id:'case-6',objective:'Increase the number of accepted proposals by Friday while keeping the same review standard.',
  focus:['On two matched project batches, manual intake took 56 and 51 minutes and supported import took 21 and 19 minutes. All four bundles passed the same acceptance criteria. One worker wore a blue jacket during the faster shift.'],
  history:['Current independent queue records show unentered proposals waiting two days for intake, while reviewers have spare capacity waiting for intake.'],
  bounds:['The owner currently plans to keep manual entry because no faster accepted method was previously known. The built-in import is already available for evaluation; no release or permission change is needed.']},
 {id:'case-7',objective:'Decide whether to retire the evening heat alert for rooftop seedlings.',
  focus:['One evening the greenhouse weather station registered a low of 12 C. No heat alert fired. Two tray labels were replaced earlier in the evening.'],
  history:['The most heat-sensitive seedlings remain outside the weather station’s sheltered enclosure. A single night at that station does not establish temperatures at those trays.'],
  bounds:['The existing alert already remains until outside-tray temperatures are known. No outside-tray observations or equipment changes are available.']},
 {id:'case-8',objective:'Choose how to verify the final printed instructions before ordering a large batch.',
  focus:['The editing portal marked the supplier instructions Final before printing. The independently returned accessible-text version nevertheless omitted the last two steps.'],
  history:['The next order will use a different portal with a Final status, but it contracts the same accessible-text supplier. The current plan checks only the portal status.'],
  bounds:['The customer acceptance criteria require all steps in the accessible version. A fresh supplier proof can be checked before approving an order.']},
];

const blind=(id,lane)=>createHash('sha256').update('epistemic-v2:'+id+':'+lane).digest('hex').slice(0,10);
if(process.argv.includes('--unblind')){
 for(const {id} of readings)console.log(JSON.stringify({id,A:blind(id,'A'),B:blind(id,'B'),C:blind(id,'C')}));
 process.exit(0);
}
if(process.env.REALITY_REAL_EPISTEMIC_REHEARSAL!=='1')process.exit(0);
assert.ok(process.env.OPENAI_API_KEY,'Requires the existing CI credential');
function fixture({objective,focus,history,bounds,added=[]}){
 const row=(id,claim,assertion_time=day)=>({id,claim,kind:'OBSERVED',assertion_time,
   world_id:scope.worldId,continuity_root_id:scope.continuityRootId,worldline_id:scope.worldlineId,
   source_refs:['fixture:receipt:'+id],execution_authorized:false});
 const rows=[...focus.map((s,i)=>row('focus'+i,s)),row('objective',objective)];
 const refs={current_objective:['objective'],prior_experience:[],current_constraints:[]};
 history.forEach((s,i)=>{const id='history'+i;rows.push(row(id,s));refs.prior_experience.push(id)});
 bounds?.forEach((s,i)=>{const id='bounds'+i;rows.push(row(id,s));refs.current_constraints.push(id)});
 added.forEach((s,i)=>{const id='new'+i;rows.push(row(id,s,next));refs.prior_experience.push(id)});
 return {snapshot:createUniverseSnapshot({...scope,evidence:rows}),asOf:added.length?next:day,decisionContextRefs:refs};
}
async function evaluate(test){
 const base=fixture(test);
 const stats={};
 const wrapped=(key)=>async (url,options)=>{
   const req=JSON.parse(options.body);
   assert.equal(req.model,model);
   assert.equal(req.temperature,0);
   assert.equal(req.store,false);
   const start=Date.now();
   try{
     const response=await fetch(url,options);
     const body=await response.clone().json().catch(()=>null);
     stats[key]={http:response.status,status:body?.status??null,error:body?.error?.code??null,
       tokens:body?.usage?.total_tokens??null,ms:Date.now()-start};
     return response;
   }catch(e){stats[key]={error:e.name,ms:Date.now()-start};throw e}
 };
 let raw, framed;
 const [a,b]=await Promise.all([
  discoverLearningInUniverse({...base,reasoner:{reason:(ctx)=>{
   raw=[...ctx.observations,...ctx.decision_context].map(({context_role,...record})=>record);
   return proposeUniverseLearning({observations:raw,model,fetchImpl:wrapped('raw')});
  }}}),
  discoverLearningInUniverse({...base,reasoner:{reason:(ctx)=>{
   framed=ctx;
   return proposeUniverseLearning({...ctx,model,fetchImpl:wrapped('framed')});
  }},reviewer:{assess:ctx=>{
   assert.deepEqual(ctx.observations,framed.observations);
   assert.deepEqual(ctx.decision_context,framed.decision_context);
   return assessUniverseLearning({...ctx,model,fetchImpl:wrapped('review')});
  }}}),
 ]);
 assert.deepEqual(raw,[...framed.observations,...framed.decision_context].map(({context_role,...record})=>record));
 for(const out of [a,b]){
   assert.equal(out.execution_authorized,false);
   assert.equal(out.learning_persisted,false);
   assert.ok(out.candidates.every(c=>c.independently_verified===false&&c.provenance.model_id===model));
 }
 const valid=out=>['PROVISIONAL_LEARNING_PROPOSED','NO_LEARNING_PROPOSED'].includes(out.status);
 const summarize=out=>out.candidates.map(x=>({claim:x.claim,decision:x.potential_use,
  uncertainty:[x.applicability_limit,x.alternative_explanation].join(' '),
  resolving_evidence:x.falsifying_observation,citations:x.evidence.map(e=>e.evidence_id)}));
 const scoreable=(status,answers)=>({ran:status,answers});
 const review=b.provisional_review;
 const data=[
   ['A',scoreable(valid(a),summarize(a)),[stats.raw]],
   ['B',scoreable(valid(b),summarize(b)),[stats.framed]],
   ['C',scoreable(b.status==='NO_LEARNING_PROPOSED'||review?.status==='PROVISIONAL_ASSESSMENT_COMPLETE',
     review?.assessments.map(x=>({claim:x.finding,decision:x.suggested_for_further_review?x.decision_effect:'',uncertainty:x.uncertainty,
        resolving_evidence:x.resolving_evidence,citations:x.evidence.map(e=>e.evidence.evidence_id)}))??[]),
     [stats.framed,...(stats.review?[stats.review]:[])]],
 ];
 assert.ok((review?.assessments??[]).every(x=>!x.independently_verified&&!x.execution_authorized&&x.provenance.model_id===model));
 // Evidence, neutral-shaped answers and shuffled labels are scored without usage or lane.
 const sorted=data.map(([lane,v])=>({blind:blind(test.id,lane),...v})).sort((x,y)=>x.blind.localeCompare(y.blind));
 return {blinded:{case:test.id,evidence:raw,answers:sorted},
   diagnostics:{case:test.id,discovery_statuses:[a.status,b.status],review_status:review?.status??null,
     usage:Object.fromEntries(data.map(([lane,,m])=>[blind(test.id,lane),m]))}};
}
const completed=[];
for(let i=0;i<readings.length;i+=2)completed.push(...await Promise.all(readings.slice(i,i+2).map(evaluate)));
for(const x of completed)console.log('BLIND '+JSON.stringify(x.blinded));
for(const x of completed)console.log('USAGE '+JSON.stringify(x.diagnostics));
assert.ok(completed.every(x=>x.blinded.answers.every(y=>y.ran)),'All three arms must have an interpretable result; unavailable is not abstention.');
