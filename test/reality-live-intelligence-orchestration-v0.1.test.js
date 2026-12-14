import test from 'node:test';
import assert from 'node:assert/strict';
import { runLiveIntelligenceOrchestration,requiresCompatibilitySourceReport } from '../src/reality-live-intelligence-orchestration-v0.1.js';

import { createRawSignalPacket,cleanFragmentedSignal } from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import { canExecute } from '../src/reality-governed-work-runtime-v0.1.js';

test('compatibility publication uses exact meaning, not known operational phrases',()=>{
 const workBridge={plain_chat_can_dispatch_workers:false};
 const cases=[
  ['Make sure the vendor gets our decision before closing.','ACTION_CANDIDATE',true],
  ['Que el proveedor reciba la decisión antes de cerrar.','ACTION_CANDIDATE',true],
  ['Explain why a shift can outlive its worker and warrant.','CONVERSATIONAL',false],
  ['Compara dos formas de llevar un turno.','CONVERSATIONAL',false]
 ];
 for(const [message,mode,required] of cases){
  const governedSignal=cleanFragmentedSignal({packet:createRawSignalPacket({message,source:'COMPATIBILITY_USER_MESSAGE'})});
  assert.equal(requiresCompatibilitySourceReport({
   workBridge,governedSignal,materialityProposal:{mode,quote:message}
  }),required,message);
 }
});

test('an unresolved or foreign meaning cannot downgrade source rendering',()=>{
 const message='Tell me whether our records show that the work was accepted.';
 const governedSignal=cleanFragmentedSignal({packet:createRawSignalPacket({message,source:'COMPATIBILITY_USER_MESSAGE'})});
 const workBridge={plain_chat_can_dispatch_workers:false};
 for(const materialityProposal of [null,{mode:'CONVERSATIONAL',quote:'a different turn'},
  {mode:'PENDING_SEMANTIC_REVIEW',quote:message}])
  assert.equal(requiresCompatibilitySourceReport({workBridge,governedSignal,materialityProposal}),true);
 assert.equal(requiresCompatibilitySourceReport({workBridge,governedSignal,
  turnInterpretation:{purpose:'STATUS'},materialityProposal:{mode:'CONVERSATIONAL',quote:message}
 }),true);
 assert.equal(requiresCompatibilitySourceReport({governedSignal}),false);
});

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


test('compatibility prose cannot guess a repository, connector, or authorize an unresolved action',async()=>{
 for(const message of ['Create a GitHub issue in client/returns.', 'Plasma la incidencia en el registro del cliente.']){
  const result=await runLiveIntelligenceOrchestration({message,apiKey:'test-key',fetchImpl:async(url,options)=>{
   const body=JSON.parse(options.body);
   const output=body.text?.format?.name==='reality_compatibility_materiality'?
    JSON.stringify({mode:'ACTION_CANDIDATE',quote:message}):
    'GitHub\nIssue title: Test report\nIssue body: File it in maloney2323/Reality.';
   assert.equal(url,'https://api.openai.com/v1/responses');
   return {ok:true,json:async()=>({id:'response-fixture',status:'completed',output_text:output})};
  }});
  assert.equal(result.mode,'ACTION_CANDIDATE');
  assert.equal(result.work.intent.statement,message);
  assert.equal(result.work.preflight.status,'CLARIFICATION_REQUIRED');
  assert.equal(result.work.preflight.execution_permitted,false);
  const item=result.work.workflow.work_items[0];
  assert.equal(item.status,'SCOPE_UNRESOLVED');
  assert.equal(item.connector,null);
  assert.equal(item.operation,'SCOPE_UNRESOLVED');
  assert.equal(canExecute({workItem:item}).allowed,false);
  assert.deepEqual(item.inputs,[]);
  assert.deepEqual(result.work.authorization_request.allowed_operations,[]);
  assert.equal(result.work.authorization_request.authorization_id,null);
  assert.equal(result.work.authorization_request.authorized,false);
  assert.doesNotMatch(JSON.stringify(result.work),/maloney2323|create_issue|external_send/);
  assert.equal(result.execution.status,'NOT_EXECUTED');
 }
});
