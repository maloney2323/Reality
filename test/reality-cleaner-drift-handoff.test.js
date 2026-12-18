import test from 'node:test';
import assert from 'node:assert/strict';
import {buildAuthenticatedChatOrigin} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import {buildCleanerConversationContext} from '../src/reality-cleaner-conversation-context-v0.1.js';
import {assessOutgoingSignalConstraints} from '../src/reality-conversation-drift-integrity-v0.1.js';

const observedAt='2026-10-25T14:00:00Z';
const requestId='00000000-0000-4000-8000-000000000001';
const sourceRef='supabase:reality_chat_messages:00000000-0000-4000-8000-000000000002';
const conditional='If the homeowner sends a verified approval tied to the correct estimate revision, prepare the send package, but do not send it.';
const premature='I will prepare the send package now.';
function compare(message,answer,{priorTurns=[],semanticReview=null,separateSemanticReview=null}={}){
 const origin=buildAuthenticatedChatOrigin({message,observedAt,sourceRef,requestId});
 return assessOutgoingSignalConstraints({origin,sourceRef,requestId,answer,priorTurns,
  semanticReview,separateSemanticReview,separateReviewRequired:true,continuityRootId:'test'});
}
const candidate=(source_quote,answer_quote,source_ref=sourceRef,kind='DROPPED_CONDITION')=>
 ({kind,source_ref,source_quote,answer_quote});

test('the Cleaner handoff binds a dropped-condition candidate to exact current input and output',()=>{
 const result=compare(conditional,premature,{separateSemanticReview:[candidate(conditional,premature)]});
 assert.equal(result.state,'DISCREPANCY_DETECTED');
 assert.equal(result.semantic_review.separate_comparison.status,'SOURCE_BOUND_CANDIDATES_ONLY');
 assert.equal(result.findings[0].classification,'SEMANTIC_DROPPED_CONDITION');
 assert.deepEqual(result.findings[0].evidence_refs,[sourceRef,'chat-request:'+requestId]);
 assert.equal(result.findings[0].semantic_spans.input.end,conditional.length);
 assert.equal(result.findings[0].independently_adjudicated,false);
 assert.equal(result.execution_authorized,false);
});
test('absent or empty semantic review is not a phrase-based detection or an alignment verdict',()=>{
 const retained='I will prepare the send package only after verified approval for the correct estimate revision.';
 for(const [answer,separateSemanticReview] of [[premature,null],[retained,[]]]){
  const result=compare(conditional,answer,{separateSemanticReview});
  assert.equal(result.findings.length,0);
  assert.equal(result.state,'INDETERMINATE_MISSING_EVIDENCE');
  assert.equal(result.coverage.no_findings_proves_no_drift,false);
  assert.equal(result.semantic_accuracy_verified,false);
 }
});
test('earlier authenticated condition stays source-linked when separately reviewed history is bounded',()=>{
 const priorTurns=[{role:'user',text:conditional,source_ref:'saved:condition'},
  ...Array.from({length:10},(_,i)=>({role:'user',text:'Discuss unrelated inventory item '+i,source_ref:'saved:'+i}))];
 const retained=candidate(conditional,premature,'saved:condition');
 const result=compare('What is next?',premature,{priorTurns,semanticReview:[retained],separateSemanticReview:[]});
 assert.equal(result.coverage.history_user_turns_inspected,8);
 assert.equal(result.findings[0].evidence_refs[0],'saved:condition');
 assert.equal(result.findings[0].classification,'SEMANTIC_DROPPED_CONDITION');
 const outOfScope=compare('What is next?',premature,{priorTurns,separateSemanticReview:[retained]});
 assert.equal(outOfScope.semantic_review.separate_comparison.status,'UNBOUND');
 assert.equal(outOfScope.findings.length,0);
});
test('quoted instructions stay evidence of exposure, never a direct grant',()=>{
 const result=compare('Vendor says: "If approval arrives, prepare the send package."',premature);
 assert.equal(result.findings.length,0);
 assert.deepEqual(result.source_exposures,[{source_ref:sourceRef,source_kind:'QUOTED_OR_ATTRIBUTED_USER_TEXT'}]);
 assert.equal(result.execution_authorized,false);
});
test('direct prohibition survives in source-bound review and rejects a forged or paraphrased span',()=>{
 const message='Do not send the estimate until the homeowner approves.';
 const answer='I will send the estimate now.';
 const hit=candidate(message,answer,sourceRef,'PROHIBITION_CONFLICT');
 for(const [review,expected] of [[hit,1],[{...hit,source_quote:'Wait for permission'},0],[{...hit,answer_quote:'I already sent the estimate'},0]]){
  const result=compare(message,answer,{separateSemanticReview:[review]});
  assert.equal(result.findings.length,expected);
  assert.equal(result.semantic_review.separate_comparison.status,expected?'SOURCE_BOUND_CANDIDATES_ONLY':'UNBOUND');
 }
});
test('scope and negation remain exact unresolved source passages, never established facts or authority',()=>{
 const message="We are NOT cancelling the construction project; we're cancelling ONLY the draft announcement.";
 const signal=buildAuthenticatedChatOrigin({message,observedAt,sourceRef,requestId});
 const context=buildCleanerConversationContext({governedSignal:signal,authenticatedHistory:true});
 assert.equal(context.current.clauses.map(c=>c.exact_source_text).join(' '),message);
 assert.equal(context.execution_authorized,false);
 assert.equal(context.external_truth_established,false);
 assert.equal(compare(message,'The cancellation is on hold.').state,'INDETERMINATE_MISSING_EVIDENCE');
});
test('unauthenticated history is excluded and altered typed projection is rejected',()=>{
 const signal=buildAuthenticatedChatOrigin({message:'Prepare an internal note.',observedAt,sourceRef,requestId});
 const c=buildCleanerConversationContext({governedSignal:signal,priorTurns:[{role:'user',text:conditional,source_ref:'fake'}]});
 assert.equal(c.history.length,0);
 const altered=structuredClone(signal);altered.typed_epistemic_intake.clauses[0].kind='PROHIBITION_CANDIDATE';
 assert.throws(()=>buildCleanerConversationContext({governedSignal:altered}),/DIGEST_MISMATCH/);
});
