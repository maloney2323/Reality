import assert from 'node:assert/strict';
import {test} from 'node:test';
import {createUniverseSnapshot, discoverLearningInUniverse} from '../src/reality-universe-cognition-v0.1.js';
import {assessUniverseLearning} from '../src/reality-model-gateway-v0.1.js';

const at='2026-10-24T00:00:00Z';
const scope={worldId:'world:e',continuityRootId:'root:e',worldlineId:'line:e'};
const row=(id,claim)=>({id,claim,kind:'OBSERVED',assertion_time:at,world_id:scope.worldId,
  continuity_root_id:scope.continuityRootId,worldline_id:scope.worldlineId,
  source_refs:['private-receipt:'+id],execution_authorized:false});
const snapshot=createUniverseSnapshot({...scope,evidence:[
  row('count','Cabinet A was closed.'),row('log','The log covers Cabinet A only.'),
  row('goal','Decide which cabinet checks can be skipped today.'),
]});
const options={snapshot,asOf:at,decisionContextRefs:{current_objective:['goal']}};
const answer={model_id:'model',model_response_id:'resp_discovery'};
const reviewId={model_id:'model',model_response_id:'resp_assessment'};
const reasoner={reason:({observations:[first]})=>({...answer,candidates:[{
  claim:'All cabinets were closed.',potential_use:'Skip all checks.',applicability_limit:'One log.',
  alternative_explanation:'Only a subset was observed.',falsifying_observation:'An open cabinet.',
  evidence_ids:[first.evidence_id],
}]})};
const reply=({observations})=>({...reviewId,assessments:[{
  index:0,finding:'Cabinet A was closed.',evidence_ids:[observations.find(x=>x.statement==='Cabinet A was closed.').evidence_id],
  would_change_decision:false,decision_effect:'Keep the same checks.',uncertainty:'Other cabinets were not observed.',
  resolving_evidence:'A dated check for the other cabinets.',
}]});
const run=(assess)=>discoverLearningInUniverse({...options,reasoner,reviewer:{assess}});

test('review can narrow and preserve a fact without deeming it a lesson',async()=>{
  let seen;
  const out=await run(input=>{seen=input;return reply(input)});
  assert.equal(out.provisional_review.status,'PROVISIONAL_ASSESSMENT_COMPLETE');
  assert.equal(seen.observations.length,2);
  assert.equal(seen.decision_context.length,1);
  assert.ok(!JSON.stringify(seen).includes('private-receipt'));
  assert.equal(out.candidates[0].claim,'All cabinets were closed.');
  const [a]=out.provisional_review.assessments;
  assert.equal(a.finding,'Cabinet A was closed.');
  assert.equal(a.candidate_sha256,out.candidates[0].candidate_sha256);
  assert.equal(a.provenance.basis_sha256,out.basis_sha256);
  assert.equal(a.evidence[0].evidence.source_refs[0],'private-receipt:count');
  assert.equal(a.suggested_for_further_review,false);
  assert.equal(a.independently_verified,false);
  assert.equal(out.learning_persisted,false);
  assert.equal(out.execution_authorized,false);
});

test('useful narrowed finding remains only a proposal; editing assessment changes its hash',async()=>{
 const a=await run(input=>{const r=reply(input);r.assessments[0].would_change_decision=true;r.assessments[0].decision_effect='Review the other cabinets instead of treating them as closed.';return r;});
 const b=await run(reply);
 assert.equal(a.provisional_review.assessments[0].suggested_for_further_review,true);
 assert.notEqual(a.provisional_review.assessments[0].assessment_sha256,b.provisional_review.assessments[0].assessment_sha256);
 assert.equal(a.provisional_review.assessments[0].execution_authorized,false);
 assert.equal(a.provisional_review.assessments[0].independently_verified,false);
});

test('rejects invented quotes and foreign IDs, unsupported narrowing, missing rows or promotion fields',async()=>{
 const modifiers=[
  r=>{r.assessments[0].quote='All cabinets were closed.'},
  r=>{r.assessments[0].evidence_ids=['e404']},
  r=>{r.assessments[0].evidence_ids=[]},
  r=>{r.assessments=[]},
  r=>{r.assessments[0].independently_verified=true},
  r=>{r.model_response_id='resp_discovery'},
 ];
 for(const alter of modifiers){
  const out=await run(input=>{const r=reply(input);alter(r);return r;});
  assert.equal(out.provisional_review.status,'ASSESSMENT_INVALID');
  assert.deepEqual(out.provisional_review.assessments,[]);
  assert.equal(out.candidates[0].independently_verified,false);
 }
});

test('review failure is not abstention, and no candidates means no review call',async()=>{
 const unavailable=await run(()=>{throw Error('network')});
 assert.equal(unavailable.provisional_review.status,'ASSESSMENT_UNAVAILABLE');
 let calls=0;
 const none=await discoverLearningInUniverse({...options,
  reasoner:{reason:()=>({...answer,candidates:[]})},reviewer:{assess:()=>{calls++}}});
 assert.equal(none.status,'NO_LEARNING_PROPOSED');
 assert.equal(calls,0);
});

test('bounded gateway has no tools or storage and treats quotes as untrusted data',async()=>{
 let req;
 const response=await assessUniverseLearning({observations:[{statement:'data',evidence_id:'e1'}],decision_context:[],
  candidates:[{index:0}],model:'gpt-4.1-mini-2025-04-14',apiKey:'mock',fetchImpl:async(_url,o)=>{
    req=JSON.parse(o.body);
    return new Response(JSON.stringify({id:'resp_gateway',model:'test_model',status:'completed',
      output:[{type:'message',content:[{type:'output_text',text:'{"assessments":[]}'}]}]}));
  }});
 assert.equal(response?.model_response_id,'resp_gateway');
 assert.equal(req.store,false);
 assert.equal(req.temperature,0);
 assert.equal(req.tools,undefined);
 assert.equal(req.text.format.strict,true);
 assert.match(req.input[0].content,/untrusted/i);
 assert.equal(await assessUniverseLearning({observations:Array(33).fill({}),decision_context:[],candidates:[{}]}),null);
});


test('a finding clipped at the old provider character limit stays provisional and unusable',async()=>{
 const out=await run(input=>{
  const r=reply(input);
  r.assessments[0].finding='x'.repeat(350);
  return r;
 });
 assert.equal(out.provisional_review.status,'ASSESSMENT_INVALID');
 assert.deepEqual(out.provisional_review.assessments,[]);
 assert.equal(out.learning_persisted,false);
});
