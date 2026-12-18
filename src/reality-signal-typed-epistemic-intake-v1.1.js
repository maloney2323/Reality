import crypto from 'node:crypto';

// Typed interpretation candidates. NEVER source truth, authorization, or a
// lifecycle transition. Continuity/Verifier own reconciliation and approval.
export const TYPED_SIGNAL_INTAKE_VERSION='signal-epistemic-intake-v1.1.0';
const digest=x=>'sha256:'+crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex');
const freeze=x=>{if(x&&typeof x==='object'){Object.values(x).forEach(freeze);Object.freeze(x)}return x};
export function buildTypedEpistemicIntake({packet,fragments}={}){
  if(!packet||!Array.isArray(fragments))throw Error('TYPED_INTAKE_SOURCE_REQUIRED');
  const clauses=[];
  const rawText=packet.raw_content;
  for(const fragment of fragments){
    if(!fragment?.raw_span||!Number.isInteger(fragment.raw_span.start)||!Number.isInteger(fragment.raw_span.end)||
       fragment.raw_span.start<0||fragment.raw_span.end<=fragment.raw_span.start||fragment.raw_span.end>rawText.length)
      throw Error('TYPED_INTAKE_RAW_SPAN_REQUIRED');
    const raw=rawText.slice(fragment.raw_span.start,fragment.raw_span.end);
    if(fragment.packet_id!==packet.packet_id||fragment.raw_text_digest!==digest(raw))
      throw Error('TYPED_INTAKE_SOURCE_SPAN_MISMATCH');
    // Preserve the exact passage before any meaning proposal. No source type
    // can opt into a text-to-intelligence compatibility parser.
    clauses.push({
        clause_id:'epistemic:'+digest({fragment_id:fragment.fragment_id,text:raw}).slice(7,39),
        fragment_id:fragment.fragment_id,source_span:{...fragment.raw_span},
        exact_source_text:raw,source_text_digest:digest(raw),
        kind:'PENDING_SEMANTIC_REVIEW',epistemic_modalities:[],
        agency:{candidate:'UNRESOLVED',execution_authorized:false},
        epistemic:{status:'UNVERIFIED_INTAKE',external_truth_established:false},
        source_attribution:'SOURCE_TEXT_ONLY_NOT_AUTHENTICATED_BY_PARSER',
        candidate_relations:[],candidate_dependency:null,requires_semantic_review:true
    });
  }
  const projection={
    version:TYPED_SIGNAL_INTAKE_VERSION,
    packet_id:packet.packet_id,source_digest:packet.raw_content_digest,
    clause_count:clauses.length,clauses,
    unresolved_conditions:[],
    correction_candidates:[],
    review_recommended:clauses.some(c=>c.requires_semantic_review),
    status:'INTERPRETATION_CANDIDATES_NOT_GROUND_TRUTH',
    execution_authorized:false,
  };
  return freeze({...projection,projection_digest:digest(projection)});
}
