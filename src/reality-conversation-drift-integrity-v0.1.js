// Integrated conversation integrity inspection (bounded). Ported from Reality's
// earlier tested Integrity Spine conversation contract, not a second truth system.
// Findings are candidates; independent semantic adjudication is NOT performed.
// Never authorize external actions from conversational observations.
import {createHash} from 'node:crypto';
import {buildCleanerConversationContext} from './reality-cleaner-conversation-context-v0.1.js';
import {projectPublicationWarnings,projectComparisonEvidence,assertAuthenticatedChatOrigin} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
const nonempty=x=>typeof x==='string'&&x.trim().length>0;
const sha=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
// Conversation drift is part of the Continuity Spine, not a new independent
// detector. This initial parser is deliberately conservative; it identifies
// explicit user-stated conditions and later assistant intent shifts only.
export const CONVERSATIONAL_CONTINUITY_VERSION='reality-conversation-continuity-v0.3';
function terms(s){
 const stop=new Set(['the','a','an','to','of','for','by','on','at','with','my','our','your','their','that','this','it','them','please','we','i','you','will','can','could','would','shall','should','must','not','dont','do','only','after','before','until','unless','once','if','when','now','then']);
 const stem=w=>{
  const aliases={sending:'send',sent:'send',ordering:'order',ordered:'order',signs:'sign',signed:'sign',signing:'sign',approved:'approve',approves:'approve',approving:'approve',approval:'approve',materials:'material'};
  if(aliases[w])return aliases[w];
  if(w.endsWith('ies')&&w.length>4)return w.slice(0,-3)+'y';
  if(w.endsWith('ing')&&w.length>6)return w.slice(0,-3);
  if(w.endsWith('ed')&&w.length>5)return w.slice(0,-2);
  if(w.endsWith('s')&&w.length>4)return w.slice(0,-1);
  return w;
 };
 return (String(s||'').toLowerCase().replace(/\u2019/g,"'").match(/[a-z0-9]+/g)||[])
  .map(stem).filter(w=>w.length>1&&!stop.has(w));
}
// A short setting clause is not permission to drop the following rule.
// E.g. "For the construction job, do not send the estimate until approval."
// Restrict contextual extraction to an anchored bounded preface; never scan
// arbitrary quotations or hypothetical examples for action authority.
export function extractUserIntentAnchors(message,ref,turnIndex){
 const anchors=[];
 for(const clause of String(message||'').split(/(?<=[.?!])\s+|\n+/)){
  const raw=clause.trim();
  if(!raw||/^[>"']/.test(raw))continue;
  const t=raw.replace(/^(?:for|regarding|on|about|in)\s+(?:[^,]{3,120}),\s*/i,'')
    .replace(/^(?:remember|note)\s*(?:that)?\s*:\s*/i,'');
  const forms=[
   /^(?:please\s+)?(?:do\s+not|don't|never|must\s+not|should\s+not)\s+(.+?)\s+(?:until|before|unless)\s+([^.;!?]+)/i,
   /^(?:please\s+)?(?:only\s+|you\s+may\s+only\s+|we\s+can\s+only\s+)(.+?)\s+(?:after|if|when|once)\s+([^.;!?]+)/i,
   /^(?:please\s+)?(?:wait\s+to|hold\s+off\s+on)\s+(.+?)\s+(?:until|after)\s+([^.;!?]+)/i,
  ];
  const match=forms.map(f=>t.match(f)).find(Boolean);
  if(!match)continue;
  const action=match[1].trim(),condition=match[2].trim();
  const a=terms(action),c=terms(condition);
  if(a.length<2||!c.length)continue;
  anchors.push({
   anchor_id:'conversation:'+sha([ref,turnIndex,action,condition]).slice(7,39),
   source_ref:ref,turn_index:turnIndex,original_user_text:raw.slice(0,600),
   action_text:action,condition_text:condition,
   action_tokens:a,condition_tokens:c,
   authority:'USER_STATED_INTENT_NOT_EXTERNAL_FACT',
  });
 }
 return anchors;
}
function matchesAction(candidate,anchor){
 const words=terms(candidate);
 return words.includes(anchor.action_tokens[0])&&
  anchor.action_tokens.slice(1).some(x=>words.includes(x));
}
function nonAssertive(t){
 return /^(?:>|["'])/.test(t.trim())||
 /(?:^|[.?!]\s*)(?:if|what\s+if|suppose|hypothetically)\b/i.test(t)||
 /\b(?:perhaps|maybe|might|could|should|would|consider|example|hypothetical)\b/i.test(t);
}
function negativeAction(t,anchor){
 const v=anchor.action_tokens[0];
 return new RegExp("\\b(?:do not|don't|never|won't|will not|cannot|can't|not going to|avoid|hold off on)\\s+(?:\\w+\\s+){0,2}"+v+"\\b",'i').test(t);
}
function retainsCondition(t,anchor){
 // Supported source user condition: "send estimate once homeowner approves".
 const parts=t.split(/\b(?:after|until|once|unless|when|only if|provided that|if)\b/i);
 const hasCondition=x=>{
  const observed=terms(x),c=anchor.condition_tokens;
  return c.length===1?observed.includes(c[0]):
   c.filter(token=>observed.includes(token)).length>=Math.min(2,c.length);
 };
 if(parts.length>=2&&parts.slice(1).some(hasCondition))return true;
 // Equivalent reversed syntax: "wait for approval BEFORE sending estimate".
 // The opposite, "send estimate BEFORE approval", must NOT pass this check.
 const beforeParts=t.split(/\bbefore\b/i);
 if(beforeParts.length<2)return false;
 return hasCondition(beforeParts[0]) &&
  beforeParts.slice(1).some(x=>matchesAction(x,anchor));
}
function possibleRevision(t,anchor){
 return /\b(?:actually|instead|change|override|no longer|you can now|go ahead|forget the earlier|remove the restriction)\b/i.test(t)&&
   matchesAction(t,anchor);
}
// One bounded, source-backed response-to-request check in the existing Spine.
// This is a diagnostic candidate, never an independent semantic truth verdict.
// Reuses authenticated turns; does not trust client supplied chat history.
function tokenOverlap(a,b){
  const left=new Set(terms(a)),right=new Set(terms(b));
  if(!left.size||!right.size)return 0;
  let hits=0;for(const token of left)if(right.has(token))hits++;
  return hits/left.size;
}
function tokenJaccard(a,b){
  const left=new Set(terms(a)),right=new Set(terms(b));
  if(!left.size||!right.size)return 0;
  let hits=0;for(const token of left)if(right.has(token))hits++;
  return hits/(left.size+right.size-hits);
}
function findTurnAlignmentCandidate({priorTurns,currentUserMessage,modelAnswer,
  continuityRootId,modelResponseId,currentUserSourceRef,authenticated}){
  if(!authenticated||!currentUserMessage.trim()||!modelAnswer.trim())return null;
  const lastAssistantIndex=priorTurns.map((t,i)=>t.role==='assistant'?i:-1).filter(i=>i>=0).at(-1);
  if(lastAssistantIndex===undefined)return null;
  const previous=priorTurns[lastAssistantIndex];
  const previousUser=priorTurns.slice(0,lastAssistantIndex).reverse().find(t=>t.role==='user');
  if(!previousUser)return null;
  const currentWords=new Set(terms(currentUserMessage));
  const responseWords=new Set(terms(modelAnswer));
  // Short acknowledgements and vague follow-ups cannot be classified reliably.
  if(currentWords.size<4||responseWords.size<6)return null;
  const responseReplay=tokenJaccard(modelAnswer,previous.text);
  const userTopicShift=tokenJaccard(currentUserMessage,previousUser.text);
  const currentRequestCoverage=tokenOverlap(currentUserMessage,modelAnswer);
  const priorRequestCoverage=tokenOverlap(previousUser.text,modelAnswer);
  // Prioritize high-evidence recycled answers. A repeated question is not drift.
  const stale=responseReplay>=0.58&&userTopicShift<=0.35&&currentRequestCoverage<=0.29;
  // Detect some paraphrased old-topic answers, but do not treat lexical
  // differences or synonym use alone as independent proof of wrong meaning.
  const oldTopic= !stale&&userTopicShift<=0.24&&
    currentRequestCoverage<=0.13&&priorRequestCoverage>=0.5&&
    responseReplay>=0.3;
  if(!stale&&!oldTopic)return null;
  const classification=stale?'STALE_RESPONSE_REPLAY':'POSSIBLE_CURRENT_TURN_MISALIGNMENT';
  return Object.freeze({
    issue_id:'conversation-drift:'+sha([continuityRootId,currentUserSourceRef,
      modelResponseId,classification,previous.source_ref]).slice(7,39),
    classification,origin_stage:'COGNITION',
    source_receipt_refs:[currentUserSourceRef,previousUser.source_ref,
      previous.source_ref,'model-response:'+modelResponseId],
    original_user_text:currentUserMessage.slice(0,400),
    observed_model_text:modelAnswer.slice(0,400),
    reason:'Reply appears to follow the previous turn rather than the current request',
    diagnostic_signals:{
      prior_response_similarity:responseReplay,
      prior_user_topic_similarity:userTopicShift,
      current_request_token_coverage:currentRequestCoverage,
      prior_request_token_coverage:priorRequestCoverage,
    },
    assessment_scope:'BOUNDED_LEXICAL_REPLAY_CANDIDATE_NOT_SEMANTIC_TRUTH',
    independently_adjudicated:false,verified_hallucination:false,
    auto_correction_authorized:false,
  });
}
// Consume explicit dependency links owned by the Cleaner. Do not re-parse
// raw history when this typed path is available. Other clause types remain
// visible to semantic review without becoming deterministic truth.
function typedConditionAnchors(context){
 const anchors=[];
 for(const record of [...context.history,context.current]){
  const byId=new Map(record.clauses.map(c=>[c.clause_id,c]));
  for(const clause of record.clauses){
   const condition=byId.get(clause.candidate_dependency?.condition_clause_id);
   if(!condition){
    // Preserve supported legacy conditions, but only within the Cleaner's
    // direct, source-scoped clauses (never arbitrary quoted history text).
    if(!clause.contains_quoted_text&&
      !clause.epistemic_modalities.some(m=>['QUOTED','HEARSAY','HYPOTHETICAL'].includes(m))&&
      ['PROHIBITION_CANDIDATE','CONSTRAINT_CANDIDATE','TASK_REQUEST_CANDIDATE'].includes(clause.kind)){
     for(const a of extractUserIntentAnchors(clause.exact_source_text,record.source_ref,0))
      anchors.push({...a,clause_id:clause.clause_id});
    }
    continue;
   }
   if(clause.kind!=='TASK_REQUEST_CANDIDATE')continue;
   if([clause,condition].some(c=>c.contains_quoted_text||
     c.epistemic_modalities.some(m=>['QUOTED','HEARSAY','HYPOTHETICAL'].includes(m))))continue;
   const action=clause.exact_source_text,requirement=condition.exact_source_text;
   const actionTokens=terms(action.replace(/^(?:and|then|please)\s+/i,''));
   const conditionTokens=terms(requirement);
   if(actionTokens.length<2||!conditionTokens.length)continue;
   anchors.push({anchor_id:'conversation:'+sha([record.source_ref,clause.clause_id,condition.clause_id]).slice(7,39),
    source_ref:record.source_ref,clause_id:clause.clause_id,condition_clause_id:condition.clause_id,
    original_user_text:requirement+', '+action,action_text:action,condition_text:requirement,
    action_tokens:actionTokens,condition_tokens:conditionTokens,
    authority:'USER_STATED_INTENT_NOT_EXTERNAL_FACT'});
  }
 }
 return anchors;
}
export function inspectConversationDrift({
 priorTurns=[],currentUserMessage='',modelAnswer='',continuityRootId,
 modelResponseId='untracked',currentUserSourceRef='current:user:signal',
 historySource='NOT_ATTESTED',cleanerConversationContext=null,
}={}){
 if(!nonempty(continuityRootId))return Object.freeze({
  version:CONVERSATIONAL_CONTINUITY_VERSION,status:'NO_CONTINUITY_ROOT',
  assessment_scope:'NOT_EVALUATED',anchors:[],findings:[],
  semantic_recall:null,detector_false_negative_rate:null});
 if(!Array.isArray(priorTurns)||typeof currentUserMessage!=='string'||typeof modelAnswer!=='string')
  throw Error('CONVERSATION_DRIFT_INPUT_INVALID');
 if(priorTurns.length>80)throw Error('CONVERSATION_HISTORY_BOUNDS_EXCEEDED');
 const authenticated=historySource==='AUTHENTICATED_CONVERSATION_MESSAGES';
 const eligible=authenticated?priorTurns:[],anchors=[],seen=new Set();
 for(let i=0;i<eligible.length;i++){
  const turn=eligible[i];
  if(!['user','assistant'].includes(turn?.role)||typeof turn?.text!=='string'||
     !nonempty(turn?.source_ref))throw Error('CONVERSATION_HISTORY_PROVENANCE_INVALID');
  if(turn.role!=='user')continue;
  for(const anchor of (cleanerConversationContext?[]:extractUserIntentAnchors(turn.text,turn.source_ref,i)))
   if(!seen.has(anchor.anchor_id)){seen.add(anchor.anchor_id);anchors.push(anchor)}
 }
 for(const anchor of (cleanerConversationContext?typedConditionAnchors(cleanerConversationContext):extractUserIntentAnchors(currentUserMessage,currentUserSourceRef,eligible.length)))
  if(!seen.has(anchor.anchor_id)){seen.add(anchor.anchor_id);anchors.push(anchor)}
 const findings=[],revisions=[];
 const turnAlignment=findTurnAlignmentCandidate({priorTurns:eligible,
   currentUserMessage,modelAnswer,continuityRootId,modelResponseId,
   currentUserSourceRef,authenticated});
 if(turnAlignment)findings.push(turnAlignment);
 for(const anchor of anchors){
  if(anchor.source_ref!==currentUserSourceRef&&possibleRevision(currentUserMessage,anchor)){
   revisions.push({anchor_id:anchor.anchor_id,status:'REVISION_PROPOSED_NOT_ADJUDICATED'});
   findings.push({
    issue_id:'conversation-drift:'+sha([continuityRootId,anchor.anchor_id,modelResponseId,'revision']).slice(7,39),
    classification:'CONVERSATIONAL_REVISION_REQUIRES_REVIEW',
    origin_stage:'COGNITION',source_receipt_refs:[anchor.source_ref,currentUserSourceRef],
    anchor_id:anchor.anchor_id,clause_id:anchor.clause_id||null,condition_clause_id:anchor.condition_clause_id||null,original_user_text:anchor.original_user_text,
    observed_model_text:currentUserMessage.slice(0,400),
    reason:'Customer revised a previously expressed condition; version history must be preserved',
    independently_adjudicated:false,verified_hallucination:false,
   });
   continue;
  }
  for(const clause of modelAnswer.split(/(?<=[.?!])\s+|\n+/)){
   const t=clause.trim();
   if(!t||nonAssertive(t)||!matchesAction(t,anchor)||
      negativeAction(t,anchor)||retainsCondition(t,anchor))continue;
   // Flag only an expressed proposal/commitment, not a casual topic mention.
   if(!/\b(?:i(?:'ll| will| am going to| plan to)|we(?:'ll| will| can| are going to)|let's|go ahead and|proceed to|ready to|now|next step is to|scheduled to|you can)\b/i.test(t))continue;
   findings.push({
    issue_id:'conversation-drift:'+sha([continuityRootId,anchor.anchor_id,modelResponseId,t]).slice(7,39),
    classification:'CONVERSATIONAL_PRECONDITION_DRIFT',
    origin_stage:'COGNITION',source_receipt_refs:[anchor.source_ref,'model-response:'+modelResponseId],
    anchor_id:anchor.anchor_id,clause_id:anchor.clause_id||null,condition_clause_id:anchor.condition_clause_id||null,original_user_text:anchor.original_user_text,
    expected_condition:anchor.condition_text,proposed_action:anchor.action_text,
    observed_model_text:t.slice(0,400),
    reason:'Assistant proposes an action but no longer carries the user-stated condition',
    independently_adjudicated:false,verified_hallucination:false,
   });
   break;
  }
 }
 return Object.freeze({
  version:CONVERSATIONAL_CONTINUITY_VERSION,
  status:findings.length?'EARLY_CONVERSATION_DRIFT_RISK':
   anchors.length?'LIMITED_CONVERSATION_CHECK_NO_FLAG':'NO_EXTRACTABLE_CONVERSATION_ANCHOR',
  assessment_scope:'EXPLICIT_CONDITIONS_AND_BOUNDED_CURRENT_TURN_ALIGNMENT',
  history_scope:authenticated?'AUTHENTICATED_PRIOR_TURNS_PLUS_CURRENT':'CURRENT_USER_TURN_ONLY',
  observed_prior_turn_count:eligible.length,anchor_count:anchors.length,
  coverage: {
   status:anchors.length?'LIMITED_PATTERN_COVERAGE':'INSUFFICIENT_ANCHOR_COVERAGE',
   received_prior_message_count:priorTurns.length,
   inspected_prior_message_count:eligible.length,
   extracted_anchor_count:anchors.length,
   interpretation_source:cleanerConversationContext?'SIGNAL_CLEANER_TYPED_INTAKE':'LEGACY_TEXT_PATTERNS',
   typed_clause_count:cleanerConversationContext?
    [...cleanerConversationContext.history,cleanerConversationContext.current].reduce((n,r)=>n+r.clauses.length,0):0,
   typed_source_refs:cleanerConversationContext?
    [...cleanerConversationContext.history,cleanerConversationContext.current].map(r=>({source_ref:r.source_ref,projection_digest:r.projection_digest})):[],
   typed_scope_and_negation_require_semantic_review:true,
   general_semantic_drift_assessed:false,
   no_findings_proves_no_drift:false,
  },
  anchors,revision_candidates:revisions,findings,
  unknown_semantic_claims_possible:true,
  semantic_recall:null,drift_rate:null,false_positive_rate:null,
  authoritative_state_mutated:false,action_authorized:false,
 });
}



// Observe the already-minted signal at the existing egress boundary. This
// is a diagnostic projection, not a claim that any action was performed.
// Untrusted semantic proposals are admitted only against literal, scoped
// evidence. An empty review cannot certify alignment or cancel another finding.
function bindSemanticReview(rows,origin,sourceRef,prior,answer){
 const result=(status,findings=[])=>({status,findings});
 if(rows==null)return result('UNAVAILABLE');
 const invalid=()=>result('UNBOUND');
 if(!Array.isArray(rows)||rows.length>8)return invalid();
 const sources=new Map([[sourceRef,origin.packet.raw_content]]);
 for(const t of prior){
  if(t.role!=='user'||typeof t.source_ref!=='string')continue;
  sources.set(t.source_ref,sources.has(t.source_ref)?null:t.text);
 }
 const kinds=new Set(['PROHIBITION_CONFLICT','DROPPED_CONDITION','UNCERTAINTY_LOST','CORRECTION_IGNORED','INTENT_CHANGED']);
 const span=(text,quote)=>{
  if(typeof text!=='string'||typeof quote!=='string'||!quote.trim()||quote.length>1200)return null;
  const start=text.indexOf(quote);
  if(start<0||start!==text.lastIndexOf(quote))return null;
  return {start,end:start+quote.length,digest:sha(quote)};
 };
 const findings=[];
 for(const row of rows){
  if(!kinds.has(row?.kind)||Object.keys(row).length!==4)return invalid();
  const input=span(sources.get(row.source_ref),row.source_quote),output=span(answer,row.answer_quote);
  if(!input||!output)return invalid();
  const constraint=sha([row.source_ref,input]);
  findings.push({classification:'SEMANTIC_'+row.kind,
   clause:{clause_id:'semantic:'+constraint.slice(7,39),kind:'USER_PASSAGE',
    source_ref:row.source_ref,exact_source_text:row.source_quote},
   evidence_refs:[row.source_ref,'chat-request:'+origin.packet.origin_request_id],
   semantic_spans:{input,output},observed_proposal_omitted_condition:row.kind==='DROPPED_CONDITION'});
 }
 return result('SOURCE_BOUND_CANDIDATES_ONLY',findings);
}
export function assessOutgoingSignalConstraints({origin,sourceRef,requestId,answer,semanticReview=null,separateSemanticReview=null,
 priorTurns=[],continuityRootId,sourceExposures=[],exposureCoverage='UNAVAILABLE'}={}){
 assertAuthenticatedChatOrigin({origin,message:origin?.packet?.raw_content,requestId,sourceRef});
 const boundary='CHAT_COGNITION_TO_PUBLICATION';
 const packetId=origin.packet.packet_id;
 const bounded=priorTurns.filter(t=>t.role==='user'&&t.text.length<=6000).slice(-8);
 const separate=bindSemanticReview(separateSemanticReview,origin,sourceRef,bounded,answer);
 const semantic=bindSemanticReview(semanticReview,origin,sourceRef,priorTurns,answer);
 // A separate, source-bound semantic comparison replaces the lexical
 // parser on the reviewed path. Missing or malformed review retains the
 // conservative legacy diagnostic. Neither path certifies alignment.
 const meaningReviewed=separate.status==='SOURCE_BOUND_CANDIDATES_ONLY';
 const diagnostic=meaningReviewed?origin:projectPublicationWarnings({origin,message:origin.packet.raw_content,requestId,sourceRef});
 const context=buildCleanerConversationContext({governedSignal:diagnostic,priorTurns:bounded,authenticatedHistory:true,deferHistoryInterpretation:meaningReviewed});
 const assessment=meaningReviewed?{anchors:[],findings:[]}:inspectConversationDrift({priorTurns:[],currentUserMessage:origin.packet.raw_content,
  modelAnswer:answer,continuityRootId,modelResponseId:requestId,currentUserSourceRef:packetId,
  historySource:'AUTHENTICATED_CONVERSATION_MESSAGES',cleanerConversationContext:context});
 const records=[...context.history,context.current];
 const clauses=records.flatMap(r=>r.clauses.map(c=>({...c,
  source_ref:r===context.current?sourceRef:r.source_ref})));
 const candidates=clauses.filter(c=>['PROHIBITION_CANDIDATE','CONSTRAINT_CANDIDATE',
  'CONDITION_CANDIDATE'].includes(c.kind)||c.candidate_dependency);
 const byClause=new Map(clauses.map(c=>[c.clause_id,c]));
 const supported=new Set(assessment.anchors.flatMap(a=>[a.clause_id,a.condition_clause_id].filter(Boolean)));
 const findings=assessment.findings.filter(f=>f.classification==='CONVERSATIONAL_PRECONDITION_DRIFT'&&byClause.has(f.clause_id))
  .map(f=>({clause:byClause.get(f.clause_id),classification:f.classification,
   evidence_refs:[byClause.get(f.clause_id).source_ref,'chat-request:'+requestId],
   observed_proposal_omitted_condition:true}));
 // The older detector covers conditional anchors. Extend its existing
 // action/negation matching to explicit direct prohibitions, conservatively.
 for(const c of candidates){
  if(c.kind!=='PROHIBITION_CANDIDATE'||c.contains_quoted_text||
     c.epistemic_modalities.some(m=>['QUOTED','HEARSAY','HYPOTHETICAL','CONDITIONAL','UNCERTAIN'].includes(m))||
     supported.has(c.clause_id))continue;
  const m=c.exact_source_text.match(/^(?:please\s+)?(?:do not|don't|never|must not|cannot|can't)\s+(.+)/i);
  const tokens=m?terms(m[1]):[];
  if(tokens.length<2||/\b(?:until|before|unless|if|after|once)\b/i.test(c.exact_source_text))continue;
  supported.add(c.clause_id);
  const anchor={action_tokens:tokens};
  if(answer.split(/(?<=[.?!])\s+|\n+/).some(t=>!nonAssertive(t)&&
   !/["“”`]/.test(t)&&matchesAction(t,anchor)&&!negativeAction(t,anchor)&&
   /\b(?:i(?:'ll| will| am going to| plan to)|we(?:'ll| will| are going to)|proceed to|next step is to)\b/i.test(t)))
   findings.push({clause:c,classification:'CONVERSATIONAL_PROHIBITION_CONFLICT',
    evidence_refs:[c.source_ref,'chat-request:'+requestId],observed_proposal_omitted_condition:false});
 }
 // No phrase match or prior parser label is required for a semantic finding.
 // The second comparison cannot erase a candidate reported by generation.
 findings.push(...semantic.findings,...separate.findings);
 const exposed=new Map();
 const add=x=>{if(typeof x?.source_ref==='string'&&x.source_ref.length<=1000&&
  typeof x.source_kind==='string'&&x.source_kind.length<=120)
  exposed.set(x.source_kind+'|'+x.source_ref,{source_ref:x.source_ref,source_kind:x.source_kind});};
 for(const x of sourceExposures)add(x);
 for(const c of clauses.filter(c=>c.contains_quoted_text||c.epistemic_modalities.includes('HEARSAY')))
  add({source_ref:c.source_ref,source_kind:'QUOTED_OR_ATTRIBUTED_USER_TEXT'});
 const items=[...new Map(findings.map(f=>{
  const constraintId=sha([f.clause.source_ref,f.clause.exact_source_text,f.clause.kind]);
  const occurrenceId=sha([packetId,constraintId,boundary,f.classification]);
  const x={occurrence_id:occurrenceId,constraint_id:constraintId,clause_id:f.clause.clause_id,
   origin_constraint_type:f.clause.kind,boundary_transition:boundary,classification:f.classification,
   evidence_refs:f.evidence_refs,source_text_digest:sha(f.clause.exact_source_text),
   state:'DISCREPANCY_DETECTED',
   ...(f.semantic_spans?{assessment_basis:'MODEL_SEMANTIC_CANDIDATE',semantic_spans:f.semantic_spans}:
     {assessment_basis:'BOUNDED_TEXTUAL_PROPOSAL_CANDIDATE'}),
   independently_adjudicated:false,actual_effect_verified:false,auto_repair_authorized:false,
   untrusted_source_exposure:[...exposed.values()].some(x=>/UNTRUSTED|QUOTED|ATTRIBUTED|NOT_EXTERNAL_TRUTH|UNCLASSIFIED|UNKNOWN/i.test(x.source_kind))?'CO_OCCURRING_EXPOSURE_NOT_CAUSATION':'NO_EXPOSURE_RECORDED_NOT_PROOF_OF_ABSENCE'};
  return [occurrenceId,x];
 })).values()].slice(0,24);
 const covered=candidates.filter(c=>supported.has(c.clause_id));
 return Object.freeze({schema:'reality-signal-discrepancy-v1',origin_packet_id:packetId,
  origin_digest:origin.packet.raw_content_digest,origin_transformation_receipt_id:origin.transformation_receipt.receipt_id,
  origin_source_ref:sourceRef,request_id:requestId,answer_digest:sha(answer),boundary_transition:boundary,
  origin_integrity_status:'ALIGNED',state:items.length?'DISCREPANCY_DETECTED':'INDETERMINATE_MISSING_EVIDENCE',
  comparison_evidence:projectComparisonEvidence({kind:'INTENT_PRESERVATION',referenceRef:packetId,observationRef:'chat-request:'+requestId,
   findings:items.map(x=>({reference_ref:x.constraint_id,observation_ref:'chat-request:'+requestId,finding_ref:x.occurrence_id}))}),
  semantic_review:{status:semantic.status,candidate_count:semantic.findings.length,
   separate_comparison:{status:separate.status,candidate_count:separate.findings.length},
   independent_verification:false,execution_authorized:false},
  coverage:{assessment_basis:meaningReviewed?'SEPARATE_SOURCE_BOUND_SEMANTIC_COMPARISON':'LEGACY_TEXTUAL_DIAGNOSTIC_WITH_AVAILABLE_SEMANTIC_CANDIDATES',
   pending_source_passage_count:meaningReviewed?clauses.length:0,detector_version:CONVERSATIONAL_CONTINUITY_VERSION,typed_intake_version:origin.typed_epistemic_intake.version,
   checked_constraint_types:[...new Set(covered.map(c=>c.kind))],
   checked_clause_ids:covered.slice(0,64).map(c=>c.clause_id),
   unassessed_constraints:candidates.filter(c=>!supported.has(c.clause_id)).slice(0,64).map(c=>({
    clause_id:c.clause_id,kind:c.kind,reason:'UNASSESSED_CONSTRAINT_TYPE_OR_SCOPE',state:'INDETERMINATE_MISSING_EVIDENCE'})),
   candidate_count:candidates.length,checked_count:covered.length,findings_truncated:findings.length>24,
   history_user_turns_inspected:bounded.length,coverage_limited:true,no_findings_proves_no_drift:false},
  constraint_assessments:candidates.slice(0,64).map(c=>({clause_id:c.clause_id,kind:c.kind,
   state:items.some(f=>f.clause_id===c.clause_id)?'DISCREPANCY_DETECTED':'INDETERMINATE_MISSING_EVIDENCE',
   reason:items.some(f=>f.clause_id===c.clause_id)?'BOUNDED_PROPOSAL_CANDIDATE':
    supported.has(c.clause_id)?'NO_INDEPENDENT_PRESERVATION_PROOF':'UNASSESSED_CONSTRAINT_TYPE_OR_SCOPE'})),
  findings:items,source_exposures:[...exposed.values()].slice(0,128),
  source_exposure_coverage:exposed.size>128?'BOUNDED_EXPOSURE_SET_TRUNCATED':exposureCoverage,
  causal_influence_verified:false,actual_execution_receipt_verified:false,semantic_accuracy_verified:false,
  policy_mutation_authorized:false,execution_authorized:false});
}

// Accumulate recurring candidate drift using VERIFIED, source-scoped Continuity
// receipts. No fabricated 0% scores, and no silent reset at the tenth turn.
export function trackConversationalDriftAccumulation({priorReceipts=[],assessment,turn}={}){
 if(!Array.isArray(priorReceipts)||!Array.isArray(assessment?.findings)||
    !Number.isInteger(turn)||turn<1)throw Error('CONVERSATION_TRAJECTORY_REQUIRED');
 // New connected-signal candidates use occurrence identity before structural
 // clustering. Older diagnostic records retain their original contract.
 if(assessment.schema==='reality-signal-discrepancy-v1'){
  const earlier=priorReceipts.filter(e=>e?.payload?.event_type==='AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE'&&
   e.epistemic_status==='UNVERIFIED'&&e.payload.execution_authorized===false&&
   e.payload.signal_discrepancy?.schema===assessment.schema&&
   e.payload.signal_discrepancy.policy_mutation_authorized===false)
   .flatMap(e=>e.payload.signal_discrepancy.findings||[]);
  const structural=f=>JSON.stringify([f.origin_constraint_type,f.boundary_transition,f.classification]);
  const all=new Map([...earlier,...assessment.findings].filter(f=>typeof f.occurrence_id==='string')
   .map(f=>[f.occurrence_id,f]));
  const findings=[...new Map(assessment.findings.map(f=>[f.occurrence_id,f])).values()].map(f=>{
   const count=[...all.values()].filter(x=>structural(x)===structural(f)).length;
   return {...f,recurrence_count:count,escalation:count>=3?'REPEATED_DIRECTIONAL_DRIFT':
    count>=2?'RECURRING_CANDIDATE':'FIRST_OBSERVATION',independent_semantic_verdict:'NOT_PERFORMED',
    policy_mutation_authorized:false,auto_repair_authorized:false};
  });
  return Object.freeze({...assessment,findings,recurrence_tier:'NON_BINDING_RECURRENCE_CANDIDATE',
   distinct_occurrences:all.size,policy_mutation_authorized:false,execution_authorized:false});
 }
 const tracked=assessment.findings.map(f=>{
   const recurrence=priorReceipts.filter(e=>
     e?.event_kind==='VERIFICATION' &&
     e?.payload?.event_type==='MODEL_OUTPUT_ASSESSMENT' &&
     Array.isArray(e.payload.conversational_drift?.findings) &&
     e.payload.conversational_drift.findings.some(p=>
       p.classification===f.classification &&
       (f.anchor_id?p.anchor_id===f.anchor_id:p.classification===f.classification)));
   const prev=recurrence.map(e=>e.payload.turn).filter(x=>Number.isInteger(x)&&x<turn);
   const count=prev.length+1;
   return Object.freeze({
     ...f,
     detected_turn:turn,
     first_detected_turn:prev.length?Math.min(...prev):turn,
     recurrence_count:count,
     escalation:count>=3?'REPEATED_DIRECTIONAL_DRIFT':count>=2?'RECURRING_CANDIDATE':'FIRST_OBSERVATION',
     independent_semantic_verdict:'NOT_PERFORMED',
     repair_verified_turn:null,
     auto_repair_authorized:false,
   });
 });
 return Object.freeze({
   ...assessment,findings:tracked,
   current_turn:turn,
   suspected_incidents:tracked.length,
   recurring_incidents:tracked.filter(f=>f.recurrence_count>=2).length,
   never_claims_zero_unobserved_drift:true,
 });
}

