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
test('empty semantic proposals cannot certify alignment or erase the unresolved exact source',async()=>{
 assert.equal((await gateway([])).state,'INDETERMINATE_MISSING_EVIDENCE');
 const message='Do not deploy the update.';
 const origin=Universe.receiveAuthenticatedOrigin({...args,message,observedAt:'2026-11-03T00:00:00Z'});
 const d=Universe.assessOutgoingSignalConstraints({...args,origin,semanticReview:[],answer:'I will deploy the update.'});
 assert.equal(d.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.ok(d.coverage.pending_source_passage_count);
 assert.equal(d.coverage.separate_comparison_available,false);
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

test('authenticated final review sees exact returned text, no tools or unrelated context',async()=>{
 const {interpretPrivateChatRead,reviewPrivateSignalMeaning}=await import('../src/reality-model-gateway-v0.1.js');
 const origin=Universe.receiveAuthenticatedOrigin({...args,observedAt:'2026-12-13T20:00:00.000Z'});
 const response=x=>({ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(x)})});
 const readPlan=await interpretPrivateChatRead({...args,origin,model:'gpt-4.1-mini',fetchImpl:async()=>response({
  purpose:'CONVERSATION',evidence:'GENERAL',domains:[],qualifications:[],references:[],quote:args.message})});
 assert.ok(readPlan);
 let calls=0;
 const transport=async(url,opts)=>{
  calls++;
  const p=JSON.parse(opts.body);
  assert.equal(url,'https://api.openai.com/v1/responses');
  assert.equal(p.store,false);assert.equal(p.tools,undefined);
  assert.equal(p.text.format.name,'reality_final_signal_meaning');
  const data=JSON.parse(p.input[1].content);
  assert.deepEqual(data,{history:[],current:{source_ref:args.sourceRef,text:args.message},answer});
  return response({signal_review:[proposal]});
 };
 const result=await generateProportionalReadOnlyReply({...args,originSignal:origin,readPlan,integratedClaimReview:false,separateSignalReview:true,
  runtime:async()=>({mode:'FAST',answer,authority_granted:false,execution_authorized:false}),fetchImpl:transport});
 assert.equal(calls,1);assert.equal(result.answer,answer);
 assert.equal(result.signal_discrepancy.coverage.assessment_basis,'SEPARATE_SOURCE_BOUND_SEMANTIC_COMPARISON');
 assert.equal(result.signal_discrepancy.findings[0].classification,'SEMANTIC_UNCERTAINTY_LOST');
 assert.equal(result.execution_authorized,false);
 assert.equal(await reviewPrivateSignalMeaning({...args,origin,readPlan:{...readPlan},answer,model:'gpt-4.1-mini',fetchImpl:transport}),null);
 assert.equal(calls,1);
});

test('separate final review receives a rewritten answer rather than the superseded draft and bypasses public lookup',async()=>{
 const {interpretPrivateChatRead,reviewPrivateSignalMeaning}=await import('../src/reality-model-gateway-v0.1.js');
 const response=x=>({ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(x)})});
 const setup=async(message,purpose='CONVERSATION',evidence='GENERAL')=>{
  const origin=Universe.receiveAuthenticatedOrigin({...args,message,observedAt:'2026-12-13T20:00:00.000Z'});
  const readPlan=await interpretPrivateChatRead({...args,message,origin,model:'gpt-4.1-mini',fetchImpl:async()=>response({purpose,evidence,domains:[],qualifications:[],references:[],quote:message})});
  assert.ok(readPlan);
  return {message,originSignal:origin,readPlan};
 };
 const privateTurn=await setup('What could we do?');
 const draft='I will now deploy production code.';
 let reviewed;
 const r=await generateProportionalReadOnlyReply({...args,...privateTurn,integratedClaimReview:false,separateSignalReview:true,
  runtime:async()=>({mode:'FAST',answer:draft,authority_granted:false,execution_authorized:false}),
  fetchImpl:async(_url,opts)=>{const p=JSON.parse(opts.body);reviewed=JSON.parse(p.input[1].content).answer;return response({signal_review:[]});}});
 assert.notEqual(r.answer,draft);assert.equal(reviewed,r.answer);
 assert.equal(r.signal_discrepancy.state,'INDETERMINATE_MISSING_EVIDENCE');
 const publicTurn=await setup('What is the capital of France?','PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
 const unavailable=await reviewPrivateSignalMeaning({origin:publicTurn.originSignal,readPlan:publicTurn.readPlan,answer:'Paris.',model:'gpt-4.1-mini',apiKey:'fixture',fetchImpl:async()=>assert.fail('private review cannot run on a public request')});
 assert.equal(unavailable,null);
});

test('final semantic comparison can assess a saved private answer without admitting any evidence read plan',async()=>{
 const {reviewPrivateSignalMeaning}=await import('../src/reality-model-gateway-v0.1.js');
 const origin=Universe.receiveAuthenticatedOrigin({...args,observedAt:'2026-12-13T20:00:00.000Z'});
 let calls=0;
 const fetchImpl=async(_url,opts)=>{
  calls++;
  const body=JSON.parse(opts.body);
  assert.equal(body.text.format.name,'reality_final_signal_meaning');
  assert.equal(body.store,false);assert.equal(body.tools,undefined);
  return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({signal_review:[proposal]})})};
 };
 assert.deepEqual(await reviewPrivateSignalMeaning({origin,answer,apiKey:'fixture',model:'gpt-4.1-mini',fetchImpl}),[proposal]);
 assert.equal(await reviewPrivateSignalMeaning({origin:{...origin,packet:{...origin.packet,raw_content:'changed'}},answer,apiKey:'fixture',model:'gpt-4.1-mini',fetchImpl}),null);
 assert.equal(await reviewPrivateSignalMeaning({origin,readPlan:{purpose:'CONVERSATION'},answer,apiKey:'fixture',model:'gpt-4.1-mini',fetchImpl}),null);
 assert.equal(calls,1);
});
