import {projectOperationalInquiryHorizon} from './reality-universe-cognition-v0.1.js';
import {createHash} from 'node:crypto';
import {createUniversePostgresPersistence} from './reality-universe-postgres-persistence-v0.1.js';
import {reconcileSignedVerifiedMaintenanceArtifact} from './reality-signed-maintenance-verified-artifact-handoff-v1.js';
import {recordOneFinalLoopEvidenceCheckpoint} from './reality-final-loop-signed-worker-bridge-v1.js';
import {returnAdmittedOriginalToExistingQualifier,verifyQualifiedSourceAdmissionReadback} from './reality-final-loop-pr-source-handoff-v1.js';
import {stageClaimedChildSourcePlan} from './reality-final-loop-pr-source-handoff-v1.js';
// Thin Universe logical contract. Existing sources, scope fences and
// independent verification remain authoritative. No new storage or dispatcher.
import {projectOwnerRealityUniverseForChat,projectAuthenticatedChatMemory,projectOwnerCapabilityRegistry,projectSavedWorkEvidence,reasonAboutSavedWork,projectSavedWorkMemory,projectUniverseClaimSnapshot}
 from './reality-chat-universe-cognitive-projection-v1.js';
import {retrieveUniverseMemory} from './reality-universe-memory-retrieval-v0.1.js';
import {projectVerifiedRecoveryTransfer,selectVerifiedRecoveryEvidence} from './reality-learning-chain-v0.1.js';
import {createBitemporalLedgerEntry,createLedgerCorrection} from './reality-universe-bitemporal-ledger-v0.1.js';
import {projectArchitectureSelfKnowledge} from './reality-evidence-grounded-self-audit-v1.js';
import {readPinnedArchitectureManifest} from './reality-chat-self-visibility-v1.js';
import {readSignedOwnerRegisteredCapabilities} from './reality-general-preview-capability-registry-v1.0.js';
import {buildRealityCapabilityOperatingContext} from './reality-capability-operating-context-v1.js';
import {orderContinuityHistory} from './reality-continuous-reliability-v0.1.js';
import {projectAuthoritativeUserGoals} from './reality-authoritative-user-goal-ledger-v0.1.js';
import {readScopedOwnerMissionEvidence,projectScopedOwnerMission} from './reality-personal-goal-readback-v0.1.js';
import {buildUserGoalContinuityState,recoverPriorUserGoalState,projectProvisionalGoalLifecycle} from './reality-user-goal-continuity-state-v0.1.js';
import {projectGoalStateContract} from './reality-goal-authority-contracts-v0.1.js';
import {buildGovernedChatSignal,buildAuthenticatedChatOrigin,assertAuthenticatedChatOrigin,inspectSignalIntegrity,inspectFinalChatSignal,assertFinalChatSignal,
 inspectOperationalTriggerInput,inspectOperationalTriggerReturn,normalizeVerifiedRecoveryFailure} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {assessOutgoingSignalConstraints} from './reality-conversation-drift-integrity-v0.1.js';
import {recordPublishedConversationSignalLineage} from './reality-continuity-spine-runtime-v0.1.js';
import {planGovernedCapabilitiesFromOwnerReceipts,invokeOneRegisteredSignedCapability,
 planCategorizedContinuityRecovery,selectRegisteredSignedEventCapability,
 validateUniverseAdmissionInventory,projectUniverseAdmissionObservations,planUniverseOriginalAdmission,hasVerifiedEvidenceCapabilityOutcome,
 boundedRegisteredCapabilityCheckpoint,selectClaimedEvidenceCapability,selectEngineeringDispatchScope,
 selectCorrectiveCiCapability,resolveQualifiedCapabilityKey,selectRegisteredCapabilityKey}
 from './reality-evidence-driven-capability-router-v1.js';
import {projectFinalLoopUniverseFeedback,projectGuardedUniverseExperience} from './reality-final-loop-universe-feedback-v1.js';
import {projectFinalLoopProviderReviewTransition} from './reality-shift-unified-execution-controller-v1.js';
import {projectRealityFinalLoopExecutiveBrief} from './reality-final-loop-executive-brief-v1.js';
import {projectOwnerFinalLoopTimeReadback,projectFinalLoopOwnerReviewedRecoveryGuidance} from './reality-final-loop-owner-time-bridge-v1.js';
import {projectRealityEmployeeTimeInquiryContext} from './reality-employee-time-inquiry-context-v1.js';
import {verifyClaimedMaintenanceCaseCi,readPreparedPrivateCiCommandOutcome} from './reality-signed-maintenance-case-ci-live-verifier-v1.js';
import {evaluateRealityWholeCycleAcceptance,reconcileVerifiedFinalLoopContinuation}
 from './reality-final-loop-whole-cycle-acceptance-v1.js';
import {projectRecoveryContractFromFinalLoop} from './reality-final-loop-proof-carrying-recovery-v1.js';
import {routeExistingSignedCaseCiForRecovery} from './reality-final-loop-existing-case-ci-bridge-v1.js';
import {advanceOneSignedProofRecovery} from './reality-final-loop-signed-proof-recovery-worker-v1.js';
import {projectSignedEngineeringReceipt} from './reality-final-loop-governed-engineering-v1.js';
import {classifyFinalLoopBlockerLiveness} from './reality-final-loop-blocker-liveness-v1.js';
import {classifySignedFinalLoopStagedPlanActions,reconcileReviewedRecoveryToFinalLoopSource,inspectFinalLoopRecoveryContinuation}
 from './reality-final-loop-staged-plan-action-router-v1.js';
import {classifyRealityContinuityRecoveryHandoff} from './reality-governed-continuity-evidence-classifier-v1.js';
export const UNIVERSE_INTERFACE_VERSION='reality-universe-interface-v1';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const fail=x=>{throw Error('UNIVERSE_INTERFACE_'+x)};
const time=x=>typeof x==='string'&&Number.isFinite(Date.parse(x));
const validRef=x=>typeof x==='string'&&x.length>8&&x.length<=1000;
const freeze=x=>Object.freeze(x);
export function validateUniverseEnvelope(envelope){
 if(envelope?.schema!==UNIVERSE_INTERFACE_VERSION||
  !['observe','discover'].includes(envelope.operation)||
  !UUID.test(envelope.lens_scope?.continuity_root_id||'')||
  !UUID.test(envelope.lens_scope?.worldline_id||'')||
  envelope.execution_authorized!==false||
  !Array.isArray(envelope.epistemic_frame)||!Array.isArray(envelope.capability_manifest))
  fail('ENVELOPE_INVALID');
 for(const x of envelope.epistemic_frame){
  if(!['ATTESTED','PROPOSED','CONTESTED','UNKNOWN'].includes(x.status)||
   !validRef(x.source_ref)||!['CURRENT','HISTORICAL','FUTURE','STALE','UNKNOWN'].includes(x.freshness)||
   !(x.valid_time===null||time(x.valid_time))||
   !(x.known_at===null||time(x.known_at))||
   !(x.continuity_rev===null||Number.isInteger(x.continuity_rev)&&x.continuity_rev>0)||
   x.execution_authorized!==false||
   x.status==='ATTESTED'&&(!validRef(x.independent_receipt_ref)||!time(x.known_at)))
   fail('EPISTEMIC_RECORD_INVALID');
 }
 for(const c of envelope.capability_manifest){
  if(!validRef(c.source_ref)||!['READY','BLOCKED_PRECONDITION','BLOCKED_AUTHORITY','UNQUALIFIED','UNKNOWN'].includes(c.readiness)||
   !['AUTHORIZED','RESTRICTED','UNAUTHORIZED','UNKNOWN'].includes(c.authority)||
   !Array.isArray(c.missing_prerequisites)||c.execution_authorized!==false)
   fail('CAPABILITY_RECORD_INVALID');
 }
 return freeze(envelope);
}
// Server-bound root/worldline; no caller-supplied lens or client authority.
// Existing authenticated route derives scope from its session and conversation.
export function createUniverseInterface({rootId,worldlineId,worldId}={}){
 if(!UUID.test(rootId||'')||!UUID.test(worldlineId||'')||typeof worldId!=='string'||!worldId.startsWith('personal:chat:'))fail('SCOPE_REQUIRED');
 const scope=freeze({continuity_root_id:rootId,worldline_id:worldlineId,world_id:worldId,
  projection:'EXISTING_AUTHENTICATED_OWNER_CONVERSATION',permission_granted_by_interface:false});
 function discover({projection}={}){
  if(projection?.cognition_context?.world_id!==worldId)fail('DISCOVERY_SCOPE_MISMATCH');
  const capabilities=projection.cognition_context.existing_capabilities||[];
  return validateUniverseEnvelope({schema:UNIVERSE_INTERFACE_VERSION,operation:'discover',lens_scope:scope,epistemic_frame:[],
   capability_manifest:capabilities.filter(c=>validRef(c.source_ref)).map(c=>freeze({
    id:c.id,source_ref:c.source_ref,registration_status:c.registration_status||null,
    readiness:'UNQUALIFIED',authority:'UNKNOWN',missing_prerequisites:['EXACT_CURRENT_CAPABILITY_QUALIFICATION','EXACT_OPERATIONAL_AUTHORITY_IF_CONSEQUENTIAL'],
    execution_authorized:false
   })),coverage:projection.cognition_context.capability_coverage,execution_authorized:false});
 }
 function observe({currentObservations=[],continuityHistory=null,reconciledOriginals=null,temporalBounds=null}={}){
  let history=continuityHistory;
  if(temporalBounds){
   if(!Array.isArray(history)||currentObservations.length||reconciledOriginals!==null)fail('HISTORICAL_VIEW_REQUIRES_SCOPED_DURABLE_HISTORY_ONLY');
   if(history.some(e=>e.continuity_root_id!==rootId||e.worldline_id!==worldlineId))fail('HISTORY_SCOPE_MISMATCH');
   const ordered=orderContinuityHistory(history);
   const rev=temporalBounds.continuity_rev??ordered.length,known=temporalBounds.known_at??null;
   if(!Number.isInteger(rev)||rev<0||rev>ordered.length||known!==null&&!time(known))fail('TEMPORAL_BOUND_INVALID');
   history=ordered.slice(0,rev).filter(e=>known===null||Date.parse(e.assertion_time)<=Date.parse(known));
   // Must be a real contiguous prefix, never remove an intermediate node.
   if(history.some((e,i)=>e.event_id!==ordered[i].event_id))fail('HISTORICAL_PREFIX_REQUIRED');
  }
  const projection=projectOwnerRealityUniverseForChat({rootId,worldlineId,worldId,continuityHistory:history,currentObservations,reconciledOriginals});
  const manifest=discover({projection});
  const entries=projection.durable_continuity.entries||[];
  const window=temporalBounds?retrieveUniverseMemory(entries,{continuityRootId:rootId,worldlineId,
   from:temporalBounds.valid_from??null,to:temporalBounds.valid_to??null,assertionTime:temporalBounds.known_at??null,limit:48}).entries:entries;
  const revisions=Array.isArray(history)?new Map(orderContinuityHistory(history).map((e,i)=>[e.event_id,i+1])):new Map();
  const frame=window.filter(e=>validRef(e.source_ref)).map(e=>freeze({
   source_ref:e.source_ref,status:e.epistemic_kind==='CONTESTED'?'CONTESTED':'PROPOSED',
   // A hash-valid event is not independent evidence of external truth.
   valid_time:time(e.effective_time)?e.effective_time:null,known_at:time(e.assertion_time)?e.assertion_time:null,
   freshness:time(e.effective_time)&&Date.parse(e.effective_time)>Date.now()?'FUTURE':'HISTORICAL',
   continuity_rev:revisions.get(e.event_id)||null,
   execution_authorized:false
  }));
  // A current source observation is not automatically a present-tense fact.
  // Only the existing independently validated final receipt adapter can
  // attest an exact original's historical settlement. Unknown freshness stays unknown.
  const present=temporalBounds?[]:currentObservations.filter(e=>validRef(e?.source_ref)&&
    typeof e.summary==='string'&&e.execution_authorized!==true&&e.installation_authorized!==true&&e.production_changed!==true).map(e=>{
    const settled=e.source_kind==='SERVICE_VERIFIED_OWNER_SCOPED_EXISTING_FINAL_RECEIPT_LEDGER'&&
     e.epistemic_status==='INDEPENDENT_ORIGINAL_JOB_SETTLEMENT_VERIFIED'&&e.original_job_completed===true&&
     UUID.test(e.independent_settlement_event_id||'')&&e.source_ref==='supabase:genuine_independent_final_receipts_v1:'+e.independent_settlement_event_id&&time(e.assertion_time);
    const known=time(e.assertion_time)?e.assertion_time:null;
    return freeze({source_ref:e.source_ref,status:settled?'ATTESTED':e.epistemic_status==='CONTESTED'?'CONTESTED':'PROPOSED',
     independent_receipt_ref:settled?e.source_ref:null,
     // Attestation establishes what was known, not necessarily when it happened.
     valid_time:time(e.effective_time)?e.effective_time:null,known_at:known,
     freshness:settled?'HISTORICAL':'UNKNOWN',continuity_rev:null,execution_authorized:false});
  });
  const envelope=validateUniverseEnvelope({schema:UNIVERSE_INTERFACE_VERSION,operation:'observe',lens_scope:scope,
   epistemic_frame:[...frame,...present],capability_manifest:temporalBounds?[]:manifest.capability_manifest,
   coverage:temporalBounds?'BOUNDED_HISTORICAL_CONTINUITY_ONLY':manifest.coverage,execution_authorized:false});
  // Historical queries return only the selected durable envelope, not the
  // current live projection or current knowledge summary.
  if(temporalBounds)return envelope;
  return freeze({...projection,universe_envelope:envelope,cognition_context:freeze({...projection.cognition_context,universe_envelope:envelope})});
 }
 const contribute=({message,answer,requestId,sourceRef,expectedAnswerHash=null,replayed=false,originSignal=null})=>
  inspectFinalChatSignal({message,answer,requestId,sourceRef,expectedAnswerHash,replayed,originSignal});
 async function reconcile(args){
  if(args?.scopedRoot!==worldId||!args.finalSignal)fail('RECONCILIATION_SCOPE_REQUIRED');
  assertFinalChatSignal({receipt:args.finalSignal,message:args.userText,answer:args.answer,requestId:args.requestId,sourceRef:args.sourceRef});
  return recordPublishedConversationSignalLineage(args);
 }
 return freeze({observe,discover,contribute,reconcile,
  projectAuthenticatedChatMemory:args=>projectAuthenticatedChatMemory({...args,rootId,worldlineId})});
}
// One logical entry point, with operation-specific scope and proof checks.
// Conversation, owner projections and signed operational adapters are not
// separate sources of intelligence or authority. Each delegates to its
// existing authenticated projector or signed claim boundary. Never send
// this server-side object to a model or client, and never treat it as a grant.
// A bounded employee context is derived from the existing authenticated owner
// time readback. Never pass another employee's work, a whole owner's memory,
// authority receipts or unverified learning to a role-specific model.
async function readOwnerCustomerMission({ownerId,db,env=process.env,fetchImpl=fetch}={}){
 const readback=await readScopedOwnerMissionEvidence({ownerId,db,env,fetchImpl});
 return projectScopedOwnerMission({ownerId,readback});
}
function projectEmployeeSourceExperience({ownerId,sourceRef,time:ownerTime}={}){
 const absent=()=>freeze({status:'SOURCE_EXPERIENCE_UNAVAILABLE',verified_source_experiences:freeze([]),
  current_source_knowledge_gap:null,
  execution_authorized:false,capability_improvement_measured:false});
 if(!UUID.test(ownerId||'')||!validRef(sourceRef)||
  ownerTime?.status!=='REALITY_OWNER_TIME_HORIZON_READ_ONLY'||ownerTime.owner_id!==ownerId||
  ownerTime.owner_scope_verified!==true||ownerTime.read_only!==true||
  ownerTime.approved_new_work_by_read!==false||ownerTime.shift_started_by_read!==false)return absent();
 const scoped=projectGuardedUniverseExperience({ownerId,sourceRef,
  feedback:ownerTime.final_loop_universe_feedback,guard:ownerTime.final_loop_shared_continuity_guard});
 if(scoped.status!=='GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY')return absent();
 // The owner-time readback already validated the current continuity head.
 // Missing independent outcome is a bounded knowledge gap, not a failed
 // test, a supersession assertion, or permission to repeat completed work.
 const g=ownerTime.final_loop_shared_continuity_guard;
 const exact=g.handoffs.filter(h=>h.source_ref===sourceRef);
 const h=exact.length===1?exact[0]:null;
 const gap=h?.continuity_identity_verified===true&&h.qualifier_digest_verified===true&&
  h.independent_original_outcome_verified===false&&h.universe_return_verified===false&&
  h.execution_authorized===false&&/^work:[a-f0-9]{32}$/.test(h.original_work_id||'')?freeze({
   status:'CURRENT_SOURCE_INDEPENDENT_OUTCOME_UNRESOLVED',source_ref:sourceRef,
   original_work_id:h.original_work_id,continuity_head_sha256:g.continuity_head_sha256,
   continuity_observation_sha256:g.observation_sha256,
   epistemic_standing:'OPEN_GAP',verified_failure:false,execution_authorized:false,
   replay_authorized:false
  }):null;
 return freeze({status:'SOURCE_SCOPED_UNIVERSE_EXPERIENCE_READ_ONLY',verified_source_experiences:scoped.verified_experiences,
  current_source_knowledge_gap:gap,execution_authorized:false,capability_improvement_measured:false});
}
// One owner-scoped PPF view for discovery and signed Final Loop diagnosis.
// Only the already validated incident supplies the original and proof gates.
// A newer head is drift to reconcile, never history for a different claim.
// Owner-level operational context is advisory, never source-level proof.
 // Do not expose it to a signed incident claim whose evidence scope is narrower.
function projectOwnerInquiryIntelligence(ownerId,time){
 if(time?.ok!==true||time.status!=='REALITY_OWNER_TIME_HORIZON_READ_ONLY'||
  time.owner_id!==ownerId||time.owner_scope_verified!==true||time.read_only!==true||
  time.approved_new_work_by_read!==false||time.shift_started_by_read!==false||
  time.deployment_changed_by_read!==false||time.billing_changed_by_read!==false||
  time.new_jobs_created_by_read!==0||time.verified_cash_savings_usd!==null)
  return null;
 const count=(r,k)=>Number.isSafeInteger(r?.[k])&&r[k]>=0?r[k]:null;
 const now=Date.now(),future=time.future;
 let admission=null;
 try{
  const a=validateUniverseAdmissionInventory(time.universe_admission_inventory,{ownerId});
  if(a.observed_at_ms<=now+1000&&now-a.observed_at_ms<=60_000)
   admission=freeze({
    status:'OBSERVED_QUALIFICATION_RECORDS_NOT_JOBS',
    observed_at_ms:a.observed_at_ms,
    unlinked_nonterminal_count:a.unlinked_nonterminal_count,
    current_independent_source_review_count:a.current_independent_source_review_count,
    exact_business_warrant_gap_count:a.exact_business_warrant_gap_count,
    linked_independent_settlement_count:a.linked_independent_settlement_count
   });
 }catch{/* Unavailable evidence is not a zero backlog. */}
 const checked=Date.parse(future?.source_checked_at||'');
 const fresh=future?.status==='OWNER_DISCOVERY_OBSERVATIONS_VERIFIED'&&
  future.snapshot_stale===false&&future.observations_are_not_authorized_work===true&&
  future.qualified_executable_jobs===0&&Number.isFinite(checked)&&
  checked<=now+5*60_000&&now-checked<=12*60*60_000;
 const discovery=fresh?freeze({
  status:'OBSERVED_DISCOVERY_COUNTS_NOT_EXECUTION_PROOF',
  source_checked_at:future.source_checked_at,
  review_observations_needing_current_proof:count(future,'review_observations_needing_current_proof'),
  historical_observations_needing_refresh:count(future,'historical_observations_needing_refresh'),
  settled_observations_not_to_replay:count(future,'settled_observations_not_to_replay')
 }):null;
 return freeze({
  scope:'OWNER_AGGREGATE_ADVISORY_ONLY',
  qualification:admission,discovery,
  aggregates_do_not_establish_claimed_source_state:true,
  execution_authorized:false,original_job_completed:false
 });
}
function projectTemporalInquiry({ownerId,sourceRef,time,incident,recurrence,sourceVerified,sourceReadback,priorSourceReadback,priorBasisId,customerMission,discoveryEvidenceSha256,discoveryPriorObservation}={}){
 const e=incident?.source_evidence;
 if(!UUID.test(ownerId||'')||(!incident&&!validRef(sourceRef))||
  (incident&&(!e||incident.status!=='SIGNED_SHIFT_CONTINUITY_INVESTIGATION_CLAIMED'||
   incident.kind!=='SIGNED_FINAL_LOOP_CONTINUITY_BLOCKED'||incident.owner_id!==ownerId||e.owner_id!==ownerId||
   !UUID.test(incident.shift_id||'')||incident.shift_id!==e.shift_id||
   !UUID.test(incident.incident_id||'')||!UUID.test(incident.lease_id||'')||
   !/^sha256:[a-f0-9]{64}$/.test(incident.evidence_sha256||'')||
   !/^work:[a-f0-9]{32}$/.test(e.original_work_id||'')||
   incident.model_inquiry_authorized!==true||incident.execution_authorized!==false||
   incident.installation_authorized!==false||incident.production_changed!==false||
   (e.source_ref&&e.source_ref!==sourceRef))))
  fail('TEMPORAL_INQUIRY_SCOPE_MISMATCH');
 const feedback=time?.final_loop_universe_feedback;
 const sameScope=!incident||!!feedback&&feedback.shift_id===incident.shift_id&&
  feedback.continuity_root_id===e.continuity_root_id;
 let experience=projectEmployeeSourceExperience({ownerId,sourceRef,time:sameScope?time:null});
 const available=experience.status==='SOURCE_SCOPED_UNIVERSE_EXPERIENCE_READ_ONLY';
 const drift=!!incident&&available&&feedback.continuity_head_sha256!==e.continuity_head_sha256;
 if(drift)experience=projectEmployeeSourceExperience({ownerId,sourceRef});
 const gap=experience.current_source_knowledge_gap;
 const differentOriginal=!!(incident&&gap&&gap.original_work_id!==e.original_work_id);
 if(differentOriginal)experience=freeze({...experience,current_source_knowledge_gap:null});
 const history=experience.verified_source_experiences;
 const settled=!!incident&&history.some(x=>x.original_work_id===e.original_work_id);
 const uncertain=e?.worker_outcome==='OUTCOME_UNKNOWN'||e?.provider_state==='RESERVED_OUTCOME_UNRESOLVED'||
  e?.blocker_code==='FINAL_LOOP_UNRESOLVED_INVOCATION_INVESTIGATION_REQUIRED';
 const constraint=uncertain?'RECONCILE_EFFECT_WITHOUT_REPLAY':settled?'RECONCILE_SETTLED_ORIGINAL':
  drift||differentOriginal?'RECONCILE_CONTINUITY_IDENTITY':null;
 const failures=incident&&recurrence?.status==='SIGNED_INCIDENT_FAILURE_RECURRENCE_PROJECTED'&&
  recurrence.incident_id===incident.incident_id&&
  recurrence.evidence_sha256===incident.evidence_sha256?recurrence.observed_failures:null;
 const mission=customerMission?.status==='OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY'&&
  customerMission.owner_id===ownerId&&customerMission.execution_authorized===false&&
  customerMission.goal_mutation_authorized===false&&customerMission.mission?.user_confirmed===true?
  customerMission.mission:null;
 const gates=[...new Set((Array.isArray(e?.unresolved_proof_gates)?e.unresolved_proof_gates:[])
  .filter(x=>typeof x==='string'&&/^[A-Z][A-Z0-9_]{2,95}$/.test(x)))].sort().slice(0,8);
 // The existing owner discovery path isn't a signed incident. Its basis
 // is the exact claimed discovery observation, not a borrowed shift.
 const discovery=!incident&&sourceVerified===true&&
  /^sha256:[a-f0-9]{64}$/.test(discoveryEvidenceSha256||'');
 const operational=incident||discovery?projectOperationalInquiryHorizon({
  binding:incident?incident.evidence_sha256:discoveryEvidenceSha256,
  scope:incident?[ownerId,incident.shift_id,incident.incident_id,incident.lease_id]:[ownerId,'owner-source-discovery'],
  sourceRef,sourceReadback,mission:discovery&&mission?freeze({title:mission.title,
   goal_transition_receipt_id:mission.goal_transition_receipt_id}):mission,constraint,proofGates:gates,
  guardedHistory:history,scopedDiscovery:discovery,
  priorSourceReadback:discovery?discoveryPriorObservation:null
 }):null;
 // Both observations came through the exact read-only source reader for
 // this signed incident. The prior observation survives as evidence of what
 // was known, not evidence that its derived decision is still appropriate.
 const priorObserved=priorSourceReadback?.status==='CURRENT_SOURCE_READBACK_VERIFIED'
  &&priorSourceReadback.source_ref===sourceRef
  &&/^sha256:[a-f0-9]{64}$/.test(priorSourceReadback.provider_proof_sha256||'')
  &&Number.isFinite(Date.parse(priorSourceReadback.provider_checked_at||''));
 const sourceChanged=!!(incident&&!constraint&&sourceVerified===true&&priorObserved
  &&operational?.present?.source?.status==='CURRENT_SOURCE_READBACK_VERIFIED'
  &&/^sha256:[a-f0-9]{64}$/.test(priorBasisId||'')&&priorBasisId!==operational.basis_id
  &&Date.parse(sourceReadback.provider_checked_at)>=Date.parse(priorSourceReadback.provider_checked_at)
  &&(priorSourceReadback.provider_proof_sha256!==sourceReadback.provider_proof_sha256||
    (priorSourceReadback.source_head_sha??null)!==(sourceReadback.source_head_sha??null)));
 let reassessment=null;
 if(sourceChanged){
  // Translate the two observed versions into the existing decision-memory
  // view. This projection is read-only; the signed incident still owns the
  // receipt, and neither checked_at asserts when the provider changed.
  const scope={continuityRootId:e.continuity_root_id??incident.shift_id,worldlineId:incident.incident_id};
  const checkedAt=sourceReadback.provider_checked_at;
  const prior=createBitemporalLedgerEntry({...scope,entryId:priorBasisId,eventKind:'OBSERVATION',
   sourceRef,effectiveTime:priorSourceReadback.provider_checked_at,assertionTime:priorSourceReadback.provider_checked_at,
   payload:{source_proof_sha256:priorSourceReadback.provider_proof_sha256,observation_only:true},
   evidenceReferences:[priorSourceReadback.provider_proof_sha256]});
  const correction=createLedgerCorrection({correctionEntryId:operational.basis_id,originalEntry:prior,
   correctionPayload:{source_proof_sha256:sourceReadback.provider_proof_sha256,observation_only:true},
   effectiveTime:checkedAt,assertionTime:checkedAt,evidenceReferences:[sourceReadback.provider_proof_sha256],
   metadata:{decision_effect:'SUPERSEDED_FROM_EFFECTIVE_TIME'}});
  const decision=retrieveUniverseMemory([prior,correction],{...scope,assertionTime:checkedAt,
   effectiveAt:checkedAt,view:'CURRENT_DECISION'});
  reassessment=decision.decision_reassessment.find(row=>row.entry_id===priorBasisId)??null;
 }
 const revision=reassessment?freeze({
  status:'PRIOR_SOURCE_BASIS_NO_LONGER_CURRENT', decision_memory_effect:reassessment.reason,
  prior_basis_id:priorBasisId,current_basis_id:operational.basis_id,
  prior_observed_at:priorSourceReadback.provider_checked_at??null,
  current_observed_at:sourceReadback.provider_checked_at??null,
  prior_source_proof_sha256:priorSourceReadback.provider_proof_sha256,
  current_source_proof_sha256:sourceReadback.provider_proof_sha256,
  prior_source_head_sha:priorSourceReadback.source_head_sha??null,
  current_source_head_sha:sourceReadback.source_head_sha??null,
  effective_change_time_verified:false,prior_historical_truth_disproved:false,
  reconsider_source_dependent_conclusions:true,
  unrelated_evidence_invalidated:false,execution_authorized:false
 }):null;
 const transfer=incident?.diagnostic_only===true&&!constraint&&revision&&
  operational?.present?.source?.status==='CURRENT_SOURCE_READBACK_VERIFIED'?
  selectVerifiedRecoveryEvidence(projectVerifiedRecoveryTransfer({readback:incident.verified_learning_input,
   scope:{...e,incident_id:incident.incident_id,source_ref:sourceRef},
   observedAt:sourceReadback.provider_checked_at,currentProof:sourceReadback.provider_proof_sha256,
   currentHead:sourceReadback.source_head_sha,requireSignedCaseSpec:true}),revision):freeze([]);
 const targets=[];
 // Bind each model reference to this observation, not a reusable list index.
 const add=(dimension,subject,anchor)=>{
  const id=createHash('sha256').update(JSON.stringify([ownerId,sourceRef,incident?.shift_id,
   incident?.incident_id,incident?.lease_id,incident?.evidence_sha256,dimension,subject,anchor]))
   .digest('hex').slice(0,20);
  targets.push(freeze({id,dimension,subject,anchor}));
 };
 if(constraint)add('PRESENT',constraint,incident.evidence_sha256);
 else{
  for(const row of failures??[])add('PAST',row.failure_reason,row.fingerprint_sha256);
  for(const row of history)add('PAST','SETTLED_DO_NOT_REPLAY',row.parent_settlement_receipt_id);
  if(experience.current_source_knowledge_gap)add('PRESENT',gap.status,gap.continuity_observation_sha256);
  for(const gate of gates)
   add('PRESENT',gate,incident.evidence_sha256);
  add('PRESENT',sourceVerified?'CURRENT_SOURCE_RELEVANCE':'CURRENT_SOURCE_EVIDENCE_MISSING',incident?.evidence_sha256??sourceRef);
  if(revision)add('PRESENT','REASSESS_SOURCE_DEPENDENT_CONCLUSIONS',revision.current_basis_id);
  for(const candidate of transfer)add('PAST','TEST_HISTORICAL_RELATION_ON_CURRENT_EVIDENCE',candidate.candidate_id);
  add('FUTURE','INDEPENDENT_OUTCOME_REQUIRED',operational?.basis_id??e?.original_work_id??sourceRef);
 }
 return freeze({experience,inquiry:freeze({
  past:freeze({verified_settlements:available&&!drift?history.length:null,
   // A signed incident sees only its exact source experience, not the
   // owner's broader conversation or work history.
   ...(available&&!drift?{scoped_verified_outcomes:freeze(history.slice(0,4).map(row=>freeze({
    outcome_ref:row.source_outcome_event_id,receipt_ref:row.parent_settlement_receipt_id,
    known_at:row.known_at,scope:'THIS_ORIGINAL_SOURCE_ONLY',
    frozen_effect_comparison:row.operational_signal_integrity?.verified_original_acceptance?.frozen_effect_comparison?.status??null,
    settlement_prevents_replay:true,current_applicability_verified:false,
    subsequent_qualification_application_verified:row.next_qualification_application_verified===true
   })))}:{}),
   observed_failure_kinds:failures?.length??null,root_cause_verified:false,
   ...(transfer.length?{verified_recovery_analogies:transfer}:{})}),
  present:freeze({original_work_id:e?.original_work_id??null,source_observed:sourceVerified===true,
   continuity_head_changed:available&&incident?drift:null,constraint,
   ...(operational?{...operational.present,...(discovery&&mission?{objective:freeze({title:mission.title})}:{})}:{}),
   ...(revision?{knowledge_revision:revision}:{})}),
  future:freeze({independent_proof_required:true,prediction_verified:false,
   ...(operational?{conditional_consequence:operational.future,basis_id:operational.basis_id}:{}),
   ...(operational?.course_comparison?{course_comparison:operational.course_comparison}:{})}),
  ...(!incident?{owner_intelligence:projectOwnerInquiryIntelligence(ownerId,time)}:{}),
  targets:freeze(targets),candidate_limit:incident?3:6,
  execution_authorized:false,replay_authorized:false
 })});
}
// Reuse the existing outcome/experience projection and executive intelligence.
 // Both the owner and signed worker receive one result from the same evidence.
 // No independent provider call, storage, dispatch or authority is introduced.
function projectFinalLoopOperationalIntelligence({canonicalView,parentOutcomes,
 recoveryGuidance=null,sharedContinuityGuard=null,customerMission=null}={}){
 const projected=projectFinalLoopUniverseFeedback({canonicalView,parentOutcomes,
  recoveryGuidance,sharedContinuityGuard});
 // Position is emitted by the same Guard, not inferred from model output,
 // current worker status, or a queue acknowledgement.
 const feedback=projected.status==='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'&&
  projected.shared_continuity_guard_crosschecked===true&&Array.isArray(sharedContinuityGuard?.operational_positions)?
   freeze({...projected,verified_operational_positions:sharedContinuityGuard.operational_positions}):projected;
 const executive=feedback.status==='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'&&
  feedback.shared_continuity_guard_crosschecked===true?
  projectRealityFinalLoopExecutiveBrief({timeHorizon:canonicalView.time_horizon,
   sharedContinuityGuard,universeFeedback:feedback,customerMission}):null;
 return freeze({feedback,executive});
}
// Read the current post-action projection on the same signed worldline.
// An acknowledged checkpoint invalidates the prior head until the next
// signed wake. Neither path can publish authority or dispatch anything.
async function readSignedPostActionUniverseFeedback({
 db,ingress,readCurrentContinuity,checkpoint=null,env=process.env,call=shiftRpc,fetchImpl=fetch
}={}){
 const held=status=>freeze({feedback:{status,read_only:true,universe_readback_verified:false,
  execution_authorized:false,original_job_completed:false},executive:null});
 if(env.VERCEL_ENV!=='preview'||env.REALITY_FINAL_LOOP_UNIVERSE_FEEDBACK_ENABLED!=='true')
  return held('FINAL_LOOP_UNIVERSE_FEEDBACK_NOT_ENABLED');
 if(checkpoint?.evidence_checkpoint_acknowledged===true)
  return held('FINAL_LOOP_UNIVERSE_CHECKPOINT_REBOUND_NEXT_WAKE_REQUIRED');
 const unavailable=()=>held('FINAL_LOOP_UNIVERSE_OUTCOME_READBACK_UNAVAILABLE');
 if(typeof readCurrentContinuity!=='function'||
  ingress?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  ingress.execution_authorized!==false)return unavailable();
 try{
  const current=await readCurrentContinuity();
  const g=current?.shared_continuity_guard;
  if(g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
   current.owner_id!==ingress.owner_id||current.shift_id!==ingress.shift_id||
   g.owner_id!==ingress.owner_id||g.shift_id!==ingress.shift_id||
   g.continuity_root_id!==ingress.continuity_root_id||!Number.isSafeInteger(g.revision)||
   g.revision<ingress.revision||g.revision!==current.revision||
   g.continuity_head_sha256!==current.continuity_head_sha256||
   (g.revision===ingress.revision&&g.continuity_head_sha256!==ingress.continuity_head_sha256)||
   g.read_only!==true||g.execution_authorized!==false)return unavailable();
  const parentOutcomes=await call(db,'reality_read_owner_final_loop_parent_outcomes_v1',{
   p_owner_id:g.owner_id,p_shift_id:g.shift_id},{fetchImpl,timeoutMs:6000});
  return projectFinalLoopOperationalIntelligence({canonicalView:current,parentOutcomes,sharedContinuityGuard:g});
 }catch{return unavailable();}
}
// Report acceptance only from the existing independent post-action return,
// never from worker completion alone. This read cannot advance a shift.
async function readExistingMaintenanceCaseCiRoute({
 db,ownerId,shiftId,contractProposal,resumeTrigger,call=shiftRpc,fetchImpl=fetch
}={}){
 const scope=contractProposal?.contract_candidate??contractProposal?.terminal_requalification;
 const args={contractProposal,resumeTrigger};
 if(!UUID.test(ownerId||'')||!UUID.test(shiftId||'')||scope?.owner_id!==ownerId||scope?.shift_id!==shiftId||
  contractProposal.read_only!==true)
  return routeExistingSignedCaseCiForRecovery(args);
 let maintenanceLedger;
 try{maintenanceLedger=await call(db,'reality_read_owner_internal_maintenance_v1',{p_owner_id:ownerId},{timeoutMs:5000,fetchImpl});}
 catch{return routeExistingSignedCaseCiForRecovery(args);}
 return routeExistingSignedCaseCiForRecovery({...args,maintenanceLedger});
}
async function readSignedWholeCycleVerdict({
 db,readGraph,ingress,continuityReturn,universeFeedback,verifiedContinuation=null,parentReturn=null,
 env=process.env,call=shiftRpc,fetchImpl=fetch
}={}){
 const unverified=()=>evaluateRealityWholeCycleAcceptance();
 const g=continuityReturn?.shared_continuity_guard;
 if(env.VERCEL_ENV!=='preview'||typeof readGraph!=='function'||
  g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||g.read_only!==true||
  g.execution_authorized!==false||g.original_job_completed!==false||
  !UUID.test(g.owner_id||'')||!UUID.test(g.shift_id||'')||
  universeFeedback?.status!=='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'||
  universeFeedback.read_only!==true||universeFeedback.execution_authorized!==false||
  universeFeedback.owner_id!==g.owner_id||universeFeedback.shift_id!==g.shift_id||
  universeFeedback.revision!==g.revision||universeFeedback.continuity_head_sha256!==g.continuity_head_sha256)
  return unverified();
 try{
  const graph=await readGraph();
  if(graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==g.owner_id||graph.shift_id!==g.shift_id||
   graph.installation_authorized!==false||graph.production_changed!==false)return unverified();
  const ownerPackets=await call(db,'reality_read_owner_final_loop_child_approvals_v1',{
   p_owner_id:g.owner_id,p_shift_id:g.shift_id},{fetchImpl,timeoutMs:5000});
  // This evaluator is not given a self-certified recovery effect. It can
  // only use verified handoffs and the independent return/continuation.
  const recovery={original_job_completed:false,recovery_verified:false,owner_approval_granted:false};
  const verdict=evaluateRealityWholeCycleAcceptance({graph,ingress,continuityReturn,ownerPackets,
   universeFeedback,verifiedContinuation,parentReturn,recovery});
  // The existing recovery projector can report a candidate from fresh
  // classified source/approval snapshots; this read never claims it.
  if(!g.handoffs?.some(h=>h.unresolved_proof_gates?.includes('CASE_SPECIFIC_FROZEN_RED_NOT_VERIFIED')))return verdict;
  let candidate=null,signedRecovery=null,existingCaseCi=null,blockerLiveness=null;
  try{
   const args={p_shift_id:g.shift_id},opts={fetchImpl,timeoutMs:5000};
   const [staged,preflight]=await Promise.all([
    call(db,'reality_read_final_loop_pr_source_plans_v1',args,opts),
    call(db,'reality_read_final_loop_child_approval_preflight_v1',args,opts)
   ]);
   const stagedRoutes=classifySignedFinalLoopStagedPlanActions({graph,staged,preflight,continuity:continuityReturn});
   candidate=projectRecoveryContractFromFinalLoop({graph,continuityReturn,stagedRoutes,ownerPackets});
   // Shared Continuity observes the existing recovery contract only. Its
   // isolated freeze adapter cannot be activated by a review or verdict.
   signedRecovery=await advanceOneSignedProofRecovery({db,env,graph,continuityReturn,stagedRoutes,ownerPackets,
    observationOnly:true,call});
   // A terminal route must be supplied by an exact claimed event. Never
   // synthesize that warrant from a post-action status projection.
   if(candidate?.contract_candidate?.continuity_root_id===g.continuity_root_id){
    const route=await readExistingMaintenanceCaseCiRoute({db,ownerId:g.owner_id,shiftId:g.shift_id,
     contractProposal:candidate,call,fetchImpl});
    // Classify against the original evidence envelope, before it is reduced
    // to a read-only display. This is direction, not a signed dispatch.
    blockerLiveness=classifyFinalLoopBlockerLiveness({
     contractProposal:candidate,existingCiRoute:route,signedRecovery});
    existingCaseCi=freeze({status:route.status,next_governed_action:route.next_governed_action,
     read_only:true,claim_created:false,handler_invoked:false,execution_authorized:false});
   }
  }catch{return verdict;}
  return freeze({...verdict,proof_carrying_recovery:candidate,signed_proof_recovery:signedRecovery,existing_case_ci_recovery:existingCaseCi,blocker_liveness:blockerLiveness});
 }catch{return unverified();}
}
 // Distribute only the already authenticated owner/shift feedback. When a
 // current shared guard is required, match the actual root/head/revision,
 // not just the presence of a status label.
function projectOwnerScopedFinalLoopObservations({ownerId,shiftId,time:ownerTime,
 requireSharedGuard=false}={}){
 const f=ownerTime?.final_loop_universe_feedback;
 const g=ownerTime?.final_loop_shared_continuity_guard;
 if(!UUID.test(ownerId||'')||!UUID.test(shiftId||'')||
  ownerTime?.status!=='REALITY_OWNER_TIME_HORIZON_READ_ONLY'||
  ownerTime.owner_id!==ownerId||ownerTime.owner_scope_verified!==true||
  ownerTime.read_only!==true||ownerTime.approved_new_work_by_read!==false||
  f?.status!=='FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY'||
  f.owner_id!==ownerId||f.shift_id!==shiftId||
  f.read_only!==true||f.execution_authorized!==false||
  f.original_job_completed!==false||f.future_is_not_execution_authority!==true||
  !Array.isArray(f.observations)||f.observations.length>24||
  f.observations.some(x=>x?.execution_authorized!==false||
   x.installation_authorized!==false||x.production_changed!==false||
   !['CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
     'CANONICAL_SIGNED_FINAL_LOOP_UNFINISHED_READBACK'].includes(x.source_kind)))
  return freeze([]);
 if((requireSharedGuard||f.shared_continuity_guard_crosschecked===true)&&
  (f.shared_continuity_guard_crosschecked!==true||
   g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
   g.owner_id!==ownerId||g.shift_id!==shiftId||
   g.continuity_root_id!==f.continuity_root_id||
   g.continuity_head_sha256!==f.continuity_head_sha256||g.revision!==f.revision||
   g.read_only!==true||g.execution_authorized!==false||
   g.original_job_completed!==false||g.transition_committed!==false))
  return freeze([]);
 // Do not copy a supplied reflection. Reproject it on the same current
 // guard and exact independent outcome before giving it to Chat cognition.
 const scoped=projectGuardedUniverseExperience({ownerId,feedback:f,guard:g});
 return freeze(f.observations.map(e=>{
  const experience=scoped.verified_experiences.find(x=>x.source_ref===e.source_ref&&
   x.original_work_id===e.original_work_id&&x.source_outcome_event_id===e.settlement_outcome_event_id&&
   x.parent_settlement_receipt_id===e.settlement_receipt_id);
  const {verified_original_acceptance:untrusted,...observation}=e;
  const reflection=experience?.operational_signal_integrity?.verified_original_acceptance;
  return freeze({...observation,...(reflection?{verified_original_acceptance:reflection}:{})});
 }));
}
// Active owner intent is a view of the existing authenticated goal ledger,
// not model inference, an additional goal store, or execution authority.
function projectConversationGoalContext({continuityHistory,continuityRootId,worldId,principalId}={}){
 const unavailable=freeze({status:'AUTHORITATIVE_CONVERSATION_GOAL_UNAVAILABLE',
  assistant_can_mutate_goals:false,external_execution_authorized:false});
 if(!Array.isArray(continuityHistory))return unavailable;
 try{
  const state=projectAuthoritativeUserGoals({continuityHistory,continuityRootId,worldId,principalId});
  const active=state.active_goal;
  return freeze({status:state.status,revision:state.transition_count,
   active_goal:active?freeze({goal_id:active.goal_id,title:active.title,
    source_user_message_ref:active.source_user_message_ref,parent_id:active.parent_id,
    last_transition_receipt_id:active.last_transition_receipt_id,user_confirmed:true}):null,
   assistant_can_mutate_goals:false,external_execution_authorized:false});
 }catch{return unavailable;}
}
// Reuse existing goal discovery, not another goal ledger or classifier.
// Only the authenticated Chat adapter supplies saved turns. Missing semantic
// reviews remain unknown: a first utterance is not an established goal.
function projectConversationGoalEvidence({continuityHistory,continuityRootId,worldId,principalId,
 currentUserMessage,currentUserSourceRef,verifiedConversationTurns=[],conversationHistoryMayBeIncomplete=false}={}){
 const unavailable=freeze({status:'PROVISIONAL_GOAL_EVIDENCE_UNAVAILABLE',working_goal:null,
  assistant_can_mutate_goals:false,external_execution_authorized:false});
 const source=/^supabase:reality_chat_messages:[0-9a-f-]{36}$/i;
 if(!UUID.test(continuityRootId||'')||!UUID.test(principalId||'')||
  typeof worldId!=='string'||!worldId.startsWith('personal:chat:')||
  !source.test(currentUserSourceRef||'')||!Array.isArray(verifiedConversationTurns)||
  verifiedConversationTurns.length>240||verifiedConversationTurns.some(x=>!source.test(x?.source_ref||'')))
  return unavailable;
 try{
  const durable=Array.isArray(continuityHistory);
  if(durable&&continuityHistory.some(e=>e?.continuity_root_id!==continuityRootId))return unavailable;
  const prior=durable?recoverPriorUserGoalState({continuityHistory,continuityRootId,worldId}):null;
  const evidence=buildUserGoalContinuityState({continuityRootId,worldId,verifiedConversationTurns,
   currentUserMessage,currentUserSourceRef,priorState:prior,
   conversationHistoryMayBeIncomplete:conversationHistoryMayBeIncomplete||!durable});
  const authoritative=projectConversationGoalContext({continuityHistory,continuityRootId,worldId,principalId});
  const lifecycle=durable?projectProvisionalGoalLifecycle({continuityHistory,continuityRootId,worldId,goalState:evidence}):null;
  const permittedWorkingCandidate=authoritative.status==='NO_EXPLICIT_USER_GOAL_COMMAND_RECORDED'&&
   lifecycle?.applied_provisional_transitions>0;
  return freeze({status:'SOURCE_LINKED_PROVISIONAL_GOAL_EVIDENCE_NOT_USER_CONFIRMED',
   authoritative_goal_status:authoritative.status,
   source_history_truncated:evidence.source_history_truncated,
   user_goal_evidence:evidence.user_goal_evidence,
   current_user_evidence_id:evidence.current_user_evidence_id,
   working_goal:permittedWorkingCandidate?projectGoalStateContract({lifecycle,goalEvidence:evidence,worldId}):null,
   lifecycle_review_available:Boolean(lifecycle?.applied_provisional_transitions>0),
   current_user_direction_takes_precedence:true,
   confirmed_goal_or_explicit_pause_cannot_be_overridden:true,
   semantic_goal_discovery_independently_verified:false,
   assistant_can_mutate_goals:false,external_execution_authorized:false});
 }catch{return unavailable;}
}
// One source-derived conversational context. The existing readers own
// authentication, source proof and availability; this projection owns
// distribution, not dispatch. Restore context formerly duplicated by Chat.
function projectOwnerConversationContext({projection,conversationGoal,shift,handoff,
 selfVisibilityObservations=[],ownerTime=null,finalLoopObservations=[],mission=null,
 incidents=null,weeklyWorkload=null,originalWork=null,reconciledOriginals=null,
 weeklyQueue=null,savedWorkEvidence=null,sourceStatus,unavailableSources=[]}={}){
 const observations=projection?.observations||[];
 const verifiedOwnerReceipt=observations.some(x=>
  x.event_kind==='owner_independent_original_job_final_receipt'&&
  x.original_job_completed===true&&x.production_changed===false);
 const activeShift=shift?.owner_shift_authorization_recorded===true&&
  shift.shift_start_command_already_satisfied===true&&UUID.test(shift.active_owner_shift_id||'')?shift:null;
 return freeze({
  source_status:sourceStatus,unavailable_sources:unavailableSources,
  canonical_continuity_is_universe_source:true,
  saved_request_evidence:savedWorkEvidence,
  universe_cognitive_state:projection?.cognition_context||null,
  authoritative_conversation_goal:conversationGoal,
  currently_authorized_shift:activeShift,current_authenticated_work_handoff:handoff,
  owner_completed_work_context_status:verifiedOwnerReceipt?
   'OWNER_SCOPED_INDEPENDENT_RECEIPT_CONTEXT_AVAILABLE':'NO_INDEPENDENT_OWNER_RECEIPT_AVAILABLE_THIS_TURN',
  owner_weekly_workload_gap:weeklyWorkload??{status:'OWNER_WEEKLY_SOURCE_ALLOCATION_UNAVAILABLE_NOT_ZERO_WORK'},
  owner_original_work_current_state:originalWork?{
   source:'AUTHENTICATED_OWNER_SCOPED_DATABASE_READBACK',
   existing_authorized_shift_id:originalWork.current_shift_id,
   unfinished_originals:reconciledOriginals?.effectively_unsettled_original_count??originalWork.observed_unfinished_count,
   jobs:reconciledOriginals?.jobs??originalWork.jobs,
   cross_ledger_disagreements:reconciledOriginals?.source_projection_disagreements||[],
   no_new_authorization_granted:true
  }:{status:'READBACK_UNAVAILABLE_DO_NOT_CLAIM_ZERO_UNFINISHED'},
  owner_weekly_employee_queue_state:weeklyQueue?{
   source:'AUTHENTICATED_OWNER_SCOPED_FROZEN_WEEKLY_QUEUE',
   shift_id:weeklyQueue.shift_id||null,candidate_count:weeklyQueue.source_candidate_count??null,
   candidates:weeklyQueue.source_candidates||[],qualification_needed:true,work_authorized_by_read:false
  }:{status:'WEEKLY_QUEUE_READBACK_UNAVAILABLE_DO_NOT_CLAIM_NO_WORK'},
  durable_universe_history_status:projection?.durable_continuity?.verified_history_event_count==null?
   'UNAVAILABLE_NOT_ABSENCE':projection.durable_continuity.status,
  current_operational_self_visibility:selfVisibilityObservations.filter(x=>x.event_kind==='reality_current_verified_operational_self_visibility').slice(0,12).map(x=>x.current_operational_facts),
  current_operational_receipts_take_precedence_over_legacy_audit_or_prior_conversation:true,
  temporal_intelligence:ownerTime?{past:ownerTime.past,present:ownerTime.present,future:ownerTime.future,
   detail_status:ownerTime.detail_status||'OPTIONAL_DETAIL_READ_COMPLETED',
   final_loop:ownerTime.final_loop_owner,ceo:ownerTime.final_loop_owner?.executive||null,
   recovery:ownerTime.final_loop_recovery_guidance,engineering:ownerTime.final_loop_governed_engineering,
   universe_feedback:finalLoopObservations.length?ownerTime.final_loop_universe_feedback:{status:'UNAVAILABLE_OR_UNVERIFIED'},
   expected_outcomes_are_not_verified_facts:true}:{status:'UNAVAILABLE_NOT_ABSENCE'},
  active_owner_mission:mission?.user_confirmed===true&&mission.status==='ACTIVE'?{
   title:mission.title,source_user_message_ref:mission.source_user_message_ref,grants_execution_authority:false}:null,
  owner_operational_incidents:incidents?.items?.slice(0,3)||null,
  owner_incident_evidence_status:incidents?'OWNER_SCOPED_READBACK':'UNAVAILABLE_NOT_ABSENCE',
  owner_shift_continuity_incidents:incidents?.shift_continuity_incidents?.slice(0,3)||null,
  chat_work_execution_bridge:freeze({
   plain_chat_can_dispatch_workers:false,
   authenticated_message_entered_existing_shift_intake:Boolean(handoff),
   owner_already_authorized_current_shift:Boolean(activeShift),
   current_owner_authorized_shift_id:activeShift?.active_owner_shift_id||null,
   current_owner_shift_status:activeShift?.shift_status||null,
   another_shift_start_or_approval_required:activeShift?false:null,
   shift_owner_authorization_requires_explicit_button_click:true,
   explicit_signed_in_start_message_is_first_shift_authorization:false,
   existing_shift_is_not_new_original_repair_admission:true,
   original_job_queued_by_this_chat_turn:false,worker_acknowledgment_verified_by_this_chat_turn:false,
   current_work_inventory_does_not_require_active_shift:true,prior_settled_jobs_must_not_be_readmitted:true,
   installed_capabilities_require_separate_exact_authorization:true
  }),
  conversation_never_grants_execution_authority:true
 });
}

// The signed recovery adapter rechecks the existing canonical event in SQL.
import {prepareExactSameOriginalRecovery} from './reality-same-original-recovery-attempt-v2.js';
import {readExactSignedShiftSupervision} from './reality-automatic-shift-supervisor-v1.js';

// Evidence-only return for the already claimed terminal-review lane. Never
// call the isolated contract-freeze writer from a canonical shared wake.
async function returnClaimedTerminalTechnicalEvidence({
 db,delivery,claim,wake,workerRunId,env=process.env,call=shiftRpc,fetchImpl=fetch,verifyProvider
}={}){
 const held=(code,details={})=>freeze({safeResult:'TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED',body:{
  status:'TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED',reason:code,terminal_technical_evidence_only:true,
  original_job_completed:false,execution_authorized:false,production_changed:false,...details}});
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  delivery?.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  claim?.terminal_technical_evidence_only!==true||claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||
  !UUID.test(delivery.event_id||'')||!UUID.test(workerRunId||'')||
  claim.event_id!==delivery.event_id||claim.worker_run_id!==workerRunId||claim.shift_id!==delivery.shift_id||
  claim.execution_authorized!==false||claim.original_job_completed!==false||claim.production_changed!==false||
  wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==delivery.shift_id)
  return held('EXACT_TERMINAL_TECHNICAL_WAKE_UNVERIFIED');
 const c=await call(db,'reality_read_final_loop_terminal_technical_context_v1',{
  p_shift_id:wake.shift_id,p_event_id:delivery.event_id,p_worker_run_id:workerRunId},{fetchImpl,timeoutMs:6000});
 if(c?.status!=='TERMINAL_TECHNICAL_CONTEXT_VERIFIED_READ_ONLY'||c.owner_id!==delivery.owner_id||
  c.shift_id!==wake.shift_id||c.event_id!==delivery.event_id||c.read_only!==true||
  c.execution_authorized!==false||c.replay_authorized!==false||c.previous_attempt_budget_preserved!==true||
  c.new_attempt_authorized!==false)return held('TERMINAL_TECHNICAL_EVIDENCE_CONTEXT_UNVERIFIED');
 const g=await call(db,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:c.shift_id},{fetchImpl,timeoutMs:6000});
 if(g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'||g.owner_id!==c.owner_id||g.shift_id!==c.shift_id||
  g.continuity_root_id!==c.continuity_root_id||g.continuity_head_sha256!==c.continuity_head_sha256||
  g.revision!==c.continuity_revision||g.execution_authorized!==false||!Array.isArray(g.obligations)||
  g.obligations.filter(o=>o.original_work_id===c.original_work_id&&o.source_ref===c.source_ref&&
   o.continuity_identity_verified===true&&o.qualifier_digest_verified===true&&o.source_proof_verified===true&&
   o.independent_original_outcome_verified===false).length!==1)
  return held('TERMINAL_TECHNICAL_CONTINUITY_SCOPE_UNVERIFIED');
 const signal=inspectOperationalTriggerInput({scope:c,guard:g,evidenceDigest:c.review_receipt_sha256});
 if(!signal)return held('TERMINAL_TECHNICAL_SIGNAL_SCOPE_UNVERIFIED');
 const direction='QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY';
 const proposal={status:'RECOVERY_EXISTING_TERMINAL_BUILDER_REQUALIFICATION_REQUIRED',contract_candidate:null,read_only:true,
  terminal_requalification:{owner_id:c.owner_id,shift_id:c.shift_id,obligation_id:c.original_work_id,
   source_ref:c.source_ref,source_revision:c.frozen_source_head_sha,continuity_root_id:c.continuity_root_id,
   qualifier_receipt_sha256:c.qualifier_receipt_sha256,next_qualified_action:direction},
  previous_attempt_budget_preserved:true,repeat_prior_ci_dispatch_permitted:false};
 const trigger={status:'FINAL_LOOP_GOVERNED_TRIGGER_TERMINAL_EVIDENCE_REQUALIFICATION_DUE',
  owner_id:c.owner_id,shift_id:c.shift_id,original_work_id:c.original_work_id,source_ref:c.source_ref,
  continuity_root_id:c.continuity_root_id,qualifier_receipt_sha256:c.qualifier_receipt_sha256,
  evidence_readback_permitted:true,dispatch_permitted:false,execution_authorized_by_trigger:false,
  new_attempt_authorized:false,previous_attempt_budget_preserved:true,repeat_prior_ci_dispatch_permitted:false};
 const route=await readExistingMaintenanceCaseCiRoute({db,ownerId:c.owner_id,shiftId:c.shift_id,
  contractProposal:proposal,resumeTrigger:trigger,terminalHistory:c.terminal_history??null,call,fetchImpl});
 if(route.status!=='RECOVERY_TERMINAL_EXISTING_CI_DIAGNOSTIC_READBACK_READY'||
  route.maintenance_id!==c.terminal_history?.maintenance_id||
  route.existing_diagnostic_receipt_sha256!==c.terminal_history?.independent_diagnostic_receipt_sha256||
  route.new_attempt_authorized!==false||route.repeat_prior_ci_dispatch_permitted!==false)
  return held('TERMINAL_TECHNICAL_DIAGNOSTIC_ROUTE_UNVERIFIED');
 const verify=verifyProvider??(await import('./reality-final-loop-technical-ci-evidence-verifier-v1.js')).verifySourceBoundTechnicalRecoveryCi;
 const proof=await verify({db,env,contractProposal:proposal,existingCiRoute:route,terminalContext:c,workerRunId,fetchImpl});
 const {returnTerminalTechnicalEvidenceToContinuity}=await import('./reality-final-loop-technical-ci-continuity-writer-v1.js');
 const returned=await returnTerminalTechnicalEvidenceToContinuity({
  db,env,wake,workerRunId,eventId:delivery.event_id,context:c,technicalCiProviderProof:proof,call});
 const outcome=returned?.status==='TERMINAL_TECHNICAL_EVIDENCE_DURABLY_RECONCILED_ORIGINAL_OPEN'&&
  returned.technical_observation_recorded===true&&returned.original_job_completed===false&&returned.replay_authorized===false;
 const status=outcome?'TERMINAL_TECHNICAL_EVIDENCE_RETURNED_ORIGINAL_OPEN':'TERMINAL_TECHNICAL_EVIDENCE_UNVERIFIED';
 const code=value=>typeof value==='string'&&/^[A-Z][A-Z0-9_]{2,120}$/.test(value)?value:null;
 const body={status,terminal_technical_evidence_only:true,provider_proof_status:code(proof?.status),
  provider_readback_diagnostic:{broker_status:code(proof?.broker_status),
   failed_operation:code(proof?.broker_failed_operation),
   broker_http_status:Number.isInteger(proof?.broker_http_status)?proof.broker_http_status:null,
   provider_http_status:Number.isInteger(proof?.provider_http_status)?proof.provider_http_status:null},
  continuity_return:returned,operational_trigger_signal:inspectOperationalTriggerReturn({input:signal,status,
   nextAction:outcome?returned.next_governed_action:'RECONCILE_EXACT_TECHNICAL_CI_EVIDENCE_NO_REPLAY',providerWriteAttempted:false}),
  // The independent readback proves a technical observation and checkpoint
  // only. Universe must classify on the rebound signed wake before learning
  // or consequential action may be published.
  final_loop_governed_engineering:outcome?projectSignedEngineeringReceipt({
   scope:c,receipt:returned.exact_technical_return_receipt,kind:'TERMINAL_TECHNICAL'}):null,
  learning_verified:false,next_signed_wake_required:outcome,
  original_business_red_verified:false,original_job_completed:false,execution_authorized:false,production_changed:false};
 return freeze({safeResult:status,body:freeze(body)});
}

// An exact prepared-test gap by itself is not execution authority. Select
// this lane only on a separately signed wake for this original, and let the
// Ledger and the independently reread private artifact gate the actual effect.
function selectClaimedPreparedCiDispatch({ingress,graph,delivery,claim,wake,env,workerRunId,eligible}={}){
 const key='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY';
 const h=ingress?.prepared_frozen_ci_admission;
 const corrective=ingress?.status==='FINAL_LOOP_SHARED_CONTINUITY_PRIVATE_CI_QUALIFICATION_DUE'&&
  h?.verified_assertion_return?.asserted_outcome==='REVIEWED_ASSERTION_REPRODUCED'&&
  h.verified_assertion_return.corrective_retest!==true&&
  (claim?.prepared_ci_admission_only===true||claim?.prepared_ci_outcome_read_only===true);
 if(!eligible||env?.VERCEL_ENV!=='preview'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_EXACT_PREPARED_CI_DISPATCH_ENABLED!=='true'||
  env.REALITY_SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED!=='true'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||
  env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED==='true'||env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED==='true'||
  (!corrective&&(ingress?.status!=='FINAL_LOOP_SHARED_CONTINUITY_PREPARED_CI_ADMISSION_REQUIRED'||ingress.next_governed_action!==key))||
  ingress.execution_authorized!==false||ingress.replay_authorized!==false||
  !h||h.status!=='EXACT_PREPARED_FROZEN_CI_ADMISSION_REQUIRED'||h.next_qualified_action!==key||
  h.read_only!==true||h.installation_authorized!==false||h.execution_authorized!==false||
  h.original_job_completed!==false||h.production_changed!==false||h.replay_authorized!==false||
  h.ci_provider_dispatch_authorized!==false||
  (Object.hasOwn(h,'verified_assertion_return')&&claim?.prepared_ci_admission_only!==true&&
   claim?.prepared_ci_outcome_read_only!==true)||
  delivery?.kind!=='RESUME'||delivery?.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  !UUID.test(delivery?.event_id||'')||!UUID.test(workerRunId||'')||
  delivery.event_id===h.preparation_event_id||workerRunId===h.preparation_worker_run_id||
  claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.worker_run_id!==workerRunId||
  claim.event_id!==delivery.event_id||claim.shift_id!==delivery.shift_id||
  claim.original_work_id!==h.original_work_id||claim.source_ref!==h.source_ref||
  claim.execution_authorized!==false||claim.original_job_completed!==false||claim.production_changed!==false||
  claim.parent_continuation_stage!=null||claim.ledger_return_only!==false||claim.investigation_only!==false||
  claim.independent_review_only!==false||claim.terminal_technical_evidence_only!==false||
  wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==h.shift_id||
  wake.installation_authorized!==false||
  delivery.owner_id!==h.owner_id||delivery.shift_id!==h.shift_id||graph?.owner_id!==h.owner_id||
  ingress.owner_id!==h.owner_id||ingress.shift_id!==h.shift_id)
  return null;
 return freeze({owner_id:h.owner_id,shift_id:h.shift_id,original_work_id:h.original_work_id,
  source_ref:h.source_ref,continuity_root_id:h.continuity_root_id,
  continuity_head_sha256:h.continuity_head_sha256,continuity_revision:h.continuity_revision,
  next_qualified_action:key,event_id:delivery.event_id,prepared_frozen_ci_admission:h,
  ...(Object.hasOwn(h,'verified_assertion_return')?{corrective_retest_required:true}:{})});
}

// Only the database-claimed readback event can select this path. Reuse the
// same signed identity checks but do not call the dispatcher on this wake.
function selectClaimedPreparedCiObservation(input={}){
 const claim=input.claim, scope=claim?.prepared_ci_outcome_scope;
 const h=input.ingress?.prepared_frozen_ci_admission;
 if(claim?.prepared_ci_outcome_read_only!==true||scope?.verification_read_only!==true||!h||
  !UUID.test(scope.approval_request_id||'')||!UUID.test(scope.dispatch_worker_run_id||'')||
  scope.dispatch_worker_run_id===input.workerRunId||
  !/^sha256:[a-f0-9]{64}$/.test(scope.pin_receipt_sha256||'')||
  ['owner_id','shift_id','original_work_id','source_ref','maintenance_id','continuity_root_id',
   'continuity_head_sha256','continuity_revision','preparation_receipt_sha256',
   'source_head_sha','frozen_test_source_sha256'].some(k=>scope[k]==null||scope[k]!==h[k]))
  return null;
 const direction=selectClaimedPreparedCiDispatch(input);
 return direction?freeze({...direction,verification_request_id:scope.approval_request_id}):null;
}

// A closed corrective result can wake a read-only Universe decision, not
// the old test command or an installer.
function selectClaimedPreparedCiVerdict({ingress,graph,delivery,claim,wake,env,workerRunId,eligible}={}){
 const v=claim?.prepared_ci_corrective_verdict_scope,h=ingress?.prepared_frozen_ci_admission;
 const hash=/^sha256:[a-f0-9]{64}$/;
 if(!eligible||env?.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='INDEPENDENTLY_ADMIT_EXACT_PREPARED_MAINTENANCE_CI_NO_REPLAY'||
  !v||!h||!UUID.test(v.approval_request_id||'')||!UUID.test(v.independent_worker_run_id||'')||
  !UUID.test(workerRunId||'')||v.independent_worker_run_id===workerRunId||
  !hash.test(v.execution_identity_sha256||'')||!hash.test(v.receipt_sha256||'')||
  v.execution_identity_sha256===h.preparation_receipt_sha256||
  ['owner_id','shift_id','original_work_id','source_ref','maintenance_id','continuity_root_id','continuity_head_sha256',
   'continuity_revision','preparation_receipt_sha256','frozen_test_source_sha256'].some(k=>v[k]==null||v[k]!==h[k])||
  graph?.owner_id!==v.owner_id||delivery?.owner_id!==v.owner_id||delivery.shift_id!==v.shift_id||
  delivery.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||v.release_sha!==delivery.release_sha||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.event_id!==delivery.event_id||
  claim.worker_run_id!==workerRunId||claim.original_work_id!==v.original_work_id||claim.source_ref!==v.source_ref||
  wake?.status!=='SHIFT_WORKER_PULSE_DURABLY_RECORDED'||wake.shift_id!==v.shift_id||wake.installation_authorized!==false||
  ingress.execution_authorized!==false||ingress.replay_authorized!==false||v.read_only!==true||
  ['execution_authorized','installation_authorized','replay_authorized','original_job_completed','production_changed'].some(k=>v[k]!==false))
  return null;
 return freeze({verdict_request_id:v.approval_request_id,verdict_receipt_sha256:v.receipt_sha256,
  event_id:delivery.event_id,shift_id:v.shift_id,continuity_root_id:v.continuity_root_id,
  continuity_head_sha256:v.continuity_head_sha256,continuity_revision:v.continuity_revision,prepared_frozen_ci_admission:h});
}
async function returnClaimedPreparedCiVerdict({db,env=process.env,direction,workerRunId,leaseId,release,
 fetchImpl=fetch,call=shiftRpc}={}){
 const hold=()=>freeze({status:'EXACT_PRIVATE_CORRECTIVE_VERDICT_RETURN_UNVERIFIED_NO_REPLAY',
  execution_authorized:false,installation_authorized:false,replay_authorized:false});
 if(!UUID.test(direction?.verdict_request_id||'')||!UUID.test(direction.event_id||'')||!UUID.test(leaseId||'')||
   release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
   release.shift_id!==direction.shift_id||release.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
   release.release_activated!==false||release.original_job_completed!==false)return hold();
 const result=await call(db,'reality_record_private_corrective_verdict_return_v1',{
  p_request_id:direction.verdict_request_id,p_event_id:direction.event_id,p_worker_run_id:workerRunId,
  p_lease_id:leaseId,p_receipt_sha256:direction.verdict_receipt_sha256},{fetchImpl,timeoutMs:5500});
 const expected={REVIEWED_ASSERTION_PASSED:'VERIFY_EXACT_PRIVATE_CI_CORRECTION_FOR_INSTALL_REVIEW',
  REVIEWED_ASSERTION_REPRODUCED:'QUALIFY_EXACT_PRIVATE_CI_REFINEMENT_NO_REPLAY',INDETERMINATE:'RECONCILE_EXACT_PRIVATE_CI_OUTCOME_NO_REPLAY'};
 if(result?.status!=='EXACT_PRIVATE_CORRECTIVE_VERDICT_RETURNED_TO_CONTINUITY'||result.event_id!==direction.event_id||
  result.approval_request_id!==direction.verdict_request_id||result.return_worker_run_id!==workerRunId||
  result.receipt_sha256!==direction.verdict_receipt_sha256||result.continuity_return_verified!==true||
  !Object.hasOwn(expected,result.verdict)||result.next_qualified_action!==expected[result.verdict]||
  ['execution_authorized','installation_authorized','replay_authorized','original_job_completed','production_changed'].some(k=>result[k]!==false))
  return hold();
 return freeze(result);
}

async function runClaimedPreparedCiDispatch({db,env=process.env,direction,workerRunId,leaseId,release,fetchImpl=fetch}={}){
 if(release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||
   release.worker_run_id!==workerRunId||release.shift_id!==direction?.shift_id||
   release.release_sha!==env.VERCEL_GIT_COMMIT_SHA||release.release_activated!==false||
   release.original_job_completed!==false)
  return freeze({status:'EXACT_PREPARED_CI_SIGNED_RELEASE_WITNESS_UNVERIFIED'});
 const {executeClaimedPreparedCi}=await import('./reality-foundational-vercel-sandbox-adapter-v1.0.js');
 return executeClaimedPreparedCi({db,direction,workerRunId,leaseId,env,fetchImpl});
}

// Future independently signed verification delivery uses this exact receipt
// boundary. A provider process exit alone cannot refine, retest or install.
async function returnClaimedPreparedCiProcessObservation({
 db,direction,requestId,env=process.env,workerRunId,leaseId,claim,release,fetchImpl=fetch,
 waitForCompletion=false,read=readPreparedPrivateCiCommandOutcome,call=shiftRpc
}={}){
 const hold=status=>freeze({status,execution_authorized:false,new_attempt_authorized:false,
  replay_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false});
 if(!UUID.test(requestId||'')||!UUID.test(workerRunId||'')||!UUID.test(leaseId||'')||
  claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.worker_run_id!==workerRunId||
  claim.event_id!==direction?.event_id||claim.shift_id!==direction?.shift_id||
  claim.original_work_id!==direction.original_work_id||claim.source_ref!==direction.source_ref||
  claim.execution_authorized!==false||claim.prepared_ci_outcome_read_only!==true||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
  release.shift_id!==direction.shift_id||release.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  release.release_activated!==false||release.original_job_completed!==false)
  return hold('EXACT_PRIVATE_CI_INDEPENDENT_RETURN_WAKE_UNVERIFIED');
 try{
  const outcome=await read({db,direction,requestId,env,fetchImpl,waitForCompletion});
  if(outcome?.status!=='EXACT_PRIVATE_CI_COMMAND_EXIT_INDEPENDENTLY_OBSERVED'||
   outcome.independent_provider_command_exit_verified!==true||outcome.dispatch_worker_run_id===workerRunId||
   outcome.approval_request_id!==requestId||outcome.original_work_id!==direction.original_work_id||
   outcome.source_ref!==direction.source_ref||outcome.continuity_head_sha256!==direction.continuity_head_sha256||
   outcome.preparation_receipt_sha256!==direction.prepared_frozen_ci_admission?.preparation_receipt_sha256||
   outcome.next_action_authorized!==false)
   return hold(outcome?.status==='EXACT_PRIVATE_CI_COMMAND_PENDING_NO_REPLAY'?
    outcome.status:'EXACT_PRIVATE_CI_RETURN_RECONCILIATION_NEEDED_NO_REPLAY');
  const saved=await call(db,'reality_record_exact_prepared_ci_exit_observation_v1',{
   p_request_id:requestId,p_claim_id:outcome.dispatch_claim_id,p_session_id:outcome.runner_session_id,
   p_command_id:outcome.provider_command_id,p_verifier_run_id:workerRunId,p_verifier_lease_id:leaseId,
   p_exit_code:outcome.provider_exit_code
  },{fetchImpl,timeoutMs:5500});
  if(saved?.status!=='EXACT_PRIVATE_CI_EXIT_OBSERVATION_RECORDED'||saved.test_verdict_verified!==false||
   saved.independent_worker_run_id!==workerRunId||saved.approval_request_id!==requestId||
   saved.preparation_receipt_sha256!==outcome.preparation_receipt_sha256||
   saved.original_work_id!==direction.original_work_id||saved.provider_exit_code!==outcome.provider_exit_code||
   saved.provider_command_id!==outcome.provider_command_id||saved.continuity_head_sha256!==direction.continuity_head_sha256||
   saved.installation_authorized!==false||!/^sha256:[a-f0-9]{64}$/.test(saved.receipt_sha256||''))
   return hold('EXACT_PRIVATE_CI_RETURN_RECONCILIATION_NEEDED_NO_REPLAY');
  // Match evidence can travel back to Universe, but the current Ledger
  // receipt still records only an exit. Do not grant a retry or use this as
  // an independently settled technical result.
  const match=outcome.technical_assertion_readback;
  const bound=match?.status==='EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_MATCHED'&&
   match.original_work_id===outcome.original_work_id&&match.shift_id===direction.shift_id&&
   match.preparation_receipt_sha256===outcome.preparation_receipt_sha256&&
   match.frozen_test_source_sha256===outcome.frozen_test_source_sha256&&
   match.provider_command_id===outcome.provider_command_id&&match.runner_session_id===outcome.runner_session_id&&
   match.asserted_outcome===(outcome.provider_exit_code===1?'REVIEWED_ASSERTION_REPRODUCED':
    outcome.provider_exit_code===0?'REVIEWED_ASSERTION_PASSED':null)&&
   match.continuity_return_verified===false&&match.next_action_authorized===false;
  let assertionReceipt;
  if(bound&&/^sha256:[a-f0-9]{64}$/.test(match.reviewed_assertion_sha256||'')&&
   /^sha256:[a-f0-9]{64}$/.test(match.transcript_sha256||'')){
   try{
    const x=await call(db,'reality_record_exact_prepared_ci_assertion_evidence_v1',{
     p_request_id:requestId,p_claim_id:outcome.dispatch_claim_id,p_session_id:match.runner_session_id,
     p_command_id:match.provider_command_id,p_verifier_run_id:workerRunId,p_verifier_lease_id:leaseId,
     p_exit_receipt_sha256:saved.receipt_sha256,p_reviewed_assertion_sha256:match.reviewed_assertion_sha256,
     p_transcript_sha256:match.transcript_sha256,p_asserted_outcome:match.asserted_outcome
    },{fetchImpl,timeoutMs:5000});
    if(x?.status==='EXACT_PRIVATE_CI_ASSERTION_EVIDENCE_RECORDED'&&
     x.approval_request_id===requestId&&x.independent_worker_run_id===workerRunId&&x.exit_receipt_sha256===saved.receipt_sha256&&
     x.original_work_id===match.original_work_id&&x.shift_id===direction.shift_id&&
     x.reviewed_assertion_sha256===match.reviewed_assertion_sha256&&x.transcript_sha256===match.transcript_sha256&&
     x.provider_command_id===match.provider_command_id&&x.asserted_outcome===match.asserted_outcome&&
     x.test_verdict_verified===false&&x.next_action_authorized===false&&x.continuity_return_verified===false&&
     /^sha256:[a-f0-9]{64}$/.test(x.receipt_sha256||'')) assertionReceipt=x.receipt_sha256;
   }catch{/* Do not retry a potentially committed evidence append. */}
  }
  return freeze({...hold(saved.status),receipt_sha256:saved.receipt_sha256,test_verdict_verified:false,
   continuity_return_verified:false,...(bound?{technical_assertion_evidence:match,
    technical_assertion_ledger_receipt_sha256:assertionReceipt??null}: {})});
 }catch{return hold('EXACT_PRIVATE_CI_RETURN_RECONCILIATION_NEEDED_NO_REPLAY');}
}

// A provider test receipt is not a continuation receipt. The existing Final
// Loop evaluator must join the exact result back to the current Spine/Ledger.
function projectSignedCaseCiReturn({graph,trigger,caseCi,continuityReturn}={}){
 const verified=reconcileVerifiedFinalLoopContinuation({graph,trigger,caseCi,continuityReturn});
 const input=trigger?.operational_trigger_signal?.input;
 const bound=input?.scope?.owner_id===trigger?.owner_id&&input?.scope?.shift_id===trigger?.shift_id&&
  input?.scope?.original_work_id===trigger?.original_work_id&&input?.scope?.source_ref===trigger?.source_ref&&
  input?.scope?.continuity_root_id===trigger?.continuity_root_id&&
  input?.scope?.continuity_head_sha256===trigger?.continuity_head_sha256&&
  input?.scope?.continuity_revision===trigger?.continuity_revision;
 const status=verified&&bound?'SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED':'SIGNED_CASE_CI_CANONICAL_RETURN_PENDING';
 const signal=bound?inspectOperationalTriggerReturn({input,status,
  nextAction:status==='SIGNED_CASE_CI_CANONICAL_RETURN_PENDING'?'RECHECK_CANONICAL_CONTINUITY_RETURN':null,
  providerWriteAttempted:false}):null;
 return Object.freeze({status:signal?status:'SIGNED_CASE_CI_CANONICAL_RETURN_PENDING',
  continuation:signal&&verified?verified:null,operational_trigger_signal:signal,
  final_loop_governed_engineering:signal&&verified?
   projectSignedEngineeringReceipt({scope:verified,receipt:caseCi,kind:'CASE_CI'}):null,
  original_job_completed:false,execution_authorized:false,production_changed:false});
}

// The signed worker supplies its live read functions and closes its own
// lease. Universe decides whether this exact provider receipt may return to
// its worldline, and which independently saved evidence it justifies.
async function runClaimedCaseCiEvidenceReturn({db,env=process.env,delivery,claim,wake,workerRunId,
 trigger,ingress,readGraph,readContinuity,fetchImpl=fetch,
 verify=verifyClaimedMaintenanceCaseCi,project=projectSignedCaseCiReturn,
 readFeedback=readSignedPostActionUniverseFeedback,readArtifact=readExactVerifiedMaintenanceArtifactReturn,
 recordArtifact=reconcileSignedVerifiedMaintenanceArtifact,evaluate=readSignedWholeCycleVerdict}={}){
 if(trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY'||
  trigger.event_id!==delivery?.event_id||claim?.event_id!==delivery?.event_id||
  wake?.shift_id!==delivery?.shift_id||typeof readGraph!=='function'||typeof readContinuity!=='function')
  throw Error('EXACT_SIGNED_CASE_CI_OUTCOME_UNVERIFIED');
 const proof=await verify({db,env,delivery,claim,wake,workerRunId,trigger,fetchImpl});
 if(proof?.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'){
  const error=Error('EXACT_SIGNED_CASE_CI_OUTCOME_UNVERIFIED');
  if(['NO_CURRENT_SIGNED_MAINTENANCE_CASE_CI_REVIEW_WARRANT',
   'NO_UNREVIEWED_SIGNED_MAINTENANCE_CASE_CI_SCOPE',
   'NO_PINNED_SIGNED_CASE_CI_GITHUB_RUN_YET',
   'NO_MATCHING_FROZEN_SOURCE_CASE_OR_PINNED_ARTIFACT',
   'NO_CURRENT_EXACT_CASE_CI_RESUME_EVENT'].includes(proof?.status)&&
   proof.case_specific_frozen_red_attested===false&&proof.original_job_completed===false&&
   proof.installation_authorized===false&&proof.production_changed===false)error.case_ci_hold=proof.status;
  throw error;
 }
 const graph=await readGraph();
 const continuityReturn=await readContinuity(graph);
 const continuation=project({graph,trigger,caseCi:proof,continuityReturn});
 if(continuation.status!=='SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED')
  throw Error('EXACT_SIGNED_CASE_CI_CONTINUITY_RETURN_UNVERIFIED_NO_REPLAY');
 const [universeReturn,artifactReturn]=await Promise.all([
  readFeedback({db,env,fetchImpl,ingress:ingress?.shared_continuity_guard,readCurrentContinuity:async()=>continuityReturn}),
  (async()=>{
   const scope={db,env,fetchImpl,trigger,caseCi:proof,continuation};
   const prior=await readArtifact(scope);
   if(prior?.status!=='EXACT_MAINTENANCE_ARTIFACT_RECEIPT_NOT_YET_RECORDED'||
      env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
      proof.case_specific_frozen_red_attested!==true||proof.code_regression_green_verified!==true||
      !Number.isSafeInteger(proof.github_run_id)||proof.github_run_id<=10000||!UUID.test(workerRunId||''))return prior;
   // The broker can record once only for the exact signed worker and CI case.
   // A lost acknowledgment is resolved by the Ledger, never by a second write.
   let recorded;
   try{recorded=await recordArtifact({db,env,fetchImpl,shiftId:trigger.shift_id,workerRunId,expectedCi:{
    owner_id:trigger.owner_id,shift_id:trigger.shift_id,source_ref:trigger.source_ref,
    maintenance_id:proof.maintenance_id,case_ci_receipt_sha256:proof.case_specific_ci_receipt_sha256,
    github_run_id:proof.github_run_id
   }});}catch{recorded=null;}
   const returned=await readArtifact(scope);
   if(returned?.status!=='EXACT_MAINTENANCE_ARTIFACT_RECEIPT_NOT_YET_RECORDED')return returned;
   return freeze({...returned,artifact_recording_status:recorded?.status??'ARTIFACT_RECORD_ACKNOWLEDGMENT_UNVERIFIED'});
  })()
 ]);
 const wholeCycle=await evaluate({db,env,fetchImpl,readGraph,ingress,continuityReturn,
  universeFeedback:universeReturn.feedback,verifiedContinuation:continuation.continuation});
 return freeze({safeResult:proof.status,body:freeze({...proof,continuity_return:continuation,
  final_loop_whole_cycle_acceptance:wholeCycle,final_loop_governed_engineering:continuation.final_loop_governed_engineering,
  verified_maintenance_artifact_return:artifactReturn,final_loop_blocker_liveness:wholeCycle.blocker_liveness??null,
  final_loop_universe_feedback:universeReturn.feedback,final_loop_executive_brief:universeReturn.executive})});
}

// Project only an independently recorded maintenance artifact for the exact
// signed CI return. This is not the old shift-wide artifact publisher.
async function readExactVerifiedMaintenanceArtifactReturn({db,trigger,caseCi,continuation,env=process.env,call=shiftRpc,fetchImpl=fetch}={}){
 const hold=status=>freeze({status,read_only:true,execution_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false});
 const c=continuation?.continuation;
 const hash=/^sha256:[a-f0-9]{64}$/;
 const sha=/^[a-f0-9]{40}$/;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  continuation?.status!=='SIGNED_CASE_CI_CANONICAL_RETURN_VERIFIED'||!c||
  !UUID.test(trigger?.owner_id||'')||!UUID.test(trigger.shift_id||'')||c.original_work_id!==trigger.original_work_id||
  c.owner_id!==trigger.owner_id||c.shift_id!==trigger.shift_id||c.source_ref!==trigger.source_ref||
  c.resume_event_id!==trigger.event_id||c.independent_resume_receipt_verified!==true||
  c.independent_resume_receipt_sha256!==caseCi?.case_specific_ci_receipt_sha256||c.original_job_completed!==false||
  caseCi?.status!=='EXACT_SIGNED_MAINTENANCE_SOURCE_CI_RED_GREEN_INDEPENDENTLY_ATTESTED'||
  caseCi.original_work_id!==trigger.original_work_id||caseCi.resume_event_id!==trigger.event_id||
  caseCi.shift_id!==trigger.shift_id||caseCi.source_ref!==trigger.source_ref||!UUID.test(caseCi.maintenance_id||'')||
  !hash.test(caseCi.case_specific_ci_receipt_sha256||'')||caseCi.installation_authorized!==false||
  caseCi.original_job_completed!==false||caseCi.production_changed!==false)
  return hold('EXACT_MAINTENANCE_ARTIFACT_RETURN_SCOPE_UNVERIFIED');
 try{
  const r=await call(db,'reality_read_owner_maintenance_verified_artifacts_v1',{p_owner_id:trigger.owner_id},{fetchImpl,timeoutMs:3000});
  if(r?.status!=='OWNER_VERIFIED_MAINTENANCE_ARTIFACTS_READ_ONLY'||r.owner_id!==trigger.owner_id||
   r.installation_authorized!==false||r.production_changed!==false||!Array.isArray(r.items)||r.count!==r.items.length)
   return hold('EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');
  const matches=r.items.filter(x=>x?.maintenance_id===caseCi.maintenance_id&&x.shift_id===trigger.shift_id&&
   x.source_ref===trigger.source_ref&&x.case_ci_receipt_sha256===caseCi.case_specific_ci_receipt_sha256);
  if(matches.length===0)return hold('EXACT_MAINTENANCE_ARTIFACT_RECEIPT_NOT_YET_RECORDED');
  const a=matches[0];
  if(matches.length!==1||a.github_run_id!==caseCi.github_run_id||!sha.test(a.candidate_commit_sha||'')||!sha.test(a.candidate_source_blob_sha||'')||
   !hash.test(a.review_receipt_sha256||'')||!hash.test(a.github_artifact_digest||'')||
   !Number.isSafeInteger(a.github_run_id)||a.github_run_id<1||!Number.isSafeInteger(a.github_artifact_id)||a.github_artifact_id<1||
   [a.owner_approval_ready,a.installation_authorized,a.repair_installed,a.original_job_completed].some(x=>x!==false))
    return hold('EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');
  // Keep the independently reviewed target as evidence. Neither stage
  // creates an approval or authorizes installation.
  const targetFields=['target_review_receipt_sha256','target_review_worker_run_id',
   'target_review_branch','target_review_head_sha','target_review_existing_blob_sha'];
  const pending=a.install_target_verified===false&&targetFields.every(k=>a[k]==null);
  const reviewed=a.install_target_verified===true&&hash.test(a.target_review_receipt_sha256||'')&&
   UUID.test(a.target_review_worker_run_id||'')&&a.target_review_receipt_sha256!==a.review_receipt_sha256&&
   a.target_review_branch==='reality/chat-direct-work-handoff-20261115'&&sha.test(a.target_review_head_sha||'')&&
   sha.test(a.historical_source_blob_sha||'')&&a.target_review_existing_blob_sha===a.historical_source_blob_sha;
  if(!pending&&!reviewed)return hold('EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');
  return freeze({...hold(reviewed?'EXACT_MAINTENANCE_INSTALL_TARGET_RECEIPT_REOBSERVED':
    'EXACT_MAINTENANCE_ARTIFACT_INDEPENDENT_RECEIPT_REOBSERVED'),
   original_work_id:trigger.original_work_id,source_ref:trigger.source_ref,maintenance_id:a.maintenance_id,
   case_ci_receipt_sha256:a.case_ci_receipt_sha256,artifact_review_receipt_sha256:a.review_receipt_sha256,
   github_artifact_digest:a.github_artifact_digest,verified_artifact_evidence_only:true,
   install_target_verified:reviewed,owner_approval_ready:false,
   ...(!reviewed?{exact_target_review_artifact:freeze({
    owner_id:trigger.owner_id,shift_id:trigger.shift_id,maintenance_id:a.maintenance_id,source_ref:trigger.source_ref,
    candidate_commit_sha:a.candidate_commit_sha,candidate_source_blob_sha:a.candidate_source_blob_sha,
    case_ci_receipt_sha256:a.case_ci_receipt_sha256,artifact_receipt_sha256:a.review_receipt_sha256,
    github_artifact_digest:a.github_artifact_digest})}:{}),
   next_action:reviewed?'EXACT_OWNER_APPROVAL_AND_ORIGINAL_RESUME_CONTRACT_REQUIRED':
    'INDEPENDENT_INSTALL_TARGET_AND_OWNER_APPROVAL_REVIEW_REQUIRED',
   ...(reviewed?{target_review_receipt_sha256:a.target_review_receipt_sha256,
    target_review_worker_run_id:a.target_review_worker_run_id,target_review_head_sha:a.target_review_head_sha}:{})});
 }catch{return hold('EXACT_MAINTENANCE_ARTIFACT_LEDGER_UNVERIFIED');}
}

// Reuse the independent reviewer; Universe carries the signed event and its
// bounded result without acting as reviewer or deciding an uncertain outcome.
// Only the existing read-only preparation capability may consume this signed review.
async function prepareClaimedDiagnosticFrozenTest({
 db,claim,delivery,release,workerRunId,env=process.env,fetchImpl=fetch,generate,requestBuilderRecovery
}={}){
 const scope=claim?.diagnostic_test_scope;
 const key='QUALIFY_DISTINCT_FROZEN_CASE_SPEC_AND_RED_TEST_FROM_EXISTING_DIAGNOSTIC';
 const format=(status,draft=null,recovery=null)=>freeze({
  status,diagnostic_test_preparation_only:true,draft,
  ...(recovery?{builder_recovery:recovery}:{}),independent_ci_verified:false,
  execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false
 });
 const hold=()=>format('DIAGNOSTIC_TEST_PREPARATION_UNVERIFIED');
 const hash=x=>/^sha256:[a-f0-9]{64}$/.test(x||'');
 if(env.VERCEL_ENV!=='preview'||env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='REQUALIFY_EXISTING_CONTINUITY_SOURCE'||
    delivery?.kind!=='DIAGNOSTIC'||!UUID.test(delivery.owner_id||'')||
    !UUID.test(delivery.shift_id||'')||!UUID.test(delivery.event_id||'')||!UUID.test(workerRunId||'')||
    !/^[a-f0-9]{40}$/.test(delivery.release_sha||'')||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
    claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.diagnostic_test_preparation_only!==true||
    claim.event_id!==delivery.event_id||claim.owner_id!==delivery.owner_id||claim.shift_id!==delivery.shift_id||
    claim.worker_run_id!==workerRunId||claim.execution_authorized!==false||claim.installation_authorized!==false||
    claim.original_job_completed!==false||claim.production_changed!==false||claim.replay_authorized!==false||
    release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
    release.shift_id!==delivery.shift_id||release.release_sha!==delivery.release_sha||
    release.original_job_completed!==false||release.production_changed!==false||
    scope?.schema!=='reality-qualified-diagnostic-test-scope-v1'||scope.status!=='EXACT_DIAGNOSTIC_READ_ONLY_TEST_SCOPE_QUALIFIED'||
    scope.next_action!==key||scope.owner_id!==claim.owner_id||scope.shift_id!==claim.shift_id||
    !validRef(scope.original_work_id)||scope.original_work_id!==claim.original_work_id||
    !validRef(scope.source_ref)||scope.source_ref!==claim.source_ref||!UUID.test(scope.maintenance_id||'')||
    !UUID.test(scope.review_worker_run_id||'')||scope.review_worker_run_id===workerRunId||
    !hash(scope.review_receipt_sha256)||!hash(scope.investigation_receipt_sha256)||
    scope.read_only!==true||scope.test_preparation_authorized!==true||scope.local_read_only_test_authorized!==true||
    ['ci_provider_dispatch_authorized','external_publication_authorized','execution_authorized',
     'installation_authorized','business_execution_authorized','original_job_completed','production_changed',
     'replay_authorized','root_cause_verified','frozen_red_verified'].some(k=>scope[k]!==false))return hold();
 const build=generate??(await import('./reality-signed-maintenance-repair-model-candidate-v1.js')).generateOneSignedMaintenanceFrozenTestDraft;
 const draft=await build({db,env,shiftId:scope.shift_id,workerRunId,fetchImpl,expectedDiagnosticScope:scope});
 if(draft?.status!=='SIGNED_FROZEN_TEST_BUILD_RESULT_RECORDED'||draft.maintenance_id!==scope.maintenance_id||
    !hash(draft.receipt_sha256)||!['DRAFT','INSUFFICIENT_EVIDENCE','PROVIDER_UNVERIFIED'].includes(draft.draft_state)||
    ['independent_ci_verified','installation_authorized','original_job_completed','production_changed'].some(k=>draft[k]!==false))
  return hold();
 let recovery=null;
 if(draft.draft_state!=='DRAFT'){
  const request=requestBuilderRecovery??(await import('./reality-shift-continuity-auto-investigation-v1.js')).triggerExactSignedBuilderFailureRecovery;
  recovery=await request({db,env,shiftId:scope.shift_id,workerRunId,fetchImpl,
   maintenanceId:draft.maintenance_id,failureReceiptSha256:draft.receipt_sha256}).catch(()=>({
    status:'EXACT_BUILDER_FAILURE_TRIAGE_UNVERIFIED_NO_REPLAY',execution_authorized:false,
    installation_authorized:false,original_job_completed:false,production_changed:false}));
 }
 return format('DIAGNOSTIC_TEST_PREPARATION_RECORDED_ORIGINAL_OPEN',draft,recovery);
}


// Universe owns diagnostic choice and proof interpretation. The signed
// executor provides identity and its durable release witness, not a new
// recovery policy, alternate job, or generic fallback.
function requireClaimedUniverseRecoveryMode({key,kind,claim,delivery,release,workerRunId}){
 if(selectClaimedEvidenceCapability({receipt:claim,delivery,workerRunId})?.key!==key||
  delivery.kind!==kind||release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||
  release.worker_run_id!==workerRunId||release.shift_id!==delivery.shift_id||
  release.release_sha!==delivery.release_sha||
  release.original_job_completed!==false||release.production_changed!==false)
  throw Error('UNIVERSE_EXACT_RECOVERY_WITNESS_UNVERIFIED_NO_REPLAY');
}
async function runClaimedSavedBuilderSourceTriage({db,claim,delivery,release,workerRunId,fetchImpl=fetch}={}){
 requireClaimedUniverseRecoveryMode({key:'TRIAGE_EXACT_SIGNED_BUILDER_FAILURE_NO_REPLAY',kind:'DIAGNOSTIC',
  claim,delivery,release,workerRunId});
 const d=claim.builder_failure_triage_scope;
 if(db?.strictSecrets!==true||!/^https:\/\/[a-z0-9]{20}\.supabase\.co\/?$/.test(db.url||'')||
    db.url.replace(/\/$/,'')!=='https://'+db.project+'.supabase.co'||
    typeof db.secretKey!=='string'||db.secretKey.length<24)throw Error('SOURCE_TRIAGE_BROKER_CONFIG_UNVERIFIED');
 const read=await fetchImpl(db.url.replace(/\/$/,'')+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1',{
  method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(27000),
  headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
  body:JSON.stringify({mode:'saved_builder_source_triage',event_id:d.event_id,
   worker_run_id:workerRunId,failure_receipt_sha256:d.failure_receipt_sha256})
 });
 const proof=read.ok?await read.json().catch(()=>null):null;
 if(proof?.status!=='SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_RECORDED'||proof.event_id!==d.event_id||
    proof.worker_run_id!==workerRunId||proof.shift_id!==delivery.shift_id||proof.maintenance_id!==d.maintenance_id||
    proof.failure_receipt_sha256!==d.failure_receipt_sha256||proof.pinned_release_sha!==d.failed_worker_release_sha||
    !/^sha256:[a-f0-9]{64}$/.test(proof.receipt_sha256||'')||proof.source_read_only!==true||
    ['reentry_authorized','execution_authorized','replay_authorized','installation_authorized',
     'original_job_completed','production_changed'].some(k=>proof[k]!==false))
  throw Error('SIGNED_BUILDER_SOURCE_TRIAGE_RECEIPT_UNVERIFIED_NO_REPLAY');
 return {safeResult:proof.status,body:{status:proof.status,source_triage_receipt_sha256:proof.receipt_sha256,
  failure_receipt_sha256:d.failure_receipt_sha256,reentry_authorized:false}};
}
async function runClaimedSuspensionInvestigation({db,claim,delivery,release,workerRunId,
 env=process.env,fetchImpl=fetch,call=shiftRpc,investigate,responseDeadline=null}={}){
 requireClaimedUniverseRecoveryMode({key:'INVESTIGATE_VERIFIED_SUSPENSION_NO_REPLAY',kind:'RESUME',
  claim,delivery,release,workerRunId});
 const run=investigate??(await import('./reality-shift-continuity-auto-investigation-v1.js')).investigateOneSignedShiftContinuityIncident;
 const investigation=await run({db,env,shiftId:delivery.shift_id,workerRunId,
  ...(claim.reserved_provider_investigation===true?
   {reservedProviderEventId:delivery.event_id}:{suspensionEventId:delivery.event_id}),fetchImpl,responseDeadline});
 let observation={status:'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',execution_authorized:false};
 if(investigation?.status==='SHIFT_CONTINUITY_INVESTIGATION_RECORDED'){
  observation=await call(db,'reality_observe_final_loop_suspension_investigation_v1',{
   p_shift_id:delivery.shift_id,p_event_id:delivery.event_id,p_worker_run_id:workerRunId,
   p_incident_id:investigation.incident_id,p_receipt_sha256:investigation.investigation_receipt_sha256
  },{fetchImpl});
 }
 const verified=observation?.status==='SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK'&&
  observation.event_id===delivery.event_id&&observation.worker_run_id===workerRunId&&
  observation.incident_id===investigation.incident_id&&
  observation.investigation_receipt_sha256===investigation.investigation_receipt_sha256&&
  observation.previous_attempt_budget_preserved===true&&
  ['replay_authorized','new_attempt_authorized','execution_authorized','original_job_completed',
   'installation_authorized','production_changed'].every(k=>observation[k]===false);
 return {safeResult:verified?'SUSPENSION_INVESTIGATION_RECEIPT_INDEPENDENTLY_READ_BACK':'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',
  body:{status:verified?'VERIFIED_SUSPENSION_INVESTIGATION_RECORDED_ORIGINAL_OPEN':'SUSPENSION_INVESTIGATION_OUTCOME_UNVERIFIED',
   investigation_only:true,investigation,observation}};
}

async function runClaimedUniverseSourceDiagnosis({db,claim,delivery,release,workerRunId,
 env=process.env,fetchImpl=fetch,call=shiftRpc,investigate,qualifyRemediation,responseDeadline=null}={}){
 requireClaimedUniverseRecoveryMode({key:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',kind:'DIAGNOSTIC',
  claim,delivery,release,workerRunId});
 // Reuse the existing one-use format remediation only for the incident
 // the signed diagnostic actually owns. The legacy reader may return a
 // different blocked incident; that is not this wake's authority.
 const qualify=qualifyRemediation??(await import('./reality-shift-investigation-remediation-v1.js')).qualifyVerifiedInvestigationRemediation;
 const remediation=await qualify({db,env,shiftId:delivery.shift_id,workerRunId,
  expectedIncident:{owner_id:delivery.owner_id,shift_id:delivery.shift_id,
   incident_id:claim.diagnostic_incident_id,evidence_sha256:claim.diagnostic_evidence_sha256},
  call,fetchImpl}).catch(()=>null);
 const run=investigate??(await import('./reality-shift-continuity-auto-investigation-v1.js')).investigateOneSignedShiftContinuityIncident;
 const investigation=await run({
  db,env,shiftId:delivery.shift_id,workerRunId:workerRunId,
  diagnosticEvent:claim,fetchImpl,responseDeadline});
 let observation={status:'DIAGNOSTIC_INVESTIGATION_OUTCOME_UNVERIFIED',execution_authorized:false};
 if(investigation?.status==='SHIFT_CONTINUITY_INVESTIGATION_RECORDED'&&
  investigation.incident_id===claim.diagnostic_incident_id){
  observation=await call(db,'reality_observe_qualifier_architecture_diagnostic_v1',{
   p_shift_id:delivery.shift_id,p_event_id:delivery.event_id,p_worker_run_id:workerRunId,
   p_incident_id:investigation.incident_id,p_receipt_sha256:investigation.investigation_receipt_sha256},{fetchImpl});
 }
 const verified=observation?.status==='DIAGNOSTIC_INVESTIGATION_RECEIPT_READ_BACK_ORIGINAL_OPEN'&&
  observation.event_id===delivery.event_id&&observation.worker_run_id===workerRunId&&
  observation.incident_id===investigation.incident_id&&
  observation.investigation_receipt_sha256===investigation.investigation_receipt_sha256&&
  observation.independent_root_cause_verified===false&&observation.independent_review_required===true&&
  observation.execution_authorized===false&&observation.installation_authorized===false&&
  observation.replay_authorized===false&&observation.original_job_completed===false&&observation.production_changed===false;
 const status=verified?'DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED':'DIAGNOSTIC_INVESTIGATION_OUTCOME_UNVERIFIED';
 return {safeResult:status,body:{status,diagnostic_only:true,investigation,observation,
  verified_format_remediation:remediation?.status==='ONE_VERIFIED_FORMAT_REMEDIATION_INQUIRY_READY'&&
   remediation.incident_id===claim.diagnostic_incident_id?remediation:null}};
}

async function returnClaimedUniverseInvocationEvidence({db,claim,delivery,release,workerRunId,
 fetchImpl=fetch,call=shiftRpc,onCanonicalWrite}={}){
 requireClaimedUniverseRecoveryMode({key:'RETURN_VERIFIED_INVOCATION_OBSERVATIONS_NO_REPLAY',kind:'RESUME',
  claim,delivery,release,workerRunId});
 const scope=claim;
 const guard=await call(db,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:delivery.shift_id},{fetchImpl});
 const matches=guard?.obligations?.filter(x=>x.original_work_id===scope.original_work_id&&x.source_ref===scope.source_ref);
 const observation=matches?.[0]?.execution_spine_readback;
 if(scope.ledger_return_only!==true||guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'||
  guard.owner_id!==delivery.owner_id||guard.shift_id!==delivery.shift_id||
  guard.continuity_head_sha256!==scope.continuity_head_sha256||guard.revision!==scope.continuity_revision||
  guard.execution_authorized!==false||matches?.length!==1||
  matches[0].continuity_identity_verified!==true||matches[0].qualifier_digest_verified!==true||
  matches[0].source_proof_verified!==true||matches[0].independent_original_outcome_verified!==false||
  observation?.status!=='SIGNED_INVOCATION_OBSERVATIONS_READY_FOR_CANONICAL_RETURN'||
  observation.observation_sha256!==scope.observation_sha256||
  observation.provider_outcome_verified!==false||observation.replay_authorized!==false)
  throw Error('LEDGER_RETURN_CURRENT_EVIDENCE_UNVERIFIED');
 onCanonicalWrite?.();
 const written=await call(db,'reality_return_final_loop_invocation_observations_v1',{
  p_shift_id:delivery.shift_id,p_original_work_id:scope.original_work_id,p_worker_run_id:workerRunId,
  p_expected_head_sha256:scope.continuity_head_sha256,p_expected_revision:scope.continuity_revision},{fetchImpl});
 if(written?.status!=='FINAL_LOOP_SPINE_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'||
  written.canonical_return_committed!==true||written.revision!==scope.continuity_revision+1||
  written.observation_sha256!==scope.observation_sha256||written.execution_authorized!==false||
  written.replay_authorized!==false||written.original_job_completed!==false)
  return {safeResult:'LEDGER_RETURN_UNVERIFIED_NO_REPLAY',body:{status:'LEDGER_RETURN_UNVERIFIED_NO_REPLAY',ledger_return_only:true}};
 const after=await call(db,'reality_read_final_loop_shared_continuity_guard_v1',{p_shift_id:delivery.shift_id},{fetchImpl});
 const returned=after?.obligations?.filter(x=>x.original_work_id===scope.original_work_id&&x.source_ref===scope.source_ref);
 const readback=returned?.[0]?.execution_spine_readback;
 const verified=after?.status==='FINAL_LOOP_SHARED_CONTINUITY_CHECKED'&&after.owner_id===guard.owner_id&&
  after.shift_id===guard.shift_id&&after.continuity_root_id===guard.continuity_root_id&&
  after.continuity_head_sha256===written.continuity_head_sha256&&after.revision===written.revision&&
  after.execution_authorized===false&&returned?.length===1&&
  readback?.status==='SIGNED_INVOCATION_OBSERVATIONS_RETURNED_ORIGINAL_OPEN'&&
  readback.canonical_return_committed===true&&readback.canonical_return_event_id===written.event_id&&
  readback.canonical_return_head_sha256===written.continuity_head_sha256&&readback.observation_sha256===written.observation_sha256;
 const status=verified?'LEDGER_RETURN_INDEPENDENTLY_OBSERVED_ORIGINAL_OPEN':'LEDGER_RETURN_UNVERIFIED_NO_REPLAY';
 return {safeResult:status,body:{status,ledger_return_only:true,continuity_return:written}};
}

async function runClaimedContinuityIndependentReview(input){
 const {advanceOneShiftContinuityIndependentReview}=await import('./reality-shift-continuity-independent-review-v1.js');
 return advanceOneShiftContinuityIndependentReview(input);
}

// Keep the original historical owner in the provider observation; only the
// native isolated Ledger claim can bind it to the local owner and same shift.
async function runClaimedIsolatedCheckpointReview({db,env,scope,claim,checkpoint,call=shiftRpc,fetchImpl=fetch,reobserve}={}){
 const held=()=>freeze({status:'ISOLATED_CHECKPOINT_REVIEW_UNVERIFIED_NO_REPLAY',
  independent_review_receipt_recorded:false,execution_authorized:false,original_job_completed:false,
  installation_authorized:false,production_changed:false});
 if(env?.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||env?.VERCEL_ENV!=='preview'||
  db?.project!==env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF||
  db?.project===env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF||
  claim?.status!=='ISOLATED_EXACT_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||
  claim.owner_id!==scope?.owner_id||claim.shift_id!==scope.shift_id||claim.event_id!==scope.event_id||
  claim.reviewer_assignment_receipt_sha256!==checkpoint?.reviewer_assignment_receipt_sha256)return held();
 const args={p_claim_id:claim.claim_id,p_worker_run_id:claim.worker_run_id,p_event_id:scope.event_id};
 let read;
 try{read=await call(db,'reality_record_isolated_checkpoint_review_v1',args,{fetchImpl});}catch{return held();}
 const a=read?.reviewer_assignment,h=read?.historical_proof;
 if(read?.status!=='ISOLATED_INDEPENDENT_REVIEW_SCOPE_VERIFIED'||read.claim_id!==claim.claim_id||
  read.owner_id!==scope.owner_id||read.shift_id!==scope.shift_id||read.event_id!==scope.event_id||
  read.worker_run_id!==claim.worker_run_id||read.execution_authorized!==false||
  a?.assignment_receipt_sha256!==checkpoint.reviewer_assignment_receipt_sha256||
  a.review_event_id!==scope.event_id||a.reviewer_function_id!=='quality_security_reliability'||
  a.owner_id!==scope.owner_id||a.shift_id!==scope.shift_id||
  !h||h.shift_id!==scope.shift_id||h.incident_id!==a.historical_incident_id||
  h.original_work_id!==checkpoint.original_work_id||h.investigation_receipt_sha256!==a.investigation_receipt_sha256||
  h.triage_worker_run_id===claim.worker_run_id||
  !['original_work_id','source_ref','triage_event_id','triage_worker_run_id','continuity_root_id',
   'continuity_head_sha256','continuity_revision'].every(k=>h[k]===a[k])||
  !['review_authorized_by_reader','execution_authorized','replay_authorized','installation_authorized',
   'original_job_completed','production_changed'].every(k=>h[k]===false))return held();
 const verify=reobserve??(await import('./reality-shift-continuity-independent-review-v1.js')).reobservePinnedBuilderTriageEvidence;
 const observed=await verify({claim:{status:'SIGNED_CONTINUITY_PINNED_BUILDER_REVIEW_CLAIMED',
   owner_id:h.owner_id,shift_id:h.shift_id,incident_id:h.incident_id,claim_id:claim.claim_id,
   event_id:scope.event_id,worker_run_id:claim.worker_run_id,investigation_worker_run_id:h.triage_worker_run_id,
   original_work_id:h.original_work_id,source_ref:h.source_ref,continuity_root_id:h.continuity_root_id,
   continuity_head_sha256:h.continuity_head_sha256,continuity_revision:h.continuity_revision,
   investigation_receipt_sha256:h.investigation_receipt_sha256,pinned_builder_source_review:h,
   execution_authorized:false,replay_authorized:false,installation_authorized:false,
   production_changed:false,original_job_completed:false},
  reviewEventId:scope.event_id,workerRunId:claim.worker_run_id,shiftId:scope.shift_id,
  fetchImpl,token:String(env.REALITY_GITHUB_TOKEN||'').trim()});
 if(observed?.status!=='PINNED_BUILDER_TRIAGE_SOURCE_INDEPENDENTLY_REOBSERVED'||observed.historical_source_verified!==true)
  return held();
 const providerProof='sha256:'+createHash('sha256').update([
  'PINNED_BUILDER_TRIAGE_SOURCE_V1',scope.event_id,claim.worker_run_id,h.investigation_receipt_sha256,
  observed.pinned_release_sha,observed.source_tree_sha,observed.worker_source_blob_sha,h.source_bytes].join('|')).digest('hex');
 let recorded;
 try{
  // A write failure is ambiguous. Reread exactly once; do not replay.
  try{await call(db,'reality_record_isolated_checkpoint_review_v1',{...args,p_observation:{...observed,
   provider_proof_sha256:providerProof}},{fetchImpl});}catch{}
  recorded=await call(db,'reality_record_isolated_checkpoint_review_v1',args,{fetchImpl});
 }catch{return held();}
 if(recorded?.status!=='PINNED_HISTORICAL_SOURCE_REOBSERVED'||recorded.receipt_independently_reread!==true||
  recorded.independent_review_receipt_recorded!==true||recorded.historical_source_verified!==true||
  recorded.owner_id!==scope.owner_id||recorded.historical_owner_id!==h.owner_id||
  recorded.shift_id!==scope.shift_id||recorded.original_work_id!==h.original_work_id||
  recorded.claim_id!==claim.claim_id||recorded.review_event_id!==scope.event_id||
  recorded.review_worker_run_id!==claim.worker_run_id||recorded.investigation_receipt_sha256!==h.investigation_receipt_sha256||
  recorded.reviewer_assignment_receipt_sha256!==a.assignment_receipt_sha256||
  recorded.provider_proof_sha256!==providerProof||!/^sha256:[a-f0-9]{64}$/.test(recorded.independent_review_receipt_sha256||'')||
  !['current_execution_target_qualified','execution_authorized','replay_authorized','installation_authorized',
   'original_job_completed','production_changed'].every(k=>recorded[k]===false))return held();
 return freeze(recorded);
}

// The same durable independent evidence feeds Universe's next qualification;
// the transport never chooses settlement, retry, or another original.
function projectClaimedInvestigationReviewReturn({claim,delivery,review}={}){
 if(claim?.pinned_builder_review_only===true){
  const status='PINNED_HISTORICAL_SOURCE_REOBSERVED';
  const verified=delivery?.event_id===claim.event_id&&delivery?.owner_id===claim.owner_id&&
   delivery?.shift_id===claim.shift_id&&hasVerifiedEvidenceCapabilityOutcome(
    'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',status,{claimedReceipt:claim,review});
  if(!verified)return {safeResult:'PINNED_REVIEW_RECEIPT_SCOPE_UNVERIFIED_NO_REPLAY',
   body:{status:'PINNED_REVIEW_RECEIPT_SCOPE_UNVERIFIED_NO_REPLAY',independent_review_only:true}};
  return {safeResult:status,body:{status,independent_review_only:true,independent_review:review,
   maintenance_review_progress:freeze({stage:'HISTORICAL_SOURCE_REVIEWED_CURRENT_SOURCE_PENDING',
    original_work_id:review.original_work_id,shift_id:review.shift_id,review_receipt_sha256:review.independent_review_receipt_sha256,
    next_qualified_action:'VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW',
    current_source_checked:false,installation_authorized:false,original_job_completed:false,execution_authorized:false})}};
 }
 const verified=['SOURCE_MATCHED_NEEDS_FROZEN_TEST','SOURCE_CHANGED_NEEDS_FROZEN_TEST'].includes(review?.status)&&
  review.review_event_id===delivery.event_id&&review.independent_source_reobservation_completed===true&&
  review.independent_repair_test_completed===false&&review.previous_attempt_budget_preserved===true&&
  review.new_attempt_authorized===false&&review.replay_authorized===false&&review.execution_authorized===false&&
  review.original_job_completed===false&&review.installation_authorized===false&&review.production_changed===false;
 const providerArchived=review?.status==='SIGNED_PROVIDER_EVIDENCE_ARCHIVED_NOT_QUALIFIED'&&
  review.review_event_id===delivery.event_id&&review.historical_provider_signatures_verified===true&&
  review.provider_outcome_verified===false&&review.execution_authorized===false&&
  review.replay_authorized===false&&review.new_attempt_authorized===false&&
  review.original_job_completed===false&&review.production_changed===false;
 const next=review?.provider_decision?.final_loop_transition;
 const providerRoute=providerArchived&&next?.owner_id===delivery.owner_id&&
  next.shift_id===delivery.shift_id&&next.review_event_id===delivery.event_id&&
  next.original_work_id===review.original_work_id&&next.execution_authorized===false&&
  next.replay_authorized===false&&next.new_attempt_authorized===false&&
  next.original_job_completed===false&&next.verified_learning_eligible===false&&
  ['PROVIDER_COMMITTED_SETTLEMENT_QUALIFICATION_REQUIRED','PROVIDER_FENCED_SUCCESSOR_QUALIFICATION_REQUIRED'].includes(next.status);
 const settlement=providerRoute&&review.provider_settlement?.status==='PROVIDER_ORIGINAL_SETTLEMENT_COMMITTED_AWAITING_INDEPENDENT_READBACK'&&
  review.provider_settlement.original_job_completed===false&&review.provider_settlement.execution_authorized===false;
 const status=settlement?review.provider_settlement.status:providerRoute?next.status:
  providerArchived?'SIGNED_PROVIDER_REVIEW_EVIDENCE_ARCHIVED_ORIGINAL_OPEN':
  verified?'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN':'INDEPENDENT_INVESTIGATION_REVIEW_UNVERIFIED';
 return {safeResult:status,body:{status,independent_review_only:true,independent_review:review,
  ...(providerRoute?{final_loop_next_qualification:next}:{} )}};
}

async function observeClaimedHistoricalReviewCurrentSource(input){
 const {observeClaimedHistoricalReviewCurrentSource:verify}=await import('./reality-shift-continuity-independent-review-v1.js');
 return verify(input);
}

async function completeClaimedHistoricalReviewCurrentSource(input){
 const {completeClaimedHistoricalReviewCurrentSource:verify}=await import('./reality-shift-continuity-independent-review-v1.js');
 return verify(input);
}

async function runClaimedRecoveryWake({
 db,claim,delivery,release,guard,runId,leaseId,env=process.env,fetchImpl=fetch,callRpc
}={}){
 const scope=claim?.exact_recovery_scope;
 const denied=()=>freeze({status:'EXACT_SAME_ORIGINAL_RECOVERY_WAKE_UNVERIFIED',original_job_completed:false,
  installation_authorized:false,production_changed:false});
 if(!scope||env.VERCEL_ENV!=='preview'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='PREPARE_EXACT_SAME_ORIGINAL_RECOVERY'||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||
  claim.original_job_completed!==false||claim.production_changed!==false||
  delivery?.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  delivery.event_id!==scope.event_id||claim.event_id!==scope.event_id||
  delivery.owner_id!==scope.owner_id||delivery.shift_id!==scope.shift_id||claim.shift_id!==scope.shift_id||
  claim.worker_run_id!==runId||scope.worker_run_id!==runId||scope.lease_id!==leaseId||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.shift_id!==scope.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  guard.owner_id!==scope.owner_id||guard.shift_id!==scope.shift_id||guard.execution_authorized!==false||
  guard.original_job_completed!==false||guard.continuity_root_id!==scope.continuity_root_id||
  guard.continuity_head_sha256!==scope.continuity_head_sha256||guard.revision!==scope.continuity_revision)
  return denied();
 return prepareExactSameOriginalRecovery({scope,db,env,fetchImpl,callRpc});
}

import {shiftRpc,isShiftDatabaseTransportUnreachable} from './reality-governed-shift-boundary-v1.js';
import {installExactSignedGeneralOriginal} from './reality-general-original-auto-install-bridge-v1.js';
import {settleExactSignedGeneralOriginal} from './reality-general-original-auto-settlement-bridge-v1.js';

// Only the existing exact installer or independent verifier may act. A
// provider response cannot substitute for the independently stored receipt.
async function deliverExactOwnerApprovedOriginal({
 db,delivery,claim,release,guard,stage,commitContinuityReturn=false,env=process.env,fetchImpl=fetch,call=shiftRpc
}={}){
 const scope=claim?.exact_original_delivery_scope;
 const key=stage==='INSTALL'?'INSTALL_EXACT_OWNER_APPROVED_ORIGINAL':
  stage==='SETTLE'?'VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL':null;
 const held=()=>freeze({status:'EXACT_OWNER_APPROVED_ORIGINAL_DELIVERY_UNVERIFIED',
  original_job_completed:false,continuity_return_committed:false,production_changed:false});
 if(!scope||!delivery||!key||env.VERCEL_ENV!=='preview'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||env.VERCEL_GIT_COMMIT_SHA!==delivery?.release_sha||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||
  claim.production_changed!==false||scope.stage!==stage||delivery.kind!=='RESUME'||
  scope.event_id!==delivery.event_id||scope.event_id!==claim.event_id||
  scope.worker_run_id!==claim.worker_run_id||scope.owner_id!==delivery.owner_id||scope.shift_id!==delivery.shift_id||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==scope.worker_run_id||
  release.shift_id!==scope.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  guard.owner_id!==scope.owner_id||guard.shift_id!==scope.shift_id||
  guard.continuity_root_id!==scope.continuity_root_id||guard.continuity_head_sha256!==scope.continuity_head_sha256||
  guard.revision!==scope.continuity_revision||guard.execution_authorized!==false)
  return held();
 const args={scope,db,env,fetchImpl};
 const wakeArgs={p_event_id:scope.event_id,p_worker_run_id:scope.worker_run_id,p_lease_id:scope.lease_id};
 const opt={fetchImpl,timeoutMs:5000};
 if(stage==='INSTALL'){
  let install;
  if(commitContinuityReturn){
   // The canonical signed worker independently reads the exact owner
   // approval before invoking the existing installer. The broker still
   // owns the one-use write fence and any uncertain effect reconciliation.
   try{install=await call(db,'reality_read_general_original_install_scope_v1',wakeArgs,opt);}
   catch{return held();}
   if(install?.status!=='GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE'||
    install.owner_id!==scope.owner_id||install.shift_id!==scope.shift_id||install.original_work_id!==scope.original_work_id||
    !UUID.test(install.approval_receipt_id||'')||!UUID.test(install.attempt_id||'')||
    !['OWNER_APPROVED','INSTALL_INTENT_FENCED','SOURCE_INSTALLED','DEPLOYMENT_VERIFIED'].includes(install.phase)||
    install.installation_authorized!==true||install.original_job_completed!==false||install.production_changed!==false)
    return held();
  }
  const outcome=await installExactSignedGeneralOriginal(args);
  // A positive provider reply and a lost reply both require the same
  // independent, lease-bound ledger read. Approval and an intent fence
  // are not installation proof; neither may trigger another provider write.
  const lost=outcome.status==='GENERAL_INSTALL_PRIVILEGED_PROVIDER_UNVERIFIED';
  const providerReportsInstall=['GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT',
   'EXACT_SIGNED_ORIGINAL_INSTALL_ALREADY_RECORDED_NO_REPLAY'].includes(outcome.status);
  if(!commitContinuityReturn||(!lost&&!providerReportsInstall))return outcome;
  const heldInstall=()=>lost?outcome:freeze({status:'EXACT_SIGNED_INSTALLATION_LEDGER_READBACK_UNVERIFIED_NO_REPLAY',
   source_installed:false,original_job_completed:false,installation_authorized:false,
   provider_write_replayed:false,replay_authorized:false,production_changed:false});
  let observed;
  try{observed=await call(db,'reality_read_general_original_install_scope_v1',wakeArgs,opt);}
  catch{return heldInstall();}
  if(observed?.status!=='GENERAL_INSTALL_OWNER_APPROVED_SOURCE_SCOPE'||
   !['SOURCE_INSTALLED','DEPLOYMENT_VERIFIED'].includes(observed.phase)||
   !['owner_id','shift_id','original_work_id','approval_receipt_id','attempt_id'].every(k=>observed[k]===install[k])||
   observed.source_installed!==true||!(/^[a-f0-9]{40}$/).test(observed.installed_commit_sha||'')||
   (providerReportsInstall&&observed.installed_commit_sha!==outcome.installed_commit_sha)||
   observed.original_job_completed!==false||observed.production_changed!==false)
   return heldInstall();
  if(providerReportsInstall)return freeze({...outcome,durable_installation_reobserved:true,
   provider_write_replayed:false,replay_authorized:false});
  return freeze({status:'EXACT_SIGNED_ORIGINAL_INSTALL_RESPONSE_LOST_REOBSERVED_NO_REPLAY',
   original_work_id:scope.original_work_id,shift_id:scope.shift_id,installed_commit_sha:observed.installed_commit_sha,
   durable_installation_reobserved:true,provider_write_replayed:false,replay_authorized:false,
   installation_authorized:false,source_installed:true,original_job_completed:false,production_changed:false});
 }
 let settlement;
 if(commitContinuityReturn){
  // A settled original may still owe its return. Do not invoke the
  // installer or independent provider verifier again for that outcome.
  let current;
  try{current=await call(db,'reality_read_general_original_postinstall_scope_v1',wakeArgs,opt);}catch{return held();}
  if(current?.status==='GENERAL_POSTINSTALL_ALREADY_SETTLED'&&current.original_job_completed===true&&
   current.original_work_id===scope.original_work_id&&current.production_changed===false)
   settlement=current;
  else if(current?.status!=='GENERAL_POSTINSTALL_EXACT_ORIGINAL_PROVIDER_VERIFICATION_ELIGIBLE'||
   current.owner_id!==scope.owner_id||current.original_work_id!==scope.original_work_id||
   current.shift_id!==scope.shift_id||current.source_ref!==scope.source_ref||
   current.original_job_completed!==false||current.production_changed!==false)
   return held();
 }
 settlement??=await settleExactSignedGeneralOriginal(args);
 if(commitContinuityReturn&&settlement.status==='GENERAL_POSTINSTALL_PROVIDER_UNAVAILABLE'){
  // The verifier can commit settlement before its reply reaches this worker.
  // Re-observe under this same wake and lease; never invoke the verifier again.
  let observed;
  try{observed=await call(db,'reality_read_general_original_postinstall_scope_v1',wakeArgs,opt);}
  catch{observed=null;}
  if(observed?.status==='GENERAL_POSTINSTALL_ALREADY_SETTLED'&&
   observed.original_job_completed===true&&observed.original_work_id===scope.original_work_id&&
   UUID.test(observed.final_receipt_id||'')&&observed.production_changed===false)
   settlement=observed;
  // The exact final-receipt reader below still verifies owner, shift, source
  // and digest before the existing Continuity writer can append a return.
 }
 if(settlement.original_job_completed!==true)
  return freeze({...settlement,continuity_return_committed:false});
 if(!settlement.final_receipt_sha256&&!commitContinuityReturn)return held();
 if(!UUID.test(settlement.final_receipt_id||''))return held();
 let receipt;
 try{receipt=await call(db,'reality_read_exact_general_original_final_receipt_v1',{
  ...wakeArgs,p_receipt_id:settlement.final_receipt_id,p_evidence_sha256:settlement.final_receipt_sha256??null
 },opt)}catch{return held();}
 if(receipt?.status!=='EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN'||
  receipt.owner_id!==scope.owner_id||receipt.shift_id!==scope.shift_id||receipt.original_work_id!==scope.original_work_id||
  receipt.source_ref!==scope.source_ref||receipt.final_receipt_id!==settlement.final_receipt_id||
  !/^sha256:[a-f0-9]{64}$/.test(receipt.final_receipt_sha256||'')||
  (settlement.final_receipt_sha256!=null&&receipt.final_receipt_sha256!==settlement.final_receipt_sha256)||
  receipt.original_job_completed!==true||receipt.read_only!==true||receipt.execution_authorized!==false||
  receipt.production_changed!==false||receipt.continuity_return_committed!==false)return held();
 if(!commitContinuityReturn)return freeze({...receipt,continuity_return_committed:false});
 let returned;
 try{returned=await call(db,'reality_reconcile_exact_general_original_universe_return_v1',{
  ...wakeArgs,p_receipt_id:receipt.final_receipt_id,p_evidence_sha256:receipt.final_receipt_sha256
 },opt);}catch{
  // A write can commit before its response is lost. Use only the
  // independent, lease-bound canonical reader to resolve that ambiguity.
  // Never send the settlement or the Continuity write a second time.
  const observed=await readSignedOriginalWorkerContinuityReturn({
   db,claim,guard,runId:scope.worker_run_id,leaseId:scope.lease_id,call,fetchImpl,
   result:receipt,readbackAfterUncertainWrite:true});
  if(!observed)return freeze({...receipt,status:'EXACT_GENERAL_ORIGINAL_RETURN_NOT_VERIFIED'});
  return freeze({...receipt,status:'EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT',
   continuity_return_committed:true,continuity_root_id:scope.continuity_root_id,
   universe_return_event_id:observed.proof.universe_return_event_id,
   return_appended:false,new_authority_granted:false,new_effect_executed:false});
 }
 if(!['EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED','EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT'].includes(returned?.status)||
  returned.continuity_return_committed!==true||returned.original_job_completed!==true||
  returned.owner_id!==scope.owner_id||returned.shift_id!==scope.shift_id||
  returned.original_work_id!==scope.original_work_id||returned.source_ref!==scope.source_ref||
  returned.final_receipt_id!==receipt.final_receipt_id||returned.final_receipt_sha256!==receipt.final_receipt_sha256||
  returned.continuity_root_id!==scope.continuity_root_id||!UUID.test(returned.universe_return_event_id||'')||
  returned.new_effect_executed!==false||returned.new_authority_granted!==false||
  returned.execution_authorized!==false||returned.production_changed!==false)
  return freeze({...receipt,status:'EXACT_GENERAL_ORIGINAL_RETURN_NOT_VERIFIED'});
 return freeze(returned);
}

function isVerifiedOriginalDeliveryWakeResult(result){
 return result?.production_changed===false&&(
  result.status==='GENERAL_ORIGINAL_EXACT_SOURCE_INSTALLED_AWAITING_INDEPENDENT_SETTLEMENT'&&
   result.durable_installation_reobserved===true&&result.source_installed===true&&result.original_job_completed===false||
  result.status==='EXACT_SIGNED_ORIGINAL_INSTALL_ALREADY_RECORDED_NO_REPLAY'&&
   result.durable_installation_reobserved===true&&result.provider_write_attempted===false&&
   result.replay_authorized===false&&result.installation_authorized===false&&
   result.source_installed===true&&result.original_job_completed===false||
  result.status==='EXACT_SIGNED_ORIGINAL_INSTALL_RESPONSE_LOST_REOBSERVED_NO_REPLAY'&&
   result.durable_installation_reobserved===true&&result.provider_write_replayed===false&&
   result.replay_authorized===false&&result.installation_authorized===false&&
   result.source_installed===true&&result.original_job_completed===false||
  ['EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED','EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT'].includes(result.status)&&
   result.continuity_return_committed===true&&result.original_job_completed===true);
}

// Re-observe the native settlement through the existing Spine/Ledger
// verifier after the writer returns and before acknowledging the wake.
// A missing read never retries installation or settlement.
// Select the candidate from one exact canonical claim, never from the
// shift's candidate ordering. The existing atomic writer still owns the
// pre-event/causal reconciliation fence; this bridge cannot bypass it.
async function recordExactSignedFinalLoopCheckpoint({
 db,wake,claim,delivery,release,inspection,runId,leaseId,env=process.env,call=shiftRpc,fetchImpl=fetch
}={}){
 const denied=()=>freeze({status:'FINAL_LOOP_EXACT_SIGNED_CHECKPOINT_SCOPE_UNVERIFIED',
  evidence_checkpoint_acknowledged:false,successor_signed_wake_verified:false,
  execution_authorized:false,original_job_completed:false,production_changed:false});
 const scope=claim?.exact_checkpoint_scope;
 const guard=inspection?.shared_continuity_guard;
 if(!scope||env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED!=='true'||
  scope.decision!=='REFRESH'||scope.reason_code!=='CANONICAL_ACCEPTANCE_PENDING'||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||
  claim.production_changed!==false||claim.worker_run_id!==runId||scope.worker_run_id!==runId||scope.lease_id!==leaseId||
  claim.event_id!==scope.event_id||delivery?.kind!=='RESUME'||delivery.event_id!==scope.event_id||
  delivery.owner_id!==scope.owner_id||delivery.shift_id!==scope.shift_id||wake?.shift_id!==scope.shift_id||
  [runId,leaseId,scope.owner_id,scope.shift_id,scope.event_id,scope.continuity_root_id].some(x=>!UUID.test(x||''))||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.shift_id!==scope.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false||
  release.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||guard.execution_authorized!==false||
  guard.owner_id!==scope.owner_id||guard.shift_id!==scope.shift_id||
  guard.continuity_root_id!==scope.continuity_root_id||guard.continuity_head_sha256!==scope.continuity_head_sha256||
  guard.revision!==scope.continuity_revision||
  !/^work:[a-f0-9]{32}$/.test(scope.original_work_id||'')||typeof scope.source_ref!=='string')return denied();
 return recordOneFinalLoopEvidenceCheckpoint({db,wake,workerRunId:runId,inspection,
  exactCheckpointScope:scope,env,call,fetchImpl});
}

async function verifySignedOriginalWorkerContinuityReturn(input={}){
 // The exported worker boundary never accepts the internal recovery mode.
 return readSignedOriginalWorkerContinuityReturn({...input,readbackAfterUncertainWrite:false});
}
async function readSignedOriginalWorkerContinuityReturn({
 db,claim,guard,result,runId,leaseId,call=shiftRpc,fetchImpl=fetch,readbackAfterUncertainWrite=false
}={}){
 const scope=claim?.exact_original_delivery_scope;
 if(scope?.stage!=='SETTLE'||scope.worker_run_id!==runId||scope.lease_id!==leaseId||
  scope.event_id!==claim.event_id||claim.worker_run_id!==runId||
  !(readbackAfterUncertainWrite?
   result?.status==='EXACT_GENERAL_FINAL_RECEIPT_VERIFIED_FOR_CONTINUITY_RETURN'&&
    result.continuity_return_committed===false&&result.read_only===true:
   ['EXACT_GENERAL_ORIGINAL_RETURN_COMMITTED','EXACT_GENERAL_ORIGINAL_RETURN_ALREADY_PRESENT'].includes(result?.status)&&
    result.continuity_return_committed===true&&result.continuity_root_id===scope.continuity_root_id&&
    result.new_authority_granted===false&&result.new_effect_executed===false&&UUID.test(result.universe_return_event_id||''))||
  result.original_job_completed!==true||result.execution_authorized!==false||result.production_changed!==false||
  result.owner_id!==scope.owner_id||result.shift_id!==scope.shift_id||result.source_ref!==scope.source_ref||
  result.original_work_id!==scope.original_work_id||!UUID.test(result.final_receipt_id||'')||
  !/^sha256:[a-f0-9]{64}$/.test(result.final_receipt_sha256||''))return null;
 const input=inspectOperationalTriggerInput({scope,evidenceDigest:result.final_receipt_sha256,guard});
 if(!input)return null;
 const readExactReturn=()=>call(db,'reality_read_signed_original_worker_continuity_return_v1',{
  p_event_id:scope.event_id,p_worker_run_id:runId,p_lease_id:leaseId,
  p_receipt_id:result.final_receipt_id,p_receipt_sha256:result.final_receipt_sha256
 },{fetchImpl,timeoutMs:2300});
 let proof;
 try{proof=await readExactReturn();}catch(error){
  // Only the read can be retried, and only once on a transport failure.
  // Do not retry an explicit refusal, invoke the verifier again or replay a write.
  if(!isShiftDatabaseTransportUnreachable(error))return null;
  try{proof=await readExactReturn();}catch{return null;}
 }
 if(proof?.status!=='VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION'||
  proof.worker_event_id!==scope.event_id||proof.worker_run_id!==runId||
  proof.owner_id!==scope.owner_id||proof.shift_id!==scope.shift_id||
  proof.original_work_id!==scope.original_work_id||proof.source_ref!==scope.source_ref||
  proof.continuity_root_id!==scope.continuity_root_id||
  proof.final_receipt_id!==result.final_receipt_id||proof.final_receipt_sha256!==result.final_receipt_sha256||
  !UUID.test(proof.universe_return_event_id||'')||
  (!readbackAfterUncertainWrite&&proof.universe_return_event_id!==result.universe_return_event_id)||
  !/^sha256:[a-f0-9]{64}$/.test(proof.continuity_head_sha256||'')||
  !Number.isSafeInteger(proof.continuity_revision)||proof.continuity_revision<scope.continuity_revision||
  (proof.continuity_revision===scope.continuity_revision&&proof.continuity_head_sha256!==scope.continuity_head_sha256)||
  proof.next_action!=='RECONCILE_EXISTING_FINAL_RECEIPT_NO_REPLAY'||
  proof.read_only!==true||proof.execution_authorized!==false||proof.replay_authorized!==false||
  proof.production_changed!==false)return null;
 const signal=inspectOperationalTriggerReturn({input,status:'EXACT_SETTLEMENT_CANONICAL_CONTINUITY_READBACK_VERIFIED',
  nextAction:proof.next_action,providerWriteAttempted:false});
 return signal?freeze({proof,operational_trigger_signal:signal}):null;
}

// Consume the existing one-use wake and read back the candidate without
// claiming independent RED, provider execution, installation or settlement.
// An exact review never classifies unrelated staged originals.
async function readExactClaimedReviewRoutes({db,graph,continuity,delivery,call=shiftRpc,fetchImpl=fetch}={}){
 const g=continuity?.shared_continuity_guard,s=continuity?.event_resume_shadow;
 const denied=()=>freeze({status:'EXACT_SIGNED_STAGED_REVIEW_SCOPE_UNVERIFIED',routes:[],read_only:true,
  action_dispatched:false,original_job_completed:false,execution_authorized:false});
 if(delivery?.kind!=='RESUME'||!UUID.test(delivery.event_id||'')||
  graph?.status!=='UNIFIED_OWNER_JOB_CONTROL_READY'||graph.owner_id!==delivery.owner_id||graph.shift_id!==delivery.shift_id||
  continuity?.owner_id!==graph.owner_id||continuity.shift_id!==graph.shift_id||
  g?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||g.owner_id!==graph.owner_id||g.shift_id!==graph.shift_id||
  g.read_only!==true||g.execution_authorized!==false||g.original_job_completed!==false||
  !Array.isArray(g.handoffs)||!Array.isArray(graph.jobs)||
  !Array.isArray(s?.ready_event_refs)||s.event_dispatch_enabled!==false||s.execution_authorized!==false)
  return denied();
 const events=s.ready_event_refs.filter(x=>x?.event_id===delivery.event_id);
 const e=events[0];
 if(events.length!==1||e.event_kind!=='QUALIFIER_PROOF_CHANGED'||
  e.next_qualified_action!=='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'||
  e.continuity_head_sha256!==g.continuity_head_sha256||e.continuity_revision!==g.revision||
  e.executor_invoked!==false||e.execution_authorized!==false)return denied();
 const exact=x=>x?.source_ref===e.source_ref&&x.original_work_id===e.original_work_id;
 const hs=g.handoffs.filter(exact),jobs=graph.jobs.filter(exact);
 if(hs.length!==1||jobs.length!==1||jobs[0].independent_source_proof_verified!==true||
  hs[0].continuity_identity_verified!==true||hs[0].qualifier_digest_verified!==true||
  hs[0].qualifier_receipt_sha256!==e.source_receipt_sha256||hs[0].original_job_completed!==false||
  hs[0].execution_authorized!==false)return denied();
 const args={p_shift_id:graph.shift_id},opts={fetchImpl,timeoutMs:6000};
 const [staged,preflight]=await Promise.all([
  call(db,'reality_read_final_loop_pr_source_plans_v1',args,opts),
  call(db,'reality_read_final_loop_child_approval_preflight_v1',args,opts)
 ]);
 if(!Array.isArray(staged?.plans)||!Array.isArray(preflight?.plans))return denied();
 const plans=staged.plans.filter(x=>x?.source_ref===e.source_ref);
 if(plans.length!==1||plans[0].parent_original_work_id!==e.original_work_id)return denied();
 const approvals=preflight.plans.filter(x=>x?.source_ref===e.source_ref||x?.plan_id===plans[0].plan_id);
 const result=classifySignedFinalLoopStagedPlanActions({graph:{...graph,jobs},
  staged:{...staged,plans},preflight:{...preflight,plans:approvals},continuity});
 const route=result.routes?.[0];
 if(result.routes?.length!==1||route.next_registered_handler!=='VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'||
  route.canonical_execution_handoff?.status!=='CANONICAL_APPROVED_REVIEW_SCOPE_BOUND_CLAIM_REQUIRED'||
  route.child_execution_authorized!==false||route.handler_dispatched!==false)return denied();
 return result;
}

// Compatibility of the one native PR source is a read-only diagnostic.
// A draft/oversized native PR does not invalidate separately approved review.
async function readExactSignedPrSourceReadiness({graph,trigger,env=process.env,fetchImpl=fetch}={}){
 const h=trigger?.canonical_claim_handoff;
 const held=()=>freeze({status:'SIGNED_EXACT_PR_SOURCE_READINESS_UNVERIFIED',
  read_only:true,worker_claim_consumed:false,execution_authorized:false,original_job_completed:false});
 if(trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXACT_REVIEW_CLAIM_ROUTE_READY'||!h||
  h.owner_id!==graph?.owner_id||h.shift_id!==graph.shift_id||h.execution_authorized!==false||
  !Array.isArray(graph.jobs))return held();
 const jobs=graph.jobs.filter(j=>j.original_work_id===h.parent_original_work_id&&j.source_ref===h.source_ref&&
  j.source_proof_sha256===h.source_proof_sha256&&j.independent_source_proof_verified===true);
 if(jobs.length!==1)return held();
 try{
  const {inspectCurrentRileyPrReviewSourceReadiness,shouldFenceRileyPrClaimForObservedIncompatibility}
   =await import('./reality-riley-authorized-pr-review-job-v1.js');
  const exactGraph={...graph,jobs};
  const boundedFetch=(url,opt)=>fetchImpl(url,{...opt,signal:AbortSignal.timeout(4000)});
  const inspection=await inspectCurrentRileyPrReviewSourceReadiness({graph:exactGraph,
   env:{...env,REALITY_FINAL_LOOP_LARGE_PR_QUALIFICATION_SHADOW_ENABLED:'false'},fetchImpl:boundedFetch});
  const d=inspection.source_diagnostics?.[0];
  if(inspection.read_only!==true||inspection.original_job_completed!==false||
   inspection.worker_claim_consumed!==false||inspection.source_diagnostics?.length!==1||
   d.original_work_id!==h.parent_original_work_id||d.source_ref!==h.source_ref)return held();
  if(d.github_source_head_sha&&d.github_source_head_sha!==h.source_head_sha)
   return freeze({...held(),status:'SIGNED_EXACT_PR_SOURCE_HEAD_DRIFT_READ_ONLY'});
  return freeze({status:inspection.status,owner_id:h.owner_id,shift_id:h.shift_id,
   original_work_id:d.original_work_id,source_ref:d.source_ref,eligibility_status:d.eligibility_status,
   native_claim_fenced:shouldFenceRileyPrClaimForObservedIncompatibility({graph:exactGraph,inspection}),
   read_only:true,worker_claim_consumed:false,execution_authorized:false,original_job_completed:false});
 }catch{return held();}
}

async function readExactReviewedRecoveryDisposition({
 db,delivery,graph,stagedActions,trigger,guard,workerRunId,leaseId,release,childReview=null,env=process.env,call=shiftRpc,fetchImpl=fetch
}={}){
 const held=status=>freeze({status,read_only:true,original_job_completed:false,recovery_verified:false,
  execution_authorized:false,installation_authorized:false,production_changed:false});
 const h=trigger?.canonical_claim_handoff;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  trigger?.status!=='FINAL_LOOP_GOVERNED_TRIGGER_EXACT_REVIEW_CLAIM_ROUTE_READY'||
  trigger.execution_authorized_by_trigger!==false||!h||h.execution_authorized!==false||
  delivery?.kind!=='RESUME'||trigger.event_id!==delivery.event_id||delivery.owner_id!==graph?.owner_id||
  delivery.shift_id!==graph.shift_id||guard?.continuity_root_id!==h.continuity_root_id||
  guard.owner_id!==h.owner_id||guard.shift_id!==h.shift_id||guard.revision!==h.revision||
  guard.continuity_head_sha256!==h.continuity_head_sha256||guard.execution_authorized!==false||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==workerRunId||
  release.shift_id!==h.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false||
  !UUID.test(leaseId||''))return held('FINAL_LOOP_REVIEWED_RECOVERY_EXACT_EVENT_REQUIRED');
 const noLink=()=>held('FINAL_LOOP_REVIEWED_RECOVERY_EXACT_SOURCE_EVIDENCE_REQUIRED');
 try{
  const native=await call(db,'reality_read_exact_reviewed_recovery_source_v1',{
   p_event:delivery.event_id,p_run:workerRunId,p_lease:leaseId,p_release_sha:delivery.release_sha},{fetchImpl,timeoutMs:5000});
  if(native?.status!=='EXACT_REVIEWED_RECOVERY_SOURCE_BOUND_READ_ONLY'||native.event_id!==delivery.event_id||
   native.owner_id!==h.owner_id||native.shift_id!==h.shift_id||native.original_work_id!==h.parent_original_work_id||
   native.source_ref!==h.source_ref||native.continuity_root_id!==h.continuity_root_id||
   native.continuity_head_sha256!==h.continuity_head_sha256||native.execution_authorized!==false||
   !UUID.test(native.incident_id||'')||!/^sha256:[a-f0-9]{64}$/.test(native.independent_review_receipt_sha256||''))return noLink();
  const args={p_owner_id:h.owner_id},opts={fetchImpl,timeoutMs:5000};
  const [incidents,actions]=await Promise.all([
   call(db,'reality_read_owner_shift_continuity_incidents_v1',args,opts),
   call(db,'reality_read_owner_signed_shift_recovery_actions_v1',args,opts)]);
  if(!Array.isArray(incidents?.items)||!Array.isArray(actions?.items)||
   incidents.count!==incidents.items.length||actions.count!==actions.items.length)return noLink();
  const i=incidents.items.filter(x=>x.incident_id===native.incident_id&&x.shift_id===h.shift_id);
  const ac=actions.items.filter(x=>x.incident_id===native.incident_id&&x.shift_id===h.shift_id);
  if(i.length!==1||ac.length!==1||i[0].investigation_receipt_sha256!==native.investigation_receipt_sha256||
   ac[0].independent_review_receipt_sha256!==native.independent_review_receipt_sha256)return noLink();
  const classification=classifyRealityContinuityRecoveryHandoff({ownerId:h.owner_id,shiftId:h.shift_id,
   incidentsReadback:{...incidents,count:1,items:i},actionsReadback:{...actions,count:1,items:ac},
   exactReviewedSource:native});
  const route=planCategorizedContinuityRecovery({classification,ownerId:h.owner_id,shiftId:h.shift_id});
  const candidate=reconcileReviewedRecoveryToFinalLoopSource({graph,stagedActions,
   continuityClassification:classification,registeredRouting:route});
  return inspectFinalLoopRecoveryContinuation({candidate,childReview});
 }catch{return noLink();}
}

// Qualification can make an existing exact owner review ready. It cannot
// stage a different Chat candidate, publish a draft, or authorize install.
// Evidence of an exhausted review is a new investigation obligation,
// not a verdict on the tested code or permission to replay the review.
async function returnClaimedChatReviewEscalation({db,delivery,review,runId,leaseId,
 call=shiftRpc,fetchImpl=fetch}={}){
 const denied=()=>freeze({status:'EXACT_SIGNED_CHAT_REVIEW_ESCALATION_UNVERIFIED_NO_REPLAY',
  execution_authorized:false,replay_authorized:false,installation_authorized:false,
  original_job_completed:false,production_changed:false});
 if(review?.status!=='SIGNED_CHAT_RECOVERY_REVIEW_ESCALATION_REQUIRED'||
  !UUID.test(review.trigger_id||'')||!/^work:[a-f0-9]{32}$/.test(review.original_work_id||'')||
  !/^sha256:[a-f0-9]{64}$/.test(review.failure_receipt_sha256||'')||
  !UUID.test(delivery?.event_id||'')||!UUID.test(runId||'')||!UUID.test(leaseId||''))
  return denied();
 try{
  const r=await call(db,'reality_ack_exact_signed_chat_review_escalation_v1',{
   p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha,
   p_attempt:review.trigger_id,p_failure:review.failure_receipt_sha256},{fetchImpl,timeoutMs:5500});
  if(r?.status!=='EXACT_SIGNED_CHAT_REVIEW_STALL_OBSERVED'||r.wake_event_id!==delivery.event_id||
   r.worker_run_id!==runId||r.shift_id!==delivery.shift_id||r.trigger_id!==review.trigger_id||
   r.original_work_id!==review.original_work_id||r.failure_receipt_sha256!==review.failure_receipt_sha256||
   !UUID.test(r.incident_id||'')||!/^sha256:[a-f0-9]{64}$/.test(r.evidence_sha256||'')||
   r.durable_chat_goal_receipt_reobserved!==true||r.investigation_only!==true||
   ['execution_authorized','replay_authorized','original_job_completed','installation_authorized','production_changed']
    .some(k=>r[k]!==false))return denied();
  return freeze(r);
 }catch{return denied();}
}

async function runClaimedSignedChatGoal({db,claim,delivery,release,runId,leaseId,env=process.env,call=shiftRpc,fetchImpl=fetch,
 reviewMaintenanceTarget}={}){
 const denied=()=>freeze({status:'SIGNED_CHAT_FULL_GOAL_EXACT_WAKE_UNVERIFIED',
  original_job_completed:false,execution_authorized:false,installation_authorized:false,production_changed:false});
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  !['VERIFY_EXACT_SIGNED_CHAT_FULL_GOAL','RECORD_EXACT_SIGNED_CHAT_GOAL_GAP','INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET','GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT','PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW','STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE','RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY'].includes(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY)||
  delivery?.kind!=='RESUME'||delivery.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
  !UUID.test(delivery.event_id||'')||!UUID.test(delivery.owner_id||'')||!UUID.test(leaseId||'')||
  claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.event_id!==delivery.event_id||
  claim.shift_id!==delivery.shift_id||claim.worker_run_id!==runId||claim.execution_authorized!==false||
  claim.original_job_completed!==false||claim.production_changed!==false||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.shift_id!==delivery.shift_id||
  release.worker_run_id!==runId||release.release_sha!==delivery.release_sha||release.release_activated!==false)return denied();
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='RECONCILE_EXACT_EXPIRED_SAVED_CHAT_WORK_NO_REPLAY'){
  if(!/^work:[a-f0-9]{32}$/.test(claim.original_work_id||'')||
   !/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i.test(claim.source_ref||''))return denied();
  let receipt;
  try{receipt=await call(db,'reality_reconcile_exact_expired_chat_work_v1',{
   p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha
  },{fetchImpl,timeoutMs:5000});}catch{return denied();}
  if(receipt?.status!=='EXACT_EXPIRED_SAVED_CHAT_WORK_RECONCILED_NO_REPLAY'||
   receipt.wake_event_id!==delivery.event_id||receipt.owner_id!==delivery.owner_id||receipt.shift_id!==delivery.shift_id||
   receipt.original_work_id!==claim.original_work_id||claim.source_ref!=='supabase:reality_chat_messages:'+receipt.message_id||
   !UUID.test(receipt.request_id||'')||!UUID.test(receipt.claim_id||'')||receipt.durable_chat_goal_receipt_reobserved!==true||
   [receipt.execution_authorized,receipt.replay_authorized,receipt.installation_authorized,receipt.job_settled,
    receipt.original_job_completed,receipt.production_changed,receipt.new_shift_started].some(x=>x!==false))return denied();
  return freeze(receipt);
 }
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE'){
  const expectedSignedWake={...delivery,lease_id:leaseId};
  const {independentlyVerifySignedRecoverySyntax}=await import('./reality-signed-chat-recovery-syntax-verifier-v1.js');
  const syntax=await independentlyVerifySignedRecoverySyntax({db,env,shiftId:delivery.shift_id,workerRunId:runId,
   expectedSignedWake,call,fetchImpl});
  if(!['SIGNED_RECOVERY_PARSE_ONLY_VERIFIED','SIGNED_RECOVERY_SYNTAX_ALREADY_VERIFIED',
   'SIGNED_RECOVERY_SYNTAX_FENCED_RECONCILIATION_ONLY'].includes(syntax.status))return syntax;
  if(syntax.status==='SIGNED_RECOVERY_SYNTAX_FENCED_RECONCILIATION_ONLY'){
   const {requalifyOneFencedSignedChatProvider}=await import('./reality-signed-fenced-provider-requalification-v1.js');
   const requalified=await requalifyOneFencedSignedChatProvider({db,env,shiftId:delivery.shift_id,
    workerRunId:runId,expectedSignedWake,call,fetchImpl});
   if(!['SIGNED_FENCED_PROVIDER_NEW_SOURCE_RELEASE_NOT_YET_AVAILABLE',
    'SIGNED_FENCED_PROVIDER_INDEPENDENT_GITHUB_SOURCE_OR_REF_UNVERIFIED'].includes(requalified.status))
    return requalified;
  }
  const {stageNextSignedChatRecoveryQuarantine}=await import('./reality-chat-recovery-quarantine-publisher-v1.js');
  const published=await stageNextSignedChatRecoveryQuarantine({db,env,workerRunId:runId,expectedSignedWake,fetchImpl});
  if(!['RECOVERY_FENCED_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY','RECOVERY_GITHUB_BRANCH_EFFECT_UNKNOWN_NO_REPLAY'].includes(published.status)||
   published.provider_effect_settled!==false||published.write_replay_authorized!==false)return published;
  // The existing incident ledger can retain this exact unknown effect once
  // its native fence is old enough. This wake does not start investigation.
  try{
   const incident=await call(db,'reality_observe_exact_fenced_chat_transition_v1',{
    p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha,p_base:env.VERCEL_GIT_COMMIT_REF
   },{fetchImpl,timeoutMs:5000});
   if(incident?.status==='EXACT_SIGNED_FENCED_TRANSITION_OBSERVED'&&incident.wake_event_id===delivery.event_id&&
    incident.original_work_id===claim.original_work_id&&UUID.test(incident.incident_id||'')&&
    incident.durable_chat_goal_receipt_reobserved===true&&/^sha256:[a-f0-9]{64}$/.test(incident.evidence_sha256||'')&&
    ['provider_effect_known','provider_effect_replayed','execution_authorized','installation_authorized',
     'original_job_completed','production_changed'].every(k=>incident[k]===false))
    return freeze(incident);
  }catch{/* Preserve the existing fenced unknown outcome. */}
  return published;
 }
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW'){
  const target=claim.exact_maintenance_target_review_scope;
  if(target!=null){
   const artifact=target.exact_target_review_artifact;
   if(target.event_id!==delivery.event_id||target.worker_run_id!==runId||target.lease_id!==leaseId||
    target.release_sha!==delivery.release_sha||artifact?.owner_id!==delivery.owner_id||
    artifact.shift_id!==delivery.shift_id||!/^work:[a-f0-9]{32}$/.test(target.original_work_id||'')||
    (claim.original_work_id!=null&&target.original_work_id!==claim.original_work_id)||
    (claim.source_ref!=null&&artifact.source_ref!==claim.source_ref))return denied();
   try{
    const review=reviewMaintenanceTarget??(await import('./reality-signed-maintenance-verified-artifact-handoff-v1.js')).independentlyReviewSignedMaintenanceInstallTarget;
    const reviewed=await review({db,env,shiftId:delivery.shift_id,
     workerRunId:runId,expectedArtifact:artifact,fetchImpl});
    if(!reviewed||!['owner_id','shift_id','source_ref','maintenance_id','candidate_commit_sha','candidate_source_blob_sha',
      'case_ci_receipt_sha256','artifact_receipt_sha256','github_artifact_digest'].every(k=>artifact[k]!=null&&reviewed[k]===artifact[k])||
      reviewed.install_target_verified!==true||reviewed.installation_authorized!==false||reviewed.owner_approval_ready!==false||
     reviewed.original_job_completed!==false||reviewed.production_changed!==false||
     !/^sha256:[a-f0-9]{64}$/.test(reviewed.target_review_receipt_sha256||''))return denied();
    const ack=await call(db,'reality_ack_exact_maintenance_target_review_wake_v1',{
     p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha,
     p_review_receipt:reviewed.target_review_receipt_sha256},{fetchImpl,timeoutMs:5000});
    if(ack?.status!=='EXACT_MAINTENANCE_TARGET_REVIEW_RECEIPT_REOBSERVED'||
     ack.wake_event_id!==delivery.event_id||ack.worker_run_id!==runId||
     ack.target_review_receipt_sha256!==reviewed.target_review_receipt_sha256||
     ack.durable_maintenance_target_review_reobserved!==true||
     [ack.execution_authorized,ack.owner_approval_ready,ack.installation_authorized,ack.original_job_completed,ack.production_changed].some(x=>x!==false))
     return denied();
    return freeze({...ack,original_work_id:target.original_work_id,install_target_verified:true});
   }catch{return denied();}
  }
  const {stageGeneralizedVerifiedOriginalInstallReview}=await import('./reality-generalized-original-install-review-v1.js');
  return stageGeneralizedVerifiedOriginalInstallReview({db,env,workerRunId:runId,
   expectedSignedWake:{...delivery,lease_id:leaseId},callRpc:call,fetchImpl});
 }
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='GENERATE_EXACT_SIGNED_CHAT_RECOVERY_DRAFT'){
  let rejection;
  try{
   rejection=await call(db,'reality_read_exact_signed_chat_model_rejection_reentry_v1',{
    p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha
   },{fetchImpl,timeoutMs:5000});
  }catch{return denied();}
  if(rejection?.status==='SIGNED_CHAT_REJECTED_ORIGINAL_REENTRY_INDEPENDENT_CI_DUE'){
   const {advanceInvestigatedSignedModelRejection}=await import('./reality-signed-model-rejection-reentry-v1.js');
   return advanceInvestigatedSignedModelRejection({db,env,shiftId:delivery.shift_id,workerRunId:runId,
    expectedSignedWake:{...delivery,lease_id:leaseId,original_work_id:claim.original_work_id},call,fetchImpl});
  }
  if(rejection?.status!=='NO_INDEPENDENTLY_INVESTIGATED_SIGNED_MODEL_REJECTION_DUE')return denied();
  const {generateNextSignedChatDevelopmentDraft}=await import('./reality-chat-new-development-worker-v1.js');
  const draft=await generateNextSignedChatDevelopmentDraft({db,env,workerRunId:runId,recoveryMode:true,
   expectedSignedWake:{...delivery,lease_id:leaseId},callRpc:call,fetchImpl});
  if(draft?.status!=='SIGNED_CHAT_RECOVERY_CODE_DRAFT_GENERATED'||!UUID.test(draft.trigger_id||'')||
   !/^sha256:[a-f0-9]{64}$/.test(draft.candidate_sha256||'')||draft.installation_authorized!==false||
   draft.original_job_completed!==false||draft.production_changed!==false)return denied();
  let receipt;
  try{receipt=await call(db,'reality_ack_exact_signed_chat_recovery_draft_v1',{
   p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha,
   p_attempt:draft.trigger_id,p_candidate_sha256:draft.candidate_sha256},{fetchImpl,timeoutMs:6000});}
  catch{return denied();}
  if(receipt?.status!=='EXACT_SIGNED_CHAT_RECOVERY_DRAFT_REOBSERVED'||receipt.wake_event_id!==delivery.event_id||
   receipt.trigger_id!==draft.trigger_id||receipt.original_work_id!==draft.original_work_id||
   receipt.candidate_sha256!==draft.candidate_sha256||receipt.original_job_completed!==false||
   receipt.installation_authorized!==false||receipt.production_changed!==false)return denied();
  return freeze({...draft,wake_event_id:delivery.event_id,durable_chat_goal_receipt_reobserved:true,execution_authorized:false});
 }
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='INDEPENDENTLY_REVIEW_EXACT_SIGNED_CHAT_RECOVERY_TARGET'){
  const {independentlyReviewOneSignedChatRecoveryTarget}=await import('./reality-signed-chat-recovery-target-review-v1.js');
  const review=await independentlyReviewOneSignedChatRecoveryTarget({db,env,workerRunId:runId,
   expectedSignedWake:{...delivery,lease_id:leaseId},callRpc:call,fetchImpl});
  if(review?.status==='SIGNED_CHAT_RECOVERY_REVIEW_ESCALATION_REQUIRED')
   return returnClaimedChatReviewEscalation({db,delivery,review,runId,leaseId,call,fetchImpl});
  return review;
 }
 if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='RECORD_EXACT_SIGNED_CHAT_GOAL_GAP'){
  const r=await call(db,'reality_record_exact_signed_chat_goal_gap_v1',{
   p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha},{fetchImpl,timeoutMs:8000});
  if(r?.status!=='CHAT_DEVELOPMENT_GOAL_GAP_SOURCE_BOUND_RECEIPTED'||
   r.wake_event_id!==delivery.event_id||r.owner_id!==delivery.owner_id||!/^work:[a-f0-9]{32}$/.test(r.original_work_id||'')||
   r.durable_chat_goal_receipt_reobserved!==true||!/^sha256:[a-f0-9]{64}$/.test(r.receipt_sha256||'')||
   r.feature_acceptance_verified!==false||r.installation_authorized!==false||
   r.original_job_completed!==false||r.production_changed!==false)return denied();
  return freeze({...r,execution_authorized:false,owner_approval_ready:false});
 }
 const {advanceSignedChatFullGoalAcceptance}=await import('./reality-signed-chat-full-goal-acceptance-v1.js');
 return advanceSignedChatFullGoalAcceptance({db,env,shiftId:delivery.shift_id,workerRunId:runId,
  expectedSignedWake:{...delivery,lease_id:leaseId},call,fetchImpl});
}

// Admission of a source creates an obligation, never authority to execute
// it. A provider timeout requires exact ledger readback, not another claim.
function qualifyExactCurrentShiftAdmissionReturn({proposal,admission,graph,staged,claim}={}){
 const denied=()=>freeze({status:'SOURCE_ADMISSION_CANONICAL_READBACK_REQUIRED',read_only:true,
  automatic_retry_permitted:false,original_job_completed:false,execution_authorized:false,production_changed:false});
 if(claim?.status!=='EXACT_SOURCE_ADMISSION_EVENT_CLAIMED'||claim.execution_authorized!==false||
  claim.owner_id!==proposal?.owner_id||claim.shift_id!==proposal.shift_id||
  claim.source_plan_id!==proposal.source_plan_id||claim.source_ref!==proposal.source_ref||
  !UUID.test(claim.event_id||'')||!UUID.test(claim.worker_run_id||'')||
  admission?.execution_authorized!==false||admission.original_job_completed!==false||admission.production_changed!==false||
  admission.owner_approval_granted!==false||admission.child_original_admitted!==false)return denied();
 return verifyQualifiedSourceAdmissionReadback({proposal,admission,graph,staged});
}

async function stageClaimedOriginalLineage({
 db,delivery,claim,release,guard,direction,runId,leaseId,env=process.env,call=shiftRpc,fetchImpl=fetch,
 graph,wakeReceipt,responseDeadline
}={}){
 const key='VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI';
 const denied=()=>freeze({status:'EXACT_SIGNED_ORIGINAL_LINEAGE_UNVERIFIED_NO_REPLAY',source_reconciled:false,
  original_job_completed:false,execution_authorized:false,installation_authorized:false,production_changed:false});
 if(env.VERCEL_ENV!=='preview'||env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!==key||env.VERCEL_GIT_COMMIT_SHA!==delivery?.release_sha||
  direction?.status!=='FINAL_LOOP_GOVERNED_ORIGINAL_LINEAGE_EVIDENCE_DUE'||direction.next_action!==key||
  direction.dispatch_permitted!==false||direction.execution_authorized_by_trigger!==false||
  !UUID.test(direction.event_id||'')||!UUID.test(runId||'')||!UUID.test(leaseId||'')||
  claim?.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.worker_run_id!==runId||
  claim.event_id!==delivery.event_id||claim.shift_id!==delivery.shift_id||claim.execution_authorized!==false||
  claim.original_job_completed!==false||claim.production_changed!==false||
  delivery.kind!=='RESUME'||delivery.event_id!==direction.event_id||
  delivery.owner_id!==direction.owner_id||delivery.shift_id!==direction.shift_id||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.release_sha!==delivery.release_sha||release.shift_id!==direction.shift_id||release.release_activated!==false||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||guard.execution_authorized!==false||
  guard.original_job_completed!==false||guard.owner_id!==direction.owner_id||guard.shift_id!==direction.shift_id||
  guard.continuity_root_id!==direction.continuity_root_id||guard.revision!==direction.continuity_revision||
  guard.continuity_head_sha256!==direction.continuity_head_sha256)return denied();
 let gate;
 try{gate=await call(db,'reality_read_exact_signed_original_lineage_scope_v1',{
  p_event:delivery.event_id,p_run:runId,p_lease:leaseId,p_sha:delivery.release_sha},{fetchImpl,timeoutMs:5000});}
 catch{return denied();}
 if(gate?.status!=='EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE'||gate.read_only!==true||
  gate.execution_authorized!==false||gate.installation_authorized!==false||gate.original_job_completed!==false||
  !UUID.test(gate.existing_maintenance_id||'')||gate.next_action!==key||
  !['owner_id','shift_id','original_work_id','source_ref','event_id','continuity_root_id','continuity_head_sha256',
   'continuity_revision','qualifier_receipt_sha256'].every(k=>gate[k]===direction[k]))return denied();
 const {stageVerifiedSignedOriginalLineagePacket}=await import('./reality-signed-original-lineage-packet-v1.js');
 const lineage=await stageVerifiedSignedOriginalLineagePacket({db,env,gate,shiftId:direction.shift_id,workerRunId:runId,
  expectedContinuityRootId:direction.continuity_root_id,expectedSignedWake:{event_id:delivery.event_id,
   lease_id:leaseId,release_sha:delivery.release_sha},call,fetchImpl});
 if(lineage?.source_reconciled!==true)return lineage;
 let qualifiedLineage=lineage;
 // An independent provider observation may enrich this same source's inbox
 // entry; it cannot change the signed lineage outcome or authorize execution.
 try{
  const {observeQualifiedInternalBusinessSource}=await import('./reality-signed-internal-business-source-readback-v1.js');
  const observation=await observeQualifiedInternalBusinessSource({db,gate,lineage,workerRunId:runId,env,fetchImpl});
  if(observation?.internal_company_provider_source_verified===true)
   qualifiedLineage=freeze({...lineage,internal_company_source_observation:observation});
 }catch{/* Keep the independently read exact lineage if the provider is unavailable. */}
 // Qualification uses only the signed source from this lane, never weekly
 // intake, and never turns a proof into authority. Do not delay closeout
 // when the optional read is too close to the worker deadline.
 if(Number.isFinite(responseDeadline)&&responseDeadline-Date.now()>=17000){
  try{
   const {qualifyExactSignedRepairOpportunity}=await import('./reality-governed-automatic-repair-qualification-v1.js');
   const qualified=await qualifyExactSignedRepairOpportunity({db,env,graph,originalGate:gate,wakeReceipt,
    expectedSourceRef:gate.source_ref,shiftId:direction.shift_id,workerRunId:runId,call,fetchImpl});
   let ownerScopeHandoff=null;
   // Do not ask for scope already included in the existing warrant. If this
   // exact independently qualified repair lacks one, use the existing Chat card.
   if(qualified?.status==='AUTOMATIC_VERIFIED_REPAIR_OPPORTUNITIES_QUALIFIED'&&
    qualified.owner_id===gate.owner_id&&qualified.shift_id===gate.shift_id&&
    qualified.work_orders?.length===1&&qualified.work_orders[0].source_ref===gate.source_ref&&
    qualified.work_orders[0].owner_scope_decision_ready===true&&
    qualified.work_orders[0].inside_existing_original_warrant===false&&responseDeadline-Date.now()>=16000){
    try{
     const {advanceSignedRepairScopeOwnerHandoff}=await import('./reality-signed-repair-scope-handoff-v1.js');
     ownerScopeHandoff=await advanceSignedRepairScopeOwnerHandoff({db,env,graph,qualification:qualified,
      shiftId:gate.shift_id,workerRunId:runId,call,fetchImpl});
    }catch{/* Never promote an uncertain preparation into an approval. */}
   }
   qualifiedLineage=freeze({...qualifiedLineage,automatic_repair_work_order_qualification:qualified,
    ...(ownerScopeHandoff?{signed_repair_owner_scope_handoff:ownerScopeHandoff}:{})});
  }catch{/* The verified lineage receipt survives an unavailable optional reader. */}
 }
 return qualifiedLineage;
}

async function runClaimedMaintenanceCandidateWake({
 db,claim,delivery,release,guard,runId,leaseId,env=process.env,fetchImpl=fetch,
 generate,call=shiftRpc
}={}){
 const scope=claim?.exact_repair_candidate_scope;
 const denied=()=>freeze({status:'EXACT_SIGNED_REPAIR_CANDIDATE_WAKE_UNVERIFIED_NO_REPLAY',
  original_job_completed:false,execution_authorized:false,installation_authorized:false,production_changed:false});
 if(!scope||env.VERCEL_ENV!=='preview'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='CANONICAL_BENCHMARK_PREVIEW'||
  env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY!=='GENERATE_EXACT_SIGNED_MAINTENANCE_REPAIR_CANDIDATE'||
  !/^[a-f0-9]{40}$/.test(scope.release_sha||'')||env.VERCEL_GIT_COMMIT_SHA!==scope.release_sha||
  claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||claim.execution_authorized!==false||
  claim.original_job_completed!==false||claim.production_changed!==false||
  delivery?.kind!=='RESUME'||delivery.event_id!==scope.event_id||claim.event_id!==scope.event_id||
  delivery.owner_id!==scope.owner_id||delivery.shift_id!==scope.shift_id||claim.shift_id!==scope.shift_id||
  claim.worker_run_id!==runId||scope.worker_run_id!==runId||scope.lease_id!==leaseId||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.shift_id!==scope.shift_id||release.release_sha!==scope.release_sha||delivery.release_sha!==scope.release_sha||
  release.release_activated!==false||
  guard?.status!=='FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY'||
  guard.owner_id!==scope.owner_id||guard.shift_id!==scope.shift_id||guard.execution_authorized!==false||
  guard.original_job_completed!==false||guard.continuity_root_id!==scope.continuity_root_id||
  guard.continuity_head_sha256!==scope.continuity_head_sha256||guard.revision!==scope.continuity_revision)
  return denied();
 // The existing builder pulls in Universe-backed adapters; resolving it here
 // keeps that dependency out of the signed worker's module initialization.
 const invoke=generate??(await import('./reality-signed-maintenance-repair-model-candidate-v1.js')).generateOneSignedMaintenanceRepairCandidate;
 const candidate=await invoke({db,env,shiftId:scope.shift_id,workerRunId:runId,
  expectedSignedScope:scope,fetchImpl,call});
 if(candidate?.status!=='SIGNED_MAINTENANCE_REPAIR_CODE_CANDIDATE_RECORDED'||
  candidate.maintenance_id!==scope.maintenance_id||candidate.original_work_id!==scope.original_work_id||
  candidate.shift_id!==scope.shift_id||candidate.owner_id!==scope.owner_id||candidate.source_ref!==scope.source_ref||
  !UUID.test(candidate.request_id||'')||!/^sha256:[a-f0-9]{64}$/.test(candidate.candidate_receipt_sha256||'')||
  candidate.independent_frozen_red_verified!==false||candidate.independent_ci_verified!==false||
  candidate.original_job_completed!==false||candidate.installation_authorized!==false||candidate.production_changed!==false)
  return denied();
 let proof;
 try{
  proof=await call(db,'reality_read_exact_signed_maintenance_candidate_return_v1',{
   p_event_id:scope.event_id,p_worker_run_id:runId,p_lease_id:leaseId,p_request_id:candidate.request_id,
   p_candidate_receipt_sha256:candidate.candidate_receipt_sha256},{fetchImpl,timeoutMs:5000});
 }catch{return denied();}
 if(proof?.status!=='EXACT_SIGNED_MAINTENANCE_CANDIDATE_RETURN_VERIFIED'||
  !['event_id','worker_run_id','owner_id','shift_id','maintenance_id','original_work_id','source_ref',
   'continuity_head_sha256','continuity_revision'].every(k=>proof[k]===scope[k])||
  proof.request_id!==candidate.request_id||proof.candidate_receipt_sha256!==candidate.candidate_receipt_sha256||
  proof.installation_authorized!==false||proof.independent_frozen_red_verified!==false||
  proof.original_job_completed!==false||proof.production_changed!==false)
  return denied();
 return freeze({...proof,execution_authorized:false,next_action:'INDEPENDENTLY_REPRODUCE_CASE_SPECIFIC_FAILURE_BEFORE_TESTING_CANDIDATE',
  final_loop_governed_engineering:projectSignedEngineeringReceipt({scope,receipt:proof,kind:'CANDIDATE'})});
}

// Only a signed, exact review wake can publish the contract already bound
// by the independent review release. No runner or approval is invoked here.
async function publishClaimedPreparedAssertionReview({
 db,claim,delivery,release,runId,leaseId,call=shiftRpc,fetchImpl=fetch
}={}){
 const q=claim?.exact_prepared_assertion_review_scope;
 const HASH=/^sha256:[a-f0-9]{64}$/;
 if(!q||claim.status!=='CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED'||
  claim.execution_authorized!==false||claim.original_job_completed!==false||claim.production_changed!==false||
  q.event_id!==claim.event_id||q.event_id!==delivery?.event_id||delivery.kind!=='RESUME'||
  q.worker_run_id!==runId||claim.worker_run_id!==runId||q.lease_id!==leaseId||
  q.owner_id!==delivery.owner_id||q.shift_id!==delivery.shift_id||
  ![q.approval_request_id,q.event_id,runId,leaseId].every(x=>UUID.test(x||''))||
  !HASH.test(q.reviewed_assertion_sha256||'')||!HASH.test(q.frozen_test_source_sha256||'')||
  release?.status!=='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'||release.worker_run_id!==runId||
  release.shift_id!==q.shift_id||release.release_sha!==delivery.release_sha||release.release_activated!==false)
  return null;
 try{
  const r=await call(db,'reality_publish_exact_prepared_ci_assertion_review_v1',{
   p_request_id:q.approval_request_id,p_review_event_id:q.event_id,p_worker_run_id:runId,
   p_lease_id:leaseId,p_contract:q.contract},{fetchImpl,timeoutMs:6000});
  if(r?.status!=='EXACT_PREPARED_CI_REVIEWED_ASSERTION_VERIFIED_READ_ONLY'||
   !['approval_request_id','owner_id','shift_id','original_work_id','source_ref','maintenance_id','preparation_receipt_sha256',
    'frozen_test_source_sha256','reviewed_assertion_sha256','continuity_root_id','continuity_head_sha256','continuity_revision']
    .every(k=>r[k]===q[k])||r.review_event_id!==q.event_id||r.independent_reviewer_worker_run_id!==runId||
   r.reviewer_lease_id!==leaseId||r.read_only!==true||r.execution_authorized!==false||r.installation_authorized!==false)
   return null;
  return freeze({status:r.status,approval_request_id:r.approval_request_id,original_work_id:r.original_work_id,
   reviewed_assertion_sha256:r.reviewed_assertion_sha256,read_only:true,execution_authorized:false,
   installation_authorized:false,original_job_completed:false,production_changed:false});
 }catch{return null;}
}

async function runClaimedOriginalDeliveryWake({runId,leaseId,env=process.env,...args}={}){
 const scope=args.claim?.exact_original_delivery_scope;
 const stage={INSTALL_EXACT_OWNER_APPROVED_ORIGINAL:'INSTALL',
  VERIFY_AND_SETTLE_EXACT_OWNER_APPROVED_ORIGINAL:'SETTLE'}[env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY];
 if(!scope||!stage||scope.stage!==stage||scope.worker_run_id!==runId||scope.lease_id!==leaseId)
  return freeze({status:'EXACT_ORIGINAL_DELIVERY_WAKE_UNVERIFIED',original_job_completed:false,production_changed:false});
 return deliverExactOwnerApprovedOriginal({...args,stage,env,commitContinuityReturn:true});
}

// Isolated readers can acknowledge independently exported history without
// consuming the benchmark's warrant, claim, owner session, or worker lease.
// The digest is pinned by the trusted release configuration after independent
// readback, never inferred from the row or accepted as a conversational input.
export async function readIsolatedHistoricalCheckpoint({db,session,decision,env=process.env,fetchImpl=fetch}={}){
 if(session?.config?.url!==db?.url)return null;
 return readIsolatedCheckpointEvidence({db,ownerId:session?.user_id,decision,env,fetchImpl});
}

// Read the bound history again before consuming an independently read exact
// isolated approval. This proves scope; it never reconstructs a live warrant
// or reports a runnable shift graph for the archived record.
export async function readIsolatedSignedCheckpointScope({db,scope,receipt,env=process.env,fetchImpl=fetch}={}){
 const approved=receipt?.runtime_scope;
 if(scope?.kind!=='DIAGNOSTIC'||receipt?.status!=='EXACT_PREVIEW_RELEASE_OWNER_APPROVED'||
  receipt.authority_origin!=='EXACT_ISOLATED_OWNER_CHAT_APPROVAL'||
  receipt.target_environment!=='ISOLATED_PREVIEW'||receipt.production_change_permitted!==false||
  approved?.authority_lane!=='ISOLATED_HISTORICAL_CHECKPOINT'||
  approved.execution_wake_claimed!==false||approved.replay_authorized!==false||
  approved.installation_authorized!==false||approved.production_changed!==false||
  !['owner_id','shift_id','release_sha','plan_fingerprint','event_id','nonce'].every(k=>approved[k]===scope[k])||
  approved.archived_evidence_event_id!==env.REALITY_ISOLATED_HISTORY_UNIVERSE_EVENT_ID||
  approved.runtime_database_project_ref!==db?.project)return null;
 const h=await readIsolatedCheckpointEvidence({db,ownerId:scope.owner_id,
  decision:{shift_id:scope.shift_id,incident_id:env.REALITY_ISOLATED_HISTORY_LOCAL_INCIDENT_ID},env,fetchImpl});
 const p=h?.past;
 if(!p||h.execution_authorized!==false||
  !['original_work_id','source_ref','continuity_head_sha256','continuity_revision',
    'investigation_receipt_sha256','verified_export_sha256'].every(k=>p[k]===approved[k]))return null;
 const assignment=approved.reviewer_assignment;
 if(assignment?.schema!=='reality-isolated-checkpoint-independent-reviewer-assignment-v1'||
  assignment.reviewer_function_id!=='quality_security_reliability'||
  assignment.required_capability!=='INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY'||
  assignment.review_event_id!==scope.event_id||assignment.release_sha!==scope.release_sha||
  assignment.owner_id!==scope.owner_id||assignment.shift_id!==scope.shift_id||
  assignment.archived_evidence_event_id!==approved.archived_evidence_event_id||
  assignment.historical_incident_id!==p.historical_incident_id||
  !['original_work_id','source_ref','triage_event_id','triage_worker_run_id','continuity_root_id',
    'continuity_head_sha256','continuity_revision','investigation_receipt_sha256','verified_export_sha256']
    .every(k=>assignment[k]===p[k])||
  !/^sha256:[a-f0-9]{64}$/.test(assignment.assignment_receipt_sha256||'')||
  !['independent_review_recorded','execution_authorized','replay_authorized','installation_authorized','production_changed']
    .every(k=>assignment[k]===false))return null;
 return freeze({status:'EXACT_ISOLATED_SIGNED_CHECKPOINT_SCOPE_VERIFIED',shift_id:scope.shift_id,
  original_work_id:p.original_work_id,archived_evidence_event_id:approved.archived_evidence_event_id,
  reviewer_assignment_receipt_sha256:assignment.assignment_receipt_sha256,
  read_only:true,execution_authorized:false,replay_authorized:false,installation_authorized:false,
  production_changed:false});
}

async function readIsolatedCheckpointEvidence({db,ownerId,decision,env,fetchImpl}){
 const uuid=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
 const sha=/^[a-f0-9]{40}$/;
 const hash=/^sha256:[a-f0-9]{64}$/;
 const project=env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF;
 const origin=env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF;
 const url='https://'+project+'.supabase.co';
 const key=String(env.REALITY_UNIVERSE_PERSISTENCE_KEY||'').trim();
 const event=env.REALITY_ISOLATED_HISTORY_UNIVERSE_EVENT_ID;
 const expected=env.REALITY_ISOLATED_HISTORY_EXPORT_SHA256;
 if(env.VERCEL_ENV!=='preview'||
  env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||
  env.REALITY_ISOLATED_HISTORY_READ_ENABLED!=='true'||
  !/^[a-z]{20}$/.test(project||'')||!/^[a-z]{20}$/.test(origin||'')||
  project===origin||db?.strictSecrets!==true||db.project!==project||db.url!==url||
  !key||db.secretKey!==key||
  [env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF,env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,
   env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF,env.REALITY_RELIABILITY_BENCHMARK_PROJECT_REF]
    .some(ref=>ref!==project)||
  !uuid.test(ownerId||'')||ownerId!==env.REALITY_SIGNED_WORKER_RELEASE_OWNER_ID||
  !uuid.test(decision?.shift_id||'')||decision.shift_id!==env.REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID||
  !uuid.test(decision.incident_id||'')||decision.incident_id!==env.REALITY_ISOLATED_HISTORY_LOCAL_INCIDENT_ID||
  !uuid.test(event||'')||!hash.test(expected||''))return null;
 try{
  const storage=createUniversePostgresPersistence({url,secretKey:key,strictSecrets:true,
   fetchImpl:(target,options)=>{
    if(!target.startsWith(url+'/rest/v1/universe_events?')||options.method!=='GET')
     throw Error('ISOLATED_HISTORICAL_STORAGE_SCOPE_REJECTED');
    const headers={...options.headers};
    if(key.startsWith('sb_secret_'))delete headers.Authorization;
    return fetchImpl(target,{...options,headers,redirect:'error',cache:'no-store'});
   }});
  const row=await storage.readExactEvidenceEvent(event);
  const encoded=row?.payload?.original_verified_export;
  if(row?.provenance?.source_project_ref!==origin||
   row?.payload?.isolated_owner_id!==ownerId||
   row?.payload?.isolated_shift_id!==decision.shift_id||
   row?.payload?.isolated_incident_id!==decision.incident_id||
   typeof encoded!=='string'||Buffer.byteLength(encoded)>16384||
   'sha256:'+createHash('sha256').update(encoded).digest('hex')!==expected)return null;
  const exportData=JSON.parse(encoded);
  const p=exportData?.proof;
  // Require the same historical shift identifier, not a duplicate shift.
  // The local owner session is separate; matching historical identity never
  // transfers its warrant, approval, lease, or ability to execute.
  if(exportData?.source_project_ref!==origin||
   p?.status!=='EXACT_PINNED_BUILDER_TRIAGE_EVIDENCE_READ_ONLY'||
   p.receipt_rechecked_in_ledger!==true||p.read_only!==true||p.shift_id!==decision.shift_id||
   !['review_authorized_by_reader','execution_authorized','replay_authorized','installation_authorized',
    'original_job_completed','production_changed'].every(field=>p[field]===false)||
   !['owner_id','shift_id','incident_id','continuity_root_id','triage_event_id','triage_worker_run_id']
    .every(field=>uuid.test(p[field]||''))||
   !['pinned_release_sha','source_tree_sha','worker_source_blob_sha'].every(field=>sha.test(p[field]||''))||
   !hash.test(p.continuity_head_sha256||'')||!hash.test(p.investigation_receipt_sha256||'')||
   !Number.isSafeInteger(p.continuity_revision)||p.continuity_revision<1||
   !/^work:[a-f0-9]{32}$/.test(p.original_work_id||'')||
   typeof p.source_ref!=='string'||p.source_ref.length===0||p.source_ref.length>512)return null;
  return freeze({status:'ISOLATED_HISTORICAL_CHECKPOINT_VERIFIED_READ_ONLY',
   past:freeze({original_work_id:p.original_work_id,source_project_ref:origin,source_ref:p.source_ref,
    pinned_release_sha:p.pinned_release_sha,source_tree_sha:p.source_tree_sha,
    worker_source_blob_sha:p.worker_source_blob_sha,
    historical_owner_id:p.owner_id,historical_shift_id:p.shift_id,triage_event_id:p.triage_event_id,
    historical_incident_id:p.incident_id,triage_worker_run_id:p.triage_worker_run_id,
    continuity_root_id:p.continuity_root_id,continuity_head_sha256:p.continuity_head_sha256,
    continuity_revision:p.continuity_revision,investigation_receipt_sha256:p.investigation_receipt_sha256,
    verified_export_sha256:expected}),
   present:freeze({database_project_ref:project,shift_id:decision.shift_id,incident_id:decision.incident_id,
    eligibility_verified:false,execution_authorized:false}),
   future:freeze({disposition:'FRESH_ISOLATED_QUALIFICATION_AND_OWNER_APPROVAL_REQUIRED'}),
   read_only:true,execution_authorized:false,replay_authorized:false,installation_authorized:false,
   original_job_completed:false,production_changed:false});
 }catch{return null;}
}

export const Universe=freeze({
 readIsolatedHistoricalCheckpoint,
 readIsolatedSignedCheckpointScope,
 readOwnerCustomerMission,projectScopedOwnerMission,stageClaimedChildSourcePlan,
 // The gateway receives Reality's foundation-owned capability description;
 // this does not prove runtime readiness or grant operational authority.
 modelCapabilityContext:buildRealityCapabilityOperatingContext,
 projectArchitectureSelfKnowledge,readPinnedArchitectureManifest,readSignedOwnerRegisteredCapabilities,
 // Same bounded memory reader; the gateway supplies its authenticated selected entries.
 retrieveMemory:retrieveUniverseMemory,
 projectClaimSnapshot:projectUniverseClaimSnapshot,projectConversationGoalContext,projectConversationGoalEvidence,projectOwnerConversationContext,
 // Same existing cleaner, both directions. Not a new engine or proof source.
 receiveSignal:buildGovernedChatSignal,receiveAuthenticatedOrigin:buildAuthenticatedChatOrigin,
 assertAuthenticatedOrigin:assertAuthenticatedChatOrigin,assessOutgoingSignalConstraints,
 inspectSignal:inspectSignalIntegrity,inspectConversationReturn:inspectFinalChatSignal,
 inspectOperationalTriggerInput,inspectOperationalTriggerReturn,normalizeVerifiedRecoveryFailure,
 projectFinalLoopOperationalIntelligence,readSignedPostActionUniverseFeedback,readSignedWholeCycleVerdict,readExistingMaintenanceCaseCiRoute,projectOwnerScopedFinalLoopObservations,
 projectFinalLoopProviderReviewTransition,
 projectEmployeeSourceExperience,projectTemporalInquiry,projectGuardedUniverseExperience,
 hasVerifiedEvidenceCapabilityOutcome,
 boundedRegisteredCapabilityCheckpoint,selectClaimedEvidenceCapability,selectEngineeringDispatchScope,
 selectCorrectiveCiCapability,resolveQualifiedCapabilityKey,selectRegisteredCapabilityKey,
 forConversation:createUniverseInterface,
 projectOwnerCapabilityRegistry,projectSavedWorkEvidence,reasonAboutSavedWork,projectSavedWorkMemory,
 projectUniverseAdmissionObservations,
 validateUniverseAdmissionInventory,planOriginalAdmission:planUniverseOriginalAdmission,qualifyExactCurrentShiftAdmissionReturn,returnAdmittedOriginalToExistingQualifier,
 projectOwnerFinalLoopTimeReadback,
 projectFinalLoopOwnerReviewedRecoveryGuidance,
 projectRealityFinalLoopExecutiveBrief,
 projectRealityEmployeeTimeInquiryContext,
 discover:args=>planGovernedCapabilitiesFromOwnerReceipts(args),
 // These remain the existing categorizer and signed event selector. No
 // capability is qualified merely by its presence in the Universe manifest.
 discoverRecovery:args=>planCategorizedContinuityRecovery(args),
 qualifySignedEvent:args=>selectRegisteredSignedEventCapability(args),
 executeRegisteredCapability:args=>invokeOneRegisteredSignedCapability(args),
 selectClaimedPreparedCiDispatch,selectClaimedPreparedCiObservation,selectClaimedPreparedCiVerdict,returnClaimedPreparedCiVerdict,runClaimedPreparedCiDispatch,returnClaimedPreparedCiProcessObservation,verifyClaimedMaintenanceCaseCi,runClaimedCaseCiEvidenceReturn,returnClaimedTerminalTechnicalEvidence,projectSignedCaseCiReturn,readExactVerifiedMaintenanceArtifactReturn,prepareExactSameOriginalRecovery,runClaimedRecoveryWake,prepareClaimedDiagnosticFrozenTest,runClaimedSavedBuilderSourceTriage,runClaimedSuspensionInvestigation,runClaimedUniverseSourceDiagnosis,returnClaimedUniverseInvocationEvidence,runClaimedContinuityIndependentReview,runClaimedIsolatedCheckpointReview,projectClaimedInvestigationReviewReturn,observeClaimedHistoricalReviewCurrentSource,completeClaimedHistoricalReviewCurrentSource,stageClaimedOriginalLineage,runClaimedMaintenanceCandidateWake,readExactSignedShiftSupervision,runClaimedSignedChatGoal,returnClaimedChatReviewEscalation,readExactClaimedReviewRoutes,readExactReviewedRecoveryDisposition,readExactSignedPrSourceReadiness,publishClaimedPreparedAssertionReview,deliverExactOwnerApprovedOriginal,runClaimedOriginalDeliveryWake,isVerifiedOriginalDeliveryWakeResult,verifySignedOriginalWorkerContinuityReturn,recordExactSignedFinalLoopCheckpoint,
 reconcile:args=>projectFinalLoopUniverseFeedback(args)
});
// Compatibility names refer to the SAME implementation, not another path.
export const signedUniverse=Universe;
export {projectOwnerCapabilityRegistry};

