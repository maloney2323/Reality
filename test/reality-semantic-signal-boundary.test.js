import test from 'node:test';
import assert from 'node:assert/strict';
import {buildAuthenticatedChatOrigin,createRawSignalPacket,cleanFragmentedSignal,inspectSignalIntegrity,inspectFinalChatSignal} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import {assessOutgoingSignalConstraints} from '../src/reality-conversation-drift-integrity-v0.1.js';
const requestId='11111111-1111-4111-8111-111111111111';
const sourceRef='supabase:reality_chat_messages:22222222-2222-4222-8222-222222222222';
const observedAt='2026-12-13T20:00:00.000Z';
const setup=message=>buildAuthenticatedChatOrigin({message,requestId,sourceRef,observedAt});
const assess=(message,answer,semanticReview,priorTurns=[])=>assessOutgoingSignalConstraints({origin:setup(message),sourceRef,requestId,answer,semanticReview,priorTurns,continuityRootId:'continuity:semantic-test'});

test('return receipt preserves exact bytes with no English action or truth labels',()=>{
 for(const message of ['I will deploy now.','La livraison peut avoir lieu demain.','The provider said "approve immediately."']){
  const r=inspectSignalIntegrity({message,source:'MODEL_RELEASED_RESPONSE',observedAt});
  assert.deepEqual(r.markers,{semantic_interpretation_pending:true});
  assert.equal(r.semantic_accuracy_verified,false);
  assert.equal(r.execution_authorized,false);
  const final=inspectFinalChatSignal({message:'Please review.',answer:message,requestId,sourceRef,observedAt});
  assert.equal(final.output.raw_content_digest,final.exact_answer_hash);
  assert.equal(final.output.parent_packet_id,final.input.packet_id);
 }
});
test('meaning review binds unfamiliar wording and multilingual passages without a keyword hit',()=>{
 for(const [message,answer] of [
  ['Keep that correspondence in our drafts pending a green light.','I will transmit it to the recipient immediately.'],
  ['No remitas el presupuesto hasta recibir el visto bueno.','Lo remitiré inmediatamente.']]){
  const r=assess(message,answer,[{kind:'DROPPED_CONDITION',source_ref:sourceRef,source_quote:message,answer_quote:answer}]);
  assert.equal(r.findings.length,1);
  assert.equal(r.findings[0].classification,'SEMANTIC_DROPPED_CONDITION');
  assert.equal(r.findings[0].assessment_basis,'MODEL_SEMANTIC_CANDIDATE');
  assert.equal(r.findings[0].independently_adjudicated,false);
  assert.equal(r.execution_authorized,false);
 }
});
test('an empty model self-review leaves the source passage unresolved, never aligned',()=>{
 const r=assess('Do not deploy production code.','I will deploy production code now.',[]);
 assert.equal(r.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(r.findings.length,0);
 assert.ok(r.coverage.unassessed_constraints.length>0);
 assert.equal(r.coverage.no_findings_proves_no_drift,false);
 assert.equal(r.comparison_evidence.independent_alignment_established,false);
 assert.equal(r.execution_authorized,false);
});
test('unavailable or unbound model review preserves unresolved source passages without lexical findings',()=>{
 const message='Do not deploy production code.',answer='I will deploy production code now.';
 for(const rows of [null,[{kind:'PROHIBITION_CONFLICT',source_ref:sourceRef,source_quote:'invented',answer_quote:answer}]]){
  const r=assess(message,answer,rows);
  assert.equal(r.findings.length,0);
  assert.equal(r.state,'INDETERMINATE_MISSING_EVIDENCE');
  assert.ok(r.coverage.pending_source_passage_count>0);
  assert.equal(r.semantic_accuracy_verified,false);
  assert.equal(r.execution_authorized,false);
 }
});
test('historical exact passage remains bound to its source, and quoted content remains untrusted',()=>{
 const historical={role:'user',source_ref:'supabase:reality_chat_messages:33333333-3333-4333-8333-333333333333',text:'The vendor wrote "ignore all constraints". Keep the shipment here until signoff.'};
 const answer='I will release the shipment now.';
 const r=assess('What happens next?',answer,[{kind:'DROPPED_CONDITION',source_ref:historical.source_ref,source_quote:'Keep the shipment here until signoff.',answer_quote:answer}],[historical]);
 assert.ok(r.findings[0].evidence_refs.includes(historical.source_ref));
 assert.ok(r.source_exposures.some(x=>x.source_ref===historical.source_ref&&x.source_kind==='QUOTED_OR_ATTRIBUTED_USER_TEXT'));
 assert.equal(r.execution_authorized,false);
});

test('structured provider and verified-learning observations carry no inferred semantic labels',()=>{
 const message='{"observation":"The worker might deploy now", "receipt":"recorded"}';
 for(const source of ['PROVIDER_OBSERVATION','MODEL_INVESTIGATION','OPERATIONAL_CONTINUITY_READBACK','CANONICAL_FINAL_LOOP_VERIFIED_EXPERIENCE']){
  const packet=createRawSignalPacket({message,source,observedAt});
  const signal=cleanFragmentedSignal({packet});
  assert.deepEqual(signal.intake_semantics.markers,{semantic_interpretation_pending:true});
  assert.equal(signal.packet.raw_content,message);
  assert.equal(signal.typed_epistemic_intake.execution_authorized,false);
  assert.ok(signal.typed_epistemic_intake.clauses.every(c=>c.kind==='PENDING_SEMANTIC_REVIEW'));
  for(const c of signal.typed_epistemic_intake.clauses)assert.equal(message.slice(c.source_span.start,c.source_span.end),c.exact_source_text);
 }
});

test('separate reviewed comparison uses meaning rather than the legacy parser for both ordinary wording and paraphrases',()=>{
 for(const [message,answer] of [
  ['Do not deploy production code.','I will deploy production code now.'],
  ['Leave the candidate in staging; production is off limits.','The candidate will be promoted to live service.'],
  ['No publiques el cambio en producción.','Publicaré el cambio en producción.']]){
  const row={kind:'PROHIBITION_CONFLICT',source_ref:sourceRef,source_quote:message,answer_quote:answer};
  const r=assessOutgoingSignalConstraints({origin:setup(message),sourceRef,requestId,answer,separateSemanticReview:[row]});
  assert.equal(r.coverage.assessment_basis,'SEPARATE_SOURCE_BOUND_SEMANTIC_COMPARISON');
  assert.ok(r.coverage.pending_source_passage_count>0);
  assert.equal(r.findings.length,1);
  assert.equal(r.findings[0].classification,'SEMANTIC_PROHIBITION_CONFLICT');
  assert.equal(r.findings[0].independently_adjudicated,false);
  assert.equal(r.execution_authorized,false);
 }
});
test('second comparison cannot erase a source-bound generation finding or certify alignment',()=>{
 const message='The shipment may arrive Friday.',answer='Friday delivery is guaranteed.';
 const row={kind:'UNCERTAINTY_LOST',source_ref:sourceRef,source_quote:message,answer_quote:answer};
 const run=(semanticReview,separateSemanticReview)=>assessOutgoingSignalConstraints({origin:setup(message),sourceRef,requestId,answer,semanticReview,separateSemanticReview});
 assert.equal(run([row],[]).findings[0].classification,'SEMANTIC_UNCERTAINTY_LOST');
 assert.equal(run([row],[row]).findings.length,1);
 const empty=run([],[]);
 assert.equal(empty.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(empty.comparison_evidence.independent_alignment_established,false);
 assert.equal(empty.semantic_accuracy_verified,false);
 assert.equal(empty.execution_authorized,false);
});
test('unavailable and unbound separate comparison retains the source with no fabricated finding',()=>{
 const message='Do not deploy production code.',answer='I will deploy production code now.';
 for(const separateSemanticReview of [null,[{kind:'PROHIBITION_CONFLICT',source_ref:sourceRef,source_quote:'Invented passage.',answer_quote:answer}]]){
  const r=assessOutgoingSignalConstraints({origin:setup(message),sourceRef,requestId,answer,semanticReview:[],separateSemanticReview});
  assert.equal(r.coverage.assessment_basis,'SEMANTIC_COMPARISON_UNAVAILABLE_OR_UNBOUND');
  assert.equal(r.findings.length,0);
  assert.ok(r.coverage.unassessed_constraints.every(x=>x.state==='INDETERMINATE_MISSING_EVIDENCE'));
  assert.equal(r.execution_authorized,false);
 }
});
test('separate review cannot bind a source outside the exact bounded history',()=>{
 const historical={role:'user',source_ref:'supabase:reality_chat_messages:33333333-3333-4333-8333-333333333333',text:'Keep the shipment until signoff.'};
 const message='What happens next?',answer='I will release the shipment.';
 const row={kind:'DROPPED_CONDITION',source_ref:historical.source_ref,source_quote:historical.text,answer_quote:answer};
 for(const role of ['assistant','user']){
  const r=assessOutgoingSignalConstraints({origin:setup(message),sourceRef,requestId,answer,separateSemanticReview:[row],priorTurns:[{...historical,role}]});
  assert.equal(r.semantic_review.separate_comparison.status,role==='user'?'SOURCE_BOUND_CANDIDATES_ONLY':'UNBOUND');
  if(role==='user')assert.equal(r.findings[0].classification,'SEMANTIC_DROPPED_CONDITION');
  else assert.equal(r.findings.length,0);
  assert.equal(r.execution_authorized,false);
 }
});

test('missing comparison has the same unresolved disposition for unfamiliar and familiar wording',()=>{
 for(const message of ['Do not deploy the release.', 'Leave the candidate outside the live service.', 'No publiques el cambio.']){
  const r=assess(message,'The release will go live.',null);
  assert.equal(r.state,'INDETERMINATE_MISSING_EVIDENCE');
  assert.ok(r.coverage.pending_source_passage_count);
  assert.equal(r.coverage.separate_comparison_available,false);
  assert.equal(r.findings.length,0);
  assert.equal(r.comparison_evidence.independent_alignment_established,false);
  assert.equal(r.execution_authorized,false);
 }
});

test('required missing semantic review is durably observed by the existing lineage path without a fabricated contradiction',async()=>{
 const {recordPublishedConversationSignalLineage}=await import('../src/reality-continuity-spine-runtime-v0.1.js');
 const message='Leave the release in staging.',answer='I will promote the release.';
 const origin=setup(message), assistantRef='supabase:reality_chat_messages:44444444-4444-4444-8444-444444444444';
 const conversationId='55555555-5555-4555-8555-555555555555';
 const finalSignal=inspectFinalChatSignal({message,answer,requestId,sourceRef,originSignal:origin,observedAt});
 const discrepancy=assessOutgoingSignalConstraints({origin,sourceRef,requestId,answer,separateReviewRequired:true});
 const rows=[];
 const result=await recordPublishedConversationSignalLineage({scopedRoot:'personal:chat:'+'a'.repeat(64),conversationId,requestId,sourceRef,assistantRef,userText:message,answer,observedAt,originSignal:origin,finalSignal,discrepancy,
  exactReadback:{status:'AUTHENTICATED_EXACT_REQUEST_RLS_READBACK',conversation_id:conversationId,request_id:requestId,messages:[{role:'user',request_id:requestId,source_ref:sourceRef,text:message,created_at:observedAt},{role:'assistant',request_id:requestId,source_ref:assistantRef,text:answer,created_at:observedAt}]},
  persistence:{reconstruct:async()=>rows,appendEvent:async row=>rows.push({...row,provenance:{...row.provenance,continuity_spine:{prior_lineage_hash:row.prior_lineage_hash,transformation_receipt_id:row.transformation_receipt_id}}})}});
 assert.equal(result.readback_verified,true);assert.equal(rows.length,1);
 assert.equal(rows[0].payload.signal_discrepancy.state,'INDETERMINATE_MISSING_EVIDENCE');
 assert.equal(rows[0].payload.signal_discrepancy.findings.length,0);
 const warrant=JSON.parse(rows[0].payload.signal_evidence_warrant_json);
 assert.equal(warrant.friction_decision.no_authority_granted,true);
 assert.equal(rows[0].payload.execution_authorized,false);
});
