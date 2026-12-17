import crypto from 'node:crypto';
const effectUuid=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const effectHash=/^sha256:[a-f0-9]{64}$/;

// Give decision makers the verified operational comparison, not a raw
// provider packet, a forecast score, or a claim about why it worked.
// The input is a row from projectGuardedUniverseExperience, whose signal
// integrity projection was reconstructed from the same independent guard.
export function summarizeVerifiedEffectExperience(row){
 const signal=row?.operational_signal_integrity;
 const acceptance=signal?.verified_original_acceptance;
 const comparison=acceptance?.frozen_effect_comparison;
 if(row?.disposition!=='HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY'||
    row.execution_authorized!==false||!/^connector:[a-z][a-z0-9_-]{2,63}:[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(row.source_ref||'')||!effectUuid.test(row.parent_settlement_receipt_id||'')||
    !effectUuid.test(row.source_outcome_event_id||'')||!Number.isFinite(Date.parse(row.known_at||''))||
    signal?.independent_settlement_receipt_linked!==true||
    acceptance?.status!=='EXACT_FROZEN_ACCEPTANCE_EFFECT_VERIFIED'||
    acceptance.receipt_id!==row.parent_settlement_receipt_id||
    acceptance.outcome_event_id!==row.source_outcome_event_id||
    acceptance.forecast_accuracy_measured!==false||acceptance.broader_objective_verified!==false||
    acceptance.causal_influence_verified!==false||acceptance.execution_authorized!==false||
    comparison?.status!=='FROZEN_EFFECT_EXPECTATION_MATCHED_INDEPENDENT_OBSERVATION'||
    !effectHash.test(comparison.expectation_ref||'')||!effectHash.test(comparison.decision_evidence_ref||'')||
    comparison.expected_state!=='COMMITTED'||comparison.observed_state!=='COMMITTED'||
    comparison.expected_effect_count!==1||comparison.observed_effect_count!==1||
    acceptance.verified_effect_count!==comparison.observed_effect_count||
    comparison.not_a_model_forecast!==true||comparison.causal_influence_verified!==false||
    comparison.execution_authorized!==false)return null;
 return Object.freeze({kind:'FROZEN_OPERATIONAL_EXPECTATION_MATCHED',known_at:row.known_at,
  expected_effect_count:comparison.expected_effect_count,observed_effect_count:comparison.observed_effect_count,
  applies_to_current_work:null,broader_objective_verified:false,causal_influence_verified:false,
  forecast_accuracy_measured:false,execution_authorized:false});
}


export const UNIVERSE_COGNITION_VERSION = '0.1.0';

export const EPISTEMIC_KINDS = Object.freeze([
  'OBSERVED',
  'DERIVED',
  'HYPOTHESIS',
  'PREDICTION',
  'DECISION',
  'ACTION',
  'VERIFIED_OUTCOME',
  'LEARNING_DELTA',
]);

export const COGNITIVE_GAPS = Object.freeze([
  'MISSING_EVIDENCE',
  'MISSING_CAPABILITY',
  'CONTRADICTION',
  'AMBIGUITY',
  'INSUFFICIENT_AUTHORITY',
]);

const TERMINAL_KINDS = new Set(['VERIFIED_OUTCOME', 'LEARNING_DELTA']);

function text(value) {
  return typeof value === 'string' ? value.trim() : '';
}

function list(value) {
  return Array.isArray(value) ? value.filter(Boolean) : [];
}

function stable(value) {
  if (value === null || typeof value !== 'object') return value;
  if (Array.isArray(value)) return value.map(stable);
  return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]));
}

function digest(value) {
  return crypto.createHash('sha256').update(JSON.stringify(stable(value))).digest('hex');
}

function ref(value) {
  return text(value) || null;
}

/**
 * Reality Universe Cognition Engine v0.1
 *
 * This is deliberately NOT an LLM wrapper.
 * It is the deterministic cognitive layer between the Information Universe
 * and any pluggable reasoning engine.
 *
 * The engine:
 *   1. materializes a bounded cognitive state from Universe evidence,
 *   2. separates observation from inference,
 *   3. preserves contradictions instead of collapsing them,
 *   4. derives machine-checkable consequences,
 *   5. records uncertainty and capability gaps,
 *   6. optionally delegates semantic reasoning to a pluggable reasoner,
 *   7. never promotes reasoner output directly to truth,
 *   8. produces a learning delta only from verified outcomes.
 *
 * Governance remains outside this module at consequence boundaries.
 */

export function createUniverseSnapshot({
  worldId,
  continuityRootId,
  worldlineId,
  particles = [],
  evidence = [],
  capabilities = [],
  work = [],
  authority = [],
  outcomes = [],
  architecture = null,
} = {}) {
  if (!text(worldId)) throw new Error('WORLD_ID_REQUIRED');
  if (!text(continuityRootId)) throw new Error('CONTINUITY_ROOT_ID_REQUIRED');
  if (!text(worldlineId)) throw new Error('WORLDLINE_ID_REQUIRED');

  const snapshot = {
    cognition_version: UNIVERSE_COGNITION_VERSION,
    world_id: worldId,
    continuity_root_id: continuityRootId,
    worldline_id: worldlineId,
    particles: list(particles),
    evidence: list(evidence),
    capabilities: list(capabilities),
    work: list(work),
    authority: list(authority),
    outcomes: list(outcomes),
    ...(architecture?.status==='ARCHITECTURAL_SELF_KNOWLEDGE_READ_ONLY'&&
      architecture.read_only===true&&architecture.execution_authorized===false&&
      architecture.installation_authorized===false&&architecture.production_changed===false?
      {architectural_self_knowledge:architecture}:{}),
  };

  return Object.freeze({
    ...snapshot,
    snapshot_id: `universe_snapshot:${digest(snapshot)}`,
    snapshot_hash: digest(snapshot),
  });
}

function normalizeClaim(item, defaultKind = 'OBSERVED') {
  if (!item || typeof item !== 'object') return null;
  const claim = text(item.claim || item.proposition || item.statement);
  if (!claim) return null;

  return {
    id: ref(item.id || item.evidence_id || item.particle_id),
    kind: EPISTEMIC_KINDS.includes(item.kind) ? item.kind : defaultKind,
    claim,
    source_refs: list(item.source_refs || item.evidence_refs || (item.id ? [item.id] : [])),
    worldline_id: ref(item.worldline_id),
    continuity_root_id: ref(item.continuity_root_id),
    confidence: Number.isFinite(Number(item.confidence)) ? Number(item.confidence) : null,
    status: ref(item.status),
    ...(item.evidence_window==='HISTORICAL_LINEAGE'||item.evidence_window==='CURRENT_SOURCE_WINDOW'?
      {evidence_window:item.evidence_window,
       effective_time:Number.isFinite(Date.parse(item.effective_time||''))?item.effective_time:null,
       assertion_time:Number.isFinite(Date.parse(item.assertion_time||''))?item.assertion_time:null,
       external_truth_inferred:false,execution_authorized:false}:{}),
  };
}

function buildClaimIndex(snapshot) {
  const claims = [
    ...snapshot.particles.map((x) => normalizeClaim(x, 'OBSERVED')),
    ...snapshot.evidence.map((x) => normalizeClaim(x, 'OBSERVED')),
    ...snapshot.outcomes.map((x) => normalizeClaim(x, 'VERIFIED_OUTCOME')),
  ].filter(Boolean);

  const groups = new Map();
  for (const claim of claims) {
    const key = claim.claim.toLowerCase().replace(/\\s+/g, ' ').trim();
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(claim);
  }
  return groups;
}

function detectContradictions(claimGroups) {
  const contradictions = [];

  // Explicit contradiction declarations are authoritative signals of conflict.
  for (const claims of claimGroups.values()) {
    const contradictory = claims.filter((claim) => claim.status === 'CONTRADICTED');
    if (contradictory.length) {
      contradictions.push({
        type: 'EXPLICIT_CONTRADICTION',
        claims: contradictory.map((claim) => claim.id).filter(Boolean),
      });
    }
  }

  // Opposing boolean statements are detectable without an LLM.
  const all = [...claimGroups.values()].flat();
  const normalized = new Map(all.map((claim) => [claim.claim.toLowerCase(), claim]));
  for (const claim of all) {
    const positive = claim.claim.toLowerCase();
    const negative = positive.startsWith('not ') ? positive.slice(4) : `not ${positive}`;
    const opposite = normalized.get(negative);
    if (opposite && opposite.id !== claim.id) {
      contradictions.push({
        type: 'OPPOSING_ASSERTIONS',
        claims: [claim.id, opposite.id].filter(Boolean),
      });
    }
  }

  return contradictions;
}

function deriveState(snapshot, claimGroups, contradictions) {
  const allClaims = [...claimGroups.values()].flat();
  const knownCapabilities = new Set(
    snapshot.capabilities
      .map((capability) => text(capability?.id || capability?.name))
      .filter(Boolean),
  );

  const unresolvedWork = snapshot.work.filter((item) =>
    ['BLOCKED', 'UNRESOLVED', 'AWAITING_AUTHORIZATION'].includes(item?.status),
  );

  // A bounded inventory cannot prove implementation absence. Preserve exact
  // source and registration observations and send unknowns to inspection.
  const requiredCapabilities = [...new Set(unresolvedWork
    .flatMap(item=>[...list(item?.missing_capabilities),...list(item?.required_capabilities)])
    .filter(x=>typeof x==='string'&&x.trim()&&x.length<=200))];
  const architecture=snapshot.architectural_self_knowledge;
  const capabilityReviews=requiredCapabilities.map(capability=>{
    const matches=[...snapshot.capabilities,...list(architecture?.current_capability_audit),
      ...list(architecture?.owner_registrations)].filter(c=>text(c?.id||c?.name)===capability);
    const evidenceRefs=[...new Set(matches.map(c=>ref(c.source_ref||c.evidence_ref)).filter(Boolean))];
    const observed=matches.length>0;
    return {capability,status:observed?'EXISTING_CAPABILITY_ENTRY_OBSERVED_RUNTIME_RECHECK_REQUIRED':
      'IMPLEMENTATION_AND_CONNECTION_UNKNOWN',
      evidence_refs:evidenceRefs,
      next_qualification_action:observed?'RECHECK_EXISTING_IMPLEMENTATION_CONNECTION_ACTIVATION_AND_HEALTH':
        'INSPECT_EXISTING_IMPLEMENTATION_AND_REGISTRATION_BEFORE_CAPABILITY_DEVELOPMENT',
      implementation_absence_proven:false,development_authorized:false,execution_authorized:false};
  });

  const missingEvidence = snapshot.work
    .flatMap((item) => list(item?.required_information || item?.missing_evidence))
    .filter((requirement) => !allClaims.some((claim) => claim.claim === requirement));

  return {
    claim_count: allClaims.length,
    contradiction_count: contradictions.length,
    known_capability_count: knownCapabilities.size,
    unresolved_work_count: unresolvedWork.length,
    missing_capabilities: [], // no independent implementation-absence proof in this read model
    unverified_capability_requirements:capabilityReviews.filter(x=>x.status==='IMPLEMENTATION_AND_CONNECTION_UNKNOWN').map(x=>x.capability),
    capability_reviews:capabilityReviews,
    missing_evidence: [...new Set(missingEvidence)],
  };
}

export function materializeCognitiveState(snapshot) {
  if (!snapshot?.snapshot_id) throw new Error('UNIVERSE_SNAPSHOT_REQUIRED');

  const claimGroups = buildClaimIndex(snapshot);
  const contradictions = detectContradictions(claimGroups);
  const derived = deriveState(snapshot, claimGroups, contradictions);
  const claims=[...claimGroups.values()].flat();

  return Object.freeze({
    state_id: `cognitive_state:${digest([snapshot.snapshot_id, derived])}`,
    snapshot_id: snapshot.snapshot_id,
    world_id: snapshot.world_id,
    continuity_root_id: snapshot.continuity_root_id,
    worldline_id: snapshot.worldline_id,
    observations: [...claimGroups.values()].flat().filter((claim) => claim.kind === 'OBSERVED'),
    verified_outcomes: claims.filter(claim => claim.kind === 'VERIFIED_OUTCOME'),
    // These are source windows, not new truth stores or a forecast engine.
    temporal_evidence: Object.freeze({
      historical_lineage:claims.filter(c=>c.evidence_window==='HISTORICAL_LINEAGE'),
      current_source_window:claims.filter(c=>c.evidence_window==='CURRENT_SOURCE_WINDOW').map(c=>({...c,current_validity_verified:false})),
      predictions:claims.filter(c=>c.kind==='PREDICTION'),
      hypotheses:claims.filter(c=>c.kind==='HYPOTHESIS'),
      decisions:claims.filter(c=>c.kind==='DECISION'),
      historical_lineage_is_not_external_truth:true,
      predictions_are_not_observations:true,execution_authorized:false
    }),
    architectural_self_knowledge:snapshot.architectural_self_knowledge||null,
    contradictions,
    derived,
    epistemic_status: contradictions.length ? 'CONTESTED' : 'COHERENT',
  });
}

export function deriveCognitiveConsequences(state) {
  if (!state?.state_id) throw new Error('COGNITIVE_STATE_REQUIRED');

  const consequences = [];

  for (const review of state.derived.capability_reviews||[]) {
    consequences.push({
      kind:'DERIVED',type:'CAPABILITY_QUALIFICATION_REQUIRED',gap:'AMBIGUITY',
      subject:review.capability,basis_refs:review.evidence_refs,
      qualification:review,
      consequence:review.status==='IMPLEMENTATION_AND_CONNECTION_UNKNOWN'?
        'Required capability is not established in the available inventory; inspect existing implementation and registration.':
        'An existing capability entry is observed; recheck connection, activation and health before development.'
    });
  }

  for (const evidence of state.derived.missing_evidence) {
    consequences.push({
      kind: 'DERIVED',
      type: 'EVIDENCE_GAP',
      gap: 'MISSING_EVIDENCE',
      subject: evidence,
      consequence: `Required information "${evidence}" is not represented in the current Universe snapshot.`,
    });
  }

  for (const contradiction of state.contradictions) {
    consequences.push({
      kind: 'DERIVED',
      type: 'EPISTEMIC_CONFLICT',
      gap: 'CONTRADICTION',
      subject: contradiction.type,
      basis_refs: contradiction.claims,
      consequence: 'Conflicting claims must remain divergent until resolved by additional evidence or explicit reassessment.',
    });
  }

  return Object.freeze(consequences);
}

export function buildReasonerContext(state, consequences = []) {
  if (!state?.state_id) throw new Error('COGNITIVE_STATE_REQUIRED');

  return Object.freeze({
    context_version: UNIVERSE_COGNITION_VERSION,
    state_id: state.state_id,
    world_id: state.world_id,
    continuity_root_id: state.continuity_root_id,
    worldline_id: state.worldline_id,
    observations: state.observations,
    verified_outcomes: state.verified_outcomes,
    contradictions: state.contradictions,
    temporal_evidence:state.temporal_evidence,
    architectural_self_knowledge:state.architectural_self_knowledge,
    derived_consequences: consequences,
    instruction: 'Reason over this state. Do not convert hypotheses into observations. Return uncertainty explicitly.',
  });
}

export async function reasonOverUniverse({
  state,
  consequences = [],
  reasoner = null,
} = {}) {
  const context = buildReasonerContext(state, consequences);

  if (!reasoner || typeof reasoner.reason !== 'function') {
    return Object.freeze({
      mode: 'DETERMINISTIC_ONLY',
      context,
      hypotheses: [],
      predictions: [],
      decisions: [],
      gaps: consequences,
      reasoner_used: false,
    });
  }

  const proposal = await reasoner.reason(context);

  // Reasoner output is ALWAYS epistemically untrusted until independently verified.
  return Object.freeze({
    mode: 'PLUGGABLE_REASONER',
    context,
    hypotheses: list(proposal?.hypotheses).map((item) => ({ ...item, kind: 'HYPOTHESIS' })),
    predictions: list(proposal?.predictions).map((item) => ({ ...item, kind: 'PREDICTION' })),
    decisions: list(proposal?.decisions).map((item) => ({ ...item, kind: 'DECISION' })),
    gaps: [...consequences, ...list(proposal?.gaps)],
    reasoner_used: true,
    reasoner_attested: false,
  });
}

export function createLearningDelta({
  verifiedOutcome,
  priorStateId,
  changedClaims = [],
  capabilityEffects = [],
  falsificationResults = [],
} = {}) {
  if (!verifiedOutcome || verifiedOutcome.kind !== 'VERIFIED_OUTCOME') {
    throw new Error('LEARNING_REQUIRES_VERIFIED_OUTCOME');
  }
  if (!ref(verifiedOutcome.id)) throw new Error('VERIFIED_OUTCOME_ID_REQUIRED');
  if (!text(priorStateId)) throw new Error('PRIOR_STATE_ID_REQUIRED');

  const delta = {
    kind: 'LEARNING_DELTA',
    source_outcome_ref: verifiedOutcome.id,
    prior_state_id: priorStateId,
    changed_claims: list(changedClaims),
    capability_effects: list(capabilityEffects),
    falsification_results: list(falsificationResults),
  };

  return Object.freeze({
    ...delta,
    learning_delta_id: `learning_delta:${digest(delta)}`,
    learning_delta_hash: digest(delta),
  });
}

export function assertEpistemicPromotion({ fromKind, toKind, evidenceRefs = [], independentVerificationRef = null } = {}) {
  if (!EPISTEMIC_KINDS.includes(fromKind) || !EPISTEMIC_KINDS.includes(toKind)) {
    throw new Error('EPISTEMIC_KIND_INVALID');
  }

  const rank = Object.freeze({
    OBSERVED: 1,
    DERIVED: 2,
    HYPOTHESIS: 3,
    PREDICTION: 4,
    DECISION: 5,
    ACTION: 6,
    VERIFIED_OUTCOME: 7,
    LEARNING_DELTA: 8,
  });

  if (rank[toKind] <= rank[fromKind]) return true;

  if (toKind === 'VERIFIED_OUTCOME' && (!independentVerificationRef || !list(evidenceRefs).length)) {
    throw new Error('VERIFIED_OUTCOME_REQUIRES_INDEPENDENT_EVIDENCE');
  }

  if (toKind === 'LEARNING_DELTA') {
    throw new Error('LEARNING_DELTA_MUST_BE_CREATED_FROM_VERIFIED_OUTCOME');
  }

  return true;
}

export function createCognitiveCycle({ snapshot, state, consequences, reasoning }) {
  if (!snapshot?.snapshot_id || !state?.state_id) throw new Error('SNAPSHOT_AND_STATE_REQUIRED');

  const cycle = {
    cycle_version: UNIVERSE_COGNITION_VERSION,
    snapshot_id: snapshot.snapshot_id,
    state_id: state.state_id,
    consequence_count: list(consequences).length,
    reasoning_mode: reasoning?.mode || 'DETERMINISTIC_ONLY',
    reasoner_used: reasoning?.reasoner_used === true,
    promotion_policy: 'NO_REASONER_OUTPUT_IS_TRUTH_WITHOUT_VERIFICATION',
  };

  return Object.freeze({
    ...cycle,
    cycle_id: `cognitive_cycle:${digest(cycle)}`,
  });
}

export const COGNITION_INVARIANTS = Object.freeze({
  persistentStateIsNotTruth: true,
  inferenceIsNotObservation: true,
  reasonerOutputIsUntrusted: true,
  contradictionsArePreserved: true,
  verifiedOutcomeRequiredForLearning: true,
  governanceBeginsAtConsequenceBoundary: true,
  modelProviderIsReplaceable: true,
  universeIsTheCanonicalCognitiveState: true,
});

// Same model judgment for both entry points; authority is checked separately.
export const OPERATIONAL_INQUIRY_COURSE_GUIDANCE =
  'Distinguish past evidence from current observations and conditional future consequences. ' +
  'Compare keeping the current approach with any credible alternative. A working approach can warrant reconsideration if the potential benefit justifies switching; otherwise retain it. ' +
  'Identify uncertainty that could change the judgment. An unexpected result or a constraint no longer observed may reveal a better option, but surprise alone does not justify another read. ' +
  'Judge inquiry by whether it could change a consequential decision enough to justify its cost and timing. A change in evidence does not establish its cause. ' +
  'Past results do not prove present applicability, future outcomes, or authority.';

// Shared temporal comparison for already scoped, read-only evidence. This
// describes how the knowledge basis changed, not why the world changed.
export function projectInquiryTemporalRelation({sourceRef,current,prior}={}){
 const timestamp=value=>typeof value==='string'&&Number.isFinite(Date.parse(value));
 const valid=row=>row?.source_ref===sourceRef&&effectHash.test(row.proof_ref||'')&&
  (row.known_at==null||timestamp(row.known_at))&&
  (row.head_sha==null||/^[a-f0-9]{40}$/.test(row.head_sha));
 if(typeof sourceRef!=='string'||!valid(current)||!timestamp(current.known_at))return null;
 const previous=valid(prior)&&(!prior.known_at||Date.parse(prior.known_at)<=Date.parse(current.known_at))?prior:null;
 const view=row=>Object.freeze({
  source_ref:sourceRef,proof_ref:row.proof_ref,head_sha:row.head_sha??null,
  known_at:row.known_at??null,
  // A provider's last-edit marker is not the time the underlying business event occurred.
  provider_updated_at:timestamp(row.provider_updated_at)&&
   (!row.known_at||Date.parse(row.provider_updated_at)<=Date.parse(row.known_at))?row.provider_updated_at:null,
  effective_at:null
 });
 const material=previous?(previous.proof_ref!==current.proof_ref||
  (previous.head_sha??null)!==(current.head_sha??null)):null;
 return Object.freeze({
  status:material===null?'PRIOR_OBSERVATION_UNAVAILABLE':
   material?'SOURCE_EVIDENCE_CHANGED':'NO_SOURCE_EVIDENCE_CHANGE',
  past:previous?view(previous):null,present:view(current),
  future:Object.freeze({
   reconsider_source_dependent_conclusions:material,
   preserve_unrelated_conclusions:true,
   possibilities_remain_conditional:true,
  }),
  change_cause_verified:false,outcome_verified:false,execution_authorized:false
 });
}

// Advisory index over the already authenticated, receipt-bound wake rows.
// It separates when something was learned from when it reportedly took
// effect. It deliberately does not infer relevance, relationships or cause.
export function projectStandaloneInquiryHorizons(rows) {
 const [anchor,...related]=rows.map(({id,observation})=>({...JSON.parse(observation),id}));
 if(!anchor)return null;
 const cutoff=Date.parse(anchor.known_at);
 const past=[],present=[anchor.id],unknownEffective=[],earlierEffective=[],futureEffectiveClaims=[];
 const independentlyChecked=[],lateIndependentChecks=[];
 for(const row of [anchor,...related]){
  const known=Date.parse(row.known_at);
  const effective=Date.parse(row.effective_at);
  if(row!==anchor)(known<cutoff?past:present).push(row.id);
  if(!Number.isFinite(effective))unknownEffective.push(row.id);
  else if(effective<cutoff)earlierEffective.push(row.id);
  else if(effective>cutoff)futureEffectiveClaims.push(row.id);
  if(row.kind==='INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME'){
   const verified=Date.parse(row.verified_at);
   const check={id:row.id,disposition:row.disposition,verified_at:row.verified_at};
   // A late check may change our present interpretation of a historical
   // observation, but cannot be credited as knowledge available at the wake.
   (verified>cutoff?lateIndependentChecks:independentlyChecked).push(check);
  }
 }
 return {
  anchor_id:anchor.id,anchor_known_at:anchor.known_at,
  past:{known_before_anchor:past,earlier_effective_time:earlierEffective,
   independently_checked_outcomes:independentlyChecked},
  present:{known_at_or_after_anchor:present,independent_checks_after_anchor:lateIndependentChecks,
   effective_time_unknown:unknownEffective,
   source_window_is_bounded:true},
  future:{future_effective_claims:futureEffectiveClaims,possibilities_are_conditional:true},
  missing_evidence_is_not_non_occurrence:true,
  causation_established_by_this_index:false,execution_authorized:false
 };
}

export function projectOperationalInquiryHorizon({
  binding, scope, sourceRef, sourceReadback, qualifierReadback, mission, constraint, proofGates=[], guardedHistory=[],
  scopedDiscovery=false, priorSourceReadback=null,
} = {}) {
  const sha = /^sha256:[a-f0-9]{64}$/;
  if (!sha.test(binding || '')) return null;
  const provider = !!sourceRef && sourceReadback?.source_ref === sourceRef &&
    sourceReadback.status === 'CURRENT_SOURCE_READBACK_VERIFIED' &&
    sha.test(sourceReadback.provider_proof_sha256 || '') &&
    Number.isFinite(Date.parse(sourceReadback.provider_checked_at || ''));
  const qualifier = !provider && !!sourceRef && qualifierReadback?.source === sourceRef &&
    qualifierReadback.kind === 'CURRENT_INDEPENDENT_QUALIFIER_OBSERVATION' &&
    sha.test(qualifierReadback.current_qualifier_receipt || '') &&
    Number.isFinite(Date.parse(qualifierReadback.observed_at || ''));
  const exact = provider || qualifier;
  // Only the already authorized owner-discovery lane can reason without a
  // goal. An absent goal does not upgrade a qualifier hint or unverified read.
  const discovery = scopedDiscovery === true && provider;
  const head = provider ? sourceReadback.source_head_sha : qualifierReadback?.source_head;
  const expectedContract = qualifier && sha.test(qualifierReadback.expected_acceptance_contract_sha256 || '') ?
    qualifierReadback.expected_acceptance_contract_sha256 : null;
  const source = Object.freeze({
    status: provider ? 'CURRENT_SOURCE_READBACK_VERIFIED' :
      qualifier ? 'CURRENT_QUALIFIER_READBACK_VERIFIED' : 'CURRENT_SOURCE_READBACK_UNVERIFIED',
    proof_ref: provider ? sourceReadback.provider_proof_sha256 :
      qualifier ? qualifierReadback.current_qualifier_receipt : null,
    head_sha: exact && /^[a-f0-9]{40}$/.test(head || '') ? head : null,
    checked_at: provider ? sourceReadback.provider_checked_at :
      qualifier ? qualifierReadback.observed_at : null,
  });
  const temporalRelation=exact?projectInquiryTemporalRelation({
    sourceRef,current:{source_ref:sourceRef,proof_ref:source.proof_ref,head_sha:source.head_sha,
     known_at:source.checked_at,provider_updated_at:sourceReadback?.provider_updated_at},
    prior:priorSourceReadback,
  }):null;
  const basis = Object.freeze([binding, source.proof_ref, source.head_sha,
    mission?.goal_transition_receipt_id || null, ...(qualifier ? [expectedContract] : [])]);
  const condition = constraint || (discovery ? 'AUTHORIZED_OBSERVATION_OPEN_TO_NEW_POSSIBILITIES' :
    exact ? 'INDEPENDENT_PROOF_GATES_REMAIN' : 'EXACT_CURRENT_SOURCE_UNVERIFIED');
  // An exact past outcome can inform a forecast, not certify it. Use only
  // observations already known by the current observation, from this source.
  // The caller is the existing guarded Universe experience projection.
  const history = (Array.isArray(guardedHistory) ? guardedHistory : [])
    .filter(row => row?.source_ref === sourceRef &&
      row.disposition === 'HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY' &&
      row.execution_authorized === false &&
      /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(row.parent_settlement_receipt_id || '') &&
      Number.isFinite(Date.parse(row.known_at || '')) &&
      exact && Date.parse(row.known_at) <= Date.parse(source.checked_at))
    .map(row => {
      const effect=summarizeVerifiedEffectExperience(row);
      return Object.freeze({
        receipt_ref: row.parent_settlement_receipt_id,
        known_at: row.known_at,
        original_work_id: row.original_work_id,
        historical_result_only: true,
        ...(effect?{verified_operational_comparison:effect}:{}),
      });
    })
    .sort((a,b) => Date.parse(b.known_at) - Date.parse(a.known_at) || a.receipt_ref.localeCompare(b.receipt_ref))
    .slice(0,4);
  const basisId = 'sha256:' + digest([basis, scope, sourceRef, condition, proofGates]);
  // Scope the reasoning to one objective, observation and evidence set.
  // The existing signed-work basis stays unchanged; this is advisory context.
  const comparison = exact && !constraint && (discovery || mission?.goal_transition_receipt_id || expectedContract) ?
    Object.freeze({
      basis_id: 'sha256:' + digest([basisId, history, ...(temporalRelation?.past?[temporalRelation.past.proof_ref,temporalRelation.past.head_sha]:[])]),
      current_source_proof: source.proof_ref,
      current_source_head: source.head_sha,
      current_source_observed_at: source.checked_at,
      objective_receipt_ref: mission?.goal_transition_receipt_id || null,
      ...(discovery ? {scope: 'OWNER_SOURCE_DISCOVERY', existing_objective_required:false, goal_mutation_authorized:false} : {}),
      ...(expectedContract ? {expected_acceptance_contract_sha256: expectedContract} : {}),
      prior_verified_outcomes: Object.freeze(history),
      current_applicability_verified: false,
      forecast_verified: false,
      execution_authorized: false,
    }) : null;
  return Object.freeze({
    basis_id: basisId,
    course_comparison: comparison,
    present: Object.freeze({ source, objective: mission || null, ...(temporalRelation?{temporal_relation:temporalRelation}:{}) }),
    future: Object.freeze({
      kind: 'PREDICTION', status: 'CONDITIONAL_NOT_VERIFIED', condition, basis,
      open_proof_gates: Object.freeze([...proofGates]),
      ...(qualifier ? {expected_acceptance_contract_sha256: expectedContract,
        exact_acceptance_outcome_verified: false} : {}),
      assumed_provider_effect: false, assumed_job_completion: false,
      // A consumer must recompute against its own current readback before use.
      invalidated_when_basis_changes: true, execution_authorized: false,
    }),
  });
}
