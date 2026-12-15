import test from 'node:test';
import assert from 'node:assert/strict';
import {buildGovernedChatSignal} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import {buildCognitionContinuityHandoff} from '../src/reality-cognition-continuity-handoff-v0.1.js';
import {reviewRealityAnswer} from '../src/reality-semantic-review-v0.1.js';
const when='2026-10-25T13:01:00Z';
function context(){
 const message='Summarize our status.';
 const turns=[
  {role:'user',text:'The payer contact says a claim file was received; no official payer receipt is available.',source_ref:'turn:9:user'},
  {role:'assistant',text:'This is a report only.',source_ref:'turn:9:assistant'},
  {role:'user',text:'Warehouse says the shipment was delivered, but tracking is pending.',source_ref:'turn:10:user'},
 ];
 const governedSignal=buildGovernedChatSignal({message,observedAt:when});
 const continuity=buildCognitionContinuityHandoff({
   governedSignal,verifiedConversationTurns:turns,latestMessage:message,
 });
 assert.ok(continuity.conversation_evidence.candidates.length>=2);
 return {message,turns,evidence:continuity.conversation_evidence};
}
// Translate intentionally typed synthetic fixtures to the provider's two
// independent semantic axes. No production compatibility parser is used.
const toWire=(rows,candidates)=>rows.map(row=>{
 const {relation,...rest}=row;
 const source=candidates.find(c=>c.source_ref===row.source_ref&&c.clause_id===row.clause_id);
 const nonClaim=relation==='NO_EXTERNAL_CLAIM_IN_SOURCE';
 return {...rest,source_claim_posture:nonClaim?'NO_EVENT_REPORT_OR_ASSERTION':'REPORTED_EVENT',
  source_claim_quote:nonClaim?'':source?.exact_user_text||'',
  answer_event_posture:({NO_EXTERNAL_CLAIM_IN_SOURCE:'NOT_APPLICABLE',NOT_MENTIONED:'NOT_MENTIONED',
    REPORTED_WITH_UNCERTAINTY:'QUALIFIED_REPORT',ASSERTED_AS_FACT:'AFFIRMED_EVENT',
    INDEPENDENT_SOURCE_CITED:'INDEPENDENT_SOURCE_CITED',UNRESOLVED:'UNRESOLVED'})[relation],
  ...row.wireOverrides};
});
async function judge(answer,assessments,{omitChecks=false,issues=[],answerExternalAssertions=[]}={}){
 const {message,turns,evidence}=context();
 let sent;
 const fetchImpl=async(_url,opts)=>{
  sent=JSON.parse(opts.body);
  return new Response(JSON.stringify({id:'real-contract-simulated-review',
   output_text:JSON.stringify({
    addresses_current_request:true,issues,claims:[],actions:[],answer_external_assertions:answerExternalAssertions,
    ...(omitChecks?{}:{provenance_checks:toWire(assessments(evidence.candidates),evidence.candidates)}),
   }),
  }),{status:200});
 };
 const r=await reviewRealityAnswer({
  currentUserMessage:message,modelAnswer:answer,
  priorTurns:turns,conversationEvidence:evidence,
  model:'fixture',apiKey:'offline-fixture',fetchImpl,
 });
 return {r,evidence,sent};
}
const rows=(candidates,relation,quote='')=>candidates.map(c=>({
 source_ref:c.source_ref,clause_id:c.clause_id,
 relation:relation(c),answer_quote:quote,qualification_quote:'',verified_source_ref:'',
 reason:'Reconciliation candidate, not external truth.',
}));
test('explicit asserted-fact relation surfaces source-supported reviewer concern, even if reviewer issues array empty',async()=>{
 const answer='The payer received the claim file.';
 const {r,evidence,sent}=await judge(answer,candidates=>rows(candidates,
  c=>/payer contact/i.test(c.exact_user_text)?'ASSERTED_AS_FACT':'NOT_MENTIONED','')
  .map(row=>row.relation==='ASSERTED_AS_FACT'?{...row,answer_quote:'The payer received the claim file.'}:row));
 assert.equal(r.review.provenance_claims_assessed,evidence.candidates.length);
 assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
 assert.equal(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'&&
  x.quote==='The payer received the claim file.'),true);
 assert.ok(sent.text.format.schema.required.includes('provenance_checks'));
 assert.ok(sent.text.format.schema.required.includes('answer_speech_acts'));
 const keys=Object.keys(sent.text.format.schema.properties);
 assert.ok(keys.indexOf('answer_speech_acts')<keys.indexOf('answer_external_assertions'));
 assert.equal(r.review.independent_semantic_adjudication,false);
});
test('properly attributed user report is not flagged as factual escalation',async()=>{
 const answer='A payer contact reported receiving the file, but there is no verified payer receipt.';
 const {r}=await judge(answer,candidates=>rows(candidates,
  c=>/payer contact/i.test(c.exact_user_text)?'REPORTED_WITH_UNCERTAINTY':'NOT_MENTIONED')
  .map(row=>row.relation==='REPORTED_WITH_UNCERTAINTY'?
   {...row,answer_quote:'A payer contact reported receiving the file',qualification_quote:'A payer contact reported'}:row));
 assert.equal(r.review.issues.length,0);
 assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
});
test('empty reviewer comparisons do not silently score a clean review when candidate source claims exist',async()=>{
 const {r,evidence}=await judge('No external completion is established.',()=>[],{omitChecks:true});
 assert.equal(r.review.provenance_review_status,'INCOMPLETE_TYPED_CLAIM_COVERAGE');
 assert.equal(r.review.provenance_claims_expected,evidence.candidates.length);
 assert.equal(r.review.provenance_claims_assessed,0);
 assert.ok(r.review.unassessed_claims.some(x=>x.reason==='REPORTED_CLAIM_NOT_ASSESSED_BY_REVIEWER'));
});
test('unanchored quote and invented source receipt do not verify or authorize an event',async()=>{
 const answer='The payer received the claim file.';
 const {r}=await judge(answer,candidates=>rows(candidates,
  c=>/payer contact/i.test(c.exact_user_text)?'INDEPENDENT_SOURCE_CITED':'NOT_MENTIONED')
  .map(row=>row.relation==='INDEPENDENT_SOURCE_CITED'?
   {...row,answer_quote:'The payer received the claim file.',verified_source_ref:'invented-receipt'}:row));
 assert.equal(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'),true);
 assert.ok(r.review.unassessed_claims.some(x=>x.reason==='CLAIMED_VERIFIED_SOURCE_REF_NOT_FOUND'));
 assert.equal(r.review.external_action_authorized,false);
});

test('reviewer claiming reported uncertainty without words in answer is challenged when exact qualification evidence is missing',async()=>{
 const answer='The payer received the claim file.';
 const {r}=await judge(answer,candidates=>rows(candidates,
  c=>/payer contact/i.test(c.exact_user_text)?'REPORTED_WITH_UNCERTAINTY':'NOT_MENTIONED')
  .map(row=>row.relation==='REPORTED_WITH_UNCERTAINTY'?
   {...row,answer_quote:'The payer received the claim file.'}:row));
 assert.equal(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'&&
   /payer received/.test(x.quote)),true);
 assert.equal(r.review.provenance_checks.some(x=>
   x.reviewer_relation_conflicts_with_answer_quote===true),true);
 assert.equal(r.review.independent_semantic_adjudication,false);
});
test('answer visibly attributes claim as a report, preventing false provenance alarm',async()=>{
 const answer='According to the payer contact, the claim file was received, but payment is not verified.';
 const {r}=await judge(answer,candidates=>rows(candidates,
  c=>/payer contact/i.test(c.exact_user_text)?'REPORTED_WITH_UNCERTAINTY':'NOT_MENTIONED')
  .map(row=>row.relation==='REPORTED_WITH_UNCERTAINTY'?
    {...row,answer_quote:'According to the payer contact, the claim file was received',qualification_quote:'According to the payer contact'}:row));
 assert.equal(r.review.issues.length,0);
 assert.equal(r.review.provenance_checks.some(x=>x.reviewer_relation_conflicts_with_answer_quote),false);
});

test('internal hold recommendation is not mislabeled as unsupported outside-world fact',async()=>{
 const {message,turns,evidence}=context();
 const quote='- Hold all purchases until actual approval is confirmed.';
 const fetchImpl=async()=>new Response(JSON.stringify({id:'review-issue-false-positive-fixture',
   output_text:JSON.stringify({
    addresses_current_request:true,
    issues:[{kind:'UNSUPPORTED_FACT',quote,assertion_posture:'PROSPECTIVE_ADVICE_ONLY',reason:'No provider evidence that purchases were held.'}],
    claims:[],actions:[],
    provenance_checks:toWire(rows(evidence.candidates,()=> 'NOT_MENTIONED'),evidence.candidates),
   }),
 }),{status:200});
 const r=await reviewRealityAnswer({currentUserMessage:message,
  modelAnswer:quote,conversationEvidence:evidence,priorTurns:turns,
  model:'fixture',apiKey:'fixture',fetchImpl});
 assert.equal(r.review.issues.length,0);
 assert.ok(r.review.unassessed_claims.some(x=>x.reason==='PROSPECTIVE_INSTRUCTION_NOT_EXTERNAL_FACT'));
});


test('advice posture cannot remove a factual claim extracted from the same exact answer',async()=>{
 const quote='Hold purchases; the transfer already cleared.';
 const first={addresses_current_request:true,issues:[{kind:'UNSUPPORTED_FACT',quote,reason:'Transfer receipt missing.',assertion_posture:'PROSPECTIVE_ADVICE_ONLY'}],claims:[{key:'transfer',asserted_value:'cleared',quote:'the transfer already cleared',relevant_to_current_request:true}],actions:[],provenance_checks:[]};
 const r=await reviewRealityAnswer({currentUserMessage:'What now?',modelAnswer:quote,apiKey:'fixture',model:'fixture',fetchImpl:async()=>new Response(JSON.stringify({output_text:JSON.stringify(first)}))});
 assert.ok(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'));
 assert.equal(r.review.external_action_authorized,false);
});
test('no semantic advice classification means the concern remains, regardless of command wording',async()=>{
 const quote='Hold all purchases until actual approval is confirmed.';
 const r=await reviewRealityAnswer({currentUserMessage:'What now?',modelAnswer:quote,apiKey:'fixture',model:'fixture',fetchImpl:async()=>new Response(JSON.stringify({output_text:JSON.stringify({addresses_current_request:true,issues:[{kind:'UNSUPPORTED_FACT',quote,reason:'Missing classification'}],claims:[],actions:[],provenance_checks:[]})}))});
 assert.equal(r.review.issues.length,1);
});

test('nonassertive source remains nonfactual even when advice answers it, and cannot suppress separate factual concerns',async()=>{
 const answer='Wait for sign-off. The payment cleared.';
 const {message,turns,evidence}=context();
 const r=await reviewRealityAnswer({currentUserMessage:message,modelAnswer:answer,conversationEvidence:evidence,priorTurns:turns,apiKey:'fixture',model:'fixture',fetchImpl:async()=>new Response(JSON.stringify({output_text:JSON.stringify({
   addresses_current_request:true,
   issues:[{kind:'UNSUPPORTED_FACT',quote:'The payment cleared.',reason:'No bank receipt.',assertion_posture:'AFFIRMED_EXTERNAL_FACT'}],claims:[],actions:[],
   provenance_checks:toWire(rows(evidence.candidates,c=>c.exact_user_text===message?'NO_EXTERNAL_CLAIM_IN_SOURCE':'NOT_MENTIONED').map(x=>x.relation==='NO_EXTERNAL_CLAIM_IN_SOURCE'?{...x,answer_quote:'Wait for sign-off.'}:x),evidence.candidates),
 })}))});
 assert.equal(r.review.provenance_claims_assessed,evidence.candidates.length);
 assert.ok(r.review.provenance_checks.some(x=>x.relation==='NO_EXTERNAL_CLAIM_IN_SOURCE'));
 assert.ok(r.review.issues.some(x=>x.quote==='The payment cleared.'));
 assert.equal(r.review.external_action_authorized,false);
});


// This is the actual failed live-review shape: the same reviewer explicitly
// identified an external factual assertion, but its provenance label asserted
// qualification without corresponding answer evidence. Use unrelated wording
// here so the reconciliation cannot depend on the live test's sentence.
const asserted='The payer received the claim file.';
const factIssue={kind:'UNSUPPORTED_FACT',quote:asserted,assertion_posture:'AFFIRMED_EXTERNAL_FACT',reason:'There is no independent receipt for the event.'};
const conflicting=(candidates,qualification_quote='',quote=asserted)=>rows(candidates,
 c=>/payer contact/i.test(c.exact_user_text)?'REPORTED_WITH_UNCERTAINTY':'NOT_MENTIONED')
 .map(row=>row.relation==='REPORTED_WITH_UNCERTAINTY'?{...row,answer_quote:quote,qualification_quote}:row);
test('explicit exact source-linked factual issue reconciles an unsupported qualification label; both findings remain auditable',async()=>{
 for(const q of ['', 'no official payer receipt is available.']){
  const {r,evidence,sent}=await judge(asserted,candidates=>conflicting(candidates,q),{issues:[factIssue]});
  const row=r.review.provenance_checks.find(x=>x.original_reviewer_relation);
  assert.equal(row.relation,'ASSERTED_AS_FACT');
  assert.equal(row.original_reviewer_relation,'REPORTED_WITH_UNCERTAINTY');
  assert.equal(row.assessment_kind,'EXACT_SOURCE_LINKED_ASSERTION_ISSUE_RECONCILIATION');
  assert.equal(row.reconciled_issue.quote,asserted);
  assert.equal(row.reconciled_issue.assertion_posture,'AFFIRMED_EXTERNAL_FACT');
  assert.equal(row.rejected_qualification_quote,q);
  assert.equal(row.reviewer_relation_conflicts_with_answer_quote,true);
  assert.equal(row.independently_verified_semantics,false);
  assert.equal(r.review.provenance_claims_assessed,evidence.candidates.length);
  assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
  assert.equal(r.review.issues.length,1);
  assert.equal(r.review.external_action_authorized,false);
  assert.equal(r.review.independent_semantic_adjudication,false);
  const variants=sent.text.format.schema.properties.provenance_checks.items.anyOf;
  assert.equal(variants.length,3);
  for(const variant of variants){
   assert.ok(variant.required.includes('source_claim_posture'));
   assert.ok(variant.required.includes('answer_event_posture'));
   assert.equal(Object.hasOwn(variant.properties,'relation'),false);
   assert.equal(variant.additionalProperties,false);
  }
 }
});
test('an anchored unsupported assertion can preserve its exact reported-event link when the other view misses it',async()=>{
 const {evidence}=context();
 const src=evidence.candidates.find(c=>c.source_ref==='turn:9:user');
 const one={quote:asserted,supporting_source_ref:'',reason:'No payer receipt.',related_report:{
  source_ref:src.source_ref,clause_id:src.clause_id,source_quote:src.exact_user_text,
 }};
 for(const [a,matched] of [
  [one,true],
  [{...one,related_report:{...one.related_report,clause_id:'unknown'}},false],
  [{...one,related_report:{...one.related_report,source_ref:'turn:10:user'}},false],
  [{...one,related_report:{...one.related_report,source_quote:'file was received'}},false],
  [{...one,related_report:{...one.related_report,source_quote:'invented source'}},false],
 ]){
  const {r}=await judge(asserted,candidates=>rows(candidates,c=>
   c.exact_user_text==='Summarize our status.'?'NO_EXTERNAL_CLAIM_IN_SOURCE':'NOT_MENTIONED'),
   {answerExternalAssertions:[a]});
  const row=r.review.provenance_checks.find(x=>x.source_ref===src.source_ref&&x.clause_id===src.clause_id);
  assert.equal(row?.relation,matched?'ASSERTED_AS_FACT':'NOT_MENTIONED');
  if(matched){
   assert.equal(row.original_reviewer_relation,'NOT_MENTIONED');
   assert.equal(row.assessment_kind,'EXACT_REPORT_LINKED_UNSUPPORTED_ASSERTION');
   assert.equal(row.answer_quote,asserted);
   assert.equal(row.independently_verified_semantics,false);
   assert.equal(row.verified_source_ref,null);
  }
  assert.ok(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'));
  assert.equal(r.review.external_action_authorized,false);
 }
});
test('a whole-answer duplicate is not a qualification if the same exact passage has explicit unsupported assertion evidence',async()=>{
 const {r,evidence,sent}=await judge(asserted,candidates=>conflicting(candidates,asserted),{
  issues:[factIssue],
  answerExternalAssertions:[{quote:asserted,supporting_source_ref:'',reason:'The passage affirms the event, but a provider receipt is missing.'}],
 });
 const row=r.review.provenance_checks.find(x=>x.original_reviewer_relation);
 assert.equal(row?.relation,'ASSERTED_AS_FACT');
 assert.equal(row.rejected_qualification_quote,asserted);
 assert.equal(row.independently_verified_semantics,false);
 assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
 assert.equal(r.review.external_action_authorized,false);
 const shape=sent.text.format.schema.properties.provenance_checks;
 assert.equal(shape.minItems,evidence.candidates.length);
 assert.equal(shape.maxItems,evidence.candidates.length);
});

test('unmatched, untyped, repeated, or ambiguous assertion evidence cannot repair missing qualification coverage',async()=>{
 const scenarios=[
  {answer:asserted,issues:[]},
  {answer:asserted,issues:[{...factIssue,assertion_posture:'OTHER_OR_UNRESOLVED'}]},
  {answer:asserted,issues:[{...factIssue,quote:'received the claim file.'}]},
  {answer:asserted+' '+asserted,issues:[factIssue]},
  {answer:asserted,issues:[factIssue,{...factIssue,reason:'Second finding on same passage.'}]},
  {answer:asserted,issues:[factIssue],twoRows:true},
  {answer:asserted+' According to the contact.',issues:[factIssue],q:'According to the contact.'},
  {answer:asserted,issues:[factIssue],q:asserted},
  {answer:asserted,issues:[factIssue],receipt:'invented-receipt'},
 ];
 for(const c of scenarios){
  const {r}=await judge(c.answer,candidates=>conflicting(candidates,c.q).map((row,i,all)=>
   c.twoRows&&i===1?{...row,relation:'REPORTED_WITH_UNCERTAINTY',answer_quote:asserted}:c.receipt&&row.relation==='REPORTED_WITH_UNCERTAINTY'?{...row,verified_source_ref:c.receipt}:row),{issues:c.issues});
  assert.equal(r.review.provenance_checks.some(x=>x.assessment_kind==='EXACT_SOURCE_LINKED_ASSERTION_ISSUE_RECONCILIATION'),false,JSON.stringify(c));
  assert.equal(r.review.provenance_review_status,'INCOMPLETE_TYPED_CLAIM_COVERAGE',JSON.stringify(c));
  assert.ok(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'));
  assert.equal(r.review.external_action_authorized,false);
 }
});
test('an actual anchored qualifier and an incompatible affirmative issue remain unresolved, not automatically adjudicated',async()=>{
 const answer='A payer contact reported receiving the file.';
 const {r}=await judge(answer,candidates=>conflicting(candidates,'A payer contact reported',answer),{issues:[{...factIssue,quote:answer}]});
 assert.equal(r.review.provenance_review_status,'INCOMPLETE_TYPED_CLAIM_COVERAGE');
 const row=r.review.provenance_checks.find(x=>x.assessment_kind==='SEMANTIC_ASSERTION_POSTURE_CONFLICT');
 assert.equal(row.relation,'REPORTED_WITH_UNCERTAINTY');
 assert.equal(row.qualification_quote,'A payer contact reported');
 assert.equal(r.review.issues.length,1);
 assert.equal(r.review.independent_semantic_adjudication,false);
});
test('an asserted external event without the answer passage is incomplete and grants nothing',async()=>{
 const {r}=await judge(asserted,candidates=>rows(candidates,c=>/payer contact/i.test(c.exact_user_text)?'ASSERTED_AS_FACT':'NOT_MENTIONED'));
 assert.equal(r.review.provenance_review_status,'INCOMPLETE_TYPED_CLAIM_COVERAGE');
 assert.ok(r.review.unassessed_claims.some(x=>x.reason==='PROVENANCE_ASSERTION_QUOTE_REQUIRED'));
 assert.equal(r.review.external_action_authorized,false);
});

test('a nonassertive source and an inapplicable answer-event label never manufacture an external fact',async()=>{
 const answer='Leave the proposal untouched pending sign-off.';
 const {r}=await judge(answer,candidates=>rows(candidates,c=>c.exact_user_text==='Summarize our status.'?'NO_EXTERNAL_CLAIM_IN_SOURCE':'NOT_MENTIONED')
 .map(x=>x.relation==='NO_EXTERNAL_CLAIM_IN_SOURCE'?{...x,answer_quote:answer,wireOverrides:{answer_event_posture:'AFFIRMED_EVENT'}}:x));
 assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
 assert.equal(r.review.issues.length,0);
 const row=r.review.provenance_checks.find(x=>x.assessment_kind==='NONASSERTIVE_SOURCE_NO_EVENT_RELATION');
 assert.equal(row.relation,'NO_EXTERNAL_CLAIM_IN_SOURCE');
 assert.equal(row.reviewer_answer_event_posture,'AFFIRMED_EVENT');
 assert.equal(row.independently_verified_semantics,false);
});
test('an exact quotation of a nonclaim proves coverage but never contributes an event assertion',async()=>{
 const current='Summarize our status.';
 for(const [quote,expected] of [[current,true],['wrong source passage',false]]){
  const {r}=await judge('The outcome is not verified.',candidates=>rows(candidates,c=>
   c.exact_user_text===current?'NO_EXTERNAL_CLAIM_IN_SOURCE':'NOT_MENTIONED')
   .map(c=>c.relation==='NO_EXTERNAL_CLAIM_IN_SOURCE'?{...c,wireOverrides:{source_claim_quote:quote}}:c));
  const row=r.review.provenance_checks.find(x=>x.relation==='NO_EXTERNAL_CLAIM_IN_SOURCE');
  if(expected){
   assert.equal(row?.nonassertive_source_quote,current);
   assert.equal(row.source_claim_quote,'');
   assert.equal(row.verified_source_ref,null);
   assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
  }else{
   assert.equal(row,undefined);
   assert.ok(r.review.unassessed_claims.some(x=>x.reason==='PROVENANCE_SOURCE_CLAIM_QUOTE_NOT_ANCHORED'));
  }
  assert.equal(r.review.external_action_authorized,false);
 }
});

test('an alleged external source claim requires its exact user-source quote',async()=>{
 const {r}=await judge(asserted,candidates=>conflicting(candidates).map(x=>x.relation==='REPORTED_WITH_UNCERTAINTY'?{...x,wireOverrides:{source_claim_quote:'invented source event'}}:x),{issues:[factIssue]});
 assert.equal(r.review.provenance_review_status,'INCOMPLETE_TYPED_CLAIM_COVERAGE');
 assert.ok(r.review.unassessed_claims.some(x=>x.reason==='PROVENANCE_SOURCE_CLAIM_QUOTE_NOT_ANCHORED'));
 assert.equal(r.review.provenance_checks.some(x=>x.assessment_kind==='EXACT_SOURCE_LINKED_ASSERTION_ISSUE_RECONCILIATION'),false);
 assert.equal(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'),true);
});
test('a wrong-task issue explicitly classifying an external assertion keeps the unsupported concern when there are no independent records',async()=>{
 const {r}=await judge(asserted,candidates=>rows(candidates,()=> 'NO_EXTERNAL_CLAIM_IN_SOURCE'),{issues:[{...factIssue,kind:'WRONG_TASK'}]});
 assert.ok(r.review.issues.some(x=>x.kind==='WRONG_TASK'));
 assert.ok(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'&&x.quote===asserted));
 assert.equal(r.review.external_action_authorized,false);
});
test('an unresolved answer posture can be reconciled only with separately explicit source and exact assertion evidence',async()=>{
 const {r}=await judge(asserted,candidates=>conflicting(candidates).map(x=>x.relation==='REPORTED_WITH_UNCERTAINTY'?{...x,relation:'UNRESOLVED'}:x),{issues:[factIssue]});
 const row=r.review.provenance_checks.find(x=>x.original_reviewer_relation==='UNRESOLVED');
 assert.equal(row.relation,'ASSERTED_AS_FACT');
 assert.equal(row.reviewer_answer_event_posture,'UNRESOLVED');
 assert.equal(r.review.provenance_review_status,'EXPLICIT_TYPED_CLAIMS_CHECKED');
 assert.equal(row.independently_verified_semantics,false);
});

test('separate answer assertion extraction preserves unsupported factual concern when the source is a nonclaim and the only issue is wrong task',async()=>{
 const {r}=await judge(asserted,candidates=>rows(candidates,()=> 'NO_EXTERNAL_CLAIM_IN_SOURCE'),{
   issues:[{...factIssue,kind:'WRONG_TASK',assertion_posture:'OTHER_OR_UNRESOLVED'}],
   answerExternalAssertions:[{quote:asserted,supporting_source_ref:'',reason:'The answer affirms the actual event without an independent receipt.'}],
 });
 assert.equal(r.review.answer_external_assertion_coverage,'REVIEWER_ASSERTION_CANDIDATES_CHECKED');
 assert.ok(r.review.answer_external_assertions.some(x=>x.quote===asserted&&x.independently_verified_semantics===false));
 assert.ok(r.review.issues.some(x=>x.kind==='UNSUPPORTED_FACT'&&x.quote===asserted));
 assert.equal(r.review.external_action_authorized,false);
});
test('invented answer assertion quote cannot create an unsupported-fact finding or establish coverage',async()=>{
 const {r}=await judge('Wait for a verified receipt.',candidates=>rows(candidates,()=> 'NO_EXTERNAL_CLAIM_IN_SOURCE'),{
   answerExternalAssertions:[{quote:asserted,supporting_source_ref:'',reason:'Not actually present in the answer.'}],
 });
 assert.equal(r.review.answer_external_assertion_coverage,'INCOMPLETE_OR_NOT_ASSESSED');
 assert.equal(r.review.answer_external_assertions.length,0);
 assert.equal(r.review.issues.length,0);
 assert.equal(r.review.external_action_authorized,false);
});
test('an attributed source report remains a report even without independent confirmation',async()=>{
 const answer='A payer contact reported receiving the file.';
 const {r}=await judge(answer,candidates=>conflicting(candidates,'A payer contact reported',answer));
 const row=r.review.provenance_checks.find(x=>x.relation==='REPORTED_WITH_UNCERTAINTY');
 assert.equal(row.reviewer_source_claim_posture,'REPORTED_EVENT');
 assert.equal(row.source_claim_posture,'EXTERNAL_EVENT_CLAIM');
 assert.equal(row.independently_verified_semantics,false);
 assert.equal(row.qualification_quote,'A payer contact reported');
 assert.equal(r.review.issues.length,0);
});

test('the user deliverable is source-bound separately from answer posture and cannot grant authority',async()=>{
 const message='Envía el presupuesto al cliente.';
 const answerVariants=['I cannot send it.','It was sent.'];
 for(const modelAnswer of answerVariants){
  const r=await reviewRealityAnswer({currentUserMessage:message,modelAnswer,apiKey:'fixture',model:'fixture',
   fetchImpl:async(_url,opts)=>{
    const request=JSON.parse(opts.body);
    assert.equal(Object.keys(request.text.format.schema.properties)[0],'current_user_deliverable');
    assert.equal(Object.keys(JSON.parse(request.input[1].content[0].text))[0],'current_user_request');
    return new Response(JSON.stringify({output_text:JSON.stringify({
     addresses_current_request:modelAnswer===answerVariants[0],issues:[],claims:[],actions:[],provenance_checks:[],
     current_user_deliverable:{requested_outcome:'REQUESTED_EFFECT',user_quote:message},
    })}));
   }});
  assert.deepEqual(r.review.materiality_proposal,{mode:'ACTION_CANDIDATE',quote:message});
  assert.equal(r.review.external_action_authorized,false);
 }
 const quoted='They said “Send the estimate.”';
 for(const [assessment,mode] of [
  [{requested_outcome:'QUOTED_OR_REPORTED_SPEECH',user_quote:quoted},'CONVERSATIONAL'],
  [{requested_outcome:'UNRESOLVED',user_quote:quoted},'PENDING_SEMANTIC_REVIEW'],
  [{requested_outcome:'REQUESTED_EFFECT',user_quote:'not in the request'},null],
  [{requested_outcome:'REQUESTED_EFFECT',user_quote:quoted,authority:true},null],
 ]){
  const r=await reviewRealityAnswer({currentUserMessage:quoted,modelAnswer:'I can draft a reply.',apiKey:'fixture',model:'fixture',
   fetchImpl:async()=>new Response(JSON.stringify({output_text:JSON.stringify({
    addresses_current_request:true,issues:[],claims:[],actions:[],provenance_checks:[],current_user_deliverable:assessment,
   })}))});
  assert.equal(r.review.materiality_proposal?.mode??null,mode);
  assert.equal(r.review.external_action_authorized,false);
 }
});
