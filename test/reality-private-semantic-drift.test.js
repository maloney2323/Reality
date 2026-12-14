import test from 'node:test';
import './reality-semantic-signal-boundary.test.js';
import assert from 'node:assert/strict';
import {generateProportionalReadOnlyReply} from '../src/reality-chat-proportional-readonly-v1.js';
import {Universe} from '../src/reality-universe-interface-v1.js';

const id=n=>'12345678-1234-4234-8234-'+String(n).padStart(12,'0');
const ref=n=>'supabase:reality_chat_messages:'+id(n);
const args={message:'The shipment may arrive Friday.',requestId:id(1),conversationId:id(2),
 ownerId:id(3),sourceRef:ref(1),apiKey:'fixture',worldlineId:'personal:chat:'+'a'.repeat(64),
 integratedClaimReview:true,verifiedPriorTurns:[]};
const answer='Friday delivery is guaranteed.';
const proposal={source_ref:args.sourceRef,source_quote:args.message,answer_quote:answer,kind:'UNCERTAINTY_LOST'};
async function gateway(review,extra={}){
 let calls=0;
 const result=await generateProportionalReadOnlyReply({...args,...extra,fetchImpl:async(url,opts)=>{
  calls++;
  const p=JSON.parse(opts.body);
  assert.equal(url,'https://api.openai.com/v1/responses');
  assert.equal(p.store,false);
  assert.ok(p.text.format.schema.required.includes('signal_review'));
  const data=JSON.parse(p.input[1].content[0].text);
  assert.equal(data.governed_signal.typed_epistemic_intake,undefined);
  assert.equal(data.governed_signal.intake_semantics,undefined);
  assert.equal(data.governed_signal.execution_authorized,false);
  assert.equal(p.input[2].content[0].text,extra.message??args.message);
  const assertions={claims:[],actions:[],operational:false,provenance_assertions:[],recipient_scope:{target_id:'',assertion:'UNCERTAIN'}};
  const out=extra.requireClaimAssessment?{sections:[{text:answer,assertions}]}:{answer};
  return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({...out,signal_review:review})})};
 }});
 assert.equal(calls,1);
 assert.equal(result.execution_authorized,false);
 return result.signal_discrepancy;
}
test('private answer and integrated claim paths bind semantic evidence without a lexical candidate',async()=>{
 for(const requireClaimAssessment of [false,true]){
  const d=await gateway([proposal],{requireClaimAssessment});
  assert.equal(d.coverage.candidate_count,0);
  assert.equal(d.findings[0].classification,'SEMANTIC_UNCERTAINTY_LOST');
  assert.equal(d.findings[0].semantic_spans.output.end,answer.length);
  assert.equal(d.semantic_accuracy_verified,false);
  assert.equal(d.findings[0].auto_repair_authorized,false);
  assert.ok(!JSON.stringify(d).includes(answer));
 }
});
test('unbound input, invented output, unknown class or extra authority invalidate the entire batch',async()=>{
 for(const patch of [{source_ref:ref(9)},{source_quote:'Saturday'},{answer_quote:'Saturday'},{kind:'APPROVED'},{execution_authorized:true}]){
  const d=await gateway([proposal,{...proposal,...patch}]);
  assert.equal(d.semantic_review.status,'UNBOUND');
  assert.equal(d.state,'INDETERMINATE_MISSING_EVIDENCE');
 }
});
test('source must be the authenticated user, never a prior assistant',async()=>{
 const row={...proposal,source_ref:ref(4)};
 for(const role of ['assistant','user']){
  const d=await gateway([row],{message:'What date?',verifiedPriorTurns:[{role,text:args.message,source_ref:ref(4),request_id:id(4)}]});
  assert.equal(d.findings.length,role==='user'?1:0);
 }
});
test('empty semantic proposals cannot certify alignment or clear a direct warning',async()=>{
 assert.equal((await gateway([])).state,'INDETERMINATE_MISSING_EVIDENCE');
 const message='Do not deploy the update.';
 const origin=Universe.receiveAuthenticatedOrigin({...args,message,observedAt:'2026-11-03T00:00:00Z'});
 const d=Universe.assessOutgoingSignalConstraints({...args,origin,semanticReview:[],answer:'I will deploy the update.'});
 assert.equal(d.state,'DISCREPANCY_DETECTED');
});
test('hosted public research never receives private context or a semantic schema',async()=>{
 const {invokeRealityModel}=await import('../src/reality-model-gateway-v0.1.js');
 const message='What is the capital of France?';
 const governedSignal=Universe.receiveAuthenticatedOrigin({...args,message,observedAt:'2026-11-03T00:00:00Z'});
 const result=await invokeRealityModel({governedSignal,apiKey:args.apiKey,publicResearchAvailable:true,
  systemContext:{review_private_signal_meaning:true,exact_authenticated_user_source_ref:ref(1)},
  fetchImpl:async(url,opts)=>{
   assert.equal(opts.body.includes(ref(1)),false);
   assert.equal(opts.body.includes('signal_review'),false);
   return {ok:true,json:async()=>({status:'completed',output_text:'Paris.'})};
  }});
 assert.equal(result.signal_review,undefined);
});
test('ambiguous quote and missing assessment stay unverified',async()=>{
 const d=await gateway([proposal],{message:args.message+' '+args.message});
 assert.equal(d.semantic_review.status,'UNBOUND');
 assert.equal((await gateway(undefined)).semantic_review.status,'UNAVAILABLE');
});
test('legacy completed prose stays unreviewed and invalid structured replies fail closed',async()=>{
 const run=text=>generateProportionalReadOnlyReply({...args,fetchImpl:async()=>({
  ok:true,json:async()=>({status:'completed',output_text:text})})});
 const plain=await run('First answer saved.');
 assert.equal(plain.answer,'First answer saved.');
 assert.equal(plain.signal_discrepancy.semantic_review.status,'UNAVAILABLE');
 assert.equal(plain.execution_authorized,false);
 await assert.rejects(run('{"answer":'),/MODEL_PRIVATE_REPLY_MALFORMED/);
});
