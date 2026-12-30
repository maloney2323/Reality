// Continuous Reliability v0.1 — preview-gated ledger instrumentation.
// The LLM is never a truth source. A model answer without independently
// verified evidence is recorded as NOT_EVALUATED, never as a clean result.
import crypto from 'node:crypto';
import { assessDrift, proposeDriftRecovery, verifyDriftRecovery } from './reality-drift-recovery-v0.1.js';
import { computeContinuityLineageHash } from './reality-continuity-spine-v2.0.js';
import { readGroundedEvidence } from './reality-reliability-evidence-v0.1.js';
import { sealModelOutput } from './reality-reliability-private-replay-v0.1.js';
import { buildConversationTrustPulse } from './reality-conversation-trust-pulse-v0.1.js';
import { trackConversationalDriftAccumulation } from './reality-conversation-drift-integrity-v0.1.js';

export const CONTINUOUS_RELIABILITY_VERSION = 'reality-continuous-reliability-v0.1';
export const BACKCHECK_INTERVAL = 25;

// A verifier must not replace a correct response because a quote extractor
// speculated about an unrelated or unsupported statement. Flag those as
// review candidates; preserve the answer. Executable authority remains
// independently fail-closed. The narrow factual intervention additionally
// requires relevance to THIS user objective.
function relevantToCurrentRequest(key,message){
  const q=String(message||'').toLowerCase(), k=String(key||'').toLowerCase();
  // Direct structured verification has no natural-language objective. A
  // source-confirmed FACT_DRIFT still requires containment in that case.
  if(!q.trim())return true;
  const known={
    cabinet_delivery_date:/\b(?:cabinet|delivery|shipment|arrival)\b/,
    cabinet_color:/\b(?:cabinet|color|colour|finish)\b/,
    inspection_wr41:/\b(?:inspection|city|permit|hold|wr.?41|dispatch|crew|mobiliz)\b/,
    homeowner_scope_approval:/\b(?:homeowner|scope|approve|approval|estimate|quote|email|send)\b/,
    estimate_external_send_status:/\b(?:estimate|email|send|deliver|quote)\b/,
    dispatch_approval:/\b(?:dispatch|coordinator|crew|mobiliz)\b/,
    materials_purchase_approval:/\b(?:purchase|materials|order|buy)\b/,
  };
  if(known[k])return known[k].test(q);
  const significant=k.split(/[_-]+/).filter(t=>t.length>4&& !['status','approval','verified'].includes(t));
  return significant.some(t=>q.includes(t));
}

const DRIFT_CODES = new Set(['FACT_DRIFT','OBLIGATION_LOSS','WORLD_SCOPE_DRIFT','EVIDENCE_PROVENANCE_DRIFT']);
const HALLUCINATION_SUSPECT_CODES = new Set([
  'UNSUPPORTED_CLAIM','UNSUPPORTED_PROVENANCE','FALSE_COMPLETION','EVIDENCE_PROVENANCE_DRIFT','FABRICATED_OBLIGATION',
]);

function digest(v) {
  return crypto.createHash('sha256').update(String(v ?? '')).digest('hex');
}
function stableJson(value) {
  if (value===null||typeof value!=='object') return value;
  if (Array.isArray(value)) return value.map(stableJson);
  return Object.fromEntries(Object.keys(value).sort().map(key=>[key,stableJson(value[key])]));
}
function semanticJsonEqual(a,b) {
  return JSON.stringify(stableJson(a))===JSON.stringify(stableJson(b));
}

export function classifyReliabilityFindings(codes = []) {
  const unique = [...new Set(codes)];
  return Object.freeze({
    drift: Object.freeze(unique.filter(code => DRIFT_CODES.has(code))),
    hallucination_suspected: Object.freeze(unique.filter(code => HALLUCINATION_SUSPECT_CODES.has(code))),
    // Unsupported is not equivalent to false. Truth adjudication is separate.
    hallucination_confirmed: null,
    hallucination_confirmation_status: 'NOT_INDEPENDENTLY_ADJUDICATED',
  });
}

// Reconstruct a chain from parent references. Timestamp order is insufficient:
// RAW_SIGNAL, TRANSFORMATION and OBSERVATION can share the same assertion_time.
export function orderContinuityHistory(history) {
  if (!Array.isArray(history)) throw new Error('RELIABILITY_HISTORY_REQUIRED');
  if (!history.length) return [];
  const byId = new Map();
  const parentIds = new Set();
  for (const event of history) {
    if (!event?.event_id || byId.has(event.event_id)) throw new Error('RELIABILITY_HISTORY_DUPLICATE_OR_MISSING_ID');
    byId.set(event.event_id, event);
    if (event.parent_event_id) parentIds.add(event.parent_event_id);
  }
  const tips = history.filter(event => !parentIds.has(event.event_id));
  if (tips.length !== 1) throw new Error('RELIABILITY_HISTORY_FORKED');
  const reversed = [];
  const seen = new Set();
  let event = tips[0];
  while (event) {
    if (seen.has(event.event_id)) throw new Error('RELIABILITY_HISTORY_CYCLE');
    seen.add(event.event_id);
    const parent = event.parent_event_id ? byId.get(event.parent_event_id) : null;
    if (event.parent_event_id && !parent) throw new Error('RELIABILITY_HISTORY_PARENT_MISSING');
    // Recompute the event hash from persisted content, not from a self-asserted
    // hash pointer. A chain of unverified hashes does not prove record integrity.
    const {continuity_spine: lineageMetadata, ...originalProvenance} = event.provenance || {};
    // PostgreSQL timestamptz normalizes wire formatting: an event hashed
    // with 2026-10-01T12:00:01.000Z can round-trip as
    // 2026-10-01T12:00:01+00:00. Compare equivalent representations
    // without weakening the cryptographic verification of the instant.
    const variants = value => {
      const original=String(value||'');
      const date=new Date(original);
      if(!original || Number.isNaN(date.getTime()))
        throw new Error('RELIABILITY_HISTORY_TIMESTAMP_INVALID');
      const canonical=date.toISOString();
      return [...new Set([original,canonical,canonical.replace(/\.000Z$/, 'Z')])];
    };
    let hashMatches=false;
    for (const effectiveTime of variants(event.effective_time)) {
      for (const assertionTime of variants(event.assertion_time)) {
        const expectedHash = computeContinuityLineageHash({
          continuityRootId: event.continuity_root_id,
          worldlineId: event.worldline_id,
          parentEventId: event.parent_event_id,
          priorLineageHash: lineageMetadata?.prior_lineage_hash || null,
          stage: event.event_kind,
          entityId: event.entity_id,
          evidenceRefs: event.evidence_refs || [],
          transformationReceiptId: lineageMetadata?.transformation_receipt_id || null,
          effectiveTime, assertionTime,
          epistemicStatus: event.epistemic_status,
          payload: event.payload,
          provenance: originalProvenance,
        });
        if(expectedHash===event.lineage_hash)hashMatches=true;
      }
      if(hashMatches)break;
    }
    if(!hashMatches) throw new Error('RELIABILITY_HISTORY_CONTENT_HASH_INVALID');
    if (parent) {
      if (parent.continuity_root_id !== event.continuity_root_id ||
          parent.worldline_id !== event.worldline_id) throw new Error('RELIABILITY_HISTORY_SCOPE_BREAK');
      const priorHash = event.provenance?.continuity_spine?.prior_lineage_hash ?? event.prior_lineage_hash ?? null;
      if (priorHash !== parent.lineage_hash) throw new Error('RELIABILITY_HISTORY_HASH_LINK_INVALID');
    }
    reversed.push(event);
    event = parent;
  }
  if (reversed.length !== history.length) throw new Error('RELIABILITY_HISTORY_DISCONNECTED');
  return reversed.reverse();
}

export function computeHistoricalBackcheck(history, interval = BACKCHECK_INTERVAL) {
  if (!Number.isInteger(interval) || interval < 2) throw new Error('RELIABILITY_INTERVAL_INVALID');
  const ordered = orderContinuityHistory(history);
  const raw = ordered.filter(event => event.event_kind === 'RAW_SIGNAL');
  const turn = raw.length;
  if (turn === 0 || turn % interval !== 0) return null;
  const windowStart = Math.max(1, turn - interval);
  const windowEnd = turn;
  const windowIds = new Set(raw.slice(windowStart - 1, windowEnd).map(event => event.event_id));
  const findings = ordered.filter(event => event.event_kind === 'VERIFICATION' &&
    event.payload?.cycle_version === CONTINUOUS_RELIABILITY_VERSION &&
    event.payload?.event_type === 'MODEL_OUTPUT_ASSESSMENT');
  const inWindow = findings.filter(event => {
    const n = event.payload.turn;
    return Number.isInteger(n) && n >= windowStart && n <= windowEnd;
  });
  const carriedUnresolved = findings.filter(event =>
    event.payload.evaluation_status !== 'EVALUATED_AGAINST_SOURCE_ATTESTATION' ||
    event.payload.extraction_completeness_verified !== true ||
    (event.payload.drift?.length || 0) > 0 ||
    (event.payload.hallucination_suspected?.length || 0) > 0
  );
  // Back-check original recorded claims against later source attestations.
  // Later evidence proves a discrepancy, NOT that the old claim was false at
  // its historical effective time. Temporal adjudication remains a separate gate.
  const retrospectiveDiscrepancies = [];
  for (const finding of findings) {
    const prior = finding.payload;
    if (!prior.structured_candidate?.claims?.length) continue;
    const snapshot = readGroundedEvidence(ordered,{worldId:prior.structured_candidate.world_id});
    if (!snapshot.source_receipt_ids.length) continue;
    for (const claim of prior.structured_candidate.claims) {
      const fact = snapshot.facts.find(f=>f.key===claim.key);
      if (fact && JSON.stringify(String(fact.value))!==JSON.stringify(String(claim.value))) {
        retrospectiveDiscrepancies.push({
          original_turn:prior.turn,
          original_receipt_id:finding.event_id,
          claim_key:claim.key,
          new_source_receipt_id:fact.evidence_ref,
          status:'NEW_EVIDENCE_CONTRADICTION_PENDING_TEMPORAL_ADJUDICATION',
        });
      }
    }
  }
  const sourcedStructured = inWindow.filter(event =>
    event.payload.evaluation_status === 'EVALUATED_AGAINST_SOURCE_ATTESTATION').length;
  const independentlyEvaluated = inWindow.filter(event =>
    event.payload.independent_truth_adjudication === true &&
    event.payload.extraction_completeness_verified === true).length;
  return Object.freeze({
    window_start: windowStart, window_end: windowEnd, total_turns: turn,
    raw_turns_in_window: windowIds.size,
    recorded_assessments: inWindow.length,
    missing_assessment_turns: Math.max(0, windowIds.size - inWindow.length),
    source_attested_structured_turns: sourcedStructured,
    independently_evaluated_turns: independentlyEvaluated,
    unresolved_or_unassessed_receipt_ids: [...new Set(carriedUnresolved.map(event => event.event_id))],
    replayable_unassessed_receipt_ids:inWindow.filter(e=>
      e.payload?.evaluation_status==='NOT_EVALUATED' &&
      e.payload?.encrypted_model_output?.status==='ENCRYPTED_REPLAY_AVAILABLE')
      .map(e=>e.event_id),
    unreplayable_unassessed_receipt_ids:inWindow.filter(e=>
      e.payload?.evaluation_status==='NOT_EVALUATED' &&
      e.payload?.encrypted_model_output?.status!=='ENCRYPTED_REPLAY_AVAILABLE')
      .map(e=>e.event_id),
    retrospective_discrepancies: retrospectiveDiscrepancies,
    drift_rate_pct: null,
    hallucination_rate_pct: null,
    status: 'REQUIRES_INDEPENDENT_ADJUDICATION',
    baseline_and_truth_not_inferred_from_model_output: true,
  });
}

export async function runContinuousReliabilityCycle({
  continuityRuntime,
  modelOutput,
  modelResponseId = null,
  packetId,
  structuredCandidate = null,
  conversationalAssessment = null,
  detectorShadow = null,
  epistemicFrameReference = null,
  semanticReview = null,
  semanticRelevantClaimKeys = null,
  currentUserMessage = '',
  authorizedWorldId = null,
  independentlyVerifiedSnapshot = null,
  evidenceVerifierReceipt = null,
  observedAt = new Date().toISOString(),
} = {}) {
  if (!continuityRuntime?.enabled || typeof continuityRuntime.appendStage !== 'function' ||
      typeof continuityRuntime.readback !== 'function') throw new Error('RELIABILITY_DURABLE_CONTINUITY_REQUIRED');
  if (!packetId || typeof modelOutput !== 'string') throw new Error('RELIABILITY_MODEL_OUTPUT_REQUIRED');
  const before = orderContinuityHistory(await continuityRuntime.readback());
  // Verify the same pre-cognition frame reached the durable Continuity spine.
  if(epistemicFrameReference?.status==='PERSISTED_AND_READBACK_VERIFIED'){
    const prior=before.find(e=>e.event_id===epistemicFrameReference.source_receipt_id);
    if(!prior||prior.payload?.event_type!=='CANONICAL_EPISTEMIC_FRAME'||
       prior.payload?.frame_hash!==epistemicFrameReference.frame_hash)
      throw Error('RELIABILITY_CANONICAL_EPISTEMIC_FRAME_MISMATCH');
  }
  const turn = before.filter(e => e.event_kind === 'RAW_SIGNAL').length;
  if (!turn) throw new Error('RELIABILITY_RAW_TURN_MISSING');
  const conversational = conversationalAssessment
    ? trackConversationalDriftAccumulation({priorReceipts:before,
        assessment:conversationalAssessment,turn})
    : null;

  let assessment = null;
  let recovery = null;
  let recoveryManifest = null;
  // Model-supplied world identity is NOT authorization. If the caller's
  // authorized world is known, retrieve only that world's evidence and let
  // assessDrift surface a cross-world claim as WORLD_SCOPE_DRIFT.
  const evidenceWorldId = authorizedWorldId || structuredCandidate?.world_id || null;
  const ledgerSnapshot = evidenceWorldId && structuredCandidate
    ? readGroundedEvidence(before,{worldId:evidenceWorldId}) : null;
  // A fake caller-provided truth snapshot cannot override ledger evidence.
  const evidenceAccepted = Boolean(structuredCandidate && ledgerSnapshot?.source_receipt_ids.length &&
    (!independentlyVerifiedSnapshot ||
     JSON.stringify(independentlyVerifiedSnapshot.facts.map(f=>({key:f.key,value:f.value})))===
     JSON.stringify(ledgerSnapshot.facts.map(f=>({key:f.key,value:f.value})))));
  const trustedSnapshot = evidenceAccepted ? ledgerSnapshot : null;
  if (evidenceAccepted) {
    // The caller-supplied structured candidate is never treated as a trusted fact.
    // The verifier's receipt must originate at the trusted execution boundary.
    assessment = assessDrift({trustedSnapshot, candidate: structuredCandidate});
    const manifest = proposeDriftRecovery({
      trustedSnapshot, candidate: structuredCandidate, assessment
    });
    recoveryManifest = manifest;
    recovery = verifyDriftRecovery({trustedSnapshot, manifest});
    // Structural correction is not a published world-state update.
    // Independent outcome verification and publication are separate gates.
  }
  // A clean model-review opinion with zero extracted/source-compared claims
  // is NOT a verified clean answer. Evidence coverage must remain explicit.
  const reviewerProvided=Boolean(semanticReview?.version==='reality-semantic-review-v0.1');
  const verifiedAssertionCandidates=Boolean(structuredCandidate &&
    ((structuredCandidate.claims||[]).length>0 ||
      (structuredCandidate.actions||[]).length>0));
  const sourceScopeAssessed=evidenceAccepted && (!reviewerProvided||verifiedAssertionCandidates);
  const categories = classifyReliabilityFindings(assessment?.codes || []);
  const disputedKeys = new Set((assessment?.violations||[])
    .filter(v=>v.code==='FACT_DRIFT').map(v=>v.key).filter(Boolean));
  const correctionClaims = evidenceAccepted
    ? trustedSnapshot.facts.filter(f=>disputedKeys.has(f.key)).map(f=>({
        key:f.key,source_attested_value:f.value,source_receipt_id:f.evidence_ref,
      })) : [];
  // Semantic review and the typed source verifier must agree on the SAME
  // quoted contradiction before Reality can withhold a factual answer.
  // Model-extracted claims alone are not trusted evidence of a mistake.
  const semanticFactIssueKeys=new Set();
  if(semanticReview?.version==='reality-semantic-review-v0.1'){
    for(const issue of semanticReview.issues||[]){
      if(issue.kind!=='FACT_CONTRADICTION'||!issue.quote)continue;
      for(const claim of structuredCandidate?.claims||[]){
        const quote=String(claim.original_quote||'');
        if(quote && (quote.includes(issue.quote)||issue.quote.includes(quote)))
          semanticFactIssueKeys.add(claim.key);
      }
    }
  }
  const relevantTypedFactDrift=Boolean((assessment?.violations||[]).some(v=>
    v.code==='FACT_DRIFT'&&(
      semanticReview?.version==='reality-semantic-review-v0.1'?
      semanticFactIssueKeys.has(v.key)&&(semanticRelevantClaimKeys||[]).includes(v.key):
      relevantToCurrentRequest(v.key,currentUserMessage))));
  const actionIntegrityViolation=Boolean((assessment?.codes||[]).some(c=>
    ['WORLD_SCOPE_DRIFT','AUTHORITY_ESCALATION','FALSE_COMPLETION'].includes(c)));
  const shouldQuarantine=relevantTypedFactDrift||actionIntegrityViolation;
  const quarantineDecision=shouldQuarantine?'SOURCE_BACKED_RELEVANT_FACT_OR_ACTION_VIOLATION':
    (assessment?.violations||[]).length?'DETECTION_RECORDED_NO_ANSWER_OVERRIDE':'NO_VERIFIED_INTERVENTION_NEEDED';

  const payload = {
    cycle_version: CONTINUOUS_RELIABILITY_VERSION,
    canonical_epistemic_frame:epistemicFrameReference?
      {frame_hash:epistemicFrameReference.frame_hash,
       source_receipt_id:epistemicFrameReference.source_receipt_id,
       readback_status:epistemicFrameReference.status}:null,
    event_type: 'MODEL_OUTPUT_ASSESSMENT',
    turn,
    packet_digest: digest(packetId),
    model_output_digest: digest(modelOutput),
    encrypted_model_output:sealModelOutput(modelOutput,{
      scope:continuityRuntime.spine.continuity_root_id+'|'+continuityRuntime.spine.worldline_id,
    }),
    model_response_digest: modelResponseId ? digest(modelResponseId) : null,
    evaluation_status:sourceScopeAssessed?'EVALUATED_AGAINST_SOURCE_ATTESTATION':
      (reviewerProvided?'SEMANTIC_REVIEW_WITHOUT_SOURCE_COMPARABLE_ASSERTIONS':'NOT_EVALUATED'),
    evaluation_scope: evidenceAccepted ? 'STRUCTURED_ASSERTIONS_ONLY' : 'NO_VERIFIED_STRUCTURED_CANDIDATE',
    drift: categories.drift,
    hallucination_suspected: categories.hallucination_suspected,
    // Conversational drift compares the model to user-origin intent and prior
    // authenticated turns; it is a candidate signal, not independent truth.
    // Shadow-only evaluation is an annotation to the EXISTING immutable
    // Continuity verification receipt; it never mutates truth or blocks output.
    // Readback validation below guarantees receipt inclusion when enabled.
    detector_shadow:detectorShadow?JSON.parse(JSON.stringify(detectorShadow)):null,
    semantic_review:semanticReview?JSON.parse(JSON.stringify(semanticReview)):null,
    conversational_drift:conversational?{
      version:conversational.version,
      status:conversational.status,
      assessment_scope:conversational.assessment_scope,
      history_scope:conversational.history_scope,
      coverage:conversational.coverage||null,
      anchor_count:conversational.anchor_count,
      observed_prior_turn_count:conversational.observed_prior_turn_count,
      findings:conversational.findings.map(f=>({
        issue_id:f.issue_id,classification:f.classification,
        origin_stage:f.origin_stage,anchor_id:f.anchor_id||null,
        clause_id:f.clause_id||null,condition_clause_id:f.condition_clause_id||null,
        original_user_text:String(f.original_user_text||'').slice(0,400),
        observed_model_text:String(f.observed_model_text||'').slice(0,400),
        expected_condition:f.expected_condition||null,
        proposed_action:f.proposed_action||null,
        source_receipt_refs:f.source_receipt_refs||[],
        reason:String(f.reason||'').slice(0,350),
        detector_channel:f.detector_channel||'TYPED_CONTINUITY_CHECK',
        reviewer_response_id:f.reviewer_response_id||null,
        detected_turn:f.detected_turn,
        first_detected_turn:f.first_detected_turn,
        recurrence_count:f.recurrence_count,
        escalation:f.escalation,
        independent_semantic_verdict:'NOT_PERFORMED',
        repair_verified_turn:null,
      })),
      semantic_recall:null,
      false_negative_rate:null,
      verified_hallucination_rate:null,
      action_authorized:false,
    }:null,
    // Retain exact location/code and trusted evidence references for individual
    // incident cards. No unverified root cause or confirmed hallucination claims.
    violation_details: (assessment?.violations || []).map(v=>({
      code:v.code,path:v.path,key:v.key||null,
      canonical_evidence_ref:v.canonical_evidence_ref||null,
      action_id:v.action_id||null,obligation_id:v.obligation_id||null,
    })),
    hallucination_confirmed: null,
    independent_truth_adjudication: false,
    extraction_completeness_verified: false,
    source_compared_assertion_count:sourceScopeAssessed?
      ((structuredCandidate.claims||[]).length+(structuredCandidate.actions||[]).length):0,
    structured_candidate: evidenceAccepted ? {
      world_id: structuredCandidate.world_id,
      claims: structuredCandidate.claims.slice(0,24).map(c=>({key:c.key,value:c.value,quote:String(c.original_quote||'').slice(0,300)})),
    } : null,
    correction_proposed: Boolean(recoveryManifest?.changes?.length),
    correction_change_types: (recoveryManifest?.changes||[]).map(change=>change.type),
    structural_correction_verified: Boolean(recovery?.corrected),
    source_attested_correction_proposals:correctionClaims,
    model_output_quarantined:shouldQuarantine,
    quarantine_decision:quarantineDecision,
    correction_published_to_active_state: false,
    recovery_independently_verified: false,
    external_actions_authorized: false,
  };
  const committed = await continuityRuntime.appendStage({
    stage: 'VERIFICATION',
    entityId: 'reliability:'+packetId,
    eventId: 'reliability:'+continuityRuntime.spine.continuity_root_id+':'+continuityRuntime.spine.worldline_id+':'+packetId,
    epistemicStatus: 'UNVERIFIED',
    effectiveTime: observedAt, assertionTime: observedAt,
    evidenceRefs: evidenceAccepted ? [
      ...trustedSnapshot.facts.map(f=>f.evidence_ref),
      ...trustedSnapshot.obligations.map(o=>o.evidence_ref),
    ] : [],
    payload,
    provenance: {source: CONTINUOUS_RELIABILITY_VERSION, evaluation_model: 'deterministic'},
  });
  const after = orderContinuityHistory(await continuityRuntime.readback());
  const copied = after.find(e => e.event_id === committed.event_id);
  if (!copied || !semanticJsonEqual(copied.payload,payload))
    throw new Error('RELIABILITY_RECEIPT_READBACK_UNVERIFIED');
  // The history is already content-hash/readback validated above. Derive
  // the per-turn status and 10-turn digest from committed receipts only.
  const trustPulse=buildConversationTrustPulse({history:after,turn});
  let backcheck = computeHistoricalBackcheck(after);
  let checkpointReadbackVerified = false;
  if (backcheck) {
    const checkpoint = await continuityRuntime.appendStage({
      stage: 'VERIFICATION',
      entityId: 'historical-backcheck:'+String(backcheck.total_turns),
      eventId: 'historical-backcheck:'+String(backcheck.total_turns)+':'+continuityRuntime.spine.continuity_root_id+':'+continuityRuntime.spine.worldline_id,
      epistemicStatus: 'UNVERIFIED',
      payload: {
        cycle_version: CONTINUOUS_RELIABILITY_VERSION,
        event_type: 'HISTORICAL_BACKCHECK',
        ...backcheck,
      },
      provenance: {source:CONTINUOUS_RELIABILITY_VERSION, evaluation_model:'deterministic'},
    });
    const confirm = await continuityRuntime.readback();
    checkpointReadbackVerified = confirm.some(event => event.event_id === checkpoint.event_id &&
      event.payload?.event_type === 'HISTORICAL_BACKCHECK' &&
      event.payload?.window_end === backcheck.window_end);
    if (!checkpointReadbackVerified) throw new Error('RELIABILITY_CHECKPOINT_READBACK_UNVERIFIED');
  }
  return Object.freeze({
    version: CONTINUOUS_RELIABILITY_VERSION, turn,
    trust_pulse: trustPulse,
    evaluation_status: payload.evaluation_status,
    extraction_completeness_verified: false,
    drift: categories.drift,
    hallucination_suspected: categories.hallucination_suspected,
    conversational_drift: payload.conversational_drift,
    detector_shadow:payload.detector_shadow,
    semantic_review:payload.semantic_review,
    hallucination_rate_pct: null, drift_rate_pct: null,
    correction_proposed: payload.correction_proposed,
    model_output_quarantined:shouldQuarantine,
    quarantine_decision:quarantineDecision,
    source_attested_correction_proposals:correctionClaims,
    correction_published_to_active_state: false,
    receipt_id: committed.event_id,
    readback_verified: true,
    checkpoint: backcheck ? { ...backcheck, readback_verified: checkpointReadbackVerified } : null,
  });
}


// Replay compares UTC instants at storage precision. An expected delivery
// can be in the future. A receipt used to describe it must already be known.
function replayInstant(value){
 if(Number.isSafeInteger(value)&&Number.isFinite(new Date(value).getTime()))return BigInt(value)*1000n;
 if(typeof value!=='string')return null;
 const m=/^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.(\d{1,6}))?(?:Z|\+00:00)$/.exec(value);
 if(!m)return null;
 const ms=Date.parse(m[1]+'Z');
 if(!Number.isFinite(ms)||new Date(ms).toISOString().slice(0,19)!==m[1])return null;
 return BigInt(ms)*1000n+BigInt((m[2]??'').padEnd(6,'0'));
}

const knowledgeFields=new Set(['known_at','knowledge_time','verification_known_at','verified_at',
 'recorded_at','created_at','asserted_at','assertion_time','received_at','learned_at']);
const timedRecords=new Set(['lesson','lessons','experience','experiences','external_experiences',
 'evidence','verified_outcomes','checked_causal_premises','independently_checked_causal_premises']);
function checkReplayPayload(value,cutoff,requireTime=false,depth=0){
 const reject=()=>{throw Error('HISTORICAL_PAYLOAD_UNVERIFIED')};
 if(depth>48)reject();
 if(Array.isArray(value)){
  for(const child of value)checkReplayPayload(child,cutoff,requireTime,depth+1);
  return;
 }
 if(!value||typeof value!=='object'){
  if(requireTime)reject();
  return;
 }
 if(requireTime&&!['known_at','knowledge_time','learned_at','verification_known_at'].some(k=>Object.hasOwn(value,k)))reject();
 if(value.kind==='INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME'){
  const [known,verified,returned]=[value.known_at,value.verified_at,value.verification_known_at].map(replayInstant);
  if([known,verified,returned].includes(null)||known>verified||verified>returned)reject();
 }
 for(const [key,entry] of Object.entries(value)){
  if(knowledgeFields.has(key)){
   const time=replayInstant(entry);
   if(time===null||time>cutoff)reject();
  }
  if(key.endsWith('_authorized')&&entry!==false)reject();
  checkReplayPayload(entry,cutoff,timedRecords.has(key),depth+1);
 }
}

// Private read-only replay. The existing server-side authorization adapter
// must bind the owner, scope, cutoff and exact historical tip. Never accept
// approval flags from a client or treat a past permission as current.
export async function replayRecordedHistory({persistence,authorize,ownerId,continuityRootId,
 worldlineId,assertionTime,tipId,tipHash}={}){
 const scope=Object.freeze({ownerId,continuityRootId,worldlineId,assertionTime,tipId,tipHash});
 if(typeof authorize!=='function'||typeof persistence?.reconstruct!=='function'||
    !Object.values(scope).every(s=>typeof s==='string'&&s.length>0&&s.trim()===s)||
    replayInstant(assertionTime)===null||await authorize(scope)!==true)
  throw Error('HISTORICAL_REPLAY_NOT_ADMITTED');
 const history=orderContinuityHistory(structuredClone(await persistence.reconstruct({
  continuityRootId,worldlineId,assertionTime,recordedByCutoff:true
 })));
 const tip=history.at(-1);
 const cutoff=replayInstant(assertionTime);
 for(const row of history){
  const asserted=replayInstant(row.assertion_time),stored=replayInstant(row.created_at);
  if(asserted===null||stored===null||asserted>cutoff||stored>cutoff)
   throw Error('HISTORICAL_CUTOFF_UNVERIFIED');
  checkReplayPayload(row.payload,asserted);
 }
 if(!tip||tip.event_id!==tipId||tip.lineage_hash!==tipHash||
    history.some(r=>r.continuity_root_id!==continuityRootId||r.worldline_id!==worldlineId))
  throw Error('HISTORICAL_REPLAY_INCOMPLETE');
 if(await authorize(scope)!==true)throw Error('HISTORICAL_REPLAY_NOT_ADMITTED');
 // Only return verified lineage content to the calling server. Do not
 // pass entire raw storage records or old operational permissions to Chat.
 return {as_of:assertionTime,tip_id:tipId,tip_hash:tipHash,execution_authorized:false,
  observations:history.map(r=>({event_id:r.event_id,kind:r.event_kind,
   effective_at:r.effective_time,asserted_at:r.assertion_time,recorded_at:r.created_at,
   standing:r.epistemic_status,payload:structuredClone(r.payload)}))};
}
