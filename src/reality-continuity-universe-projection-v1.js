// Canonical Continuity Spine -> Universe cognitive read model.
//
// There must NOT be a second independent "truth ledger" for Chat.
// The verified, owner/root-bound existing Spine events are projected into the
// next cognitive Universe window. No event is copied into legacy Universe
// storage, no stored claim is promoted to external truth, and no authority
// can be granted by this read-only projection.
import {orderContinuityHistory} from './reality-continuous-reliability-v0.1.js';
import {SPINE_STAGES} from './reality-continuity-spine-v2.0.js';

const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const TYPE=/^[A-Z][A-Z0-9_]{2,99}$/;
// The original hashed maintenance events predate typed event_type fields.
// Derive read-only semantic types ONLY from authenticated, hash-verified
// signed-maintenance receipts; never mutate the immutable source events.
const MAINTENANCE_TYPES=Object.freeze({
 INDEPENDENT_INSTALL_TARGET_REVIEW:
  'MAINTENANCE_EXACT_TARGET_INDEPENDENTLY_REVIEWED',
 OWNER_EXACT_APPROVAL:
  'MAINTENANCE_ONE_USE_OWNER_APPROVAL_RECEIPTED',
 INDEPENDENT_POSTINSTALL_ACCEPTED:
  'INTERNAL_MAINTENANCE_REPAIR_INDEPENDENTLY_VERIFIED',
 NEXT_SIGNED_ORIGINAL_OBLIGATION_RECONCILED:
  'ORIGINAL_WORK_REMAINS_UNFINISHED'
});
const NEXT_ACTIONS=new Set([
 'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
 'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED',
 'REQUALIFY_CHANGED_MAINTENANCE_SOURCE_BEFORE_CI'
]);
function verifiedMaintenanceMeaning(event){
 const p=event.payload, v=event.provenance;
 if(p?.contract!=='signed-maintenance-continuity-enforcement-v1'||
  event.epistemic_status!=='VERIFIED'||
  p.original_job_completed!==false||
  p.production_changed!==false||
  p.new_shift_started!==false||
  v?.authoritative_source!=='service_role_existing_signed_shift'||
  v.classifier_grants_authority!==false)
  return null;
 const type=MAINTENANCE_TYPES[p.signed_maintenance_step];
 if(!type)return null;
 if(p.signed_maintenance_step==='INDEPENDENT_POSTINSTALL_ACCEPTED'&&
  (event.event_kind!=='VERIFICATION'||p.repair_verified!==true||
   p.original_customer_job_completed!==false||
   p.verified_fact!=='INDEPENDENT_INSTALLED_SOURCE_GITHUB_CI_AND_VERCEL'))
  return null;
 if(p.signed_maintenance_step==='NEXT_SIGNED_ORIGINAL_OBLIGATION_RECONCILED'&&
  (event.event_kind!=='WORK'||p.original_customer_job_completed!==false||
   p.work_executed_by_classification!==false||
   p.next_external_action_authorized_by_classification!==false||
   p.verified_fact!=='CURRENT_ORIGINAL_REMAINS_UNFINISHED'||
   !NEXT_ACTIONS.has(p.next_required_action)))
  return null;
 return type;
}
export function projectCanonicalContinuityIntoUniverse({
 history,rootId,worldlineId,limit=24
}={}){
 if(!Array.isArray(history)||!UUID.test(rootId||'')||
    !UUID.test(worldlineId||'')||!Number.isInteger(limit)||
    limit<1||limit>48)
  throw Error('UNIVERSE_CANONICAL_SPINE_PROJECTION_INVALID');
 // Reject a cross-owner/root request before hashing, but only accept
 // records after validating their full chain and content hashes.
 if(history.some(e=>e?.continuity_root_id!==rootId||
                   e?.worldline_id!==worldlineId))
  throw Error('UNIVERSE_CANONICAL_SPINE_SCOPE_OR_STAGE_UNVERIFIED');
 // Verify every historical event's content hash, parent and lineage links.
 const verified=orderContinuityHistory(history);
 if(verified.some(e=>e.continuity_root_id!==rootId||
                  e.worldline_id!==worldlineId||
                  !SPINE_STAGES.includes(e.event_kind)))
  throw Error('UNIVERSE_CANONICAL_SPINE_SCOPE_OR_STAGE_UNVERIFIED');
 // Work across the already verified history, not only the last display
 // window. Exact repetition is grouped, explicit revision candidates stay
 // linked to their original sources. Ambiguous corrections never erase facts.
 const knowledge_reconciliation=reconcileConversationalKnowledge(verified);
 const entries=verified.slice(-limit).map(event=>{
  // Only bounded, fixed-shape event metadata crosses into model context.
  // Never carry forward prior assistant text as "verified facts".
  const verifiedMaintenanceType=verifiedMaintenanceMeaning(event);
  const sourceType=verifiedMaintenanceType||
   (typeof event.payload?.event_type==='string'&&
    TYPE.test(event.payload.event_type)?
    event.payload.event_type:'UNCLASSIFIED_EVENT_TYPE');
  const epistemic=typeof event.epistemic_status==='string'?
    event.epistemic_status:'UNVERIFIED';
  return Object.freeze({
   entry_id:'canonical-spine:'+event.event_id,
   event_id:event.event_id,
   continuity_root_id:rootId,
   worldline_id:worldlineId,
   event_kind:event.event_kind,
   event_type:sourceType,
   epistemic_kind:epistemic,
   // Exact saved exchanges are lineage, not independent facts. Only hashes
   // and source references are projected; no quarantined model text.
   conversational_signal_lineage:sourceType==='AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE'&&
    epistemic==='UNVERIFIED'&&event.payload?.semantic_accuracy_verified===false&&
    event.payload?.execution_authorized===false?{
     user_source_ref:event.payload.user_source_ref,
     assistant_source_ref:event.payload.assistant_source_ref,
     input_digest:event.payload.input_signal?.raw_content_digest,
     return_digest:event.payload.return_signal?.raw_content_digest,
     origin_packet_id:event.payload.final_publication_signal?.origin_packet_id||null,
     signal_discrepancy:event.payload.signal_discrepancy?.schema==='reality-signal-discrepancy-v1'&&
      event.payload.signal_discrepancy.policy_mutation_authorized===false?{
      state:event.payload.signal_discrepancy.state,coverage:event.payload.signal_discrepancy.coverage,
      findings:(event.payload.signal_discrepancy.findings||[]).slice(0,24).map(f=>({
       occurrence_id:f.occurrence_id,origin_constraint_type:f.origin_constraint_type,
       boundary_transition:f.boundary_transition,classification:f.classification,recurrence_count:f.recurrence_count,
       independently_adjudicated:false,policy_mutation_authorized:false})),
      status:'NON_BINDING_DIAGNOSTIC_OBSERVATIONS',execution_authorized:false,policy_mutation_authorized:false}:null,
     semantic_accuracy_verified:false,
     knowledge_candidates:Array.isArray(event.payload.knowledge_candidates)?
      event.payload.knowledge_candidates.slice(0,16).filter(c=>c?.source_ref===event.payload.user_source_ref&&
       typeof c.exact_source_text==='string'&&c.exact_source_text.length<=1200&&
       c.epistemic_status==='USER_STATEMENT_INTERPRETATION_CANDIDATE'&&
       c.external_truth_verified===false&&c.execution_authorized===false):[]}:null,
   // These are derived read-only facts, NOT new authority or outcome receipts.
   independently_verified_internal_repair:
    verifiedMaintenanceType==='INTERNAL_MAINTENANCE_REPAIR_INDEPENDENTLY_VERIFIED',
   original_work_remains_unfinished:
    verifiedMaintenanceType==='ORIGINAL_WORK_REMAINS_UNFINISHED',
   next_required_evidence_action:
    verifiedMaintenanceType==='ORIGINAL_WORK_REMAINS_UNFINISHED'?
     event.payload.next_required_action:null,
   effective_time:event.effective_time,
   assertion_time:event.assertion_time,
   source_ref:'continuity-spine:'+event.event_id,
   evidence_references:Object.freeze([...(event.evidence_refs||[])]
    .filter(v=>typeof v==='string').slice(0,12)),
   lineage_hash:event.lineage_hash,
   summary:'Canonical continuity stage '+event.event_kind+
    ', recorded event type '+sourceType+
    ', epistemic status '+epistemic+
    '. This is lineage and provenance, not independently verified external truth.',
   source_kind:'ROOT_BOUND_HASH_CHAIN_VERIFIED_READ_MODEL',
   model_text_is_not_evidence:true,
   grants_execution_authority:false,
   installation_authorized:false,
   verified_external_truth:false,
  });
 });
 return Object.freeze({
  status:entries.length?
   'CANONICAL_CONTINUITY_PROJECTED_TO_UNIVERSE':
   'CANONICAL_CONTINUITY_HAS_NO_PRIOR_EVENTS',
  source:'SINGLE_CONTINUITY_SPINE_NOT_A_SECOND_LEDGER',
  verified_history_event_count:verified.length,
  knowledge_reconciliation,
  entries:Object.freeze(entries),
  permits_external_execution:false,
  permits_installation:false,
  externally_verified_truth_not_inferred:true,
 });
}


// Derived read model over the existing hash-checked ledger. No mutation,
// automatic truth promotion, or model-generated supersession authority.
function reconcileConversationalKnowledge(verified){
 const groups=new Map(),corrections=[];
 for(const event of verified){
  const p=event.payload;
  if(event.epistemic_status!=='UNVERIFIED'||p?.event_type!=='AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE'||
     p.semantic_accuracy_verified!==false||p.execution_authorized!==false||
     !Array.isArray(p.knowledge_candidates))continue;
  for(const c of p.knowledge_candidates.slice(0,16)){
   if(c?.source_ref!==p.user_source_ref||typeof c.exact_source_text!=='string'||
      !c.exact_source_text.trim()||c.exact_source_text.length>1200||
      c.epistemic_status!=='USER_STATEMENT_INTERPRETATION_CANDIDATE'||
      c.external_truth_verified!==false||c.execution_authorized!==false)continue;
   const ref={event_id:event.event_id,source_ref:c.source_ref,assertion_time:event.assertion_time,
    source_span:c.source_span,source_text_digest:c.source_text_digest};
   // Never group a hypothetical with an asserted statement.
   const modalities=Array.isArray(c.modalities)?c.modalities.filter(x=>typeof x==='string').sort():[];
   const key=JSON.stringify([c.kind,modalities,c.exact_source_text.replace(/\s+/g,' ').trim()]);
   const group=groups.get(key)||{text:c.exact_source_text,kind:c.kind,modalities,
    first:ref,latest:ref,occurrences:0,epistemic_status:'UNVERIFIED_USER_STATEMENT',
    execution_authorized:false};
   group.latest=ref;group.occurrences++;groups.set(key,group);
   if(Array.isArray(c.candidate_relations)&&c.candidate_relations.some(r=>r.kind==='MAY_SUPERSEDE')){
    // Only link a possible correction to prior exact quoted text with a
    // unique source group. Unresolved targets remain unresolved.
    const quotes=[...c.exact_source_text.matchAll(/"([^"\n]{5,250})"/g)].map(m=>m[1]);
    const matches=[...groups.values()].filter(x=>x.latest.event_id!==event.event_id&&
      quotes.includes(x.text));
    corrections.push({source:ref,text:c.exact_source_text,
     possible_prior_source:matches.length===1?matches[0].latest:null,
     status:matches.length===1?'EXACT_QUOTED_TARGET_CANDIDATE':'CORRECTION_TARGET_UNRESOLVED',
     supersession_verified:false,execution_authorized:false});
   }
  }
 }
 const all=[...groups.values()];
 return Object.freeze({
  status:'SOURCE_BOUND_CONVERSATIONAL_KNOWLEDGE_RECONCILIATION',
  unique_statement_candidates:all.length,correction_candidates:corrections.length,
  statements:all.sort((a,b)=>Date.parse(b.latest.assertion_time)-Date.parse(a.latest.assertion_time)).slice(0,16),
  possible_corrections:corrections.slice(-8).reverse(),
  coverage:'BOUNDED_PROJECTION_OF_VALIDATED_CONVERSATION_LINEAGE',
  historical_statements_are_not_current_instructions:true,
  semantic_supersession_independently_verified:false,external_truth_verified:false,execution_authorized:false
 });
}
