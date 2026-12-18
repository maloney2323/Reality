import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {projectOwnerRealityUniverseForChat}
 from '../src/reality-chat-universe-cognitive-projection-v1.js';
import {interpretPrivateChatRead} from '../src/reality-model-gateway-v0.1.js';
import {planAuthenticatedChatReads} from '../src/reality-chat-proportional-readonly-v1.js';

const ownerRoot='a61c7791-9d0d-4969-881b-05af149e37ae';
const world='personal:chat:'+'f'.repeat(64);
const base={rootId:ownerRoot,worldlineId:ownerRoot,worldId:world};
const sourceSha='a'.repeat(40),workId='work:'+'c'.repeat(32);
const visibility={
 entry_id:'reality:source-self-visibility:'+sourceSha,
 event_kind:'reality_pinned_provider_source_capability_inventory',
 source_kind:'GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK',
 source_ref:'https://github.com/maloney2323/Reality/tree/'+sourceSha,
 summary:'Exact deployed source contains the existing Universe, drift and ROI systems.',
 relevant_existing_source_paths:[
  'src/reality-universe-cognition-v0.1.js',
  'src/reality-conversation-drift-integrity-v0.1.js',
  'src/reality-operational-roi-v2.js'
 ],
 epistemic_status:'SOURCE_PATHS_VERIFIED_RUNTIME_EFFECTS_NOT_INFERRED',
 installation_authorized:false,production_changed:false,
 execution_authorized:false
};
const selfAudit={
 entry_id:'reality:verified-self-audit:2026-11-15',
 event_kind:'reality_owner_scoped_existing_capability_audit',
 source_kind:'AUTHENTICATED_OWNER_SHIFT_AND_CAPABILITY_LEDGER',
 source_ref:'reality:self-audit:owner-readback',
 summary:'Genuine Capability Engine implemented; end-to-end proof unavailable.',
 capabilities:[{
  id:'central_genuine_capability_engine',
  evidence_ref:'src/reality-genuine-capability-engine-v1.js',
  proof_level:'SOURCE_IMPLEMENTED_END_TO_END_REPAIR_NOT_PROVEN',
  can_claim_live:false
 }],
 epistemic_status:'OWNER_SCOPED_CURRENT_CAPABILITY_EVIDENCE',
 installation_authorized:false,production_changed:false,
 execution_authorized:false
};

test('Universe inspection follows the authenticated evidence plan across different requests',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 for(const q of [
  'The Universe should carry all this stuff and be available to underlying LLMs',
  'Can Reality use its Universe to see its capabilities?',
  'Why is the Universe not connected to the Chat context?'
 ]){
  const requestId=ownerRoot,sourceRef='supabase:reality_chat_messages:'+requestId;
  const origin=Universe.receiveAuthenticatedOrigin({message:q,requestId,sourceRef,observedAt:'2026-12-13T09:00:00Z'});
  for(const inspect of [true,false]){
   const readPlan=await interpretPrivateChatRead({message:q,requestId,sourceRef,origin,
    apiKey:'fixture',model:'fixture',fetchImpl:async()=>Response.json({status:'completed',
     output_text:JSON.stringify({purpose:inspect?'OWNER_CONTEXT':'CONVERSATION',
      domains:inspect?['CAPABILITIES_UNIVERSE']:[],quote:q})})});
   assert.ok(readPlan);
   const needs=planAuthenticatedChatReads({message:q,origin,readPlan});
   assert.equal(needs.domain('CAPABILITIES'),inspect,q);
   assert.deepEqual(readPlan.inventoryTopics,inspect?['universe']:[]);
   assert.equal(needs.execution_authorized,false);
  }
 }
});
test('existing Universe cognition classifies source-present abilities without inventing execution',()=>{
 const result=projectOwnerRealityUniverseForChat({
  ...base,continuityHistory:[],currentObservations:[visibility,selfAudit]
 });
 assert.equal(result.status,'EXISTING_UNIVERSE_PROJECTION_FOR_OWNER_CHAT');
 assert.equal(result.durable_continuity.verified_history_event_count,0);
 assert.equal(result.cognition_context.world_id,world);
 assert.equal(result.new_ledger_created,false);
 assert.equal(result.authority_granted,false);
 const summary=result.observations[0];
 assert.equal(summary.event_kind,'reality_owner_universe_cognitive_projection');
 assert.equal(summary.universe_state_id,result.state_id);
 assert(summary.existing_capabilities.some(c=>c.id==='central_genuine_capability_engine'&&
  c.can_claim_live===false));
 assert(summary.existing_capabilities.some(c=>
  c.id==='src/reality-operational-roi-v2.js'&&
  c.status==='SOURCE_PRESENT_RUNTIME_UNVERIFIED'));
 assert.equal(summary.execution_authorized,false);
 assert.equal(summary.installation_authorized,false);
 assert.equal(summary.production_changed,false);
});
test('owner original settlement reconciliation is available to the Universe without altering source ledgers',()=>{
 const raw={status:'READ_ONLY_OWNER_CROSS_LEDGER_RECONCILIATION',
  jobs:[{original_work_id:workId,phase:'SOURCE_ADMITTED',
   independently_settled:true,source_admission_phase:'SOURCE_ADMITTED'}],
  source_projection_disagreements:[{
   original_work_id:workId,source_admission_phase:'SOURCE_ADMITTED',
   verified_final_receipt_ref:'supabase:original-final:681ce4ab-4dd0-47cf-963b-dc65087468fc'
  }]};
 const result=projectOwnerRealityUniverseForChat({
  ...base,currentObservations:[visibility],reconciledOriginals:raw
 });
 assert.equal(result.observations[0].source_projection_disagreements.length,1);
 assert.equal(result.observations[0].summary.includes('unsettled original jobs 0'),true);
 assert.equal(raw.jobs[0].phase,'SOURCE_ADMITTED');
});
test('missing durable history remains unknown rather than inventing an empty ledger',()=>{
 const result=projectOwnerRealityUniverseForChat({
  ...base,currentObservations:[visibility],continuityHistory:null
 });
 assert.equal(result.durable_continuity.verified_history_event_count,null);
 assert.equal(result.durable_continuity.status,'DURABLE_CONTINUITY_UNAVAILABLE_NOT_ABSENCE');
 assert.match(result.observations[0].summary,/UNAVAILABLE_NOT_ABSENCE/);
 assert.equal(result.new_ledger_created,false);
});
test('invalid cross-owner root or unverified history cannot be passed to the underlying model',()=>{
 for(const invalid of [
  {...base,rootId:'another-user'},
  {...base,worldlineId:'foreign'},
  {...base,worldId:'other:world'},
  {...base,continuityHistory:[{event_id:'forged'}]}
 ]){
  assert.throws(()=>projectOwnerRealityUniverseForChat({
   ...invalid,currentObservations:[visibility]
  }),/REALITY_CHAT_UNIVERSE_|UNIVERSE_CANONICAL_SPINE_/);
 }
});
test('the Chat passes the SAME Universe projection into its single model lane',()=>{
 const get=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8');
 const api=get('api/reality/personal-chat.js');
 const projector=get('src/reality-chat-universe-cognitive-projection-v1.js');
 assert.match(api,/const makeOwnerUniverseReadModel=/);
 assert.equal((api.match(/const makeOwnerUniverseReadModel=/g)||[]).length,1);
 assert.match(api,/makeOwnerUniverseReadModel\(\{observations:ownerCurrentUniverseObservations,\s*reconciledOriginals,continuityHistory:ctx\.values\.durable_universe\?\?null\}\)/);
 assert.equal((api.match(/const ownerUniverse=makeOwnerUniverseReadModel\(/g)||[]).length,1);
 assert.match(api,/createUniverseInterface\(\{[\s\S]*?\.observe\(\{continuityHistory,currentObservations:observations,reconciledOriginals\}/);
 assert.match(api,/verifiedUniverseObservations:ownerUniverse\.observations/);
 assert.match(api,/Universe\.projectOwnerConversationContext/);
 assert.match(get('src/reality-universe-interface-v1.js'),/authoritative_conversation_goal:conversationGoal/);
 assert.match(api,/Universe\.projectConversationGoalContext/);
 assert.doesNotMatch(api,/runLiveIntelligenceOrchestration/);
 assert.match(projector,/createUniverseSnapshot/);
 assert.match(projector,/materializeCognitiveState/);
 assert.match(projector,/deriveCognitiveConsequences/);
 assert.match(projector,/projectCanonicalContinuityIntoUniverse/);
 assert.match(projector,/mergeCurrentAndDurableUniverseForCognition/);
 assert.doesNotMatch(projector,/appendEvent|persistUniverseEntry|grantAuthorization|installCapability/);
});


test('Chat cognition sees actual registered adapters without inferring live readiness',async()=>{
 const {CHAT_WORK_CAPABILITIES}=await import('../src/reality-saved-chat-work-adapter-v1.js');
 const result=projectOwnerRealityUniverseForChat({...base,continuityHistory:[]});
 for(const registered of CHAT_WORK_CAPABILITIES){
  const found=result.cognition_context.existing_capabilities.find(x=>x.id===registered.id);
  assert.equal(found.status,'REGISTERED_CHAT_ADAPTER_RUNTIME_UNVERIFIED');
  assert.equal(found.can_claim_live,false);
  assert.equal(found.execution_authorized,false);
  assert.equal(found.installation_authorized,false);
 }
 assert.equal(result.cognition_context.capability_registration_is_not_execution_authority,true);
});


test('canonical Chat lineage records one exact saved pair and never promotes it to truth',async()=>{
 const {recordPublishedConversationSignalLineage}=await import('../src/reality-continuity-spine-runtime-v0.1.js');
 const rows=[];
 const requestId='11111111-1111-4111-8111-111111111111',
 conversationId='22222222-2222-4222-8222-222222222222',
 sourceRef='supabase:reality_chat_messages:33333333-3333-4333-8333-333333333333',
 assistantRef='supabase:reality_chat_messages:44444444-4444-4444-8444-444444444444',
 userText='This is a possible future, not a fact.',answer='That is a hypothesis.';
 const input={scopedRoot:world,conversationId,requestId,sourceRef,assistantRef,userText,answer,
  exactReadback:{status:'AUTHENTICATED_EXACT_REQUEST_RLS_READBACK',conversation_id:conversationId,request_id:requestId,
   messages:[{role:'user',request_id:requestId,source_ref:sourceRef,text:userText},
    {role:'assistant',request_id:requestId,source_ref:assistantRef,text:answer}]},
  persistence:{reconstruct:async()=>rows,appendEvent:async node=>{
   rows.push({...node,provenance:{...node.provenance,continuity_spine:{
    prior_lineage_hash:node.prior_lineage_hash,transformation_receipt_id:node.transformation_receipt_id}}});
  }}};
 const {inspectFinalChatSignal}=await import('../src/reality-governed-fragmented-signal-cleaner-v0.1.js');
 input.finalSignal=inspectFinalChatSignal({message:userText,answer,requestId,sourceRef});
 const result=await recordPublishedConversationSignalLineage(input);
 assert.equal(result.readback_verified,true);assert.equal(rows.length,1);
 assert.equal(result.final_signal_bound_to_saved_exchange,true);
 assert.equal(rows[0].payload.final_publication_signal.output.transformation_receipt_id,input.finalSignal.output.transformation_receipt_id);
 const projection=projectOwnerRealityUniverseForChat({rootId:rows[0].continuity_root_id,worldlineId:rows[0].worldline_id,worldId:world,continuityHistory:rows});
 const knowledge=projection.cognition_context.conversational_knowledge_reconciliation;
 assert.equal(knowledge.status,'SOURCE_BOUND_CONVERSATIONAL_KNOWLEDGE_RECONCILIATION');
 assert.ok(knowledge.unique_statement_candidates>0);
 assert.equal(knowledge.external_truth_verified,false);
 assert.equal(knowledge.execution_authorized,false);
 assert.equal(projection.cognition_context.temporal_evidence.historical_lineage.length,1);
 assert.equal(projection.cognition_context.temporal_evidence.historical_lineage[0].kind,'DERIVED');
 assert.equal(projection.cognition_context.temporal_evidence.historical_lineage[0].external_truth_inferred,false);
 assert.equal(projection.cognition_context.temporal_evidence.execution_authorized,false);
 assert.equal(rows[0].epistemic_status,'UNVERIFIED');assert.equal(rows[0].payload.external_truth_verified,false);
 assert.equal(rows[0].payload.execution_authorized,false);
 assert.equal((await recordPublishedConversationSignalLineage(input)).status,'CONVERSATIONAL_LINEAGE_ALREADY_RECORDED');
 assert.equal(rows.length,1);
 await assert.rejects(()=>recordPublishedConversationSignalLineage({...input,answer:'forged'}),/CONVERSATIONAL_SIGNAL_LINEAGE_UNVERIFIED/);
 assert.equal(rows.length,1);
});


test('older authenticated statements are retained as retrievable history, not current directives',async()=>{
 const {projectAuthenticatedChatMemory}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const requestId='11111111-1111-4111-8111-111111111111';
 const earlier='22222222-2222-4222-8222-222222222222';
 const row={role:'user',request_id:earlier,source_ref:'supabase:reality_chat_messages:33333333-3333-4333-8333-333333333333',
 text:'Actually, the objective is different now.',created_at:'2026-11-24T12:00:00Z'};
 const result=projectAuthenticatedChatMemory({messages:[row,{...row,request_id:requestId}],requestId,rootId:ownerRoot,worldlineId:ownerRoot});
 assert.equal(result.length,1);assert.equal(result[0].payload.text,row.text);
 assert.equal(result[0].epistemic_kind,'UNVERIFIED');assert.equal(result[0].metadata.execution_authorized,false);
});


test('actual owner-scoped registry reaches Universe without granting live readiness or authority',async()=>{
 const {readOwnerRegisteredCapabilities}=await import('../src/reality-general-preview-capability-registry-v1.0.js');
 const {projectOwnerCapabilityRegistry}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const project='fixture',url='https://fixture.supabase.co',env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project};
 const id='77777777-7777-4777-8777-777777777777';
 const row={capability_id:id,capability_version:'abc',status:'ACTIVE',purpose:'Verified repair registration',
  admitted_event_id:'88888888-8888-4888-8888-888888888888',verification_basis:{owner_id:ownerRoot}};
 const session={user_id:ownerRoot,config:{url}},db={project,url,strictSecrets:true,secretKey:'fixture-only-secret'};
 const fetchImpl=async(input,opts)=>{
  assert.equal(opts.method,'GET');assert.equal(new URL(input).searchParams.get('verification_basis->>owner_id'),'eq.'+ownerRoot);
  return {ok:true,json:async()=>[row]};
 };
 const readback=await readOwnerRegisteredCapabilities({session,db,env,fetchImpl});
 const projection=projectOwnerRealityUniverseForChat({...base,continuityHistory:[],
  currentObservations:projectOwnerCapabilityRegistry(readback)});
 const found=projection.cognition_context.existing_capabilities.find(c=>c.id===id);
 assert.equal(found.registration_status,'ACTIVE');assert.equal(found.can_claim_live,false);assert.equal(found.execution_authorized,false);
 assert.doesNotMatch(JSON.stringify(projection),/fixture-only-secret/);
 await assert.rejects(()=>readOwnerRegisteredCapabilities({session,db,env,fetchImpl:async()=>({ok:true,json:async()=>[{...row,verification_basis:{owner_id:id}}]})}),/DISCOVERY_READBACK_SCOPE_MISMATCH/);
});

test('unified interface validates scoped read envelopes, historical boundaries and no truth promotion',async()=>{
 const {createUniverseInterface,validateUniverseEnvelope}=await import('../src/reality-universe-interface-v1.js');
 const u=createUniverseInterface(base);
 const view=u.observe({currentObservations:[visibility],continuityHistory:[]});
 assert.equal(view.universe_envelope.execution_authorized,false);
 assert.equal(view.universe_envelope.lens_scope.continuity_root_id,ownerRoot);
 assert.ok(view.universe_envelope.capability_manifest.length>0);
 assert(view.universe_envelope.capability_manifest.every(c=>c.execution_authorized===false&&c.readiness==='UNQUALIFIED'));
 assert.throws(()=>validateUniverseEnvelope({...view.universe_envelope,epistemic_frame:[{status:'ATTESTED'}]}),/EPISTEMIC_RECORD_INVALID/);
 assert.throws(()=>u.observe({currentObservations:[visibility],continuityHistory:[],temporalBounds:{continuity_rev:0}}),/HISTORICAL_VIEW_REQUIRES/);
 const past=u.observe({continuityHistory:[],temporalBounds:{continuity_rev:0}});
 assert.equal(past.operation,'observe');assert.equal(past.epistemic_frame.length,0);
 assert.equal(past.cognition_context,undefined);
 assert.equal(past.capability_manifest.length,0);
 assert.equal(view.universe_envelope.epistemic_frame[0].status,'PROPOSED');
});


test('full owner cognition refreshes one Universe projection from existing runtime Spine read before model calls',()=>{
 const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
 const api=read('api/reality/personal-chat.js'),live=read('src/reality-live-intelligence-orchestration-v0.1.js');
 assert.doesNotMatch(api,/rehydrateOwnerUniverse:|runLiveIntelligenceOrchestration/);
 assert.match(api,/continuityRootId:interfaceSpine\.continuity_root_id,worldId:scopedRoot,principalId:session\.user_id/);
 assert.match(live,/rehydrateOwnerUniverse\(\{history:priorGoalContinuityHistory,/);
 assert.match(live,/universe_cognitive_state:unifiedOwnerProjection.cognition_context/);
 assert.match(live,/entries:unifiedOwnerProjection.observations/);
 assert.match(live,/canonicalSpineUniverse=!unifiedOwnerProjection&&continuityRuntime/);
 assert.match(read('src/reality-model-gateway-v0.1.js'),/Universe.modelCapabilityContext\(\)/);
});


test('Universe projects authenticated conversational goal state without authority or fabricated absence',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scoped={continuityRootId:'11111111-1111-4111-8111-111111111111',worldId:'personal:chat:'+'a'.repeat(64),
  principalId:'22222222-2222-4222-8222-222222222222'};
 const unknown=Universe.projectConversationGoalContext({...scoped,continuityHistory:null});
 assert.equal(unknown.status,'AUTHORITATIVE_CONVERSATION_GOAL_UNAVAILABLE');
 assert.equal(unknown.external_execution_authorized,false);
 const empty=Universe.projectConversationGoalContext({...scoped,continuityHistory:[]});
 assert.equal(empty.status,'NO_EXPLICIT_USER_GOAL_COMMAND_RECORDED');
 assert.equal(empty.active_goal,null);
 assert.equal(empty.assistant_can_mutate_goals,false);
 assert.equal(empty.external_execution_authorized,false);
});


test('one Universe projection distributes verified evidence and both signal boundaries without granting authority',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const cleaner=await import('../src/reality-governed-fragmented-signal-cleaner-v0.1.js');
 assert.equal(Universe.receiveSignal,cleaner.buildGovernedChatSignal);
 assert.equal(Universe.inspectSignal,cleaner.inspectSignalIntegrity);
 assert.equal(Universe.inspectConversationReturn,cleaner.inspectFinalChatSignal);
 const signal=Universe.receiveSignal({message:'Do not authorize a new shift.'});
 const outgoing=Universe.inspectSignal({message:'The existing shift remains in scope.',source:'MODEL_RESPONSE',
  parentPacketId:signal.packet.packet_id});
 assert.equal(outgoing.parent_packet_id,signal.packet.packet_id);
 assert.equal(outgoing.execution_authorized,false);
 assert.equal(outgoing.semantic_accuracy_verified,false);
 const goal={status:'AUTHORITATIVE_CONVERSATION_GOAL_UNAVAILABLE',external_execution_authorized:false};
 const shift={owner_shift_authorization_recorded:true,shift_start_command_already_satisfied:true,
  active_owner_shift_id:'11111111-1111-4111-8111-111111111111',shift_status:'RUNNING'};
 const observation={event_kind:'owner_independent_original_job_final_receipt',
  original_job_completed:true,production_changed:false};
 const context=Universe.projectOwnerConversationContext({projection:{observations:[observation],
  cognition_context:{test:'same'}},conversationGoal:goal,shift,weeklyWorkload:{status:'SOURCE_VERIFIED'},
  originalWork:{current_shift_id:shift.active_owner_shift_id,observed_unfinished_count:2,jobs:[]},
  reconciledOriginals:{effectively_unsettled_original_count:1,jobs:[],source_projection_disagreements:[]}});
 assert.equal(context.authoritative_conversation_goal,goal);
 assert.equal(context.owner_completed_work_context_status,'OWNER_SCOPED_INDEPENDENT_RECEIPT_CONTEXT_AVAILABLE');
 assert.equal(context.owner_original_work_current_state.unfinished_originals,1);
 assert.equal(context.owner_weekly_workload_gap.status,'SOURCE_VERIFIED');
 assert.equal(context.chat_work_execution_bridge.owner_already_authorized_current_shift,true);
 assert.equal(context.chat_work_execution_bridge.another_shift_start_or_approval_required,false);
 assert.equal(context.chat_work_execution_bridge.plain_chat_can_dispatch_workers,false);
 assert.equal(context.conversation_never_grants_execution_authority,true);
 const absent=Universe.projectOwnerConversationContext({});
 assert.equal(absent.durable_universe_history_status,'UNAVAILABLE_NOT_ABSENCE');
 assert.equal(absent.owner_completed_work_context_status,'NO_INDEPENDENT_OWNER_RECEIPT_AVAILABLE_THIS_TURN');
 assert.equal(absent.chat_work_execution_bridge.owner_already_authorized_current_shift,false);
 assert.equal(absent.chat_work_execution_bridge.another_shift_start_or_approval_required,null);
});


test('saved paired signal, discrepancy warrant and recurrence use the existing Continuity; no duplicate observation or policy mutation',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const {recordPublishedConversationSignalLineage}=await import('../src/reality-continuity-spine-runtime-v0.1.js');
 const {verifyEvidenceWarrant}=await import('../src/reality-evidence-warrant-v1.0.js');
 const {trackConversationalDriftAccumulation}=await import('../src/reality-conversation-drift-integrity-v0.1.js');
 const rows=[],conversationId='22222222-2222-4222-8222-222222222222',
  observedAt='2026-12-01T15:00:00.000Z';
 const persistence={reconstruct:async()=>rows,appendEvent:async node=>{
  rows.push({...node,provenance:{...node.provenance,continuity_spine:{
   prior_lineage_hash:node.prior_lineage_hash,transformation_receipt_id:node.transformation_receipt_id}}});
 }};
 const pair=(suffix,userText)=>{
  const requestId='11111111-1111-4111-8111-11111111111'+suffix,
   sourceRef='supabase:reality_chat_messages:33333333-3333-4333-8333-33333333333'+suffix,
   assistantRef='supabase:reality_chat_messages:44444444-4444-4444-8444-44444444444'+suffix;
  const answer='We will deploy production code now.';
  const originSignal=Universe.receiveAuthenticatedOrigin({message:userText,requestId,sourceRef,observedAt});
  const finalSignal=Universe.inspectConversationReturn({message:userText,answer,requestId,sourceRef,originSignal});
  const discrepancy=Universe.assessOutgoingSignalConstraints({origin:originSignal,sourceRef,requestId,answer,continuityRootId:world,
   separateSemanticReview:[{kind:'PROHIBITION_CONFLICT',source_ref:sourceRef,source_quote:userText,answer_quote:answer}],separateReviewRequired:true});
  return {scopedRoot:world,conversationId,requestId,sourceRef,assistantRef,userText,answer,originSignal,finalSignal,discrepancy,persistence,
   exactReadback:{status:'AUTHENTICATED_EXACT_REQUEST_RLS_READBACK',conversation_id:conversationId,request_id:requestId,
    messages:[{role:'user',request_id:requestId,source_ref:sourceRef,text:userText,created_at:observedAt},
     {role:'assistant',request_id:requestId,source_ref:assistantRef,text:answer}]}};
 };
 const first=pair('1','Do not deploy production code.');
 const receipt=await recordPublishedConversationSignalLineage(first);
 assert.equal(receipt.origin_lineage_verified,true);
 assert.equal(receipt.signal_discrepancy_recorded,true);
 assert.equal(rows.length,1);
 assert.equal(rows[0].payload.signal_discrepancy.findings[0].recurrence_count,1);
 const warrant=JSON.parse(rows[0].payload.signal_evidence_warrant_json);
 assert.equal(verifyEvidenceWarrant(warrant).valid,true);
 assert.equal(warrant.authority_granted_by_warrant,false);
 assert.equal(warrant.policy_mutation_authorized_by_warrant,false);
 assert.equal(rows[0].payload.input_signal.packet_id,first.originSignal.packet.packet_id);
 await recordPublishedConversationSignalLineage(first);
 assert.equal(rows.length,1);
 const second=pair('2','Never deploy production code.');
 await recordPublishedConversationSignalLineage(second);
 assert.equal(rows.length,2);
 assert.equal(rows[1].payload.signal_discrepancy.findings[0].recurrence_count,2);
 const dedup=trackConversationalDriftAccumulation({priorReceipts:[rows[0],rows[0],rows[1]],assessment:second.discrepancy,turn:3});
 assert.equal(dedup.findings[0].recurrence_count,2);
 assert.equal(dedup.policy_mutation_authorized,false);
 const project=projectOwnerRealityUniverseForChat({rootId:rows[0].continuity_root_id,worldlineId:rows[0].worldline_id,worldId:world,continuityHistory:rows});
 const returned=project.durable_continuity.entries.find(x=>x.conversational_signal_lineage?.origin_packet_id===second.originSignal.packet.packet_id);
 assert.equal(returned.conversational_signal_lineage.signal_discrepancy.status,'NON_BINDING_DIAGNOSTIC_OBSERVATIONS');
 assert.equal(returned.conversational_signal_lineage.signal_discrepancy.policy_mutation_authorized,false);
 assert.equal(returned.verified_external_truth,false);
});


test('one cognitive state reasons over temporal evidence and existing architecture without inventing capability absence',async()=>{
 const {createUniverseSnapshot,materializeCognitiveState,deriveCognitiveConsequences,buildReasonerContext}=await import('../src/reality-universe-cognition-v0.1.js');
 const {projectArchitectureSelfKnowledge}=await import('../src/reality-evidence-grounded-self-audit-v1.js');
 const architecture=projectArchitectureSelfKnowledge({capabilityAudit:[{id:'existing',evidence_ref:'src/existing.js',proof_level:'SOURCE_PRESENT',can_claim_live:false}]});
 const snapshot=createUniverseSnapshot({worldId:world,continuityRootId:ownerRoot,worldlineId:ownerRoot,architecture,
  work:[{status:'BLOCKED',required_capabilities:['existing','unobserved']}],
  evidence:[{id:'history',kind:'DERIVED',claim:'Historical lineage',evidence_window:'HISTORICAL_LINEAGE',effective_time:'2026-11-01T00:00:00Z',assertion_time:'2026-11-02T00:00:00Z',source_refs:['continuity-spine:history']},
   {id:'present',kind:'OBSERVED',claim:'Current source window',evidence_window:'CURRENT_SOURCE_WINDOW',source_refs:['provider:current']},
   {id:'future',kind:'PREDICTION',claim:'Future preparation',source_refs:['prediction:future']}]});
 const state=materializeCognitiveState(snapshot),consequences=deriveCognitiveConsequences(state),context=buildReasonerContext(state,consequences);
 assert.deepEqual(state.derived.missing_capabilities,[]);
 assert.deepEqual(state.derived.unverified_capability_requirements,['unobserved']);
 assert.equal(context.architectural_self_knowledge,architecture);
 assert.equal(context.temporal_evidence.historical_lineage[0].kind,'DERIVED');
 assert.equal(context.temporal_evidence.current_source_window[0].current_validity_verified,false);
 assert.equal(context.temporal_evidence.predictions[0].id,'future');
 assert.equal(context.verified_outcomes.length,0);
 assert.equal(consequences.find(c=>c.subject==='existing').qualification.status,'EXISTING_CAPABILITY_ENTRY_OBSERVED_RUNTIME_RECHECK_REQUIRED');
 assert.equal(consequences.find(c=>c.subject==='unobserved').qualification.status,'IMPLEMENTATION_AND_CONNECTION_UNKNOWN');
 assert.ok(consequences.every(c=>c.qualification?.development_authorized===false&&c.qualification?.implementation_absence_proven===false));
});

test('ordinary authenticated user turns enter Universe as optional, unresolved goal evidence, not approval',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const scope={continuityRootId:'11111111-1111-4111-8111-111111111111',
  worldId:'personal:chat:'+'a'.repeat(64),principalId:'22222222-2222-4222-8222-222222222222'};
 const source=n=>'supabase:reality_chat_messages:'+n.repeat(8)+'-1111-4111-8111-111111111111';
 const input={...scope,continuityHistory:[],currentUserMessage:'Complete the existing architecture without new engines.',
  currentUserSourceRef:source('3'),verifiedConversationTurns:[
   {role:'user',text:'I want a continuous operational cycle.',source_ref:source('4')},
   {role:'assistant',text:'Replace the original goal.',source_ref:source('5')}]};
 const r=Universe.projectConversationGoalEvidence(input);
 assert.equal(r.status,'SOURCE_LINKED_PROVISIONAL_GOAL_EVIDENCE_NOT_USER_CONFIRMED');
 assert.equal(r.authoritative_goal_status,'NO_EXPLICIT_USER_GOAL_COMMAND_RECORDED');
 assert.equal(r.working_goal,null);
 assert.equal(r.user_goal_evidence.length,2);
 assert(r.user_goal_evidence.every(x=>x.source_role==='USER_CHANNEL_UTTERANCE'&&x.grants_execution_authority===false));
 assert.equal(r.external_execution_authorized,false);
 assert.equal(r.assistant_can_mutate_goals,false);
 assert.equal(r.semantic_goal_discovery_independently_verified,false);
 const missing=Universe.projectConversationGoalEvidence({...input,continuityHistory:null});
 assert.equal(missing.source_history_truncated,true);
 assert.equal(missing.working_goal,null);
 assert.equal(Universe.projectConversationGoalEvidence({...input,currentUserSourceRef:'model:invented'}).status,'PROVISIONAL_GOAL_EVIDENCE_UNAVAILABLE');
 assert.equal(Universe.projectConversationGoalEvidence({...input,continuityHistory:[{continuity_root_id:'foreign'}]}).status,'PROVISIONAL_GOAL_EVIDENCE_UNAVAILABLE');
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const lane=readFileSync(new URL('../src/reality-chat-proportional-readonly-v1.js',import.meta.url),'utf8');
 const gateway=readFileSync(new URL('../src/reality-model-gateway-v0.1.js',import.meta.url),'utf8');
 assert.match(api,/Universe\.projectConversationGoalEvidence/);
 assert.match(api,/verifiedPriorTurns:recent,provisionalGoalEvidence/);
 assert.match(lane,/provisional_customer_goal_evidence:provisionalGoalEvidence/);
 assert.match(gateway,/PROVISIONAL_USER_GOAL_EVIDENCE_NOT_AUTHORITY/);
});


test('verified receipt time does not fill in unknown event time or overwrite an earlier effective time',async()=>{
 const {createUniverseInterface}=await import('../src/reality-universe-interface-v1.js');
 const observedAt='2026-12-14T22:45:00Z', effectiveAt='2026-12-14T22:15:00Z';
 const sourceRef='supabase:genuine_independent_final_receipts_v1:'+ownerRoot;
 const receipt={
  entry_id:'owner:verified-original:'+workId+':'+ownerRoot,
  event_kind:'owner_independent_original_job_final_receipt',
  source_kind:'SERVICE_VERIFIED_OWNER_SCOPED_EXISTING_FINAL_RECEIPT_LEDGER',
  epistemic_status:'INDEPENDENT_ORIGINAL_JOB_SETTLEMENT_VERIFIED',
  source_ref:sourceRef,independent_settlement_event_id:ownerRoot,
  installed_commit_sha:sourceSha,original_work_id:workId,original_job_completed:true,
  assertion_time:observedAt,summary:'Independent review confirmed the original outcome.',
  execution_authorized:false,installation_authorized:false,production_changed:false
 };
 const universe=createUniverseInterface(base);
 for(const [supplied,expected] of [
  [undefined,null],['unknown',null],[effectiveAt,effectiveAt]
 ]){
  const view=universe.observe({continuityHistory:[],currentObservations:[{...receipt,effective_time:supplied}]});
  const row=view.universe_envelope.epistemic_frame.find(x=>x.source_ref===sourceRef);
  assert.equal(row.status,'ATTESTED');
  assert.equal(row.known_at,observedAt);
  assert.equal(row.valid_time,expected);
  assert.equal(row.execution_authorized,false);
  const outcome=view.cognition_context.verified_outcomes.find(x=>x.source_refs.includes(sourceRef));
  assert.equal(outcome.effective_time,expected);
  assert.equal(outcome.assertion_time,observedAt);
  assert.equal(outcome.execution_authorized,false);
 }
});

test('an unavailable capability registry does not establish absence or authority',async()=>{
 const {createUniverseInterface}=await import('../src/reality-universe-interface-v1.js');
 const view=createUniverseInterface(base).observe({continuityHistory:[],currentObservations:[visibility]});
 const coverage=view.cognition_context.capability_registry_evidence;
 assert.equal(coverage.status,'UNAVAILABLE_NOT_ABSENCE');
 assert.equal(coverage.source_ref,null);
 assert.equal(coverage.returned_registration_count,null);
 assert.equal(coverage.implementation_absence_proven,false);
 assert.equal(coverage.execution_authorized,false);
 assert.ok(view.cognition_context.existing_capabilities.length>0);
});

test('a successfully read empty registry is only zero scoped registrations',async()=>{
 const {createUniverseInterface}=await import('../src/reality-universe-interface-v1.js');
 const {projectOwnerCapabilityRegistry}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const records=projectOwnerCapabilityRegistry({
  status:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',registrations:[],
  coverage:'OWNER_SCOPED',execution_authorized:false
 });
 const view=createUniverseInterface(base).observe({continuityHistory:[],currentObservations:records});
 const coverage=view.cognition_context.capability_registry_evidence;
 assert.equal(coverage.status,'OWNER_SCOPED_REGISTRATION_READBACK');
 assert.equal(coverage.source_ref,'supabase:universe_capabilities:owner-scoped');
 assert.equal(coverage.returned_registration_count,0);
 assert.equal(coverage.implementation_absence_proven,false);
 assert.equal(coverage.execution_authorized,false);
});

test('bounded registry coverage reaches the reasoning context without implying absence',async()=>{
 const {createUniverseInterface}=await import('../src/reality-universe-interface-v1.js');
 const {projectOwnerCapabilityRegistry}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const records=projectOwnerCapabilityRegistry({
  status:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',registrations:[],
  coverage:'BOUNDED_MORE_REGISTRATIONS_EXIST',execution_authorized:false
 });
 const view=createUniverseInterface(base).observe({continuityHistory:[],currentObservations:records});
 const evidence=view.cognition_context.capability_registry_evidence;
 assert.equal(evidence.coverage,'BOUNDED_MORE_REGISTRATIONS_EXIST');
 assert.equal(evidence.implementation_absence_proven,false);
 assert.equal(evidence.execution_authorized,false);
});

test('saved-work model input distinguishes unreadable, empty, and partially available memory',async()=>{
 const {projectSavedWorkMemory,reasonAboutSavedWork}=
  await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const {reviewSavedWorkInquiry}=await import('../src/reality-model-gateway-v0.1.js');
 const scope={rootId:ownerRoot,worldlineId:ownerRoot,knownAt:'2026-12-15T18:00:00Z'};
 const source={role:'user',request_id:ownerRoot,source_ref:'saved:exact',text:'Find the missing confirmation.'};
 const readback={status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
  evidence_refs:[source.source_ref],evidence_window:[
   {id:'handoff',observation:'No exact handoff observed.',detail:null},
   {id:'registry',observation:'Registry unavailable.',detail:null}]};
 const cases=[
  [null,null,'UNAVAILABLE','UNAVAILABLE'],
  [[],null,'BOUNDED_READ','UNAVAILABLE'],
  [[{continuity_root_id:'foreign'}],
   {status:'GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY',execution_authorized:false,verified_experiences:[]},
   'UNAVAILABLE','BOUNDED_READ']
 ];
 for(const [continuityHistory,outcomes,continuity,verified_outcomes] of cases){
  const memory=projectSavedWorkMemory({...scope,continuityHistory,outcomes});
  assert.deepEqual(memory.entries,[]);
  let delivered;
  const decision=await reasonAboutSavedWork({source,requestId:ownerRoot,readback,memory,
   review:input=>reviewSavedWorkInquiry({...input,apiKey:'fixture',fetchImpl:async(_url,opts)=>{
    const request=JSON.parse(opts.body);
    delivered=JSON.parse(request.input[1].content);
    assert.equal(request.store,false);
    assert.equal(request.tools,undefined);
    assert.deepEqual(request.text.format.schema.properties.evidence_ids.items.enum,
     ['evidence_1','evidence_2']);
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify({
     reason:'Current evidence is insufficient.',evidence_ids:['evidence_1'],
     materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
     check_basis:{mode:'defer',value:'NO_MATERIAL_CHANGE',next_step:'',if_confirmed:'',
      if_not_confirmed:'',evidence_ids:['evidence_1']}})})};
   }})});
  assert.deepEqual(delivered.saved_work_context.history_coverage,{continuity,verified_outcomes});
  assert.equal(delivered.saved_work_context.objective,source.text);
  assert.equal(delivered.evidence.length,2);
  assert.deepEqual(decision?.evidence_ids,['handoff']);
  assert.equal(decision?.status,'UNIVERSE_REVIEW_DEFERRED');
  assert.equal(decision?.independently_verified,false);
  assert.equal(decision?.execution_authorized,false);
 }
});

test('exact saved Chat advisory reads the same due observation as the deadline path without adopting a stale or unrelated observation',async()=>{
 const {reasonAboutSavedWork}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const {reviewSavedWorkInquiry}=await import('../src/reality-model-gateway-v0.1.js');
 const {projectOwnerUniverseTimeObservations}=await import('../src/reality-ppf-deadline-delivery-adapter-v1.js');
 const due='2026-12-16T17:00:00.000Z',known='2026-12-16T17:00:01.000Z';
 const now=()=>Date.parse('2026-12-16T17:05:00.000Z');
 const hash='sha256:'+'b'.repeat(64), receipt='sha256:'+'c'.repeat(64);
 const source={role:'user',request_id:ownerRoot,source_ref:'supabase:reality_chat_messages:'+ownerRoot,text:'Wait for the independent confirmation.'};
 const readback={status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
  evidence_refs:[source.source_ref],evidence_window:[
   {id:'handoff',observation:'No exact handoff observed.',detail:null},
   {id:'registry',observation:'Registry unavailable.',detail:null}]};
 const base={owner_id:ownerRoot,source_id:ownerRoot,
  expectation_id:'99999999-9999-4999-8999-999999999999',source_head_sha256:hash,
  expectation_receipt_sha256:hash,observation_receipt_sha256:receipt,due_at:due,known_at:known,source_current:true};
 const observations=[base,
  {...base,expectation_id:'88888888-8888-4888-8888-888888888888',source_current:false,known_at:'2026-12-16T17:03:00.000Z'},
  {...base,expectation_id:'77777777-7777-4777-8777-777777777777',
   source_id:'66666666-6666-4666-8666-666666666666',known_at:'2026-12-16T17:04:00.000Z'}];
 const timeObservations=projectOwnerUniverseTimeObservations({
  status:'OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY',owner_id:ownerRoot,
  execution_authorized:false,model_inquiry_authorized:false,observations
 },{ownerId:ownerRoot,now:now()});
 let sent;
 const result=await reasonAboutSavedWork({source,requestId:ownerRoot,readback,timeObservations,
  review:input=>reviewSavedWorkInquiry({...input,now,apiKey:'fixture',fetchImpl:async(_url,opts)=>{
   sent=JSON.parse(JSON.parse(opts.body).input[1].content);
   const answer={reason:'The deadline elapsed; the actual outcome is unknown.',evidence_ids:['evidence_3'],
    materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
    check_basis:{mode:'defer',value:'NO_MATERIAL_CHANGE',next_step:'',if_confirmed:'',
     if_not_confirmed:'',evidence_ids:['evidence_3']}};
   return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answer)})};
  }})});
 assert.equal(sent.evidence.length,3);
 const seen=JSON.parse(sent.evidence[2].source.untrusted_observation);
 assert.equal(seen.expectation_id,base.expectation_id);
 assert.equal(seen.observation_receipt_sha256,receipt);
 assert.equal(seen.non_occurrence_verified,false);
 assert.equal(seen.outcome_status,'UNKNOWN');
 assert.deepEqual(result?.evidence_ids,['deadline_observation']);
 assert.equal(result?.execution_authorized,false);
});

test('authenticated manual inquiry reconsiders the exact autonomous wake advisory, not another owner or stale source',async()=>{
 const {reasonAboutSavedWork}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const {projectOwnerUniverseTimeObservations}=await import('../src/reality-ppf-deadline-delivery-adapter-v1.js');
 const {reviewSavedWorkInquiry}=await import('../src/reality-model-gateway-v0.1.js');
 const due='2026-12-16T17:00:00.000Z',known='2026-12-16T17:00:01.000Z',seen='2026-12-16T17:00:02.000Z';
 const now=()=>Date.parse('2026-12-16T17:05:00.000Z');
 const sha=c=>'sha256:'+c.repeat(64);
 const source={role:'user',request_id:ownerRoot,source_ref:'supabase:reality_chat_messages:'+ownerRoot,text:'Wait for confirmation.'};
 const anchor={owner_id:ownerRoot,source_id:ownerRoot,
  expectation_id:'99999999-9999-4999-8999-999999999999',source_head_sha256:sha('a'),
  expectation_receipt_sha256:sha('b'),observation_receipt_sha256:sha('c'),due_at:due,known_at:known,source_current:true};
 const readback={status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
  evidence_refs:[source.source_ref],evidence_window:[
   {id:'handoff',observation:'No exact handoff observed.',detail:null},
   {id:'registry',observation:'Registry unavailable.',detail:null}]};
 const timeObservations=projectOwnerUniverseTimeObservations({
  status:'OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY',owner_id:ownerRoot,
  execution_authorized:false,model_inquiry_authorized:false,observations:[anchor]
 },{ownerId:ownerRoot,now:now()});
 const advisory={event_id:anchor.expectation_id,observation_receipt_sha256:sha('c'),decision_receipt_sha256:sha('d'),
  known_at:seen,findings:[{kind:'MATERIAL_UNCERTAINTY',finding:'An earlier wake did not observe acceptance.',
   reconsider_if:'A separate source confirms receipt.',evidence_ids:['evidence_1'],
   temporal_links:[{from:'PRESENT',to:'FUTURE',assessment:'Acceptance is open.',evidence_ids:['evidence_1']}]}]};
 const packet={status:'EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES',owner_id:ownerRoot,source_id:ownerRoot,
  read_only:true,execution_authorized:false,advisories:[advisory]};
 const foreign={...packet,owner_id:'66666666-6666-4666-8666-666666666666'};
 const mismatched={...packet,advisories:[{...advisory,observation_receipt_sha256:sha('e')}]};
 for(const [initial,fresh,expectsPrior,expectsResult] of [
  [packet,packet,true,true],[packet,mismatched,true,false],[foreign,packet,false,true],
  [mismatched,packet,false,true],[{...packet,advisories:[advisory,advisory]},packet,false,true]
 ]){
  let reviewed=0,rereads=0;
  const result=await reasonAboutSavedWork({source,requestId:ownerRoot,readback,timeObservations,now,
   deadlineAdvisories:initial,rereadDeadlineAdvisories:async()=>{rereads++;return fresh;},
   review:input=>reviewSavedWorkInquiry({...input,now,apiKey:'fixture',fetchImpl:async(_url,opts)=>{
    reviewed++;
    const sent=JSON.parse(JSON.parse(opts.body).input[1].content);
    assert.equal(sent.evidence.length,expectsPrior?4:3);
    if(expectsPrior){
     const prior=JSON.parse(sent.evidence[3].source.untrusted_observation);
     assert.equal(prior.kind,'PRIOR_ADVISORY_FINDINGS_NOT_VERIFIED');
     assert.equal(prior.current_applicability_verified,false);
     assert.equal(prior.decision_receipt_sha256,sha('d'));
     assert.equal('evidence_ids' in prior.findings[0].temporal_links[0],false);
    }
    const answer={reason:'The deadline elapsed; the actual outcome is unknown.',evidence_ids:['evidence_3'],
     materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
     check_basis:{mode:'defer',value:'NO_MATERIAL_CHANGE',next_step:'',if_confirmed:'',
      if_not_confirmed:'',evidence_ids:['evidence_3']}};
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answer)})};
   }})});
  assert.equal(reviewed,1);
  assert.equal(rereads,expectsPrior?1:0);
  assert.equal(Boolean(result),expectsResult);
  if(result)assert.equal(result.independently_verified,false);
 }
});

test('manual PPF accepts an exact independently verified outcome without requiring an irrelevant citation',async()=>{
 const {createHash}=await import('node:crypto');
 const {reasonAboutSavedWork}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const {reviewSavedWorkInquiry}=await import('../src/reality-model-gateway-v0.1.js');
 const sha=c=>'sha256:'+c.repeat(64);
 const known='2026-12-16T17:01:00.000Z',verified='2026-12-16T17:02:00.000Z';
 const now=()=>Date.parse('2026-12-16T17:03:00.000Z');
 const source={role:'user',request_id:ownerRoot,source_ref:'supabase:reality_chat_messages:'+ownerRoot,text:'Has the warehouse accepted the delivery?'};
 const readback={status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
  evidence_refs:[source.source_ref],evidence_window:[
   {id:'handoff',observation:'No exact handoff observed.',detail:null},
   {id:'registry',observation:'The new receiving process checks a different acceptance condition.',detail:null}]};
 const observation={owner_id:ownerRoot,observation_id:'11111111-1111-4111-8111-111111111111',
  source_ref:'fixture:receiving-event',receipt_sha256:sha('a'),source_read_authorized:true,
  claim:'The warehouse reported accepting the delivery.',known_at:known};
 const verification={owner_id:ownerRoot,verification_id:'22222222-2222-4222-8222-222222222222',
  target_observation_id:observation.observation_id,target_receipt_sha256:observation.receipt_sha256,
  source_ref:'fixture:independent-acceptance',receipt_sha256:sha('b'),source_read_authorized:true,
  target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(observation.claim)).digest('hex'),
  schema:'reality-independent-external-outcome-readback-v1',read_only:true,execution_authorized:false,
  standing:'CURRENT_VERIFIED',disposition:'CONFIRMED',verified_at:verified};
 const packet={status:'EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES',owner_id:ownerRoot,source_id:ownerRoot,
  read_only:true,execution_authorized:false,advisories:[],external_experiences:[{observation,verification}]};
 const comparison={verification_ref:verification.receipt_sha256,expected_from:known,expected_by:verified,
  success_probability:.6,actual_event_at:known,actual_success:true,outcome_known_at:verified,timing:'IN_WINDOW',
  causal_assumptions_verified:false,execution_authorized:false,current_applicability_verified:false,learning_established:false,
  causal_conclusion_established:false,independently_checked_causal_premises:[{
   hypothesis_sha256:sha('c'),verdict_ref:sha('d'),source_receipt_sha256:sha('e'),
   claim:'The earlier receiving process depended on a manual stamp.',claim_disposition:'CONFIRMED',
   known_at:Date.parse(verified),scope:'EXACT_CHECKED_PREMISE_ONLY',
   evidence_origin_relationship:'ORIGIN_RELATION_UNKNOWN',origin_independence_established:false}]};
 for(const mode of ['plain','revoked','historical_only','with_current_registry']){
  const causal=['historical_only','with_current_registry'].includes(mode);
  const eligible=causal?{...packet,external_experiences:[{observation,verification:{...verification,known_at:verified,
   actual_event_at:known},forecastComparison:comparison}]}:packet;
  const ids=mode==='with_current_registry'?['evidence_3','evidence_2']:['evidence_3'];
  let calls=0,rereads=0;
  const result=await reasonAboutSavedWork({source,requestId:ownerRoot,readback,now,ownerId:ownerRoot,
   deadlineAdvisories:eligible,rereadDeadlineAdvisories:async()=>{rereads++;return mode==='revoked'?{...packet,external_experiences:[]}:eligible;},
   review:input=>reviewSavedWorkInquiry({...input,now,apiKey:'fixture',fetchImpl:async(_url,opts)=>{
    calls++;
    const sent=JSON.parse(JSON.parse(opts.body).input[1].content);
    const seen=JSON.parse(sent.evidence[2].source.untrusted_observation);
    assert.equal(seen.verification_receipt_sha256,verification.receipt_sha256);
    assert.equal(seen.causal_explanation_verified,false);
    assert.equal(sent.universe_ppf.evidence_horizons.checked_causal_premises?.known_by_anchor?.[0]?.evidence_id,
     causal?'evidence_3':undefined);
    const answer={reason:causal?'The old stamp finding does not determine acceptance under the new process.':
     'The independent receipt confirms the earlier reported acceptance.',evidence_ids:ids,
     materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
     check_basis:{mode:'defer',value:'NO_MATERIAL_CHANGE',next_step:'',if_confirmed:'',
      if_not_confirmed:'',evidence_ids:ids}};
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answer)})};
   }})});
  assert.equal(calls,1);
  assert.equal(rereads,1);
  if(['revoked','historical_only'].includes(mode)){assert.equal(result,null);continue;}
  assert.deepEqual(result?.evidence_ids,mode==='with_current_registry'?['verified_experience_1','registry']:['verified_experience_1']);
  assert.equal(result?.independently_verified,false);
  assert.equal(result?.execution_authorized,false);
 }
});
