import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createUniverseSnapshot, discoverLearningInUniverse, projectLearningDiscoveryWindow,
} from '../src/reality-universe-cognition-v0.1.js';
import {proposeUniverseLearning} from '../src/reality-model-gateway-v0.1.js';

const t='2026-10-12T00:00:00.000Z';
const scope={worldId:'world:a',continuityRootId:'root:a',worldlineId:'line:a'};
const row=(id,claim,overrides={})=>({
  kind:'OBSERVED',id,claim,world_id:scope.worldId,continuity_root_id:scope.continuityRootId,
  worldline_id:scope.worldlineId,source_refs:['private:receipt:'+id],assertion_time:t,
  execution_authorized:false,...overrides,
});
const snapshot=evidence=>createUniverseSnapshot({...scope,evidence});
const thought={
  claim:'A dispatch acknowledgement does not show custody transferred.',
  potential_use:'Check custody records before reporting deliveries complete.',
  applicability_limit:'Applies only when a dispatch acknowledgement does not certify custody.',
  alternative_explanation:'The receiving scanner was unavailable.',
  falsifying_observation:'An independently recorded custody receipt bound to the same item.',
};
const respond=candidates=>({model_response_id:'resp_fixture',model_id:'fixture',candidates});

test('as-of evidence excludes foreign, unscoped, superseded, future and predicted state',async()=>{
  const one=row('one','A record with unknown event time.');
  const alias={...one,id:'alias'};
  const two=row('two','Later corroboration.',{assertion_time:'2026-10-13T00:00:00.000Z'});
  const rows=[one,alias,two,row('three','foreign',{world_id:'world:b'}),
    row('four','wrong line',{worldline_id:'line:b'}),
    row('five','no grounds',{source_refs:[]}),
    row('six','future event',{effective_time:'2026-10-14T00:00:00.000Z'}),
    row('seven','future forecast',{kind:'PREDICTION'}),
    row('eight','superseded',{status:'SUPERSEDED'}),
    row('nine','unknown assertion time',{assertion_time:null})];
  const before=projectLearningDiscoveryWindow({snapshot:snapshot(rows),asOf:t});
  const after=projectLearningDiscoveryWindow({snapshot:snapshot(rows),asOf:'2026-10-13T00:00:00.000Z'});
  assert.deepEqual(before.observations.map(x=>x.statement),[one.claim]);
  assert.equal(before.observations[0].effective_time,null);
  assert.equal(after.observations.length,2);
  assert.notEqual(after.basis_sha256,before.basis_sha256);
  assert.equal(projectLearningDiscoveryWindow({snapshot:snapshot([...rows].reverse()),asOf:t}).basis_sha256,before.basis_sha256);
});

test('governed adapter receives no suggestion, label, raw receipt or scope and can abstain',async()=>{
  const x=snapshot([row('a','Signed shipment notice posted.',{lesson:'do not send'}),
    row('b','The same notice was forwarded.',{source_refs:['private:receipt:a'],expected:'do not send'})]);
  let request;
  const answer=await discoverLearningInUniverse({snapshot:x,asOf:t,reasoner:{
    reason:ctx=>proposeUniverseLearning({...ctx,model:'gpt-4.1-mini-2025-04-14',apiKey:'test',
      fetchImpl:async (url,opts)=>{
        assert.equal(url,'https://api.openai.com/v1/responses');
        request=JSON.parse(opts.body);
        return {ok:true,json:async()=>({status:'completed',id:'resp_fixture',model:request.model,
          output_text:JSON.stringify({candidates:[]})})};
      }})
  }});
  assert.equal(answer.status,'NO_LEARNING_PROPOSED');
  assert.equal(answer.learning_persisted,false);
  const sent=JSON.parse(request.input[1].content);
  assert.deepEqual(Object.keys(sent),['observations']);
  assert.deepEqual(sent.observations.map(x=>x.source_handles[0]),['s1','s1']);
  assert.equal(JSON.stringify(sent).includes('private:receipt'),false);
  assert.equal(JSON.stringify(sent).includes('do not send'),false);
  assert.equal(request.store,false);
  assert.equal(request.tools,undefined);
});

test('model hypotheses bind to exact source and remain provisional',async()=>{
 const x=snapshot([row('notice','Carrier posted departure.'),row('custody','No exact receipt from the customer.')]);
 const reasoner={reason:async ({observations})=>respond([{...thought,evidence_ids:observations.map(x=>x.evidence_id)}])};
 const out=await discoverLearningInUniverse({snapshot:x,asOf:t,reasoner});
 assert.equal(out.status,'PROVISIONAL_LEARNING_PROPOSED');
 const [candidate]=out.candidates;
 assert.equal(candidate.kind,'HYPOTHESIS');
 assert.equal(candidate.provenance.basis_sha256,out.basis_sha256);
 assert.equal(candidate.independently_verified,false);
 assert.equal(candidate.execution_authorized,false);
 assert.equal(out.learning_persisted,false);
 const different=await discoverLearningInUniverse({snapshot:x,asOf:t,reasoner:{
  reason:async ({observations})=>respond([{...thought,applicability_limit:'Only for terminals without custody readers.',
   evidence_ids:observations.map(x=>x.evidence_id)}])
 }});
 assert.notEqual(different.candidates[0].candidate_sha256,candidate.candidate_sha256);
});

test('invented and duplicate evidence IDs and model-supplied authority fail closed',async()=>{
 const x=snapshot([row('one','Operator logged delivery attempt.')]);
 for(const proposal of [{...thought,evidence_ids:['e99']},{...thought,evidence_ids:['e1','e1']},
   {...thought,evidence_ids:['e1'],execution_authorized:true}]){
  const result=await discoverLearningInUniverse({snapshot:x,asOf:t,reasoner:{reason:async()=>respond([proposal])}});
  assert.equal(result.status,'LEARNING_DISCOVERY_INVALID_PROPOSAL');
  assert.deepEqual(result.candidates,[]);
 }
});

test('availability failures and ambiguous windows are not abstentions',async()=>{
 const x=snapshot([row('one','A source record.')]);
 const bad=await discoverLearningInUniverse({snapshot:x,asOf:t,reasoner:{reason:async()=>null}});
 assert.equal(bad.status,'LEARNING_DISCOVERY_UNAVAILABLE');
 const dup=snapshot([row('one','A source record.'),row('one','A contradictory record.')]);
 assert.equal(projectLearningDiscoveryWindow({snapshot:dup,asOf:t}),null);
 const many=snapshot(Array.from({length:33},(_,i)=>row('id'+i,'A record.')));
 assert.equal(projectLearningDiscoveryWindow({snapshot:many,asOf:t}),null);
});

test('as-of decision context is separate and its exact roles and provenance bind the same focal input',async()=>{
 const focal=row('focal','The door closed at 11:04.');
 const objective=row('goal','Owner recorded: reduce disruption without changing opening hours.');
 const history=row('history','The previous delivery missed its scheduled receiving window.');
 const first=snapshot([focal,objective,history]);
 const second=snapshot([focal,objective,{...history,claim:'The previous delivery met its scheduled receiving window.'}]);
 const decisionContextRefs={current_objective:['goal'],prior_experience:['history']};
 const contexts=[];
 const reasoner={reason:async ctx=>{contexts.push(ctx);return respond([]);}};
 const a=await discoverLearningInUniverse({snapshot:first,asOf:t,decisionContextRefs,reasoner});
 const b=await discoverLearningInUniverse({snapshot:second,asOf:t,decisionContextRefs,reasoner});
 assert.deepEqual(contexts[0].observations,contexts[1].observations);
 assert.deepEqual(contexts[0].observations.map(x=>x.statement),[focal.claim]);
 assert.equal(contexts[0].decision_context.length,2);
 assert.equal(contexts[0].decision_context.find(x=>x.context_role==='current_objective').statement,objective.claim);
 assert.notEqual(a.basis_sha256,b.basis_sha256);
 const otherRole=projectLearningDiscoveryWindow({snapshot:first,asOf:t,
  decisionContextRefs:{current_objective:['goal'],current_constraints:['history']}});
 assert.notEqual(a.basis_sha256,otherRole.basis_sha256);
});

test('a future, foreign or replaced decision context cannot quietly be omitted or promoted',async()=>{
 const focal=row('focal','An observation.');
 for(const overrides of [{world_id:'foreign'},{assertion_time:'2026-10-13T00:00:00Z'},
   {status:'SUPERSEDED'},{status:'CONTESTED'},{execution_authorized:true}]){
  const x=snapshot([focal,row('goal','A reported objective.',overrides)]);
  const result=await discoverLearningInUniverse({snapshot:x,asOf:t,
    decisionContextRefs:{current_objective:['goal']},reasoner:{reason:()=>assert.fail('invalid context crossed gateway')}});
  assert.equal(result.status,'LEARNING_DISCOVERY_UNAVAILABLE');
 }
 assert.equal(projectLearningDiscoveryWindow({snapshot:snapshot([focal]),asOf:t,
  decisionContextRefs:{current_objective:['missing']}}),null);
});

test('contexts can be cited as evidence but still cannot verify a proposal',async()=>{
 const x=snapshot([row('one','A relay switched.'),row('two','The operator wants reliable service.')]);
 let sent;
 const answer=await discoverLearningInUniverse({snapshot:x,asOf:t,decisionContextRefs:{current_objective:['two']},reasoner:{
  reason:ctx=>proposeUniverseLearning({...ctx,apiKey:'test',fetchImpl:async (url,options)=>{
   sent=JSON.parse(JSON.parse(options.body).input[1].content);
   return {ok:true,json:async()=>({status:'completed',id:'resp_pair',model:'test-model',
    output_text:JSON.stringify({candidates:[{...thought,evidence_ids:[sent.observations[0].evidence_id,sent.decision_context[0].evidence_id]}]})})};
  }})
 }});
 assert.equal(sent.decision_context.length,1);
 assert.ok(!JSON.stringify(sent).includes('private:receipt:two'));
 assert.equal(answer.candidates[0].evidence[1].context_role,'current_objective');
 assert.equal(answer.candidates[0].independently_verified,false);
 assert.equal(answer.learning_persisted,false);
});
