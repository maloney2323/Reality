import { inspectInternalSignalTransfer } from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import crypto from 'node:crypto';

export const LEARNING_CHAIN_VERSION = '0.1.1';

function text(value) { return typeof value === 'string' ? value.trim() : ''; }
function list(value) { return Array.isArray(value) ? value.filter(Boolean) : []; }
function stable(value) { if (value === null || typeof value !== 'object') return value; if (Array.isArray(value)) return value.map(stable); return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])])); }
function digest(value) { return crypto.createHash('sha256').update(JSON.stringify(stable(value))).digest('hex'); }
function freeze(value) { if (!value || typeof value !== 'object') return value; if (Array.isArray(value)) value.forEach(freeze); else Object.values(value).forEach(freeze); return Object.freeze(value); }
function requireRef(value, name) { if (!text(value)) throw new Error(`${name}_REQUIRED`); return value; }

export const LEARNING_CHAIN_INVARIANTS = Object.freeze({
  learningRequiresVerifiedOutcome: true,
  verificationMustReferenceExecution: true,
  verificationMustReferenceTargetObservation: true,
  learningCommitsToPriorState: true,
  learningCommitsToEvidenceBundle: true,
  historyIsAppendOnly: true,
  correctionsAreNewRecords: true,
  learningDoesNotRewriteObservations: true,
});

export function createVerifiedOutcomeRecord({ outcomeId, executionReceiptHash, targetObservationId, independentVerificationId, verificationResult, evidenceReferences = [], priorStateId, worldId, continuityRootId, worldlineId } = {}) {
  requireRef(outcomeId, 'OUTCOME_ID');
  requireRef(executionReceiptHash, 'EXECUTION_RECEIPT_HASH');
  requireRef(targetObservationId, 'TARGET_OBSERVATION_ID');
  requireRef(independentVerificationId, 'INDEPENDENT_VERIFICATION_ID');
  requireRef(priorStateId, 'PRIOR_STATE_ID');
  requireRef(worldId, 'WORLD_ID');
  requireRef(continuityRootId, 'CONTINUITY_ROOT_ID');
  requireRef(worldlineId, 'WORLDLINE_ID');
  const evidence = list(evidenceReferences).map(String);
  if (!evidence.length) throw new Error('VERIFIED_OUTCOME_EVIDENCE_REQUIRED');
  const record = { chain_version: LEARNING_CHAIN_VERSION, kind: 'VERIFIED_OUTCOME', outcome_id: outcomeId, execution_receipt_hash: executionReceiptHash, target_observation_id: targetObservationId, independent_verification_id: independentVerificationId, verification_result: verificationResult ?? null, evidence_references: evidence, prior_state_id: priorStateId, world_id: worldId, continuity_root_id: continuityRootId, worldline_id: worldlineId };
  return freeze({ ...record, outcome_hash: digest(record) });
}

export function createLearningDeltaRecord({ learningDeltaId, verifiedOutcome, changedClaims = [], capabilityEffects = [], falsificationResults = [], evidenceReferences = [], priorLearningHash = null } = {}) {
  if (!verifiedOutcome || verifiedOutcome.kind !== 'VERIFIED_OUTCOME') throw new Error('LEARNING_REQUIRES_VERIFIED_OUTCOME');
  const evidence = [...verifiedOutcome.evidence_references, ...list(evidenceReferences).map(String)].filter(Boolean);
  const delta = { chain_version: LEARNING_CHAIN_VERSION, kind: 'LEARNING_DELTA', learning_delta_id: requireRef(learningDeltaId, 'LEARNING_DELTA_ID'), source_outcome_id: verifiedOutcome.outcome_id, source_outcome_hash: verifiedOutcome.outcome_hash, prior_state_id: verifiedOutcome.prior_state_id, world_id: verifiedOutcome.world_id, continuity_root_id: verifiedOutcome.continuity_root_id, worldline_id: verifiedOutcome.worldline_id, changed_claims: list(changedClaims), capability_effects: list(capabilityEffects), falsification_results: list(falsificationResults), evidence_references: evidence, prior_learning_hash: text(priorLearningHash) || null };
  return freeze({ ...delta, learning_delta_hash: digest(delta) });
}

// Canonical independently verified settlement is a distinct evidence input.
// It is NOT a raw execution receipt, a recorded prior model state, or proof
// of a measured capability gain. The trusted Universe return adapter must
// crosscheck the exact owner/shift/root and independently read settlement.
export function projectVerifiedSettlementLearning({ experience: e, anchor: a, ownerId, shiftId, rootId } = {}) {
  const uuid = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
  const hash = /^sha256:[a-f0-9]{64}$/;
  const missing = () => freeze({ status: 'VERIFIED_SETTLEMENT_LEARNING_BASIS_UNAVAILABLE', learning_delta: null, execution_authorized: false, policy_mutation_authorized: false, capability_improvement_measured: false });
  if (a?.schema !== 'reality-verified-experience-anchor-v1' ||
      !uuid.test(ownerId || '') || !uuid.test(shiftId || '') || !uuid.test(rootId || '') ||
      a.owner_id !== ownerId || a.shift_id !== shiftId || a.continuity_root_id !== rootId ||
      a.read_only !== true || a.execution_authorized !== false || a.policy_mutation_authorized !== false ||
      e?.owner_id !== ownerId || e.shift_id !== shiftId || !/^work:[a-f0-9]{32}$/.test(e.original_work_id || '') ||
      typeof e.source_ref !== 'string' || !e.source_ref ||
      a.original_work_id !== e.original_work_id || a.source_ref !== e.source_ref ||
      a.source_outcome_event_id !== e.source_outcome_event_id || a.parent_settlement_receipt_id !== e.parent_settlement_receipt_id ||
      a.independent_verifier_worker_run_id !== e.independent_verifier_worker_run_id ||
      ![a.return_event_id,a.parent_event_id,a.worldline_id,a.source_outcome_event_id,a.parent_settlement_receipt_id,a.independent_verifier_worker_run_id].every(x => uuid.test(x || '')) ||
      a.return_event_id === a.parent_event_id || ![a.content_sha256,a.lineage_sha256,a.prior_lineage_sha256].every(x => hash.test(x || '')) ||
      !Number.isFinite(Date.parse(a.assertion_time || '')) || !Number.isFinite(Date.parse(a.effective_time || '')) ||
      e.verification_status !== 'VERIFIED' || e.observation !== 'ORIGINAL_INDEPENDENTLY_SETTLED' ||
      e.result !== 'SUCCESS' || e.expected !== true || e.policy_mutation_authorized !== false ||
      e.capability_improvement_measured !== false || e.execution_authorized !== false || e.production_changed !== false) return missing();
  // Verify the persisted factual delta against the same independently read
  // experience and canonical parent. The legacy projection remains read-only.
  const stored = a.stored_learning;
  const experienceHash = 'sha256:'+digest(e);
  const references = [e.source_ref, 'universe-event:'+a.return_event_id, 'universe-event:'+a.source_outcome_event_id,
    'independent-settlement:'+a.parent_settlement_receipt_id,
    ...(stored?[experienceHash]:[a.content_sha256,a.lineage_sha256]),a.prior_lineage_sha256];
  const record = {
    chain_version: LEARNING_CHAIN_VERSION, kind: 'VERIFIED_OUTCOME', outcome_id: e.source_outcome_event_id,
    execution_receipt_hash: null, verification_basis: stored?'CANONICAL_INDEPENDENT_SETTLEMENT_EXPERIENCE':'CANONICAL_INDEPENDENT_SETTLEMENT_RETURN',
    ...(stored?{settlement_experience_content_sha256:experienceHash}:{settlement_return_content_sha256:a.content_sha256}),
    settlement_return_event_id: a.return_event_id,
    target_observation_id: a.source_outcome_event_id, independent_verification_id: a.parent_settlement_receipt_id,
    verification_result: 'VERIFIED_INDEPENDENT_SETTLEMENT', evidence_references: references,
    prior_state_id: a.prior_lineage_sha256, prior_state_kind: 'CANONICAL_CONTINUITY_LEDGER_HEAD_NOT_MODEL_STATE',
    world_id: shiftId, world_id_kind: 'SIGNED_SHIFT_SCOPE', continuity_root_id: rootId, worldline_id: a.worldline_id
  };
  const outcome = freeze({ ...record, outcome_hash: digest(record) });
  const delta = createLearningDeltaRecord({ learningDeltaId: 'learning-delta:'+a.return_event_id,
    verifiedOutcome: outcome, changedClaims: [{ kind: 'VERIFIED_ORIGINAL_SETTLEMENT', original_work_id: e.original_work_id,
      source_ref: e.source_ref, source_outcome_event_id: e.source_outcome_event_id, disposition: 'DO_NOT_REPLAY_SETTLED_ORIGINAL' }] });
  const persisted=stored!=null;
  if(persisted&&digest(stored)!==digest({verified_outcome:outcome,learning_delta:delta}))return missing();
  return freeze({ status: 'LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT', verified_outcome: outcome, learning_delta: delta,
    return_event_id: a.return_event_id, predecessor_learning_hash_verified: false,
    derived_delta_persisted: persisted, next_qualification_application_verified: false,
    execution_authorized: false, policy_mutation_authorized: false, capability_improvement_measured: false });
}

// Project negative knowledge from the existing signed private CI ledger
// readback. A frozen assertion rejects only the exact tested subject; it
// does not prove a root cause or disprove every related hypothesis.
export function projectVerifiedPrivateRepairFailure({ evidence: e, scope } = {}) {
  const uuid = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
  const hash = /^sha256:[a-f0-9]{64}$/;
  const receipt = e?.provider_receipt;
  const editable = e?.editable_source;
  if (e?.schema !== 'reality-verified-recovery-failure-v1' ||
      e.provider !== 'PRIVATE_FROZEN_CI' || e.result !== 'FAILED' ||
      e.tested_subject_kind !== 'APPROVED_RUNNABLE_ARTIFACT' ||
      e.read_only !== true || e.execution_authorized !== false ||
      !scope || !['owner_id', 'shift_id'].every(k => uuid.test(scope[k] || '') && e[k] === scope[k]) ||
      !/^work:[a-f0-9]{32}$/.test(scope.original_work_id || '') ||
      e.original_work_id !== scope.original_work_id || !scope.source_ref || e.source_ref !== scope.source_ref ||
      !hash.test(e.source_proof_sha256 || '') || e.source_proof_sha256 !== scope.source_proof_sha256 ||
      !hash.test(e.evidence_sha256 || '') || e.evidence_sha256 !== scope.failed_recovery_evidence_sha256 ||
      e.evidence_sha256 !== receipt?.assertion_receipt_sha256 ||
      !hash.test(e.tested_subject_sha256 || '') ||
      !/^[a-f0-9]{40}$/.test(e.tested_commit_sha || '') || e.tested_commit_sha !== editable?.commit_sha ||
      !/^[a-f0-9]{40}$/.test(editable.blob_sha || '') || typeof editable.path !== 'string' ||
      !hash.test(editable.frozen_test_source_sha256 || '') ||
      receipt.frozen_test_source_sha256 !== editable.frozen_test_source_sha256 ||
      !hash.test(receipt.preparation_receipt_sha256 || '') ||
      !uuid.test(receipt.approval_request_id || '') || !uuid.test(receipt.dispatch_claim_id || '')) return null;
  const fact = {
    kind: 'FROZEN_ASSERTION_REPRODUCED_FOR_EXACT_TESTED_SUBJECT',
    owner_id: e.owner_id, shift_id: e.shift_id, original_work_id: e.original_work_id, source_ref: e.source_ref,
    source_proof_sha256: e.source_proof_sha256, tested_commit_sha: e.tested_commit_sha,
    tested_subject_sha256: e.tested_subject_sha256, tested_source_path: editable.path,
    tested_source_blob_sha: editable.blob_sha, frozen_test_source_sha256: editable.frozen_test_source_sha256,
    assertion_receipt_sha256: receipt.assertion_receipt_sha256,
    preparation_receipt_sha256: receipt.preparation_receipt_sha256,
    approval_request_id: receipt.approval_request_id, dispatch_claim_id: receipt.dispatch_claim_id,
    root_cause_verified: false, execution_authorized: false, policy_mutation_authorized: false
  };
  return freeze({ ...fact, evidence_fingerprint_sha256: 'sha256:' + digest(fact) });
}

export function assertLearningChainLink(previousRecord, nextRecord) {
  if (!previousRecord) return true;
  if (!nextRecord) throw new Error('NEXT_LEARNING_RECORD_REQUIRED');
  const expectedPreviousHash = previousRecord.learning_delta_hash || previousRecord.outcome_hash || previousRecord.ledger_entry_hash;
  const actualPreviousHash = nextRecord.prior_learning_hash || nextRecord.prior_outcome_hash || nextRecord.prior_ledger_hash;
  if (expectedPreviousHash !== actualPreviousHash) throw new Error('LEARNING_CHAIN_BREAK');
  return true;
}

export function createEpistemicCorrection({ correctionId, priorLearningDelta, correctedClaims = [], correctionEvidenceReferences = [], reason } = {}) {
  if (!priorLearningDelta?.learning_delta_hash) throw new Error('PRIOR_LEARNING_DELTA_REQUIRED');
  const evidence = list(correctionEvidenceReferences).map(String);
  if (!evidence.length) throw new Error('CORRECTION_EVIDENCE_REQUIRED');
  const correction = { chain_version: LEARNING_CHAIN_VERSION, kind: 'EPISTEMIC_CORRECTION', correction_id: requireRef(correctionId, 'CORRECTION_ID'), corrects_learning_delta_hash: priorLearningDelta.learning_delta_hash, corrected_claims: list(correctedClaims), correction_evidence_references: evidence, reason: text(reason) || 'NEW_EVIDENCE_OR_REASSESSMENT' };
  return freeze({ ...correction, correction_hash: digest(correction) });
}

export function createUniverseLearningUpdate({ verifiedOutcome, learningDelta, bitemporalLedgerEntry, cognitiveStateId } = {}) {
  if (!verifiedOutcome?.outcome_hash) throw new Error('VERIFIED_OUTCOME_REQUIRED');
  if (!learningDelta?.learning_delta_hash) throw new Error('LEARNING_DELTA_REQUIRED');
  if (learningDelta.source_outcome_hash !== verifiedOutcome.outcome_hash) throw new Error('LEARNING_OUTCOME_MISMATCH');
  if (!bitemporalLedgerEntry?.ledger_entry_hash) throw new Error('BITEMPORAL_LEDGER_ENTRY_REQUIRED');
  if (!text(cognitiveStateId)) throw new Error('COGNITIVE_STATE_ID_REQUIRED');
  const update = { chain_version: LEARNING_CHAIN_VERSION, kind: 'UNIVERSE_LEARNING_UPDATE', verified_outcome_hash: verifiedOutcome.outcome_hash, learning_delta_hash: learningDelta.learning_delta_hash, ledger_entry_hash: bitemporalLedgerEntry.ledger_entry_hash, cognitive_state_id: cognitiveStateId, continuity_root_id: verifiedOutcome.continuity_root_id, worldline_id: verifiedOutcome.worldline_id };
  return freeze({ ...update, universe_learning_update_id: `universe_learning_update:${digest(update)}`, universe_update_hash: digest(update) });
}

export function validateLearningChain(records = []) {
  if (!Array.isArray(records)) throw new Error('LEARNING_RECORDS_ARRAY_REQUIRED');
  for (let index = 0; index < records.length; index += 1) {
    const record = records[index];
    if (!record || typeof record !== 'object') throw new Error(`LEARNING_RECORD_${index}_INVALID`);
    if (index === 0) continue;
    assertLearningChainLink(records[index - 1], record);
  }
  return Object.freeze({ valid: true, record_count: records.length, terminal_hash: records.length ? records[records.length - 1].learning_delta_hash || records[records.length - 1].outcome_hash || records[records.length - 1].ledger_entry_hash || records[records.length - 1].correction_hash || null : null });
}

export function projectExternalOutcomeExperience({observation:o,verification:v,ownerId,asOf}={}){
 const sha=/^sha256:[a-f0-9]{64}$/;
 const id=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
 const ref=x=>typeof x==='string'&&!!x.trim()&&x.length<=1024;
 const at=x=>typeof x==='string'?Date.parse(x):NaN;
 if(!id.test(ownerId||'')||!Number.isFinite(asOf)||
    o?.owner_id!==ownerId||v?.owner_id!==ownerId||
    !ref(o.source_ref)||!ref(v.source_ref)||o.source_ref===v.source_ref||
    !id.test(o.observation_id||'')||!id.test(v.verification_id||'')||
    o.observation_id===v.verification_id||v.target_observation_id!==o.observation_id||
    !sha.test(o.receipt_sha256||'')||!sha.test(v.receipt_sha256||'')||
    o.receipt_sha256===v.receipt_sha256||v.target_receipt_sha256!==o.receipt_sha256||
    o.source_read_authorized!==true||v.source_read_authorized!==true||
    v.schema!=='reality-independent-external-outcome-readback-v1'||
    v.read_only!==true||v.execution_authorized!==false||v.standing!=='CURRENT_VERIFIED'||
    !['CONFIRMED','DISPROVEN'].includes(v.disposition)||
    typeof o.claim!=='string'||!o.claim.trim()||o.claim.length>500||
    v.target_claim_sha256!=='sha256:'+digest(o.claim)||
    !Number.isFinite(at(o.known_at))||!Number.isFinite(at(v.verified_at))||
    at(o.known_at)>at(v.verified_at)||at(v.verified_at)>asOf||
    (v.known_at!=null&&(!Number.isFinite(at(v.known_at))||at(v.known_at)<at(v.verified_at)||at(v.known_at)>asOf))||
    (o.effective_at!=null&&(!Number.isFinite(at(o.effective_at))||at(o.effective_at)>at(o.known_at))))return null;
 const checked=freeze({
  kind:'INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME',
  observation_id:o.observation_id,verification_id:v.verification_id,
  observation_source_ref:o.source_ref,verification_source_ref:v.source_ref,
  observation_receipt_sha256:o.receipt_sha256,verification_receipt_sha256:v.receipt_sha256,
  externally_reported_claim:o.claim,disposition:v.disposition,
  effective_at:o.effective_at??null,known_at:o.known_at,verified_at:v.verified_at,
  ...(v.known_at==null?{}:{verification_known_at:v.known_at}),
  current_applicability_verified:false,causal_explanation_verified:false,
  execution_authorized:false
 });
 // At the Learning Chain boundary, bind the outgoing experience to both
 // exact input receipts without exposing private fields or changing the
 // lesson projection. Neither incoming nor outgoing inspection grants trust.
 inspectInternalSignalTransfer({inputs:[
  {source:'PROVIDER_OBSERVATION',sourceRef:o.source_ref,value:{
   observation_id:o.observation_id,claim:o.claim,receipt_sha256:o.receipt_sha256,
   known_at:o.known_at,effective_at:o.effective_at??null}},
  {source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:v.source_ref,value:{
   verification_id:v.verification_id,receipt_sha256:v.receipt_sha256,
   target_claim_sha256:v.target_claim_sha256,target_receipt_sha256:v.target_receipt_sha256,
   source_receipt_sha256:v.source_receipt_sha256,disposition:v.disposition,standing:v.standing,
   verified_at:v.verified_at,known_at:v.known_at}}
],output:checked,
  outputSource:'OPERATIONAL_CONTINUITY_READBACK',outputRef:v.receipt_sha256,observedAt:v.known_at??v.verified_at});
 return checked;
}

