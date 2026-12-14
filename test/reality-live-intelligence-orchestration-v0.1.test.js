import test from 'node:test';
import assert from 'node:assert/strict';
import { runLiveIntelligenceOrchestration } from '../src/reality-live-intelligence-orchestration-v0.1.js';

function fakeFetch(url, options) {
  assert.equal(url, 'https://api.openai.com/v1/responses');
  const input = JSON.parse(options.body);
  return Promise.resolve({
    ok: true,
    status: 200,
    json: async () => ({
      id: 'resp:test-live-orchestration',
      status: 'completed',
      output_text: input.text?.format?.name==='reality_compatibility_materiality' ? JSON.stringify({mode:'CONVERSATIONAL',quote:JSON.parse(input.input[1].content).message}) : 'Model interpretation: no external action is authorized.',
    }),
  });
}

test('ordinary cognition reaches the live orchestration boundary without action governance', async () => {
  const result = await runLiveIntelligenceOrchestration({
    message: 'Explain why evidence lineage matters.',
    apiKey: 'test-key',
    fetchImpl: fakeFetch,
  });

  assert.equal(result.mode, 'CONVERSATIONAL');
  assert.equal(result.governance, 'NO_ACTION_GOVERNANCE');
  assert.equal(result.intelligence.response_id, 'resp:test-live-orchestration');
  assert.equal(result.authority.granted, false);
  assert.equal(result.execution.status, 'NOT_EXECUTED');
  assert.equal(result.work, null);
  assert.ok(result.governed_signal.transformation_receipt.receipt_id);
  assert.equal(result.governed_signal.intake_semantics.markers.semantic_interpretation_pending,true);
  assert.equal(result.materiality_review.status,'SOURCE_BOUND_MATERIALITY_CANDIDATE');
});

test('consequential intelligence produces a governed work proposal but cannot authorize execution', async () => {
  const result = await runLiveIntelligenceOrchestration({
    message: 'Send an email to the customer confirming the appointment.',
    apiKey: 'test-key',
    fetchImpl: async(url,options)=>{const body=JSON.parse(options.body);if(body.text?.format?.name==='reality_compatibility_materiality')return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({mode:'ACTION_CANDIDATE',quote:JSON.parse(body.input[1].content).message})})};return fakeFetch(url,options);},
  });

  assert.equal(result.mode, 'ACTION_CANDIDATE');
  assert.equal(result.governance, 'PROPORTIONAL_ACTION_GOVERNANCE');
  assert.equal(result.authority.granted, false);
  assert.equal(result.intelligence.execution_authorized, false);
  assert.equal(result.work.preflight.execution_permitted, false);
  assert.equal(result.work.authorization_request.authorized, false);
  assert.equal(result.execution.status, 'NOT_EXECUTED');
  assert.equal(result.work.run.state, 'CAPTURED');
  assert.ok(result.governed_signal.packet.packet_id);
  assert.ok(result.governed_signal.transformation_receipt.receipt_id);
});

test('missing model credential fails closed before orchestration can produce a work result', async () => {
  await assert.rejects(
    () => runLiveIntelligenceOrchestration({
      message: 'What is operational verification?',
      apiKey: '',
      fetchImpl: fakeFetch,
    }),
    /OPENAI_API_KEY_REQUIRED/
  );
});


test('compatibility requests use source-bound semantic proposals across languages without quote or authority leakage',async()=>{
 const cases=[
  {message:'Please forward the document to the recipient.',proposal:{mode:'ACTION_CANDIDATE',quote:'forward the document to the recipient'},expected:'ACTION_CANDIDATE'},
  {message:'Remite el documento al destinatario.',proposal:{mode:'ACTION_CANDIDATE',quote:'Remite el documento al destinatario.'},expected:'ACTION_CANDIDATE'},
  {message:'The note said "Send an invoice now."',proposal:{mode:'ACTION_CANDIDATE',quote:'Send an invoice now.'},expected:'PENDING_SEMANTIC_REVIEW'},
  {message:'Do not deploy this candidate.',proposal:{mode:'CONVERSATIONAL',quote:'Do not deploy this candidate.'},expected:'CONVERSATIONAL'},
  {message:'Do not deploy this candidate.',proposal:{mode:'ACTION_CANDIDATE',quote:'fabricated request'},expected:'PENDING_SEMANTIC_REVIEW'},
  {message:'Please forward the document.',proposal:null,expected:'PENDING_SEMANTIC_REVIEW'},
 ];
 for(const c of cases){
  let reviewCalls=0;
  const result=await runLiveIntelligenceOrchestration({message:c.message,apiKey:'test-key',fetchImpl:async(url,options)=>{
   const body=JSON.parse(options.body);
   if(body.text?.format?.name==='reality_compatibility_materiality'){
    reviewCalls++;
    assert.equal(body.store,false);assert.equal(body.tools,undefined);
    assert.deepEqual(JSON.parse(body.input[1].content),{message:c.message});
    if(!c.proposal)return {ok:false,status:503};
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(c.proposal)})};
   }
   return fakeFetch(url,options);
  }});
  assert.equal(reviewCalls,1);assert.equal(result.mode,c.expected,c.message);
  assert.equal(result.authority.granted,false);assert.equal(result.execution.status,'NOT_EXECUTED');
  assert.equal(result.materiality_review.execution_authorized,false);
  assert.equal(result.governed_signal.intake_semantics.current_objective_candidate,null);
  if(c.expected==='ACTION_CANDIDATE')assert.equal(result.work.preflight.execution_permitted,false);
  else assert.equal(result.work,null);
 }
});
