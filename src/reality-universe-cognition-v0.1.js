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

// Retain the work identity of scoped observations for discovery, without
// reclassifying hypotheses, granting standing, or exposing raw records.
function projectWorkDiscoveryObservations(snapshot) {
  const rows = new Map(), resolutions = new Map(), claimsById = new Map();
  const addResolution=(row,reason)=>{
    const r=resolutions.get(row.work_key)||{ids:new Set(),refs:new Set(),reasons:new Set()};
    r.ids.add(row.id); for(const x of row.evidence_refs)r.refs.add(x);
    r.reasons.add(reason); resolutions.set(row.work_key,r);
  };
  const scoped = [];
  const now = Date.now();
  for (const item of [...snapshot.particles, ...snapshot.evidence]) {
    if (!item || (item.kind != null && item.kind !== 'OBSERVED') ||
        item.continuity_root_id !== snapshot.continuity_root_id ||
        item.worldline_id !== snapshot.worldline_id ||
        item.evidence_window === 'HISTORICAL_LINEAGE' ||
        ['SUPERSEDED','INVALIDATED','RETRACTED'].includes(item.status)) continue;
    const claim = normalizeClaim(item);
    if (!claim || claim.kind !== 'OBSERVED') continue;
    const id = text(item.observation_id || claim.id);
    const workKey = text(item.work_key || item.task_key || item.commitment_key || item.opportunity_key);
    const occurred = Date.parse(item.occurred_at || item.effective_time || item.created_at || '');
    if (!id || id.length > 200 || !workKey || workKey.length > 200 ||
        !Number.isFinite(occurred) || occurred > now) continue;
    const refs = [...new Set(list(item.evidence_refs || item.evidence_references ||
      item.source_refs || [item.evidence_ref]).map(text).filter(x=>x && x.length<=1024))].sort();
    if (!refs.length || refs.length>16) continue;
    const value = item.expected_revenue ?? item.revenue ?? item.value;
    const estimate = typeof value === 'number' && Number.isFinite(value) && value >= 0 ? value : null;
    const row = Object.freeze({
      id, observation_id:id, work_key:workKey, kind:text(item.work_kind).slice(0,48),
      operational_event_id:text(item.operational_event_id).slice(0,200)||id,
      occurred_at:new Date(occurred).toISOString(),
      evidence_refs:Object.freeze(refs),
      objective:(text(item.objective || item.action) || claim.claim).slice(0,500),
      recurring_work:item.recurring_work === true,
      ...(estimate === null ? {} : {expected_revenue:estimate}),
      continuity_root_id:snapshot.continuity_root_id,
      worldline_id:snapshot.worldline_id,
      independently_verified:false, execution_authorized:false,
    });
    const prior = rows.get(id);
    if (prior && (digest(prior) !== digest(row) || claimsById.get(id)!==claim.claim)) {
      addResolution(prior,'CONFLICTING_OBSERVATION_ID');
      addResolution(row,'CONFLICTING_OBSERVATION_ID');
    } else if (!prior) {
      rows.set(id,row); claimsById.set(id,claim.claim);
    }
    if (['CONTESTED','CONTRADICTED'].includes(item.status)) addResolution(row,'CONTESTED_SOURCE_EVIDENCE');
    scoped.push({ ...claim,id });
  }
  const scopedClaims=new Map(scoped.map(claim=>[claim.id,[claim]]));
  for(const conflict of detectContradictions(scopedClaims)){
    for(const id of conflict.claims) if(rows.has(id)) addResolution(rows.get(id),conflict.type);
  }
  // One component per observed event or overlapping source receipt, even
  // when alias observations arrive out of order or share a chain of refs.
  const ordered=[...rows.values()].sort((a,b)=>a.occurred_at.localeCompare(b.occurred_at)||a.id.localeCompare(b.id));
  const sourceIndex=new Map(), parent=ordered.map((_,i)=>i);
  const find=i=>{while(parent[i]!==i){parent[i]=parent[parent[i]];i=parent[i];}return i;};
  ordered.forEach((row,i)=>{
    const keys=['event:'+row.operational_event_id,...row.evidence_refs.map(x=>'receipt:'+x)];
    for(const key of keys){
      const previous=sourceIndex.get(key);
      if(previous===undefined)sourceIndex.set(key,i);
      else {
        const other=ordered[previous];
        if(other.work_key!==row.work_key){
          addResolution(other,'CONFLICTING_RECEIPT_WORK_IDENTITY');addResolution(row,'CONFLICTING_RECEIPT_WORK_IDENTITY');
        } else if(other.kind!==row.kind || claimsById.get(other.id)!==claimsById.get(row.id)){
          addResolution(other,'CONFLICTING_EVENT_EVIDENCE');addResolution(row,'CONFLICTING_EVENT_EVIDENCE');
        }
        const a=find(i),b=find(previous); if(a!==b)parent[Math.max(a,b)]=Math.min(a,b);
      }
    }
  });
  return {
    observations:Object.freeze(ordered.filter((row,i)=>find(i)===i&&!resolutions.has(row.work_key))),
    resolutions:Object.freeze([...resolutions.entries()].sort(([a],[b])=>a.localeCompare(b)).map(([workKey,r])=>Object.freeze({
      work_key:workKey,status:'EVIDENCE_RESOLUTION_REQUIRED',
      continuity_root_id:snapshot.continuity_root_id,worldline_id:snapshot.worldline_id,
      observation_ids:Object.freeze([...r.ids].sort()),
      evidence_refs:Object.freeze([...r.refs].sort()),
      reasons:Object.freeze([...r.reasons].sort()),
      execution_authorized:false,
    }))),
  };
}

// A recent read may keep a historical pattern relevant, but only within
// its own objective and source. Forecasts never become discovery observations.
function projectWorkDiscoveryConsequences(snapshot, observations, now) {
  const day = 86400000, currentByKey = new Map(), historyByKey = new Map();
  for (const e of snapshot.evidence) {
    if (e?.kind !== 'OBSERVED' || e.evidence_type !== 'SCOPED_WORK_RECURRENCE_READBACK' ||
        e.continuity_root_id !== snapshot.continuity_root_id || e.worldline_id !== snapshot.worldline_id ||
        !text(e.work_key)) continue;
    const current = currentByKey.get(e.work_key) || [];
    current.push(e); currentByKey.set(e.work_key, current);
  }
  for (const row of observations) {
    if (row.kind !== 'RECURRING_OPERATION') continue;
    const history = historyByKey.get(row.work_key) || [];
    history.push(row); historyByKey.set(row.work_key, history);
  }
  const projections = [];
  for (const [key, rows] of historyByKey) {
    // Distinct events are already deduplicated by the existing observation projection.
    if (rows.length < 3 || currentByKey.get(key)?.length !== 1) continue;
    const current = currentByKey.get(key)[0];
    const checkedAt = Date.parse(current.checked_at || '');
    const refs = list(current.evidence_refs);
    const dates = rows.map(row => Date.parse(row.occurred_at));
    const last = dates.at(-1);
    if (current.status !== 'NO_LATER_SUCCESS_OBSERVED_IN_BOUNDED_READ' ||
        current.execution_authorized !== false || !text(current.objective_id) ||
        !text(current.id) || !refs.length || !Number.isFinite(checkedAt) ||
        checkedAt < last || checkedAt > now || now - checkedAt > 5 * 60000 ||
        now - dates[0] > 45 * day) continue;
    const intervals = dates.slice(1).map((date,i) => date - dates[i]);
    const shortest = Math.min(...intervals), longest = Math.max(...intervals);
    // No forecast from same-time alias events or irregular clusters.
    if (shortest < 60000 || longest > shortest * 1.25) continue;
    const expected = last + intervals.reduce((sum,n) => sum+n,0) / intervals.length;
    if (expected <= now) continue;
    const basis = Object.freeze([current.id, current.objective_id, ...rows.map(row => row.operational_event_id)]);
    projections.push(Object.freeze({
      work_key:key, kind:'PREDICTION', status:'CONDITIONAL_NOT_VERIFIED',
      conditional_on:'OBSERVED_CADENCE_CONTINUES_WITHOUT_LATER_CONFIRMED_SUCCESS',
      predicted_recurrence_at:new Date(expected).toISOString(), priority_window_at:new Date(last+shortest).toISOString(),
      evidence_refs:Object.freeze([...new Set([...refs,...rows.flatMap(row=>row.evidence_refs)])]),
      basis_id:'sha256:'+digest([snapshot.snapshot_id,basis,checkedAt]),
      checked_at:current.checked_at, execution_authorized:false,
    }));
  }
  return Object.freeze(projections);
}

export function materializeCognitiveState(snapshot) {
  if (!snapshot?.snapshot_id) throw new Error('UNIVERSE_SNAPSHOT_REQUIRED');

  const claimGroups = buildClaimIndex(snapshot);
  const contradictions = detectContradictions(claimGroups);
  const derived = deriveState(snapshot, claimGroups, contradictions);
  const claims=[...claimGroups.values()].flat();
  const discovery=projectWorkDiscoveryObservations(snapshot);

  return Object.freeze({
    state_id: `cognitive_state:${digest([snapshot.snapshot_id, derived])}`,
    snapshot_id: snapshot.snapshot_id,
    world_id: snapshot.world_id,
    continuity_root_id: snapshot.continuity_root_id,
    worldline_id: snapshot.worldline_id,
    observations: [...claimGroups.values()].flat().filter((claim) => claim.kind === 'OBSERVED'),
    work_discovery_observations: discovery.observations,
    work_discovery_consequences: projectWorkDiscoveryConsequences(snapshot, discovery.observations, Date.now()),
    work_discovery_evidence_resolution: discovery.resolutions,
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

// A source-scoped forecast is a conditional decision aid, never observed truth.
// Called only after Universe admits the signed incident and verifies its scope.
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
 const independentlyChecked=[],lateIndependentChecks=[],unknownVerificationKnowledgeTime=[];
 const causalInTime=[],causalAfterAnchor=[],byExactPremise=new Map();
 for(const row of [anchor,...related]){
  const known=Date.parse(row.known_at);
  const effective=Date.parse(row.effective_at);
  if(row!==anchor)(known<cutoff?past:present).push(row.id);
  if(!Number.isFinite(effective))unknownEffective.push(row.id);
  else if(effective<cutoff)earlierEffective.push(row.id);
  else if(effective>cutoff)futureEffectiveClaims.push(row.id);
  if(row.kind==='INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME'){
   const learned=Date.parse(row.verification_known_at);
   const check={id:row.id,disposition:row.disposition,verified_at:row.verified_at,
    ...(row.verification_known_at==null?{}:{verification_known_at:row.verification_known_at})};
   // The independent check and when its result became knowable are distinct.
   // A late correction is not historical knowledge merely because it occurred earlier.
   (!Number.isFinite(learned)||!Number.isFinite(cutoff)?unknownVerificationKnowledgeTime:
    learned>cutoff?lateIndependentChecks:independentlyChecked).push(check);
   // A premise has its own knowledge time; it is not part of the older outcome.
   const premises=row.forecast_comparison?.independently_checked_causal_premises??row.checked_causal_premises;
   if(Array.isArray(premises))for(const premise of premises){
    if(premise?.scope!=='EXACT_CHECKED_PREMISE_ONLY'||!/^sha256:[0-9a-f]{64}$/.test(premise.verdict_ref||'')||
       !Number.isSafeInteger(premise.known_at)||!Number.isFinite(new Date(premise.known_at).getTime())||
       !Number.isFinite(cutoff)||!Number.isFinite(learned)||premise.known_at<learned||
       !['CONFIRMED','DISPROVEN'].includes(premise.claim_disposition)||
       !['ORIGIN_RELATION_UNKNOWN','COMMON_RECORDED_ORIGIN','DISTINCT_RECORDED_ROOTS'].includes(premise.evidence_origin_relationship)||
       premise.origin_independence_established!==false)continue;
    const index={evidence_id:row.id,verdict_ref:premise.verdict_ref,knowledge_time:new Date(premise.known_at).toISOString(),
     exact_premise_disposition:premise.claim_disposition,evidence_origin_relationship:premise.evidence_origin_relationship,
     ...(premise.original_forecast_assumption_match==='EXACT_STATEMENT_ONLY'?
      {original_forecast_assumption_match:'EXACT_STATEMENT_ONLY'}:{}),
     current_applicability_established:false};
    const late=premise.known_at>cutoff;
    (late?causalAfterAnchor:causalInTime).push(index);
    // Text identity is a grouping key, not proof of equivalent conditions.
    if(typeof premise.claim==='string'&&premise.claim.trim()&&premise.claim.length<=500){
     const key=digest(premise.claim);
     const group=byExactPremise.get(key)??{known:[],after:[]};
     (late?group.after:group.known).push(index);
     byExactPremise.set(key,group);
    }
   }
  }
 }
 const divergent=[];
 const addDivergence=(rows,visible)=>{
  const affirmed=rows.filter(x=>x.exact_premise_disposition==='CONFIRMED');
  const denied=rows.filter(x=>x.exact_premise_disposition==='DISPROVEN');
  if(!affirmed.some(x=>denied.some(y=>x.verdict_ref!==y.verdict_ref)))return false;
  const summarize=list=>Array.from(new Map(list.map(x=>[x.verdict_ref,{
   evidence_id:x.evidence_id,verdict_ref:x.verdict_ref,knowledge_time:x.knowledge_time
  }])).values());
  divergent.push({
   temporal_standing:visible,standing:'OPPOSING_EXACT_STATEMENT_CHECKS_UNRESOLVED',
   affirmed:summarize(affirmed),denied:summarize(denied),
   same_conditions_established:false,independence_established:false
  });
  return true;
 };
 for(const {known,after} of byExactPremise.values()){
  if(!addDivergence(known,'KNOWN_BY_ANCHOR')&&after.length)
   addDivergence([...known,...after],'BECAME_VISIBLE_AFTER_ANCHOR');
 }
 return {
  anchor_id:anchor.id,anchor_known_at:anchor.known_at,
  past:{known_before_anchor:past,earlier_effective_time:earlierEffective,
   independently_checked_outcomes:independentlyChecked},
  present:{known_at_or_after_anchor:present,independent_checks_after_anchor:lateIndependentChecks,
   independent_checks_knowledge_time_unknown:unknownVerificationKnowledgeTime,
   effective_time_unknown:unknownEffective,
   source_window_is_bounded:true},
  future:{future_effective_claims:futureEffectiveClaims,possibilities_are_conditional:true},
  ...((causalInTime.length||causalAfterAnchor.length)?{checked_causal_premises:{
   known_by_anchor:causalInTime,known_after_anchor:causalAfterAnchor,transferable_lesson_established:false,
   ...(divergent.length?{opposing_checks:divergent}:{})}}:{}),
  missing_evidence_is_not_non_occurrence:true,
  causation_established_by_this_index:false,execution_authorized:false
 };
}

// A verified historical outcome, with or without an attached causal check,
// is not current-case evidence. Citations are a floor, not proof of applicability.
export function hasCurrentCausalDecisionBasis(decision,horizon,currentCaseEvidenceIds,{allowExactOutcomeOnly=false}={}) {
 if(!horizon)return true;
 const causal=horizon.checked_causal_premises;
 const prior=new Set([
  ...(allowExactOutcomeOnly?[]:[
   ...(horizon.past?.independently_checked_outcomes??[]).map(row=>row.id),
   ...(horizon.present?.independent_checks_after_anchor??[]).map(row=>row.id),
  ]),
  ...(causal?.known_by_anchor??[]).map(row=>row.evidence_id),
  ...(causal?.known_after_anchor??[]).map(row=>row.evidence_id),
 ]);
 if(!prior.size)return true;
 const current=new Set(currentCaseEvidenceIds??
  [horizon.selected_source_read?.current_evidence_id??horizon.anchor_id]);
 const contemporaneous=(causal?.opposing_checks??[]).filter(group=>group.temporal_standing==='KNOWN_BY_ANCHOR');
 const grounded=ids=>{
  if(ids.some(id=>prior.has(id))&&!ids.some(id=>current.has(id)&&!prior.has(id)))return false;
  // If the cited finding uses a known dispute, its citations must retain
  // both sides. A later disagreement cannot retroactively change the basis.
  return contemporaneous.every(group=>
   group.affirmed.some(check=>ids.includes(check.evidence_id))===
   group.denied.some(check=>ids.includes(check.evidence_id)));
 };
 return grounded(decision.evidence_ids)&&
  (!decision.conditional_courses||grounded(decision.conditional_courses.evidence_ids))&&
  (decision.inquiry_questions??[]).every(q=>grounded(q.evidence_ids))&&
  (decision.findings??[]).every(finding=>grounded(finding.evidence_ids)&&
   (finding.temporal_links??[]).every(link=>grounded(link.evidence_ids)));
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

// Only call after the existing exact signed claim has read private Ledger
// observations. A text payload cannot establish scope or supply authority.
export function projectSignedQualifierInquiryHorizon({scope,evidence,binding}={}){
 const read=id=>{
  try{return JSON.parse(evidence?.find(row=>row.id===id)?.observation??'null')}
  catch{return null}
 };
 const current=read('evidence_1'),prior=read('evidence_2');
 const validGates=value=>Array.isArray(value)&&value.length<=32&&value.every(
  gate=>typeof gate==='string'&&/^[A-Z][A-Z0-9_]{2,95}$/.test(gate));
 if(!scope||!current||!prior||current.kind!=='CURRENT_INDEPENDENT_QUALIFIER_OBSERVATION'||
  prior.kind!=='PAST_SUBSCRIBED_QUALIFIER_EVIDENCE'||current.source!==scope.source_ref||prior.source!==scope.source_ref||
  prior.subscribed_receipt!==scope.source_receipt_sha256||prior.continuity_revision!==scope.continuity_revision||
  current.current_qualifier_receipt===prior.subscribed_receipt||
  prior.proves_job_failed!==false||prior.proves_job_completed!==false||
  current.original_final_receipt_verified!==false||
  !validGates(current.unsatisfied_gates)||(prior.unresolved_gates!==null&&!validGates(prior.unresolved_gates)))return null;
 const view=projectOperationalInquiryHorizon({binding,sourceRef:scope.source_ref,qualifierReadback:current,
  scope:[scope.owner_id,scope.shift_id,scope.original_work_id,scope.event_id],
  proofGates:current.unsatisfied_gates,priorSourceReadback:{source_ref:prior.source,
   proof_ref:prior.subscribed_receipt,known_at:prior.observed_at??null}});
 if(view?.present.source.status!=='CURRENT_QUALIFIER_READBACK_VERIFIED')return null;
 // Compare like with like: a report losing a proof requirement is an
 // opening to reconsider, not proof it was satisfied or that work succeeded.
 // An unavailable earlier list is not an observed empty earlier list.
 const before=prior.unresolved_gates===null?null:new Set(prior.unresolved_gates);
 const after=new Set(current.unsatisfied_gates);
 const difference=(a,b)=>Object.freeze([...a].filter(gate=>!b.has(gate)).sort());
 const noLongerReported=before?difference(before,after):null;
 const newlyReported=before?difference(after,before):null;
 const proofChange=Object.freeze({
  status:!before?'PRIOR_PROOF_REQUIREMENTS_UNAVAILABLE':
   noLongerReported.length||newlyReported.length?'PROOF_REQUIREMENTS_CHANGED':'NO_MATERIAL_PROOF_REQUIREMENT_CHANGE',
  prior_receipt_ref:prior.subscribed_receipt,current_receipt_ref:current.current_qualifier_receipt,
  no_longer_reported:noLongerReported,newly_reported:newlyReported,
  cause_established:false,outcome_verified:false,execution_authorized:false,
 });
 const comparison=view.course_comparison&&Object.freeze({...view.course_comparison,
  basis_id:'sha256:'+digest([view.course_comparison.basis_id,proofChange]),
 });
 return Object.freeze({...view,course_comparison:comparison,
  present:Object.freeze({...view.present,proof_change:proofChange}),
  past:Object.freeze({receipt_ref:prior.subscribed_receipt,
   unresolved_proof_gates:prior.unresolved_gates===null?null:Object.freeze([...prior.unresolved_gates]),
   verified_outcomes:null,proves_job_failed:false,proves_job_completed:false}),
  execution_authorized:false,replay_authorized:false});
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
    work_discovery_consequences:state.work_discovery_consequences,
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

// Server-side projection of already authorized observations. Learning input is
// evidence, not a list of lessons, proposed strategies, or suggested matches.
// Bind the exact as-of receipt set so a reviewer can reconstruct the proposal.
export function projectLearningDiscoveryWindow({snapshot, asOf, decisionContextRefs = null} = {}) {
  const cutoff = Date.parse(asOf || '');
  if (!snapshot?.snapshot_id || !Number.isFinite(cutoff)) return null;
  const rows = new Map();
  const seen = new Set();
  // Context roles describe existing records, not what is worth learning.
  // The trusted caller supplies IDs from its already scoped PPF read. Every
  // supplied ID must resolve at this cutoff; don't silently omit context.
  const roles = ['current_objective','prior_expectations','prior_experience','current_constraints','open_uncertainties'];
  const roleFor = new Map();
  if (decisionContextRefs !== null) {
    if (!decisionContextRefs || typeof decisionContextRefs !== 'object' ||
        Array.isArray(decisionContextRefs) ||
        Object.keys(decisionContextRefs).some(role=>!roles.includes(role)) ||
        !Array.isArray(decisionContextRefs.current_objective) || decisionContextRefs.current_objective.length!==1) return null;
    for (const role of roles) {
      if (!Object.hasOwn(decisionContextRefs,role)) continue;
      const ids=decisionContextRefs[role];
      if (!Array.isArray(ids)||ids.length>12) return null;
      for (const id of ids) {
        if (typeof id!=='string'||!id||id.length>240||roleFor.has(id)) return null;
        roleFor.set(id,role);
      }
    }
  }
  const exactContext = new Set();
  const evidence = [...snapshot.evidence, ...snapshot.outcomes];
  if (evidence.length > 32) return null; // Do not silently hide part of the sample.
  for (const row of evidence) {
    const known = Date.parse(row.assertion_time || '');
    const occurred = Date.parse(row.effective_time || '');
    if (!['OBSERVED', 'VERIFIED_OUTCOME'].includes(row.kind) ||
        row.continuity_root_id !== snapshot.continuity_root_id ||
        row.worldline_id !== snapshot.worldline_id || row.world_id !== snapshot.world_id ||
        !Number.isFinite(known) || known > cutoff ||
        (Number.isFinite(occurred) && occurred > cutoff) ||
        (row.assertion_time && Number.isFinite(occurred) && occurred > known) ||
        !Array.isArray(row.source_refs) || !row.source_refs.length || row.source_refs.length > 4 ||
        row.source_refs.some(r => typeof r !== 'string' || !text(r) || r.length > 240) ||
        row.execution_authorized !== false || row.status === 'INVALIDATED' || row.status === 'SUPERSEDED') continue;
    const id = text(row.id);
    const claim = text(row.claim);
    if (!id || id.length > 240 || !claim || claim.length > 850 || seen.has(id)) return null;
    seen.add(id);
    const refs = Object.freeze([...new Set(row.source_refs)].sort());
    const role=roleFor.get(id) ?? null;
    if (role) {
      if (role==='current_objective' && ['CONTESTED','CONTRADICTED'].includes(row.status)) return null;
      exactContext.add(id);
    }
    const entry = Object.freeze({
      kind: row.kind, statement: claim, standing: text(row.status).slice(0, 64) || null,
      effective_time: Number.isFinite(occurred) ? new Date(occurred).toISOString() : null,
      known_at: new Date(known).toISOString(),
    });
    // An exact repeat of the same source is not independent corroboration.
    // Distinct claims from any shared source may remain visible but keep
    // their same receipt references for independent review.
    const key = digest([entry, refs]);
    if (rows.has(key) && (role || rows.get(key).role)) return null;
    if (!rows.has(key)) rows.set(key, {entry,refs,role});
  }
  const inputs = [...rows.entries()].sort(([a,x],[b,y]) => Number(Boolean(x.role))-Number(Boolean(y.role))||a.localeCompare(b));
  if (!inputs.some(([,row])=>!row.role) || exactContext.size!==roleFor.size) return null;
  const scope = [snapshot.world_id, snapshot.continuity_root_id, snapshot.worldline_id];
  const at = new Date(cutoff).toISOString();
  const basis = 'sha256:' + digest([scope, at, inputs]);
  const observations = inputs.map(([, {entry,refs,role}],i) =>
    Object.freeze({...entry, evidence_id:'e'+(i+1), source_refs:refs, ...(role?{context_role:role}:{})}));
  return Object.freeze({
    basis_sha256:basis, world_id:scope[0], continuity_root_id:scope[1],
    worldline_id:scope[2], as_of:at, observations:Object.freeze(observations),
    execution_authorized:false, policy_mutation_authorized:false,
  });
}

export async function discoverLearningInUniverse({snapshot, asOf, reasoner, decisionContextRefs = null, reviewer = null} = {}) {
  const window = projectLearningDiscoveryWindow({snapshot, asOf, decisionContextRefs});
  const result = (status, candidates = []) => Object.freeze({
    status, basis_sha256:window?.basis_sha256 ?? null, as_of:window?.as_of ?? null,
    candidates:Object.freeze(candidates), execution_authorized:false,
    policy_mutation_authorized:false, learning_persisted:false,
  });
  if (!window || typeof reasoner?.reason !== 'function') return result('LEARNING_DISCOVERY_UNAVAILABLE');
  // Only the raw as-of evidence is shared. Internal scope/receipt IDs and any
  // previously curated conclusions are not part of this reasoning request.
  const sourceIds = new Map();
  const wireRows = window.observations.map(({source_refs,...row})=>Object.freeze({
    ...row, source_handles:Object.freeze(source_refs.map(source=>{
      if(!sourceIds.has(source))sourceIds.set(source,'s'+(sourceIds.size+1));
      return sourceIds.get(source);
    })),
  }));
  const observations = Object.freeze(wireRows.filter(x=>!x.context_role));
  const decision_context = Object.freeze(wireRows.filter(x=>x.context_role));
  let answer;
  try { answer = await reasoner.reason(Object.freeze({observations,
    ...(decision_context.length?{decision_context}:{})})); }
  catch { return result('LEARNING_DISCOVERY_UNAVAILABLE'); }
  if (!answer || !Array.isArray(answer.candidates) || answer.candidates.length > 3 ||
      !/^resp_[A-Za-z0-9_-]+$/.test(answer.model_response_id || '') ||
      !text(answer.model_id) || answer.model_id.length > 120) return result('LEARNING_DISCOVERY_UNAVAILABLE');
  if (!answer.candidates.length) return result('NO_LEARNING_PROPOSED');
  const byId = new Map(window.observations.map(row=>[row.evidence_id,row]));
  const candidates = [];
  const seen = new Set();
  const narrative = ['claim','potential_use','applicability_limit','alternative_explanation','falsifying_observation'];
  for (const proposal of answer.candidates) {
    if (!proposal || Object.keys(proposal).sort().join() !== [...narrative,'evidence_ids'].sort().join() ||
        narrative.some(k=>typeof proposal[k]!=='string'||!text(proposal[k])||proposal[k].length>350) ||
        !Array.isArray(proposal.evidence_ids) || !proposal.evidence_ids.length || proposal.evidence_ids.length>8 ||
        new Set(proposal.evidence_ids).size!==proposal.evidence_ids.length ||
        !proposal.evidence_ids.every(id=>byId.has(id)) ||
        seen.has(text(proposal.claim).toLowerCase())) return result('LEARNING_DISCOVERY_INVALID_PROPOSAL');
    seen.add(text(proposal.claim).toLowerCase());
    const evidence = Object.freeze(proposal.evidence_ids.map(id=>byId.get(id)));
    const content = Object.freeze(Object.fromEntries(narrative.map(k=>[k,text(proposal[k])])));
    candidates.push(Object.freeze({
      // Bind the entire proposal, not only its title, to the input window.
      candidate_sha256:'sha256:'+digest([window.basis_sha256,content,proposal.evidence_ids]),
      kind:'HYPOTHESIS', ...content, evidence,
      provenance:Object.freeze({origin:'MODEL_INFERENCE', model_id:answer.model_id,
        model_response_id:answer.model_response_id, basis_sha256:window.basis_sha256}),
      independently_verified:false, execution_authorized:false, policy_mutation_authorized:false,
    }));
  }
  const discovery = result('PROVISIONAL_LEARNING_PROPOSED',candidates);
  if (reviewer === null) return discovery;
  const reviewResult = (status, assessments = []) => Object.freeze({
    ...discovery,
    provisional_review: Object.freeze({
      status, assessments:Object.freeze(assessments), independently_verified:false,
      execution_authorized:false, learning_persisted:false,
    }),
  });
  if (typeof reviewer?.assess !== 'function') return reviewResult('ASSESSMENT_UNAVAILABLE');
  // Provide the entire identical window, including disconfirming observations,
  // not just the discoverer's citations. Private receipt IDs stay server-side.
  const reviewCandidates = candidates.map((candidate, index) => Object.freeze({
    index, ...Object.fromEntries(narrative.map(k=>[k,candidate[k]])),
    evidence_ids:Object.freeze(candidate.evidence.map(row=>row.evidence_id)),
  }));
  let answerReview;
  try {
    answerReview = await reviewer.assess(Object.freeze({
      observations, decision_context, candidates:Object.freeze(reviewCandidates),
    }));
  } catch { return reviewResult('ASSESSMENT_UNAVAILABLE'); }
  if (!answerReview) return reviewResult('ASSESSMENT_UNAVAILABLE');
  if (!Array.isArray(answerReview.assessments)||answerReview.assessments.length!==candidates.length||
      !/^resp_[A-Za-z0-9_-]+$/.test(answerReview.model_response_id||'')||
      answerReview.model_response_id===answer.model_response_id||
      !text(answerReview.model_id)||answerReview.model_id.length>120)
    return reviewResult('ASSESSMENT_INVALID');

  const assessed = new Set();
  const output = [];
  const fields = ['finding','decision_effect','uncertainty','resolving_evidence'];
  for (const review of answerReview.assessments) {
    if (!review || Object.keys(review).sort().join()!==[...fields,'index','evidence_ids','would_change_decision'].sort().join()||
        !Number.isInteger(review.index)||!candidates[review.index]||assessed.has(review.index)||
        fields.some(k=>typeof review[k]!=='string'||review[k].length>=350)||
        typeof review.would_change_decision!=='boolean'||
        !Array.isArray(review.evidence_ids)||review.evidence_ids.length>6)
      return reviewResult('ASSESSMENT_INVALID');
    const [finding, decisionEffect] = fields.slice(0,2).map(k=>text(review[k]));
    if (Boolean(finding)!==Boolean(review.evidence_ids.length)||
        (review.would_change_decision&&(!finding||!decisionEffect)))
      return reviewResult('ASSESSMENT_INVALID');
    if (new Set(review.evidence_ids).size!==review.evidence_ids.length||
        !review.evidence_ids.every(id=>typeof id==='string'&&byId.has(id)))
      return reviewResult('ASSESSMENT_INVALID');
    // Resolve source text ourselves. The reviewer chooses evidence IDs; it
    // cannot insert a modified or fabricated passage into the evidence basis.
    const basis = review.evidence_ids.map(id=>{
      const evidence=byId.get(id);
      return Object.freeze({quote:evidence.statement,evidence});
    });
    assessed.add(review.index);
    const candidate = candidates[review.index];
    const content = Object.freeze(Object.fromEntries(fields.map(k=>[k,text(review[k])])));
    output.push(Object.freeze({
      ...content,
      candidate_sha256:candidate.candidate_sha256,
      assessment_sha256:'sha256:'+digest([candidate.candidate_sha256,content,review.evidence_ids,review.would_change_decision,
        answerReview.model_id,answerReview.model_response_id]),
      evidence:Object.freeze(basis),
      // This is a recommendation about usefulness, not independent proof.
      suggested_for_further_review:review.would_change_decision,
      independently_verified:false, execution_authorized:false,
      provenance:Object.freeze({origin:'MODEL_ASSESSMENT', model_id:answerReview.model_id,
        model_response_id:answerReview.model_response_id, basis_sha256:window.basis_sha256}),
    }));
  }
  return reviewResult('PROVISIONAL_ASSESSMENT_COMPLETE',output);
}


// An exact, current verifier read can support a saved-request advisory without
// an unrelated handoff. Unverified historical rows and prior advice cannot.
export function isSavedInquiryDecisionBasis(id){
 return ['handoff','registry','deadline_observation','verified_experience_1','verified_experience_2','fresh_observation'].includes(id);
}
