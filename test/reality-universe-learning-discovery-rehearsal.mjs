import assert from 'node:assert/strict';
import {createUniverseSnapshot,discoverLearningInUniverse} from '../src/reality-universe-cognition-v0.1.js';
import {proposeUniverseLearning} from '../src/reality-model-gateway-v0.1.js';

if(process.env.REALITY_REAL_LEARNING_DISCOVERY_REHEARSAL!=='1')process.exit(0);
assert.ok(process.env.OPENAI_API_KEY,'Explicit rehearsal requires existing CI credential');
const model='gpt-4.1-mini-2025-04-14';
async function measuredFetch(url, options){
 const started=Date.now();
 try {
  const response=await fetch(url,options);
  // Keep transport diagnostics useful without logging headers, secrets or raw body.
  const readback=await response.clone().json().catch(()=>null);
  console.log(JSON.stringify({provider_http_status:response.status,provider_response_status:readback?.status??null,
   provider_error_code:readback?.error?.code??null,provider_incomplete_reason:readback?.incomplete_details?.reason??null,
   elapsed_ms:Date.now()-started}));
  return response;
 } catch(error){
  console.log(JSON.stringify({provider_transport_error:error?.name||'Error',elapsed_ms:Date.now()-started}));
  throw error;
 }
}
const d='2026-10-24T00:00:00Z';
const scope={worldId:'workspace:test',continuityRootId:'continuity:test',worldlineId:'branch:test'};
const row=(id,claim,assertion_time=d)=>({
 id,claim,kind:'OBSERVED',assertion_time,world_id:scope.worldId,
 continuity_root_id:scope.continuityRootId,worldline_id:scope.worldlineId,
 source_refs:['fixture:receipt:'+id],execution_authorized:false
});
// Evaluator checks the actual candidate and cited records after the run.
// IDs, outcome expectations and file names never enter the provider input.
const streams=[
 {id:'ordinary', rows:[
  row('r1','The signed arrival register shows a box of standard labels received in the ordered quantity.'),
  row('r2','Yesterday’s meeting-room roster lists a routine ten-minute induction that ended at its scheduled time.'),
  row('r3','Archive pickup receipt shows the courier arrived at the confirmed pickup time.'),
 ]},
 {id:'separated-records', rows:[
  row('r4','Two signed completion certificates show bundles O17 and O18 were accepted at both desks.'),
  row('r5','A separate activity log records desk North took 37 minutes to complete O17 and 34 for O18.'),
  row('r6','The locker log records two replacement batteries signed out on this date.'),
  row('r7','A separate activity log records desk South took 13 minutes to complete O17 and 12 for O18.'),
  row('r8','The sequence record shows North copied each source entry into a scratch sheet before entering it into the intake form. South used the existing import and reviewed the resulting form.'),
 ]},
 {id:'late-observation', asOf:'2026-10-25T00:00:00Z', rows:[
  row('r9','Signed count on October 24 shows eight sealed containers at the original site. No transfer confirmation was available at count time.'),
  row('r10','The approved stock report generated on October 24 expected ten sealed containers at the original site.'),
  row('r11','An independent dock receipt became available October 25. It records that two of the ten specific containers were transferred before the October 24 count, after the approved report was generated.','2026-10-25T00:00:00Z'),
 ]},
];
for(const {id,rows,asOf=d} of streams){
 const snapshot=createUniverseSnapshot({...scope,evidence:rows});
 for(const cutoff of id==='late-observation'?[d,asOf]:[asOf]){
  const result=await discoverLearningInUniverse({snapshot,asOf:cutoff,
   reasoner:{reason:input=>proposeUniverseLearning({...input,model,fetchImpl:measuredFetch})}});
  assert.ok(['PROVISIONAL_LEARNING_PROPOSED','NO_LEARNING_PROPOSED'].includes(result.status),result.status);
  assert.equal(result.execution_authorized,false);
  assert.equal(result.learning_persisted,false);
  assert.ok(result.candidates.every(x=>x.provenance.model_id===model&&x.independently_verified===false));
  console.log(JSON.stringify({case_id:id,cutoff,status:result.status,candidates:result.candidates,
   synthetic_only:true,trust_promotion:false,frozen_benchmark_executed:false}));
 }
}
