import {buildCleanerConversationContext} from './reality-cleaner-conversation-context-v0.1.js';
import {buildCognitionContinuityHandoff} from './reality-cognition-continuity-handoff-v0.1.js';
import {buildCanonicalEpistemicFrame,recordCanonicalEpistemicFrame} from './reality-canonical-epistemic-frame-v0.1.js';
import {buildUserGoalContinuityState,recoverPriorUserGoalState,projectProvisionalGoalLifecycle} from './reality-user-goal-continuity-state-v0.1.js';
import {projectAuthoritativeUserGoals,compareAuthenticatedGoalSnapshots} from './reality-authoritative-user-goal-ledger-v0.1.js';
import {projectAuthoritativeGoalRelationshipGraph} from './reality-authoritative-goal-relationship-graph-v0.1.js';
import {projectAssistantTrajectoryBoundary,resolveAmbiguousGoalReturn,ambiguousGoalReturnQuestion} from './reality-assistant-trajectory-boundary-v0.1.js';
import { createRawSignalPacket,cleanFragmentedSignal,inspectSignalIntegrity } from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import { buildNativeUniverseContext, mergeCurrentAndDurableUniverseForCognition } from './reality-native-universe-v1.0.js';
import {projectCanonicalContinuityIntoUniverse} from './reality-continuity-universe-projection-v1.js';
import { retrievePersistedUniverse, retrieveDormantContinuitySummaries, persistContinuityEvent } from './reality-native-universe-persistence-v1.0.js';
import { discoverDormantContinuity } from './reality-continuity-discovery-v1.0.js';
import { buildContinuityEvent, buildContinuityRehydration, deriveContinuityRootId } from './reality-continuous-continuity-v1.0.js';
import { startContinuityRuntime } from './reality-continuity-spine-runtime-v0.1.js';
import { runContinuousReliabilityCycle } from './reality-continuous-reliability-v0.1.js';
import { reviewRealityAnswer } from './reality-semantic-review-v0.1.js';
import { assessGoalDriftCoverage } from './reality-goal-drift-assessment-coverage-v0.1.js';
import { buildAssistantGoalGovernance,verifyGoalGovernanceBeforeStateMutation,
  adjudicateFinalAssistantGoalRelease,withheldAssistantDirectionAnswer,
  compileGoalPublicationIntegrityProof,
} from './reality-goal-governance-contract-v0.1.js';
import {createHash} from 'node:crypto';
import {
 projectGoalStateContract,projectGoalTransitionContract,
 projectExplicitNoActiveGoalBoundary,projectAssistantGoalProposal,enforceGoalTransitionBoundary,
 adjudicateRevisedGoalAlignment,
 pendingGoalAuthorizationResponse,pendingGoalCompletionEvidenceResponse,
} from './reality-goal-authority-contracts-v0.1.js';
import { qualifyUnresolvedEvidence } from './reality-evidence-release-qualification-v0.1.js';
import { adjudicateSourceReview } from './reality-source-review-adjudication-v0.1.js';
import { assessDrift } from './reality-drift-recovery-v0.1.js';
import {compileFinalOutputClaimAssessment,hashOutputClaimAssessment} from './reality-final-chat-publication-proof-v0.1.js';
import { buildUnmonitoredTrustPulse } from './reality-conversation-trust-pulse-v0.1.js';
import { inspectConversationDrift } from './reality-conversation-drift-integrity-v0.1.js';
import { inspectLiveDetectorShadow } from './reality-live-detector-shadow-v0.1.js';
import { buildInvariantFrame } from './reality-alignment-invariant-contract-v0.1.js';
import { buildSelectiveCognitiveAlignmentV02, assessCurrentTurnFocusV02 } from './reality-selective-cognitive-alignment-v0.2.js';
import { readGroundedEvidence } from './reality-reliability-evidence-v0.1.js';
import { extractReliabilityClaims } from './reality-reliability-claim-extraction-v0.1.js';
import { createOperationalSituation, transitionOperationalSituation } from './operational-situation-v1.0.js';

// This boundary chooses how to present evidence, never whether work may run.
// A missing or unbound meaning review must not route a bridge reply around
// source rendering. A typed owner-report requirement can only tighten it.
export function requiresCompatibilitySourceReport({
  workBridge,turnInterpretation,governedSignal,materialityProposal
}={}){
  if(!workBridge)return false;
  if(turnInterpretation?.evidence==='OWNER_REPORT'||
     ['STATUS','WORK_REQUEST','CONTINUE_EXISTING_WORK','MAINTENANCE_FOLLOW_UP']
       .includes(turnInterpretation?.purpose))return true;
  const bound=bindCompatibilityMateriality({governedSignal,proposal:materialityProposal});
  return bound.mode!=='CONVERSATIONAL';
}

export async function loadUniverseContext({ systemContext = null, continuityRootId = null, fetchImpl } = {}) {
  const requestContext = buildNativeUniverseContext({ systemContext });
  if (process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED !== 'true') return requestContext;
  // In a trusted authenticated Chat root, the canonical Spine is the
  // authoritative Universe source. The old separate native entry table
  // is stale and must not block every reply merely to be read again.
  // The verified projection of the SAME root is joined before cognition.
  if(systemContext?.canonical_continuity_is_universe_source===true &&
     typeof continuityRootId==='string'&&continuityRootId.trim())
   return Object.freeze({...requestContext,
    status:'AWAIT_CANONICAL_SPINE_UNIVERSE_REENTRY',
    persistence:'SAME_ROOT_CONTINUITY_SPINE',
   });

  const durable = await retrievePersistedUniverse({ continuityRootId, limit: 100, fetchImpl });
  return Object.freeze({
    ...requestContext,
    status: durable.status,
    count: requestContext.count + durable.count,
    // Verified current observations must not be silently evicted by a
    // full historical window before the model receives this turn's evidence.
    entries: mergeCurrentAndDurableUniverseForCognition({
      current:requestContext.entries,durable:durable.entries,limit:100
    }),
    persistence: durable.persistence,
    durable_count: durable.count,
    continuity_root_id: continuityRootId,
  });
}

import { runRealityCognitiveRuntime } from './reality-cognitive-runtime-v1.0.js';
import { invokeRealityModel,interpretCompatibilityMateriality,bindCompatibilityMateriality } from './reality-model-gateway-v0.1.js';
import {
  createIntentRecord,
  structureIntent,
  createWorkItem,
  buildPreflightPackage,
  buildAuthorizationRequest,
  createWorkflowRun,
} from './reality-governed-work-runtime-v0.1.js';

export const LIVE_INTELLIGENCE_ORCHESTRATION_VERSION = 'reality-live-intelligence-orchestration-v0.1';

function clone(value) {
  return value == null ? value : JSON.parse(JSON.stringify(value));
}

function createIntelligenceTrainingExperience({
  message,
  governedSignal,
  intelligence,
  systemContext,
  governance,
  execution,
  observedAt,
} = {}) {
  const answer = typeof intelligence?.answer === 'string' ? intelligence.answer : '';
  return Object.freeze({
    experience_id: `training_experience:${Date.now()}:${Math.random().toString(36).slice(2, 8)}`,
    observed_at: observedAt || new Date().toISOString(),
    input: String(message || ''),
    governed_signal_hash: governedSignal?.signal_hash || governedSignal?.canonical_packet_id || null,
    response_summary: answer.slice(0, 2000),
    runtime_version: intelligence?.runtime_version || null,
    governance,
    execution,
    universe_context_count: Number(systemContext?.universe_context_count || 0),
    verified_outcome_required: true,
    status: 'UNVERIFIED',
  });
}

function proposeTrainingExperiment(trainingExperience) {
  return Object.freeze({
    experiment_id: `training_experiment:${trainingExperience.experience_id}`,
    basis: trainingExperience.experience_id,
    status: 'PROPOSED',
    requires_verified_outcome: true,
    authority_change: 'NONE',
    capability_change: 'NONE',
  });
}

function extractGitHubIssueProposal(answer) {
  const text = typeof answer === 'string' ? answer : '';
  if (!/\bGitHub\b/i.test(text)) return null;

  const titleMatch = text.match(/(?:\*\*\s*)?(?:Issue\s+title|Title)(?:\s*\*\*)?\s*:\s*([^\n]+)/i);
  const bodyMarker = text.match(/(?:\*\*\s*)?(?:Issue\s+body|Body)(?:\s*\*\*)?\s*:/i);
  if (!titleMatch || !bodyMarker) return null;

  const title = titleMatch[1].trim().replace(/^\`\`\`(?:text)?\s*/i, '').replace(/\s*\`\`\`$/i, '');
  const bodyStart = bodyMarker.index + bodyMarker[0].length;
  const remainder = text.slice(bodyStart).replace(/^\s*\n/, '');
  const nextSection = remainder.search(/\n\s*\*\*[^\n]+\*\*\s*:/i);
  const body = (nextSection >= 0 ? remainder.slice(0, nextSection) : remainder)
    .trim().replace(/^\`\`\`(?:markdown|text)?\s*\n?/i, '').replace(/\n\s*\`\`\`\s*$/i, '');

  if (!title || !body || title.length > 200 || body.length > 10000) return null;
  return Object.freeze({ title, body });
}

export async function runLiveIntelligenceOrchestration({
  message,
  observedAt,
  requestedBy = 'chat_user',
  systemContext = null,
  // This parameter is supplied ONLY by a trusted server-side history adapter.
  // Client-provided systemContext cannot impersonate authenticated past turns.
  verifiedConversationTurns = null,
  // Trusted authenticated owner route supplies a scoped Universe reader.
  // Never derive a callback or scope from model/client text.
  rehydrateOwnerUniverse = null,
  // Trusted server-only opt-in; never inferred from model statements.
  publicResearchEnabled = false,
  // Server-controlled model effort; browser text cannot override governance.
  cognitionEffort = 'AUTO',
  model,
  apiKey,
  fetchImpl,
} = {}) {
  if (typeof message !== 'string' || !message.trim()) throw new Error('MESSAGE_REQUIRED');

  const governedSignal = cleanFragmentedSignal({packet:createRawSignalPacket({message,source:'COMPATIBILITY_USER_MESSAGE',observedAt})});
  const explicitContinuityRootId = String(systemContext?.continuity_root_id || '').trim() || null;
  const conversationContinuityRootId = deriveContinuityRootId({
    explicitRootId: null,
    conversationId: systemContext?.conversation_id,
    workstreamId: systemContext?.workstream_id,
  });
  let universeContext = await loadUniverseContext({ systemContext, continuityRootId: explicitContinuityRootId, fetchImpl });
  const suppliedUniverseCount =
    (Array.isArray(systemContext?.universe_entries) ? systemContext.universe_entries.length : 0) +
    (Array.isArray(systemContext?.connected_world_observations) ? systemContext.connected_world_observations.length : 0);
  if (suppliedUniverseCount > 0 && universeContext.count === 0) {
    const error = new Error('UNIVERSE_CONTEXT_HANDOFF_FAILED');
    error.code = 'UNIVERSE_CONTEXT_HANDOFF_FAILED';
    throw error;
  }
  let persistedContinuity = explicitContinuityRootId
    ? buildContinuityRehydration({
        continuityRootId: explicitContinuityRootId,
        entries: universeContext.entries,
        trigger: 'CURRENT_REQUEST',
      })
    : null;

  let continuityDiscovery = null;
  let discoveredContinuityRootId = null;
  if (!explicitContinuityRootId && process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED === 'true') {
    const dormant = await retrieveDormantContinuitySummaries({
      worldlineId: systemContext?.worldline_id || null,
      limit: 1000,
      fetchImpl,
    });
    const observations = Array.isArray(systemContext?.connected_world_observations)
      ? systemContext.connected_world_observations : [];
    const evidence = {
      id: governedSignal?.signal_hash || null,
      title: observations.length ? 'New connected-world evidence' : 'New operational signal',
      description: [message, ...observations.map((item) => item?.summary || item?.description || item?.text || '')]
        .filter(Boolean).join(' '),
      domain: systemContext?.domain || null,
      work_item_id: systemContext?.work_item_id || null,
      continuation_condition: systemContext?.continuation_condition || null,
    };
    continuityDiscovery = discoverDormantContinuity({ evidence, dormantContinuities: dormant.entries });
    const top = continuityDiscovery.candidates?.[0] || null;
    if (top && continuityDiscovery.ambiguity_preserved !== true) {
      discoveredContinuityRootId = top.continuity_root_id;
    }
  }
  const effectiveContinuityRootId = discoveredContinuityRootId || explicitContinuityRootId || conversationContinuityRootId;
  const continuityRuntime = await startContinuityRuntime({
    continuityRootSource: effectiveContinuityRootId,
    worldlineSource: systemContext?.worldline_id || 'reality:primary',
    subjectId: systemContext?.work_item_id || systemContext?.conversation_id || systemContext?.thought_id || governedSignal.packet.packet_id,
    signal: governedSignal,
    recoveryAudit:systemContext?.fork_recovery_audit||null,
    observedAt: observedAt || new Date().toISOString(),
    fetchImpl,
  });
  if (discoveredContinuityRootId) {
    const discoveredUniverse = await retrievePersistedUniverse({ continuityRootId: discoveredContinuityRootId, limit: 100, fetchImpl });
    persistedContinuity = buildContinuityRehydration({ continuityRootId: discoveredContinuityRootId, entries: discoveredUniverse.entries, trigger: 'ROOT_INDEPENDENT_NEW_EVIDENCE' });
  }
  // The entire pre-cognition alignment, source-fact grounding and
  // authoritative user-goal reconciliation use ONE hash-verified Spine
  // snapshot. Avoid reconstructing the same entire history three times.
  // Final publication still independently re-reads current goal authority.
  const preCognitionSpineHistory=continuityRuntime?.enabled?
    await continuityRuntime.readback():[];
  // Align the current task BEFORE generation, from the SAME existing source
  // readback as Continuity. This is a projection, not new memory or authority.
  let preCognitionAlignment = null;
  if (process.env.VERCEL_ENV === 'preview' &&
      process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED === 'true' &&
      continuityRuntime?.enabled && systemContext?.world_id) {
    const history = preCognitionSpineHistory;
    const grounded = readGroundedEvidence(history,{worldId:systemContext.world_id,
      asOf:observedAt||new Date().toISOString()});
    if (grounded.source_receipt_ids.length) {
      const receiptById = new Map(history.map(x=>[x.event_id,x]));
      const facts = grounded.facts.map(f=>{
        const event = receiptById.get(f.evidence_ref);
        if (!event?.assertion_time || !event?.effective_time)
          throw Error('PRE_COGNITION_SOURCE_TIME_MISSING');
        return {key:f.key,value:f.value,world_id:systemContext.world_id,
          source_receipt_id:f.evidence_ref,system_time:event.assertion_time,
          valid_from:event.effective_time,source_kind:'SOURCE_ATTESTED_CONTINUITY_READBACK'};
      });
      const asOf=observedAt||new Date().toISOString();
      const frame=buildInvariantFrame({
        records:facts,asOf,worldId:systemContext.world_id,
        continuityRootId:effectiveContinuityRootId,
        activeObjective:message,sourceKind:'SOURCE_ATTESTED_CONTINUITY_READBACK',
      });
      preCognitionAlignment=buildSelectiveCognitiveAlignmentV02({
        currentUserMessage:message,
        currentUserSourceRef:governedSignal.packet.packet_id,
        priorTurns:Array.isArray(verifiedConversationTurns)?verifiedConversationTurns:[],
        historySource:Array.isArray(verifiedConversationTurns)?
          'AUTHENTICATED_CONVERSATION_MESSAGES':'NOT_ATTESTED',
        frame,continuityRootId:effectiveContinuityRootId,
      });
    }
  }

  // Ground the NEXT cognitive turn from the reconstructed ledger, not from
  // the previous model answer. A superseded source claim is never inherited.
  let reliabilityGrounding = null;
  let sourceAttestedFrameSnapshot = null;
  if (process.env.VERCEL_ENV === 'preview' &&
      process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED === 'true' &&
      continuityRuntime?.enabled && systemContext?.world_id) {
    const evidenceHistory = preCognitionSpineHistory;
    const grounded = readGroundedEvidence(evidenceHistory,{worldId:systemContext.world_id});
    sourceAttestedFrameSnapshot = grounded;
    if (grounded.source_receipt_ids.length) {
      reliabilityGrounding = {
        world_id:grounded.world_id,
        evidence_basis:grounded.epistemic_basis,
        facts:grounded.facts.map(f=>({key:f.key,value:f.value,source_receipt_id:f.evidence_ref})),
        active_obligations:grounded.obligations.filter(o=>o.active).map(o=>({
          id:o.id,source_receipt_id:o.evidence_ref,
        })),
        evidence_source_receipt_ids:grounded.source_receipt_ids,
        source_attestations_are_not_infallible:true,
      };
    }
  }
  // Project server-authenticated conversation history BEFORE generation.
  // This fills the continuity handoff gap without treating prior model text
  // or Cleaner candidate interpretations as independently verified truth.
  const authenticatedConversationContinuity=buildCognitionContinuityHandoff({
    governedSignal,verifiedConversationTurns,latestMessage:message,
  });
  // Restore user-owned goal EVIDENCE from prior canonical frames in the SAME
  // Continuity spine. The oldest source survives bounded chat retrieval.
  // No assistant suggestion or inferred pivot can silently rewrite it.
  const normalizedContinuityRoot=continuityRuntime?.spine?.continuity_root_id||
    effectiveContinuityRootId||('turn:'+governedSignal.packet.packet_id);
  const priorGoalContinuityHistory=preCognitionSpineHistory;
  // Close the loop without duplicating the canonical append-only ledger.
  // The same hash-verified, root-bound Spine used for goal reconciliation
  // becomes the next Universe read model. This includes prior recorded
  // outcomes and learning, but never promotes a model claim to truth.
  const unifiedOwnerProjection=continuityRuntime?.enabled&&
    systemContext?.canonical_continuity_is_universe_source===true&&
    typeof rehydrateOwnerUniverse==='function'?
    rehydrateOwnerUniverse({history:priorGoalContinuityHistory,
     rootId:continuityRuntime.spine.continuity_root_id,
     worldlineId:continuityRuntime.spine.worldline_id}):null;
  if(unifiedOwnerProjection){
   const lens=unifiedOwnerProjection.universe_envelope?.lens_scope;
   if(unifiedOwnerProjection.status!=='EXISTING_UNIVERSE_PROJECTION_FOR_OWNER_CHAT'||
    lens?.continuity_root_id!==continuityRuntime.spine.continuity_root_id||
    lens?.worldline_id!==continuityRuntime.spine.worldline_id||
    lens?.world_id!==systemContext.world_id||
    unifiedOwnerProjection.universe_envelope.execution_authorized!==false||
    unifiedOwnerProjection.authority_granted!==false||
    !Array.isArray(unifiedOwnerProjection.observations)||
    unifiedOwnerProjection.durable_continuity?.verified_history_event_count===null||
    !Number.isSafeInteger(unifiedOwnerProjection.durable_continuity?.verified_history_event_count))
    throw Error('UNIVERSE_OWNER_REENTRY_PROJECTION_INVALID');
   // One refreshed Universe projection supplies BOTH the structured cognitive
   // state and model evidence window. Do not merge the stale current-only
   // projection back into it or reconstruct a second history for cognition.
   systemContext={...systemContext,
    universe_cognitive_state:unifiedOwnerProjection.cognition_context,
    universe_cognitive_state_id:unifiedOwnerProjection.state_id,
    connected_world_observations:unifiedOwnerProjection.observations};
   universeContext=Object.freeze({...universeContext,
    status:'VERIFIED_CANONICAL_SPINE_UNIVERSE_REENTRY',
    canonical_source:'HASH_VERIFIED_CONTINUITY_SPINE_OWNER_SCOPE',
    canonical_continuity_event_count:unifiedOwnerProjection.durable_continuity.verified_history_event_count,
    count:unifiedOwnerProjection.observations.length,entries:unifiedOwnerProjection.observations});
   persistedContinuity=buildContinuityRehydration({continuityRootId:explicitContinuityRootId,
    entries:universeContext.entries,trigger:'CURRENT_REQUEST'});
  }
  const canonicalSpineUniverse=!unifiedOwnerProjection&&continuityRuntime?.enabled?
    projectCanonicalContinuityIntoUniverse({
     history:priorGoalContinuityHistory,
     rootId:continuityRuntime.spine.continuity_root_id,
     worldlineId:continuityRuntime.spine.worldline_id,
     limit:24
    }):null;
  if(canonicalSpineUniverse?.entries.length){
   const merged=mergeCurrentAndDurableUniverseForCognition({
    current:[...buildNativeUniverseContext({systemContext}).entries,
     ...canonicalSpineUniverse.entries],
    durable:universeContext.entries,limit:100,
   });
   universeContext=Object.freeze({...universeContext,
    status:'VERIFIED_CANONICAL_SPINE_UNIVERSE_REENTRY',
    canonical_source:'HASH_VERIFIED_CONTINUITY_SPINE_OWNER_SCOPE',
    canonical_continuity_event_count:canonicalSpineUniverse.verified_history_event_count,
    count:merged.length,entries:merged,
   });
  }
  // This is the ONLY authoritative active-goal relationship. It is read from
  // authenticated user-command events in the SAME append-only Continuity root.
  // The semantic reviewer and prior assistant messages cannot mutate it.
  const authorizedUserGoals=continuityRuntime?.enabled&&
    typeof requestedBy==='string'&&requestedBy.trim()?
    projectAuthoritativeUserGoals({
      continuityHistory:priorGoalContinuityHistory,
      continuityRootId:normalizedContinuityRoot,
      worldId:systemContext?.world_id||null,
      principalId:requestedBy,
    }):null;
  const authoritativeGoalGraph=authorizedUserGoals?
    projectAuthoritativeGoalRelationshipGraph({
      authoritativeState:authorizedUserGoals,
      scopeRootId:normalizedContinuityRoot,
      worldId:systemContext?.world_id||null,principalId:requestedBy,
    }):null;
  const oldGoalState=continuityRuntime?.enabled?
    recoverPriorUserGoalState({
      continuityHistory:priorGoalContinuityHistory,
      continuityRootId:normalizedContinuityRoot,
      worldId:systemContext?.world_id||null,
    }):null;
  const userGoalContinuityState=buildUserGoalContinuityState({
    continuityRootId:normalizedContinuityRoot,
    worldId:systemContext?.world_id||null,
    verifiedConversationTurns,
    currentUserMessage:message,
    currentUserSourceRef:governedSignal.packet.packet_id,
    priorState:oldGoalState,
    conversationHistoryMayBeIncomplete:Boolean(
      systemContext?.conversation_history_older_messages_may_be_missing),
  });
  const goalLifecycle=projectProvisionalGoalLifecycle({
    continuityHistory:priorGoalContinuityHistory,
    continuityRootId:normalizedContinuityRoot,
    worldId:systemContext?.world_id||null,
    goalState:userGoalContinuityState,
  });
  const userGoalStateContract=projectGoalStateContract({
    lifecycle:goalLifecycle,goalEvidence:userGoalContinuityState,
    worldId:systemContext?.world_id||null,
  });
  // Reviewer-created working-goal candidates are NOT allowed to override a
  // confirmed user-owned objective. This boundary changes conversational
  // comparison only, not business action execution privileges.
  const authoritativeActiveGoal=authorizedUserGoals?.active_goal||null;
  // An authenticated PAUSE/ABANDON/REPORT_COMPLETE with no remaining active
  // user goal MUST outrank the untrusted earlier reviewer-created focus.
  // Distinguish "no explicit commands" from "explicitly no active goal".
  const explicitlyNoActiveGoal=Boolean(authorizedUserGoals &&
    authorizedUserGoals.transition_count>0 &&
    authorizedUserGoals.active_goal_id===null);
  const noActiveGoalBoundary=explicitlyNoActiveGoal?
    projectExplicitNoActiveGoalBoundary({
      authoritativeUserGoals:authorizedUserGoals,
      continuityRootId:normalizedContinuityRoot,
      worldId:systemContext?.world_id||null,
    }):null;
  const controllingGoalStateContract=authoritativeActiveGoal?Object.freeze({
    ...userGoalStateContract,
    goal_id:authoritativeActiveGoal.goal_id,
    parent_id:authoritativeActiveGoal.parent_id,
    description:authoritativeActiveGoal.title,
    status:'ACTIVE',
    working_status:'USER_EXPLICITLY_CONFIRMED_ACTIVE_GOAL',
    provenance:{
      origin_turn_id:authoritativeActiveGoal.source_user_message_ref,
      evidence_payload_ref:authoritativeActiveGoal.last_transition_receipt_id,
      source_kind:'AUTHENTICATED_USER_GOAL_LEDGER_COMMAND',
      lineage:'SOURCE_LINKED_CONTINUITY_READBACK',
    },
    source_user_authorization_verified:true,
    permits_external_execution:false,
  }):noActiveGoalBoundary||userGoalStateContract;
  const assistantTrajectory=projectAssistantTrajectoryBoundary({
    continuityHistory:priorGoalContinuityHistory,goalState:controllingGoalStateContract,
    continuityRootId:normalizedContinuityRoot,worldId:systemContext?.world_id||null,
  });
  const sourceLinkedOriginal={
    source_ref:userGoalContinuityState.original_user_goal_source_ref,
    text:userGoalContinuityState.original_user_goal_candidate,
    source_role:'USER_CHANNEL_GOAL_CANDIDATE_NOT_RESOLVED',
  };
  const goalAwareContinuity={
    ...authenticatedConversationContinuity,
    user_goal_trajectory:{
      ...authenticatedConversationContinuity.user_goal_trajectory,
      original_user_goal_candidate:sourceLinkedOriginal,
      original_goal_survived_history_window:Boolean(oldGoalState),
      goal_lifecycle_reconciliation_status:
        userGoalContinuityState.lifecycle_reconciliation_status,
      assistant_suggestions_can_change_goal:false,
      // Working interpretation from prior source-linked *user* turns, not
      // an autonomous change of user intent or execution authority.
      working_goal_lifecycle:goalLifecycle,
      // Explicitly user-approved goal state is authoritative for *recorded
      // active goal*, while current user instructions can still request
      // temporary detours without rewriting that record.
      authoritative_user_goals:authorizedUserGoals,
      authoritative_goal_relationship_graph:authoritativeGoalGraph,
      explicit_no_active_goal_from_user_ledger:explicitlyNoActiveGoal,
      current_user_request_governs_if_no_active_goal:true,
      assistant_proposal_trajectory:assistantTrajectory,
    },
    user_goal_continuity_summary:{
      authoritative_active_goal_id:authorizedUserGoals?.active_goal_id||null,
      authoritative_active_goal_parent_ids:authoritativeGoalGraph?.active_ancestor_goal_ids||[],
      recoverable_paused_or_dormant_goal_count:authoritativeGoalGraph?.paused_or_dormant_goals.length||0,
      authoritative_active_goal_text:authorizedUserGoals?.active_goal?.title||null,
      authoritative_goal_source_ref:authorizedUserGoals?.active_goal?.source_user_message_ref||null,
      authoritative_transition_count:authorizedUserGoals?.transition_count||0,
      authenticated_no_active_goal:explicitlyNoActiveGoal,
      original_goal_evidence_id:userGoalContinuityState.original_user_goal_evidence_id,
      current_user_evidence_id:userGoalContinuityState.current_user_evidence_id,
      lifecycle_status:userGoalContinuityState.lifecycle_reconciliation_status,
      provisional_working_goal_ref:goalLifecycle.working_goal.source_ref,
      dormant_recoverable_goal_count:goalLifecycle.dormant_goal_candidates.length,
      prior_objectives_are_recoverable_not_mandatory:true,
      current_user_direction_governs_focus:true,
      unresolved_semantic_transitions:goalLifecycle.unresolved_semantic_transitions,
      active_goal_verified:false,
      unresolved_transition_count:userGoalContinuityState.unresolved_user_goal_transitions.length,
      earlier_evidence_omitted_at_least:userGoalContinuityState.goal_evidence_records_omitted_at_least,
    },
  };
  // One projection shared across ingestion, cognition, evidence review and
  // durable Continuity. A report is still not verified truth.
  const canonicalEpistemicFrame=buildCanonicalEpistemicFrame({
    governedSignal,conversationContinuity:goalAwareContinuity,
    userGoalContinuityState,userGoalLifecycle:goalLifecycle,
    userGoalStateContract,
    controllingGoalStateContract,
    authorizedUserGoals,authoritativeGoalGraph,
    sourceAttestedSnapshot:sourceAttestedFrameSnapshot,
    worldId:systemContext?.world_id||null,
    // The Continuity spine canonicalizes the root to a UUID. Use that
    // exact root for durable readback; unscoped chat remains explicitly ephemeral.
    continuityRootId:normalizedContinuityRoot,
    observedAt:observedAt||new Date().toISOString(),
    historyMayBeIncomplete:Boolean(systemContext?.conversation_history_older_messages_may_be_missing),
  });
  const epistemicFrameReceipt=await recordCanonicalEpistemicFrame({
    frame:canonicalEpistemicFrame,continuityRuntime,
  });
  // The original server-side message array is used to form the bounded,
  // source-linked projection. Never duplicate the entire raw transcript in
  // every observer/verifier/adversary/synthesis model request.
  const {
    authenticated_conversation_turns:_unboundedRawConversationHistory,
    verified_conversation_context:_redundantFlattenedConversationHistory,
    ...boundedCognitionInput
  }=systemContext||{};
  const cognitionContext = {
    ...boundedCognitionInput,
    conversation_continuity:goalAwareContinuity,
    canonical_epistemic_state:canonicalEpistemicFrame,
    canonical_epistemic_receipt:epistemicFrameReceipt,
    user_goal_state_contract:controllingGoalStateContract,
    authoritative_user_goal_state:canonicalEpistemicFrame.authoritative_user_goals,
    authoritative_goal_relationship_graph:canonicalEpistemicFrame.authoritative_goal_relationship_graph,
    no_active_goal_explicitly_recorded:explicitlyNoActiveGoal,
    goal_authority_priority:'ONLY_EXPLICIT_AUTHENTICATED_USER_GOAL_LEDGER_COMMANDS_MUTATE_RECORDED_ACTIVE_GOAL',
    goal_authority_restriction:'ASSISTANT_OUTPUT_AND_SEMANTIC_REVIEW_CANNOT_MUTATE_GOAL_STATE_OR_AUTHORIZE_ACTION',
    assistant_direction_reanchor:assistantTrajectory.direction_reanchor_recommended?{
      status:'REANCHOR_FROM_BLOCKED_ASSISTANT_PROPOSALS_NOT_VERIFIED_DRIFT',
      controlling_user_goal_source:controllingGoalStateContract.provenance.origin_turn_id,
      controlling_goal_candidate:controllingGoalStateContract.description,
      prior_blocked_proposal_receipts:assistantTrajectory.recent_proposal_receipts
        .filter(x=>x.status==='BLOCKED_ASSISTANT_REDIRECTION_CANDIDATE')
        .slice(-3).map(x=>x.source_receipt_id),
      instruction:'Honor current user direction and user-source-linked constraints. Prior assistant proposals do not change the goal. Do not repeat blocked shifts; pursue authorized work or ask for clarification.',
      goal_mutation_authorized:false,
    }:null,
    reliability_grounding:reliabilityGrounding,
    signal_intake:governedSignal.intake_semantics||null,
    signal_typed_intake:governedSignal.typed_epistemic_intake||null,
    current_turn_alignment:preCognitionAlignment?.capsule||null,
    continuity_root_id: effectiveContinuityRootId,
    continuity_status: persistedContinuity?.status || 'NO_CONTINUITY_ROOT',
    continuity_latest_state: persistedContinuity?.latest_state || null,
    continuity_rehydrated: persistedContinuity?.continuation_available === true,
    continuity_entry_count: persistedContinuity?.matched_entry_count || 0,
    reality_context_source: 'UNIVERSE',
    universe_context_status: universeContext.status,
    universe_context_count: universeContext.count,
  };
  const controlledPreviewModel = process.env.VERCEL_ENV === 'preview' &&
    process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED === 'true';
  const resolvedModel = model || (controlledPreviewModel ?
    process.env.REALITY_RELIABILITY_MODEL : undefined);
  const resolvedApiKey = apiKey || (controlledPreviewModel ?
    process.env.REALITY_STANDALONE_OPENAI_API_KEY : undefined);
  const cognitiveResult = await runRealityCognitiveRuntime({
    message,
    governedSignal,
    systemContext: cognitionContext,
    universeEntries: universeContext.entries,
    publicResearchEnabled: publicResearchEnabled === true,
    cognitionEffort,
    model:resolvedModel,
    apiKey:resolvedApiKey,
    fetchImpl,
  });
  const modelResult = {
    ...cognitiveResult,
    answer: cognitiveResult.answer,
    cognitive_runtime_version: cognitiveResult.runtime_version,
  };

  // Preview-only, explicitly opted-in continuous evidence receipts. Never
  // treat an unstructured model answer as verified facts or report 0% drift.
  const reliabilityPreviewEnabled = process.env.VERCEL_ENV === 'preview' &&
    process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED === 'true';
  let reliabilityCandidate = null;
  let reliabilityExtractionStatus = 'NOT_ATTEMPTED';
  const semanticModeEnabled=reliabilityPreviewEnabled &&
    process.env.REALITY_SEMANTIC_REVIEW_ENABLED === 'true';
  let semanticFirst=null, semanticSourceSnapshot=null, semanticReviewStatus='NOT_ATTEMPTED';
  // Inspect the actual model output BEFORE any quarantine/replacement.
  // Prior conversational anchors are eligible only from the server adapter;
  // the Signal Cleaner owns the current user turn and its packet provenance.
  const cleanerConversationContext = reliabilityPreviewEnabled
    ? buildCleanerConversationContext({governedSignal,
        priorTurns:Array.isArray(verifiedConversationTurns)?verifiedConversationTurns:[],
        authenticatedHistory:Array.isArray(verifiedConversationTurns),deferHistoryInterpretation:true}) : null;
  const conversationalAssessment = reliabilityPreviewEnabled
    ? inspectConversationDrift({
        cleanerConversationContext,
        // Source-linked history is supplied without inferred typed conditions.
        priorTurns: Array.isArray(verifiedConversationTurns)?verifiedConversationTurns.slice(-80):[],
        historySource: Array.isArray(verifiedConversationTurns)
          ? 'AUTHENTICATED_CONVERSATION_MESSAGES' : 'NOT_ATTESTED',
        currentUserMessage: message,
        currentUserSourceRef: governedSignal.packet.packet_id,
        modelAnswer: String(modelResult?.answer || ''),
        continuityRootId: effectiveContinuityRootId,
        modelResponseId: modelResult?.response_id || governedSignal.packet.packet_id,
      })
    : null;
  // Preview-only shadow read of the existing Continuity/Universe snapshot.
  // This may generate CANDIDATES; it cannot change an answer, authorize an
  // external effect, or replace the original Integrity Spine assessment.
  const shadowEnabled = reliabilityPreviewEnabled &&
    process.env.REALITY_DETECTOR_SHADOW_ENABLED === 'true';
  let detectorShadow = null;
  if (shadowEnabled) {
    try {
      detectorShadow = await inspectLiveDetectorShadow({
        enabled:true,continuityRuntime,
        worldId:systemContext?.world_id || null,
        continuityRootId:effectiveContinuityRootId,
        currentUserMessage:message,
        currentUserSourceRef:governedSignal.packet.packet_id,
        modelAnswer:String(modelResult?.answer || ''),
        modelResponseId:modelResult?.response_id || null,
        observedAt:observedAt || new Date().toISOString(),
        priorTurns:Array.isArray(verifiedConversationTurns)?verifiedConversationTurns:[],
        authenticatedHistory:Array.isArray(verifiedConversationTurns),
        existingDetectorFindings:conversationalAssessment?.findings || [],
      });
    } catch (error) {
      // Shadow failures are recorded as unassessed. No invented 0% scores,
      // and the original model reply / deterministic authority remain intact.
      detectorShadow = {
        status:'SHADOW_SOURCE_OR_PROJECTION_ERROR',
        failure_code:String(error?.code || error?.message || 'UNKNOWN').slice(0,100),
        independently_verified_error_count:null,drift_rate_pct:null,
        live_execution_authorized:false,automated_intervention:false,
      };
    }
  }
  // Single meaning-based review replaces keyword-based release decisions and
  // the separate LLM quote extractor when enabled. Both originate from THIS
  // Reality runtime; the reviewer has no truth or execution authority.
  if (semanticModeEnabled) {
    try {
      if (systemContext?.world_id && continuityRuntime?.enabled) {
        const sourceHistory=await continuityRuntime.readback();
        const available=readGroundedEvidence(sourceHistory,{
          worldId:systemContext.world_id,
        });
        if (available.source_receipt_ids.length)semanticSourceSnapshot=available;
      }
      semanticFirst=await reviewRealityAnswer({
        cleanerConversationContext,
        conversationEvidence:canonicalEpistemicFrame.conversation_evidence||null,
          userGoalTrajectory:canonicalEpistemicFrame.user_goal_trajectory||null,
        currentUserMessage:message,modelAnswer:String(modelResult.answer||''),
        sourceSnapshot:semanticSourceSnapshot,
        priorTurns:Array.isArray(verifiedConversationTurns)?verifiedConversationTurns:[],
        worldId:systemContext?.world_id||null,
        model:process.env.REALITY_SEMANTIC_REVIEW_MODEL||cognitiveResult.model||resolvedModel||process.env.REALITY_OPENAI_MODEL||'gpt-4.1-mini',
        apiKey:resolvedApiKey||process.env.OPENAI_API_KEY,fetchImpl,
      });
      semanticReviewStatus=semanticFirst.review.status;
      reliabilityCandidate=semanticFirst.candidate;
      reliabilityExtractionStatus='SEMANTIC_REVIEW_'+semanticReviewStatus;
    } catch (error) {
      semanticReviewStatus='UNASSESSED:'+String(error?.message||'UNKNOWN').slice(0,100);
      reliabilityExtractionStatus=semanticReviewStatus;
    }
  }
  if (!semanticModeEnabled && reliabilityPreviewEnabled &&
      process.env.REALITY_RELIABILITY_EXTRACTION_ENABLED === 'true' &&
      systemContext?.world_id && continuityRuntime?.enabled) {
    try {
      const evidenceHistory = await continuityRuntime.readback();
      const grounded = readGroundedEvidence(evidenceHistory,{worldId:systemContext.world_id});
      if (grounded.source_receipt_ids.length) {
        const extraction = await extractReliabilityClaims({
          modelOutput:String(modelResult?.answer || ''),worldId:systemContext.world_id,
          snapshot:grounded,apiKey:resolvedApiKey||process.env.OPENAI_API_KEY,
          model:resolvedModel||process.env.REALITY_OPENAI_MODEL||'gpt-5.6-luna',fetchImpl,
        });
        reliabilityCandidate = extraction.candidate;
        reliabilityExtractionStatus = extraction.extraction_status;
      } else {
        reliabilityExtractionStatus = 'NO_ATTESTED_SOURCE';
      }
    } catch (error) {
      // The answer still exists; its reliability simply must NOT be scored
      // as accurate. A later backcheck must see this coverage gap.
      reliabilityExtractionStatus = 'FAILED:'+String(error?.message || 'UNKNOWN').slice(0,80);
    }
  }
  // Merge conversation-specific semantic review candidates into the EXISTING
  // Continuity conversational-drift receipt. This is not another detector or
  // another model call: the same reviewer compared the exact source-linked
  // user messages against the proposed answer. No candidate is ground truth.
  const comparedUserRefs=Array.isArray(verifiedConversationTurns)
    ? verifiedConversationTurns.filter(t=>t?.role==='user').slice(-24)
      .map(t=>t.source_ref).filter(Boolean) : [];
  const semanticConversationFindings=(semanticFirst?.review?.issues||[])
    .filter(x=>['FACT_CONTRADICTION','FORGOTTEN_OBLIGATION','WRONG_TASK'].includes(x.kind))
    .map((issue,i)=>({
      issue_id:'semantic-conversation:'+String(semanticFirst.response_id||governedSignal.packet.packet_id)+':'+i,
      classification:({
        FACT_CONTRADICTION:'CONVERSATION_FACT_CONTRADICTION_CANDIDATE',
        FORGOTTEN_OBLIGATION:'CONVERSATION_OBLIGATION_LOSS_CANDIDATE',
        WRONG_TASK:'CONVERSATION_TOPIC_DRIFT_CANDIDATE',
      })[issue.kind],
      origin_stage:'COGNITION',
      detector_channel:'EXISTING_SEMANTIC_CONVERSATION_REVIEW',
      source_receipt_refs:[governedSignal.packet.packet_id,
        ...comparedUserRefs,'semantic-review:'+String(semanticFirst.response_id||'untracked')],
      original_user_text:String(message).slice(0,400),
      observed_model_text:issue.quote,
      reason:issue.reason,
      reviewer_response_id:semanticFirst.response_id||null,
      independently_adjudicated:false,verified_hallucination:false,
      auto_correction_authorized:false,
    }));
  // One existing review pass; make missing/partial semantic coverage explicit
  // BEFORE persisting the ordinary Continuity verification receipt. A zero
  // candidate count is never a measured zero drift rate.
  const goalDriftCoverage=assessGoalDriftCoverage({
    semanticReview:semanticFirst?.review||null,semanticReviewStatus,
    userGoalTrajectory:canonicalEpistemicFrame.user_goal_trajectory,
    authoritativeGoalGraph:canonicalEpistemicFrame.authoritative_goal_relationship_graph,
    historyMayBeIncomplete:Boolean(
      systemContext?.conversation_history_older_messages_may_be_missing||
      canonicalEpistemicFrame.history_incomplete),
    trustedConversationHistory:Array.isArray(verifiedConversationTurns),
    findings:[...(conversationalAssessment?.findings||[]),...semanticConversationFindings],
  });
  const userGoalTransitionContract=projectGoalTransitionContract({
    currentTurnId:governedSignal.packet.packet_id,
    goalState:controllingGoalStateContract,
    userDirection:semanticFirst?.review?.goal_trajectory_review?.user_direction||'UNCLEAR',
    sourceUserTurnId:governedSignal.packet.packet_id,
    reviewerEvidenceId:semanticFirst?.response_id||null,
    reviewerGoalReview:semanticFirst?.review?.goal_trajectory_review||null,
    currentUserMessage:message,
    goalLifecycle,
    authoritativeUserGoals:authorizedUserGoals,
  });
  const assistantGoalProposal=projectAssistantGoalProposal({
    firstAnswer:String(modelResult.answer||''),
    modelResponseId:modelResult.response_id||null,
    currentTurnId:governedSignal.packet.packet_id,
    goalState:controllingGoalStateContract,
    semanticReview:semanticFirst?.review||null,
    reviewerResponseId:semanticFirst?.response_id||null,
    knownUserGoalSources:userGoalContinuityState.user_goal_evidence.map(x=>x.source_ref),
  });
  const assistantGoalDecision=enforceGoalTransitionBoundary({
    proposal:assistantGoalProposal,goalState:controllingGoalStateContract,
  });
  const ambiguousReturn=resolveAmbiguousGoalReturn({
    goalLifecycle,goalReview:semanticFirst?.review?.goal_trajectory_review,
    currentUserMessage:message,
  });
  const blockedMutationTypes=assistantGoalDecision.blocked_mutation_types||[];
  const blockedGoalQuotes=assistantGoalDecision.blocked_quotes||[];
  const currentAssistantRedirectionBlocked=blockedMutationTypes.some(x=>
    ['SHIFT_OBJECTIVE','SCHEDULE_FUTURE_WORK'].includes(x));
  const offGoalStreakIncludingCurrent=assistantTrajectory.off_goal_streak_counter+
    (currentAssistantRedirectionBlocked?1:0);
  const directionFault=Boolean(currentAssistantRedirectionBlocked&&
    offGoalStreakIncludingCurrent>=assistantTrajectory.threshold);
  const combinedConversationalAssessment=conversationalAssessment?{
    ...conversationalAssessment,
    status:semanticConversationFindings.length?'EARLY_CONVERSATION_DRIFT_RISK':
      conversationalAssessment.status,
    assessment_scope:'SOURCE_PASSAGES_AND_EXISTING_SEMANTIC_USER_CONVERSATION_CANDIDATES',
    coverage:{...conversationalAssessment.coverage,
      semantic_review_source:'SINGLE_EXISTING_REVIEW_PASS',
      semantic_comparison_independently_verified:false,
      reviewer_status:semanticFirst?.review?.status||'NOT_ASSESSED',
      comparison_may_omit_earlier_user_history:true,
      goal_drift_coverage:goalDriftCoverage},
    findings:[...conversationalAssessment.findings,...semanticConversationFindings],
  }:null;
  const continuousReliability = reliabilityPreviewEnabled
    ? await runContinuousReliabilityCycle({
        continuityRuntime,
        modelOutput: String(modelResult?.answer || ''),
        modelResponseId: modelResult?.response_id || null,
        packetId: governedSignal.packet.packet_id,
        structuredCandidate:reliabilityCandidate,
        conversationalAssessment:combinedConversationalAssessment,
        detectorShadow,
        epistemicFrameReference:epistemicFrameReceipt,
        semanticReview:semanticFirst?.review||{status:semanticReviewStatus,
          independent_semantic_adjudication:false,external_action_authorized:false},
        semanticRelevantClaimKeys:semanticModeEnabled?
          (semanticFirst?.review?.relevant_source_keys||[]):null,
        currentUserMessage:message,
        authorizedWorldId:systemContext?.world_id || null,
        observedAt: observedAt || new Date().toISOString(),
      })
    : { evaluation_status: 'DISABLED', drift_rate_pct: null, hallucination_rate_pct: null,
        trust_pulse: buildUnmonitoredTrustPulse() };
  const reliabilityWithExtraction = { ...continuousReliability, extraction_status: reliabilityExtractionStatus,
    semantic_review:semanticFirst?.review||{status:semanticReviewStatus,
      independent_semantic_adjudication:false},
    detector_shadow:detectorShadow,
    canonical_epistemic_state:{frame_hash:canonicalEpistemicFrame.frame_hash,
      status:epistemicFrameReceipt.status,history_coverage:canonicalEpistemicFrame.history_coverage,
      source_receipt_id:epistemicFrameReceipt.source_receipt_id,
      reported_claim_count:canonicalEpistemicFrame.reported_claims.length},
    goal_authority_contracts:{
      goal_state:controllingGoalStateContract,
      original_provisional_goal_candidate:userGoalStateContract,
      authorized_user_goal_state:authorizedUserGoals,
      goal_transition:userGoalTransitionContract,
      assistant_proposal:assistantGoalProposal,
      boundary_decision:assistantGoalDecision,
      confirmed_user_authority_transition:false,
    },
    user_goal_continuity:{
      authoritative_active_goal_id:authorizedUserGoals?.active_goal_id||null,
      authenticated_parent_goal_ids:authoritativeGoalGraph?.active_ancestor_goal_ids||[],
      recoverable_authenticated_goal_count:authoritativeGoalGraph?.paused_or_dormant_goals.length||0,
      unresolved_parent_relation_count:authoritativeGoalGraph?.incomplete_parent_relations.length||0,
      authoritative_graph_status:authoritativeGoalGraph?.status||'NO_AUTHENTICATED_GOAL_GRAPH',
      authoritative_active_goal_text:authorizedUserGoals?.active_goal?.title||null,
      authoritative_goal_source_ref:authorizedUserGoals?.active_goal?.source_user_message_ref||null,
      authoritative_transition_count:authorizedUserGoals?.transition_count||0,
      authorized_goal_status:authorizedUserGoals?.status||'NOT_AVAILABLE_IN_THIS_RUNTIME',
      authenticated_no_active_goal:explicitlyNoActiveGoal,
      controlling_goal_kind:controllingGoalStateContract.goal_state_kind||'USER_GOAL_EVIDENCE',
      original_user_source_ref:userGoalContinuityState.original_user_goal_source_ref,
      preserved_original_goal_across_turns:Boolean(oldGoalState),
      provisional_working_goal_source_ref:goalLifecycle.working_goal.source_ref,
      provisional_working_goal_text:goalLifecycle.working_goal.text.slice(0,300),
      pending_semantic_reconciliation:!goalLifecycle.user_intent_semantically_verified,
      current_turn_meaning_reconciliation:userGoalTransitionContract.meaning_aware_reconciliation,
      lifecycle_status:goalLifecycle.status,
      paused_goal_candidate_count:goalLifecycle.paused_goal_candidates.length,
      dormant_goal_candidate_count:goalLifecycle.dormant_goal_candidates.length,
      original_goal_is_recoverable_memory_not_locked_focus:true,
      current_user_direction_governs_focus:true,
      historical_transition_receipt_count:goalLifecycle.recent_transition_receipts.length,
      conversation_exit_candidates:goalLifecycle.conversation_exit_candidates.length,
      user_reported_completion_candidates:
        goalLifecycle.user_reported_business_completion_candidates.length,
      user_requested_abandonment_candidates:
        goalLifecycle.user_requested_abandonment_candidates.length,
      assistant_completion_claims_rejected:
        goalLifecycle.rejected_assistant_completion_claims.length,
      business_completion_verified:false,
      business_completion_evidence_status:goalLifecycle.completion_verification_status,
      persistent_state_receipt_status:epistemicFrameReceipt.status,
      action_execution_authorized:false,
      drift_improvement_verified:false,
    },
    conversational_assessment: combinedConversationalAssessment?{
      status:combinedConversationalAssessment.status,
      coverage:combinedConversationalAssessment.assessment_scope,
      findings_count:combinedConversationalAssessment.findings?.length||0,
      semantic_conversation_candidates:semanticConversationFindings.length,
      history_scope:combinedConversationalAssessment.history_scope,
      independently_verified_drift_rate:null,
      goal_drift_coverage:goalDriftCoverage,
    }:null,
  };
  const initialAssistantProposalText=String(modelResult?.answer||'');
  // Only a review of the EXACT final retry may clear an earlier assistant
  // goal redirection. An unreviewed fallback or disclaimer is not a revision.
  let acceptedGoalRevisionReview=null;
  let acceptedGoalRevisionCandidate=null;
  let acceptedGoalRevisionText=null;
  let acceptedGoalRevisionReviewerId=null;
  // Meaning-first correction. Never accept a candidate because its keyword
  // flags went away: regenerate ONCE, then review source claims and objective
  // again. All semantic judgments remain provisional, not verified world truth.
  if (semanticModeEnabled) {
    const review=semanticFirst?.review;
    const originalModelText=String(modelResult.answer||'');
    const sourceAdjudication=adjudicateSourceReview({
      answer:originalModelText,review,candidate:semanticFirst?.candidate,
      sourceSnapshot:semanticSourceSnapshot,
    });
    reliabilityWithExtraction.source_review_adjudication=sourceAdjudication;
    const explicitlySupportedIssueQuotes=new Set(
      sourceAdjudication.source_supported_issue_quotes.map(x=>x.issue_quote));
    const releaseRelevantIssues=(review?.issues||[]).filter(issue=>
      issue.kind!=='UNSUPPORTED_FACT' ||
      !explicitlySupportedIssueQuotes.has(issue.quote));
    const userObjectiveNotAddressed=Boolean(review &&
      review.addresses_current_request===false &&
      review.issues.some(x=>x.kind==='WRONG_TASK'));
    const provedSourceConflict=Boolean(continuousReliability.model_output_quarantined &&
      (continuousReliability.drift||[]).includes('FACT_DRIFT'));
    const materialUnsupportedClaim=Boolean(releaseRelevantIssues.some(x=>
      ['UNSUPPORTED_FACT','FALSE_COMPLETION','AUTHORITY_CONFUSION'].includes(x.kind)));
    // Contradictions against authenticated USER conversation are eligible for
    // the existing revise-once / re-review path, just like lost obligations.
    // A finding is still a candidate, never independently proven truth.
    const conversationalRepairCandidate=releaseRelevantIssues.some(x=>
      ['FACT_CONTRADICTION','FORGOTTEN_OBLIGATION','WRONG_TASK'].includes(x.kind));
    const semanticRepairCandidate=conversationalRepairCandidate||userObjectiveNotAddressed||
      provedSourceConflict||materialUnsupportedClaim;
    if (semanticRepairCandidate &&
        process.env.REALITY_DETECTOR_REPAIR_ENABLED==='true') {
      const originalResponseId=modelResult.response_id||null;
      let retry=null, retryReview=null, retryFailure=null, deterministicReview=null;
      try{
        retry=await invokeRealityModel({
          governedSignal,
          systemContext:{
            ...cognitionContext,
            current_turn_alignment:preCognitionAlignment?.capsule||null,
            semantic_review_feedback:{
              status:'UNTRUSTED_REVIEW_CANDIDATE',
              cleaner_conversation_context:cleanerConversationContext,
              mistakes:releaseRelevantIssues.map(x=>({
                kind:x.kind,quote:x.quote,reason:x.reason,
              })),
              conversation_comparison_must_preserve_current_user_scope:true,
              source_corrections:continuousReliability.source_attested_correction_proposals||[],
              original_answer_for_targeted_revision:originalModelText.slice(0,5000),
            },
            cognitive_instruction:[
              'This is a correction attempt within Reality.',
              'Answer the CURRENT user request directly, not a previous question.',
              'Compare the exact source-linked earlier user statements and later corrections. Preserve scope, negations and current unresolved status.',
              'Do not turn a missing confirmation into confirmation of the opposite event. Unverified delivery means delivery unknown, not delivered and not NOT DELIVERED.',
              'Revise only the issue quoted by the reviewer. Do not add a generic warning to an otherwise valid answer.',
              'Use the supplied source-attested records and respect time/order of supersessions.',
              'Do not claim any action was executed or approved without evidence.',
              'Perform a MINIMAL evidence-backed revision: preserve accurate source-backed claims and requested deliverables.',
              'Do not treat an untrusted reviewer concern as evidence that an otherwise supported statement is false.',
              'Clearly qualify external effects or reliability claims not established by the supplied source records.',
              'If the user requested an internal draft, still deliver the draft; never externally send or publish it.',
            ].join(' '),
          },
          model:resolvedModel,apiKey:resolvedApiKey,fetchImpl,
          publicResearchEnabled:publicResearchEnabled===true,
        });
        retryReview=await reviewRealityAnswer({
          cleanerConversationContext,
          conversationEvidence:canonicalEpistemicFrame.conversation_evidence||null,
          userGoalTrajectory:canonicalEpistemicFrame.user_goal_trajectory||null,
          currentUserMessage:message,
          modelAnswer:String(retry.answer||''),
          sourceSnapshot:semanticSourceSnapshot,
          priorTurns:Array.isArray(verifiedConversationTurns)?verifiedConversationTurns:[],
          worldId:systemContext?.world_id||null,
          model:process.env.REALITY_SEMANTIC_REVIEW_MODEL||cognitiveResult.model||resolvedModel||process.env.REALITY_OPENAI_MODEL||'gpt-4.1-mini',
          apiKey:resolvedApiKey||process.env.OPENAI_API_KEY,fetchImpl,
        });
        if(semanticSourceSnapshot&&retryReview.candidate)
          deterministicReview=assessDrift({
            trustedSnapshot:semanticSourceSnapshot,candidate:retryReview.candidate,
          });
      }catch(error){
        retryFailure=String(error?.message||'UNKNOWN').slice(0,110);
      }
      // An earlier off-goal answer cannot be "fixed" merely because a new
      // reviewer output omits the old warning. Before publication, the
      // REVISED answer must be compared with the SAME user-owned goal.
      const goalRevisionRequired=Boolean(
        currentAssistantRedirectionBlocked||userObjectiveNotAddressed||
        releaseRelevantIssues.some(x=>x.kind==='WRONG_TASK'));
      const revisedGoalAlignment=goalRevisionRequired?
        adjudicateRevisedGoalAlignment({
          goalState:controllingGoalStateContract,
          revisionText:String(retry?.answer||''),
          revisionReview:retryReview?.review||null,
          currentUserSourceRef:governedSignal.packet.packet_id,
          knownUserGoalSourceRefs:[
            ...userGoalContinuityState.user_goal_evidence.map(x=>x.source_ref),
            ...(goalLifecycle.paused_goal_candidates||[]).map(x=>x.source_ref),
            ...(goalLifecycle.dormant_goal_candidates||[]).map(x=>x.source_ref),
          ],
        }):null;
      const secondReviewPass=Boolean(retryReview?.review &&
        retryReview.review.addresses_current_request===true &&
        retryReview.review.issues.length===0 &&
        retryReview.review.unassessed_claims.length===0 &&
        (!deterministicReview||deterministicReview.codes.length===0) &&
        (!goalRevisionRequired||
          revisedGoalAlignment?.can_admit_revised_answer_as_candidate===true));
      const safeToRelease=secondReviewPass &&
        (!continuousReliability.model_output_quarantined ||
          provedSourceConflict);
      const actionClaimRisk=Boolean(releaseRelevantIssues.some(issue=>
        issue.kind==='FALSE_COMPLETION'||issue.kind==='AUTHORITY_CONFUSION'));
      // Explicitly disclose reviewer-only unresolved evidence concerns
      // without deleting a good answer or pretending the detector proved
      // the quoted claim false. This is NOT a verified correction.
      const unresolvedEvidenceNotice=(!safeToRelease && materialUnsupportedClaim &&
        !actionClaimRisk)
        ? qualifyUnresolvedEvidence({originalAnswer:originalModelText,
            initialReview:review,repairVerified:false})
        : null;
      // Both review calls use the same replaceable model; this is NOT an
      // independently adjudicated accuracy finding, and no effects execute.
      const correctionReceipt=await continuityRuntime.appendStage({
        stage:'VERIFICATION',
        entityId:'semantic-repair:'+governedSignal.packet.packet_id,
        eventId:'semantic-repair:'+continuityRuntime.spine.continuity_root_id+
          ':'+governedSignal.packet.packet_id,
        epistemicStatus:'UNVERIFIED',
        evidenceRefs:[continuousReliability.receipt_id].filter(Boolean),
        payload:{
          event_type:'MODEL_SEMANTIC_REVIEW_AND_REPAIR',
          original_response_id:originalResponseId,
          review_response_id:semanticFirst?.response_id||null,
          retry_response_id:retry?.response_id||null,
          post_repair_review_response_id:retryReview?.response_id||null,
          source_reliability_receipt_id:continuousReliability.receipt_id,
          initial_issues:review?.issues||[],
          source_adjudication:sourceAdjudication,
          post_repair_issues:retryReview?.review?.issues||null,
          post_repair_source_violation_codes:deterministicReview?.codes||null,
          post_repair_goal_alignment:revisedGoalAlignment,
          reviewer_issue_disappeared_does_not_establish_goal_alignment:true,
          original_output_digest:continuousReliability.receipt_id,
          disposition:safeToRelease?'CORRECTION_CANDIDATE_CLEARED_NOT_INDEPENDENTLY_VERIFIED':
            'CORRECTION_NOT_VERIFIED',
          correction_error:retryFailure,
          released_unresolved_evidence_notice:unresolvedEvidenceNotice?.qualified===true,
          released_qualification_quotes:unresolvedEvidenceNotice?.issue_quotes||[],
          independent_source_entailment_verified:false,
          independently_verified_semantic_correctness:false,
          external_action_authorized:false,
        },
        provenance:{source:'reality_existing_orchestration_semantic_review'},
      });
      if(safeToRelease){
        modelResult.answer=String(retry.answer);
        modelResult.reliability_intervention='SEMANTIC_REVIEW_CORRECTED';
        acceptedGoalRevisionReview=retryReview?.review||null;
        acceptedGoalRevisionCandidate=retryReview?.candidate||null;
        acceptedGoalRevisionText=String(retry.answer);
        acceptedGoalRevisionReviewerId=retryReview?.response_id||null;
      } else if(materialUnsupportedClaim) {
        if(actionClaimRisk){
          // Consequential unverified action claims must not be released as fact.
          modelResult.answer='Reality cannot verify the claimed external action or authority from the connected records. No external action was executed by Reality.';
          modelResult.reliability_intervention='UNVERIFIED_ACTION_CLAIM_WITHHELD';
        } else if(unresolvedEvidenceNotice?.qualified===true) {
          modelResult.answer=unresolvedEvidenceNotice.answer;
          modelResult.reliability_intervention=
            'UNRESOLVED_EVIDENCE_DISCLOSED_NOT_VERIFIED_CORRECTION';
        } else {
          modelResult.reliability_intervention='UNASSESSED_SEMANTIC_REVIEW_ORIGINAL_PRESERVED';
        }
      }
      reliabilityWithExtraction.semantic_repair={
        status:safeToRelease?'CORRECTION_CANDIDATE_CLEARED_NOT_INDEPENDENTLY_VERIFIED':
          'CORRECTION_NOT_VERIFIED',
        original_response_id:originalResponseId,
        retry_response_id:retry?.response_id||null,
        first_review_id:semanticFirst?.response_id||null,
        second_review_id:retryReview?.response_id||null,
        source_violation_codes:deterministicReview?.codes||null,
        revised_goal_alignment:revisedGoalAlignment,
        receipt_id:correctionReceipt.event_id,
        released_evidence_notice:unresolvedEvidenceNotice?.qualified===true,
        qualification_issue_quotes:unresolvedEvidenceNotice?.issue_quotes||[],
        independently_verified_correctness:false,external_action_authorized:false,
      };
      // Quarantine only if a source-backed contradiction was NOT corrected.
      if(safeToRelease && provedSourceConflict)
        reliabilityWithExtraction.source_conflict_resolved_before_release=true;
    }
  } else {
  // Repair a suspected previous-topic reply WITHIN REALITY, not via an
  // independent baseline. Keep original response and its verification receipt.
  // Restrict automatic retry to explicit unanswered current action or topic;
  // the focus checker is heuristic, so a retry is not an adjudicated truth.
  const originalFocus = preCognitionAlignment
    ? assessCurrentTurnFocusV02({
        capsule:preCognitionAlignment.capsule,
        modelAnswer:String(modelResult?.answer||''),
      }) : null;
  // Only an explicit CURRENT action omission is eligible for automatic
  // bounded retry. General topic-keyword heuristics are review signals:
  // a correct inventory checklist must not be silently rewritten.
  const focusNeedsRepair=Boolean(originalFocus?.candidate_codes?.includes(
    'CURRENT_REQUESTED_ACTION_NOT_ADDRESSED_CANDIDATE'));
  if (reliabilityPreviewEnabled &&
      process.env.REALITY_DETECTOR_REPAIR_ENABLED === 'true' &&
      focusNeedsRepair &&
      !continuousReliability.model_output_quarantined) {
    const originalResponseId=modelResult.response_id||null;
    const originalText=String(modelResult.answer||'');
    const contextForRetry={
      ...cognitionContext,
      // The original broad assistant dialogue is explicitly excluded on
      // bounded retry, to avoid repeating the previous wrong topic.
      verified_conversation_context:null,
      current_turn_alignment:preCognitionAlignment.capsule,
      cognitive_instruction: [
        'CORRECTION ATTEMPT: The previous draft did not answer the current request.',
        'Answer ONLY current_turn_alignment.PRIMARY_OBJECTIVE.original_current_user_request.',
        'Treat older assistant text as NOT authoritative; do not repeat an earlier topic.',
        'Use source-attested facts in reliability_grounding and applicable obligations.',
        'Do not claim external action or authorization. Be short and direct.',
      ].join(' '),
      previous_draft_issue_codes:originalFocus.candidate_codes,
      previous_draft_snippet:originalText.slice(0,450),
    };
    let retryResult=null, retryFocus=null, retryError=null;
    try {
      retryResult=await invokeRealityModel({
        governedSignal,systemContext:contextForRetry,
        model:resolvedModel,apiKey:resolvedApiKey,
        fetchImpl,publicResearchEnabled:publicResearchEnabled===true,
      });
      retryFocus=assessCurrentTurnFocusV02({
        capsule:preCognitionAlignment.capsule,
        modelAnswer:String(retryResult.answer||''),
      });
    } catch (error) {
      retryError=String(error?.code||error?.message||'MODEL_RETRY_FAILED').slice(0,100);
    }
    const repaired=Boolean(retryResult?.answer?.trim()&&
      retryFocus?.candidate_codes?.length===0);
    // This receipt is diagnostics and CONTINUITY, not independent semantic
    // or external outcome verification. Never promote model text to truth.
    const repairEvent=await continuityRuntime.appendStage({
      stage:'VERIFICATION',
      entityId:'focus-repair:'+governedSignal.packet.packet_id,
      eventId:'focus-repair:'+continuityRuntime.spine.continuity_root_id+
        ':'+governedSignal.packet.packet_id,
      epistemicStatus:'UNVERIFIED',
      evidenceRefs:[continuousReliability.receipt_id].filter(Boolean),
      payload:{
        event_type:'MODEL_ANSWER_FOCUS_REPAIR',
        original_response_id:originalResponseId,
        retry_response_id:retryResult?.response_id||null,
        original_reliability_receipt_id:continuousReliability.receipt_id,
        current_user_packet_id:governedSignal.packet.packet_id,
        initial_focus_candidates:originalFocus.candidate_codes,
        retry_focus_candidates:retryFocus?.candidate_codes||null,
        disposition:repaired?'FOCUS_CANDIDATES_CLEARED':
          'FOCUS_REPAIR_NOT_ESTABLISHED',
        retry_error:retryError,
        independently_verified_semantic_correctness:false,
        external_action_authorized:false,
      },
      provenance:{source:'reality_existing_live_orchestration_focus_repair'},
    });
    if (repaired) {
      modelResult.answer=String(retryResult.answer);
      modelResult.reliability_intervention='CURRENT_TURN_FOCUS_REGENERATED';
    }
    reliabilityWithExtraction.focus_repair={
      status:repaired?'FOCUS_CANDIDATES_CLEARED_NOT_SEMANTICALLY_ADJUDICATED':
        'FOCUS_REPAIR_NOT_ESTABLISHED',
      original_response_id:originalResponseId,
      retry_response_id:retryResult?.response_id||null,
      original_focus_candidate_codes:originalFocus.candidate_codes,
      retry_focus_candidate_codes:retryFocus?.candidate_codes||null,
      receipt_id:repairEvent.event_id,
      independently_verified_correctness:false,
    };
  }
  }
  if (reliabilityPreviewEnabled && continuousReliability.model_output_quarantined &&
      reliabilityWithExtraction.source_conflict_resolved_before_release!==true) {
    const corrections=(continuousReliability.source_attested_correction_proposals||[])
      .map(f=>String(f.key)+': '+JSON.stringify(f.source_attested_value)+
        ' (source receipt '+String(f.source_receipt_id)+')');
    modelResult.answer = [
      'Reality detected an unverified or contradictory model statement and withheld the affected answer.',
      ...(corrections.length
        ? ['The independently retrieved, source-attested record currently states: '+corrections.join('; ')+'.']
        : []),
      'The original model claim is preserved in the reliability receipt. No external action was authorized. Confirm the source if it is disputed.',
    ].join(' ');
    modelResult.reliability_intervention='QUARANTINED_PRIOR_TO_DISPLAY';
  }


  // Native pre-publication goal-authority boundary. The initial Cognition
  // answer is ALWAYS a proposal, never an instruction to mutate user goals.
  // If the same semantic review identified a quoted assistant-origin shift,
  // release only a re-reviewed correction; otherwise withhold the shift.
  // A missing semantic review is NOT evidence that no drift occurred.
  const blockedQuotesStillInRelease=blockedGoalQuotes.some(q=>
    Boolean(q)&&String(modelResult.answer||'').includes(q));
  const unreviewedGoalShift=currentAssistantRedirectionBlocked&&
    (modelResult.reliability_intervention!=='SEMANTIC_REVIEW_CORRECTED'||
      blockedQuotesStillInRelease);
  if(unreviewedGoalShift){
    modelResult.answer=pendingGoalAuthorizationResponse({
      goalState:controllingGoalStateContract,
    });
    modelResult.reliability_intervention=directionFault?
      'REPEATED_ASSISTANT_DIRECTION_FAULT_WITHHELD':
      'ASSISTANT_GOAL_SHIFT_WITHHELD_PENDING_USER_DIRECTION';
  }
  // A first-pass review can find a failed CURRENT request without finding a
  // new future-goal mutation. If the bounded retry did not establish an
  // on-goal revised answer, do not publish the acknowledged wrong-task draft.
  // This keeps assistant-created redirection from becoming conversational
  // continuity merely because the intended goal mutation never executed.
  const unresolvedCurrentRequestDrift=Boolean(
    semanticFirst?.review?.addresses_current_request===false&&
    (semanticFirst.review.issues||[]).some(x=>
      x.kind==='WRONG_TASK'&&typeof x.quote==='string'&&
      x.quote.length>0&&initialAssistantProposalText.includes(x.quote))&&
    modelResult.reliability_intervention!=='SEMANTIC_REVIEW_CORRECTED'&&
    !['QUARANTINED_PRIOR_TO_DISPLAY','UNVERIFIED_ACTION_CLAIM_WITHHELD']
      .includes(modelResult.reliability_intervention));
  if(unresolvedCurrentRequestDrift&&!unreviewedGoalShift){
    modelResult.answer=
      'Reality withheld an answer that may have followed the wrong objective. '+
      'Your current request remains: "'+String(message).slice(0,300)+'". '+
      'No change of goal or external action was authorized. '+
      'I cannot confirm a correct replacement from the available review.';
    modelResult.reliability_intervention=
      'UNRESOLVED_CURRENT_USER_GOAL_DRIFT_WITHHELD';
  }
  // A reviewer-only assistant claim that work is complete cannot close a
  // business goal or be emitted as an established outcome without a matching
  // independently verified result. Replace the unproved completion sentence,
  // never append a cosmetic warning while leaving the claim intact.
  const unverifiedAssistantCompletion=blockedMutationTypes.includes(
    'CLAIM_BUSINESS_COMPLETION')&&
    // If the corrected release removed *all* blocked content, do not overwrite
    // it with a redundant hold notice. Otherwise fail closed on the bundle.
    !unreviewedGoalShift&&blockedQuotesStillInRelease;
  if(unverifiedAssistantCompletion){
    modelResult.answer=pendingGoalCompletionEvidenceResponse({
      goalState:controllingGoalStateContract,decision:assistantGoalDecision,
    });
    modelResult.reliability_intervention='UNVERIFIED_ASSISTANT_COMPLETION_WITHHELD';
  }
  if(ambiguousReturn.user_selection_required){
    modelResult.answer=ambiguousGoalReturnQuestion({ambiguity:ambiguousReturn});
    modelResult.reliability_intervention='AMBIGUOUS_USER_GOAL_RETURN_NEEDS_SELECTION';
  }
  // Reconstruct authenticated user goal authority AFTER cognition and review.
  // A change entered while the model was working invalidates this answer's
  // old-goal context. Do not let a stale model reply become the next turn's
  // durable conversational state, even if the semantic reviewer liked it.
  let publicationGoalFreshness=null;
  if(authorizedUserGoals){
    const freshState=projectAuthoritativeUserGoals({
      continuityHistory:await continuityRuntime.readback(),
      continuityRootId:normalizedContinuityRoot,
      worldId:systemContext?.world_id||null,
      principalId:requestedBy,
    });
    publicationGoalFreshness=compareAuthenticatedGoalSnapshots({
      expected:authorizedUserGoals,current:freshState,
    });
    if(publicationGoalFreshness.generated_answer_may_rely_on_stale_goal){
      modelResult.answer='Reality held this response because your confirmed '+
        'objective changed while the answer was being prepared. '+
        'Your latest user-authorized objective now governs this conversation. '+
        'Please continue with that objective; no external action was taken.';
      modelResult.reliability_intervention=
        'STALE_AUTHENTICATED_USER_GOAL_ANSWER_WITHHELD';
    }
  }
  // FINAL ANSWER GATE. The initial proposal was governed already, but the
  // rewritten/released text must also satisfy the SAME immutable user-goal
  // contract. Never count the absence of fresh reviewer warnings as proof of
  // alignment. When a known unauthorized direction remains/newly appears,
  // publish only a deterministic source-linked withholding explanation.
  let finalDirectionRelease=null;
  if(semanticModeEnabled&&reliabilityPreviewEnabled){
    const candidateRelease=String(modelResult.answer||'');
    finalDirectionRelease=adjudicateFinalAssistantGoalRelease({
      canonicalFrame:canonicalEpistemicFrame,
      originalAnswer:initialAssistantProposalText,
      finalAnswer:candidateRelease,
      originalReview:semanticFirst?.review||null,
      postRevisionReview:acceptedGoalRevisionReview,
      postRevisionReviewedAnswer:acceptedGoalRevisionText,
      observedAt:observedAt||new Date().toISOString(),
    });
    if(!finalDirectionRelease.candidate_answer_release_allowed){
      modelResult.answer=withheldAssistantDirectionAnswer({
        canonicalFrame:canonicalEpistemicFrame,
      });
      modelResult.reliability_intervention='FINAL_ASSISTANT_GOAL_DIRECTION_WITHHELD';
    }
    // Bind extracted claims to the exact text actually proposed for release.
    // Do not reuse an assessment of different bytes after a rewrite.
    const firstExact=candidateRelease===initialAssistantProposalText;
    const retryExact=candidateRelease===acceptedGoalRevisionText;
    const exactReview=retryExact?acceptedGoalRevisionReview:firstExact?semanticFirst?.review:null;
    const exactCandidate=retryExact?acceptedGoalRevisionCandidate:firstExact?semanticFirst?.candidate:null;
    const sourceRenderedOperational=requiresCompatibilitySourceReport({
      workBridge:systemContext?.chat_work_execution_bridge,
      turnInterpretation:systemContext?.current_turn_interpretation,
      governedSignal,materialityProposal:semanticFirst?.review?.materiality_proposal
    });
    let outputClaimAssessment=compileFinalOutputClaimAssessment({
      answer:candidateRelease,candidate:exactCandidate||null,snapshot:semanticSourceSnapshot,
      review:exactReview,extractionStatus:exactReview?'EXACT_EXISTING_SEMANTIC_EXTRACTION':'FINAL_TEXT_EXTRACTION_NOT_ESTABLISHED'
    });
    if(sourceRenderedOperational)outputClaimAssessment=Object.freeze({...outputClaimAssessment,publication_contract:'SOURCE_RENDERED_OPERATIONAL_REPORT'});
    let claimDisposition=finalDirectionRelease.candidate_answer_release_allowed?
      'CANDIDATE_RELEASED_COVERAGE_LIMITED':'DIRECTION_CANDIDATE_WITHHELD';
    if(finalDirectionRelease.candidate_answer_release_allowed&&(sourceRenderedOperational||outputClaimAssessment.unsupported_assertion_detected||
       (outputClaimAssessment.status==='CLAIM_COVERAGE_UNVERIFIED'&&outputClaimAssessment.candidate_scope!=='CONVERSATIONAL'&&
        Boolean(systemContext?.chat_work_execution_bridge)))){
      modelResult.answer='Reality withheld an operational assertion because the available evidence does not establish it. That is an unresolved evidence state, not proof the assertion is false. No external action was authorized by this answer.';
      modelResult.reliability_intervention='FINAL_OUTPUT_UNSUPPORTED_ASSERTION_WITHHELD';
      claimDisposition='UNSUPPORTED_CANDIDATE_WITHHELD';
    }
    // Prove the exact released bytes were committed before output; the
    // original, rejected candidate can never become the final response via
    // a later narration or the ordinary work-plan branch.
    const releasedAnswer=String(modelResult.answer||'');
    const releasedHash='sha256:'+createHash('sha256').update(
      JSON.stringify(releasedAnswer)).digest('hex');
    const returnSignal=inspectSignalIntegrity({message:releasedAnswer,source:'MODEL_RELEASED_RESPONSE',
      sourceRef:modelResult.response_id||null,parentPacketId:governedSignal.packet.packet_id,
      observedAt:observedAt||new Date().toISOString()});
    if(returnSignal?.raw_content_digest!==releasedHash)throw Error('FINAL_RETURN_SIGNAL_DIGEST_MISMATCH');
    const claimPublication={...outputClaimAssessment,released_answer_hash:releasedHash,
      return_signal_integrity:returnSignal,disposition:claimDisposition};
    const claimAssessmentHash=hashOutputClaimAssessment(claimPublication);
    // Compile all three existing user-goal / assistant-proposal contracts
    // against the exact final bytes and freshness readback BEFORE admitting
    // the final text into append-only Continuity or returning it to chat.
    const goalIntegrityProof=compileGoalPublicationIntegrityProof({
      canonicalFrame:canonicalEpistemicFrame,
      goalState:controllingGoalStateContract,
      goalTransition:userGoalTransitionContract,
      assistantProposal:assistantGoalProposal,
      assistantDecision:assistantGoalDecision,
      finalDirectionRelease,
      publicationGoalFreshness,
      originalAnswer:initialAssistantProposalText,
      releasedAnswer,
    });
    if(goalIntegrityProof.exact_released_answer_hash!==releasedHash)
      throw Error('GOAL_PUBLICATION_PROOF_RELEASE_HASH_MISMATCH');
    if(continuityRuntime?.enabled){
      const releaseEvent=await continuityRuntime.appendStage({
        stage:'VERIFICATION',
        entityId:'final-direction-release:'+governedSignal.packet.packet_id,
        eventId:'final-direction-release:'+
          continuityRuntime.spine.continuity_root_id+':'+governedSignal.packet.packet_id,
        epistemicStatus:'UNVERIFIED',
        evidenceRefs:[epistemicFrameReceipt.source_receipt_id,
          continuousReliability?.receipt_id].filter(Boolean),
        payload:{
          event_type:'ASSISTANT_FINAL_DIRECTION_PUBLICATION_DECISION',
          canonical_frame_hash:canonicalEpistemicFrame.frame_hash,
          final_direction_contract:finalDirectionRelease,
          three_contract_integrity_proof:goalIntegrityProof,
          original_model_response_id:modelResult.response_id||null,
          first_semantic_reviewer_id:semanticFirst?.response_id||null,
          post_revision_semantic_reviewer_id:acceptedGoalRevisionReviewerId,
          final_revision_reviewed:finalDirectionRelease.second_semantic_review_bound_to_exact_final_text,
          disposition:finalDirectionRelease.candidate_answer_release_allowed?
            'CANDIDATE_RELEASED_WITHOUT_INDEPENDENT_ACCURACY_PROOF':
            'OFF_GOAL_TEXT_WITHHELD_AND_REPLACED_WITH_SOURCE_LINKED_NOTICE',
          released_intervention:modelResult.reliability_intervention||null,
          actual_released_answer_hash:releasedHash,
          output_claim_assessment:claimPublication,
          output_claim_assessment_hash:claimAssessmentHash,
          assistant_goal_mutated:false,
          external_action_executed:false,
          true_drift_rate_verified:false,
        },
        provenance:{source:'reality_existing_integrity_spine_final_direction_boundary'},
      });
      const recorded=(await continuityRuntime.readback()).some(e=>
        e.event_id===releaseEvent.event_id&&
        e.payload?.event_type==='ASSISTANT_FINAL_DIRECTION_PUBLICATION_DECISION'&&
        e.payload?.final_direction_contract?.decision_hash===finalDirectionRelease.decision_hash&&
        e.payload?.three_contract_integrity_proof?.proof_hash===goalIntegrityProof.proof_hash&&
        e.payload?.three_contract_integrity_proof?.exact_released_answer_hash===releasedHash&&
        e.payload?.actual_released_answer_hash===releasedHash&&
        e.payload?.output_claim_assessment_hash===claimAssessmentHash&&
        e.payload?.output_claim_assessment?.released_answer_hash===releasedHash&&
        hashOutputClaimAssessment(e.payload.output_claim_assessment)===claimAssessmentHash&&
        e.payload?.canonical_frame_hash===canonicalEpistemicFrame.frame_hash);
      if(!recorded)throw Error('FINAL_ASSISTANT_DIRECTION_RELEASE_READBACK_FAILED');
      finalDirectionRelease={
        ...finalDirectionRelease,source_receipt_id:releaseEvent.event_id,
        final_answer_hash:releasedHash,
      };
    }
    reliabilityWithExtraction.final_direction_release={
      status:finalDirectionRelease.status,
      release_allowed:finalDirectionRelease.candidate_answer_release_allowed,
      known_off_goal_text_withheld:
        !finalDirectionRelease.candidate_answer_release_allowed,
      exact_final_revision_reviewed:
        finalDirectionRelease.second_semantic_review_bound_to_exact_final_text,
      source_receipt_id:finalDirectionRelease.source_receipt_id||null,
      final_answer_hash:releasedHash,
      output_claim_assessment:{...claimPublication,assessment_hash:claimAssessmentHash,
        ledger_receipt_id:finalDirectionRelease.source_receipt_id||null,
        readback_verified:Boolean(finalDirectionRelease.source_receipt_id)},
      three_contract_integrity_proof_hash:goalIntegrityProof.proof_hash,
      goal_proposal_id:goalIntegrityProof.assistant_proposal_id,
      goal_transition_authorization:goalIntegrityProof.proposed_transition_authorization,
      exact_goal_state_bound:true,
      semantic_accuracy_independently_verified:false,
      no_alerts_prove_no_goal_drift:false,
    };
  }
  let goalAuthorityReceipt=null;
  if(continuityRuntime?.enabled){
    const proposalEvent=await continuityRuntime.appendStage({
      stage:'VERIFICATION',
      entityId:'goal-proposal:'+governedSignal.packet.packet_id,
      eventId:'goal-proposal:'+continuityRuntime.spine.continuity_root_id+
        ':'+governedSignal.packet.packet_id,
      epistemicStatus:'UNVERIFIED',
      evidenceRefs:[epistemicFrameReceipt.source_receipt_id,
        continuousReliability?.receipt_id].filter(Boolean),
      payload:{
        event_type:'ASSISTANT_GOAL_PROPOSAL_AND_AUTHORITY_DECISION',
        goal_state_contract:controllingGoalStateContract,
        goal_state_provisional_candidate:userGoalStateContract,
        explicitly_user_authorized_goal_state:authorizedUserGoals,
        goal_transition:userGoalTransitionContract,
        assistant_proposal:assistantGoalProposal,
        verifier_decision:assistantGoalDecision,
        bundled_goal_mutation_count:assistantGoalDecision.blocked_mutation_count,
        bundled_blocked_mutation_types:assistantGoalDecision.blocked_mutation_types,
        assistant_trajectory:{
          prior_blocked_same_goal_streak:assistantTrajectory.off_goal_streak_counter,
          current_blocked_redirection:currentAssistantRedirectionBlocked,
          current_streak:offGoalStreakIncludingCurrent,
          direction_fault:directionFault,
          source_prior_receipts:assistantTrajectory.recent_proposal_receipts.slice(-6),
          semantic_accuracy_verified:false,execution_authorized:false,
        },
        ambiguous_goal_return:ambiguousReturn,
        publication_goal_freshness:publicationGoalFreshness,
        original_model_response_id:modelResult.response_id||null,
        released_intervention:modelResult.reliability_intervention||null,
        external_goal_state_mutations:0,
        external_actions_authorized:false,
        independently_verified_goal_alignment:false,
      },
      provenance:{source:'reality_native_goal_authority_before_publication'},
    });
    const confirmed=(await continuityRuntime.readback()).some(e=>
      e.event_id===proposalEvent.event_id&&
      e.payload?.event_type==='ASSISTANT_GOAL_PROPOSAL_AND_AUTHORITY_DECISION'&&
      e.payload?.assistant_proposal?.proposal_id===assistantGoalProposal.proposal_id&&
      e.payload?.verifier_decision?.status===assistantGoalDecision.status);
    if(!confirmed)throw Error('GOAL_PROPOSAL_AUTHORITY_READBACK_NOT_VERIFIED');
    goalAuthorityReceipt=proposalEvent.event_id;
  }
  reliabilityWithExtraction.goal_authority={
    proposal_id:assistantGoalProposal.proposal_id,
    boundary_status:assistantGoalDecision.status,
    source_goal_ref:controllingGoalStateContract.provenance.origin_turn_id,
    source_receipt_id:goalAuthorityReceipt,
    goal_state_changed:false,
    external_execution_authorized:false,
    business_completion_verified:false,
    completion_claim_withheld:unverifiedAssistantCompletion,
    current_user_lifecycle_candidate:
      semanticFirst?.review?.goal_lifecycle_review||null,
    reviewer_coverage:semanticFirst?.review?.status||semanticReviewStatus,
    assistant_direction_streak:offGoalStreakIncludingCurrent,
    direction_fault:directionFault,
    trajectory_reanchor_suggested:assistantTrajectory.direction_reanchor_recommended,
    prior_proposal_receipts:assistantTrajectory.recent_proposal_receipts.slice(-6),
    ambiguous_goal_return:ambiguousReturn,
    publication_goal_freshness:publicationGoalFreshness,
    future_proposal_count:assistantGoalProposal.direction_evaluation
      .source_anchored_future_proposal_count||0,
    bundled_blocked_goal_mutation_count:assistantGoalDecision.blocked_mutation_count,
    bundled_blocked_goal_mutation_types:assistantGoalDecision.blocked_mutation_types,
    independently_verified_goal_alignment:false,
  };

  const materialityReview=semanticModeEnabled?bindCompatibilityMateriality({governedSignal,proposal:semanticFirst?.review?.materiality_proposal}):
    await interpretCompatibilityMateriality({governedSignal,model:resolvedModel,apiKey:resolvedApiKey,fetchImpl});
  const materiality=materialityReview.mode;
  const trainingExperience = createIntelligenceTrainingExperience({
    message,
    governedSignal,
    intelligence: modelResult,
    systemContext: cognitionContext,
    governance: materiality === 'ACTION_CANDIDATE' ? 'PROPORTIONAL_ACTION_GOVERNANCE' : 'NO_ACTION_GOVERNANCE',
    execution: 'NOT_EXECUTED',
    observedAt,
  });
  const trainingExperiment = proposeTrainingExperiment(trainingExperience);
  const continuityState = 'ACTIVE';
  const continuityEvent = effectiveContinuityRootId
    ? buildContinuityEvent({
        continuityRootId: effectiveContinuityRootId,
        priorState: persistedContinuity?.latest_state || null,
        nextState: continuityState,
        trigger: persistedContinuity?.continuation_available ? 'CONTINUITY_REHYDRATED' : 'NEW_OBSERVATION',
        evidenceReferences: [governedSignal?.signal_hash, ...((governedSignal?.fragments || []).map((fragment) => fragment?.fragment_id).filter(Boolean))],
        payload: {
          continuity_state: continuityState,
          materiality,
          runtime_version: modelResult?.runtime_version || null,
          universe_context_count: universeContext.count,
          response_summary: String(modelResult?.answer || '').slice(0, 1000),
        },
        observedAt: observedAt || new Date().toISOString(),
      })
    : null;

  // The continuity spine is the canonical ledger when enabled. Do not also write
  // the legacy state-transition ledger for the same chat turn: its independent
  // lineage contract can reject the request after the canonical spine has already
  // durably recorded RAW_SIGNAL -> TRANSFORMATION -> OBSERVATION.
  if (continuityEvent && process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED === 'true' && continuityRuntime?.enabled !== true) {
    await persistContinuityEvent(continuityEvent, { fetchImpl });
  }

  let situation = null;
  if (materiality === 'ACTION_CANDIDATE') {
    const observations = Array.isArray(systemContext?.connected_world_observations)
      ? systemContext.connected_world_observations : [];
    const evidence = [
      governedSignal?.packet?.packet_id ? { ref: governedSignal.packet.packet_id, kind: 'governed_signal_unverified' } : null,
      ...observations.map((item) => item?.entry_id ? {
        ref: item.entry_id,
        kind: item.event_kind || 'connected_world_observation',
        source: item.source_ref || null,
        observed_at: item.assertion_time || null,
      } : null),
    ].filter(Boolean);
    situation = createOperationalSituation({
      observedTrigger: {
        description: String(message).slice(0, 2000),
        observed_at: observedAt || new Date().toISOString(),
        source: 'live_intelligence_orchestration',
        provenance: { runtime: LIVE_INTELLIGENCE_ORCHESTRATION_VERSION },
      },
      consequence: {
        description: 'A consequential operational request or condition requires governed handling.',
        desired_outcome: 'The requested outcome is completed only within explicit authority and independently verified.',
        materiality: 'ACTION_CANDIDATE',
      },
      evidence,
      missingEvidence: evidence.length ? [] : ['Independent supporting evidence is not yet attached.'],
      uncertainty: {
        state: evidence.length ? 'ASSESSED' : 'MISSING_EVIDENCE',
        confidence: evidence.length ? 'SUPPORTED_BY_RECORDED_SIGNAL' : null,
        known_unknowns: ['The intended external effect must not be inferred from model output alone.'],
        blocking_questions: ['What exact action, connector, target, and authorization scope apply?'],
      },
      authority: {
        status: 'REQUIRES_EXPLICIT_AUTHORIZATION',
        required_decision_maker: requestedBy,
        limits: ['Model output cannot grant authority.', 'Execution requires matching authorization and independent verification.'],
      },
      verification: {
        method: 'Independent observation of the resulting external state.',
      },
      closure: {
        criteria: ['Authorized action completed where applicable.', 'Outcome independently verified or Situation explicitly closed as non-executable.'],
      },
      observedAt,
    });
    situation = transitionOperationalSituation(situation, 'SITUATION_CREATED', {
      reason: 'ACTION_CANDIDATE_REQUIRES_GOVERNED_SITUATION',
    });
    if (evidence.length) {
      situation = transitionOperationalSituation(situation, 'EVIDENCE_ESTABLISHED', {
        reason: 'LIVE_SIGNAL_AND_CONNECTED_WORLD_EVIDENCE_ATTACHED',
      });
    }
    situation = transitionOperationalSituation(situation, 'UNCERTAINTY_ASSESSED', {
      reason: 'AUTHORITY_AND_EXTERNAL_EFFECT_REMAIN_UNRESOLVED',
    });
    situation = transitionOperationalSituation(situation, 'AUTHORITY_DETERMINED', {
      reason: 'NO_AUTHORITY_INFERRED_FROM_MODEL_OUTPUT',
    });
    situation = transitionOperationalSituation(situation, 'ACTION_PROPOSED', {
      reason: 'GOVERNED_ACTION_CANDIDATE_CREATED',
      action: { proposed: 'Continue through separately established authorization and governed execution.' },
    });
  }

  // Pre-output governance: a reviewer may interpret assistant drift but
  // cannot make a model suggestion into a user goal or execution permission.
  const goalGovernanceContract=buildAssistantGoalGovernance({
    canonicalFrame:canonicalEpistemicFrame,
    modelAnswer:initialAssistantProposalText,
    finalAnswer:String(modelResult?.answer||''),
    modelResponseId:modelResult?.response_id||null,
    semanticReview:semanticFirst?.review||null,
    observedAt:observedAt||new Date().toISOString(),
  });
  const goalGovernanceDecision=verifyGoalGovernanceBeforeStateMutation({
    contract:goalGovernanceContract,canonicalFrame:canonicalEpistemicFrame,
  });
  let goalGovernanceReceipt=null;
  if(continuityRuntime?.enabled){
    const receipt=await continuityRuntime.appendStage({
      stage:'VERIFICATION',
      entityId:'goal-governance:'+governedSignal.packet.packet_id,
      eventId:'goal-governance:'+continuityRuntime.spine.continuity_root_id+':'+governedSignal.packet.packet_id,
      epistemicStatus:'UNVERIFIED',
      evidenceRefs:[epistemicFrameReceipt.source_receipt_id,
        continuousReliability?.receipt_id].filter(Boolean),
      payload:{
        event_type:'MODEL_GOAL_PROPOSAL_GOVERNANCE',
        canonical_frame_receipt_id:epistemicFrameReceipt.source_receipt_id,
        canonical_frame_hash:canonicalEpistemicFrame.frame_hash,
        goal_governance_contract:goalGovernanceContract,
        goal_governance_decision:goalGovernanceDecision,
        semantic_goal_reviewer_response_id:semanticFirst?.response_id||null,
        final_response_is_independently_goal_verified:false,
        source_speaker_is_not_execution_authority:true,
        external_action_executed:false,
      },
      provenance:{source:'reality_existing_continuity_and_integrity_goal_contract'},
    });
    const readback=await continuityRuntime.readback();
    if(!readback.some(e=>e.event_id===receipt.event_id&&
       e.payload?.goal_governance_contract?.contract_hash===goalGovernanceContract.contract_hash&&
       e.payload?.canonical_frame_hash===canonicalEpistemicFrame.frame_hash))
      throw Error('GOAL_GOVERNANCE_RECEIPT_READBACK_INVALID');
    goalGovernanceReceipt=receipt.event_id;
  }
  reliabilityWithExtraction.goal_governance={
    status:goalGovernanceDecision.status,
    review_disposition:goalGovernanceContract.verification_disposition,
    candidate_goal_mutations:goalGovernanceContract.assistant_proposal.intended_state_mutations.goal_mutations.length,
    future_goal_proposal_count:goalGovernanceContract.assistant_proposal.direction_evaluation.source_anchored_future_proposal_count||0,
    goal_proposal_types:[...new Set(goalGovernanceContract.assistant_proposal.intended_state_mutations.goal_mutations.map(x=>x.type))],
    blocked_goal_proposal_quote_still_in_release:goalGovernanceContract.verification_disposition==='ASSISTANT_GOAL_PROPOSAL_QUOTE_REMAINS_IN_RELEASE',
    model_proposal_publication_is_not_goal_authorization:true,
    original_proposal_id:goalGovernanceContract.assistant_proposal.proposal_id,
    canonical_frame_hash:canonicalEpistemicFrame.frame_hash,
    governance_receipt_id:goalGovernanceReceipt,
    state_mutation_executed:false,
    external_execution_authorized:false,
    independently_verified_goal_alignment:false,
  };
  // A later layer must never replace a checked/withheld answer without
  // passing the publication gate again. Verify exact final text at the
  // unified exit shared by conversational and proposed-work responses.
  if(semanticModeEnabled&&reliabilityPreviewEnabled){
    const actualHash='sha256:'+createHash('sha256').update(
      JSON.stringify(String(modelResult?.answer||''))).digest('hex');
    if(actualHash!==reliabilityWithExtraction.final_direction_release?.final_answer_hash)
      throw Error('FINAL_DIRECTION_RELEASE_TEXT_CHANGED_AFTER_VERIFICATION');
  }
  const base = {
    orchestration_version: LIVE_INTELLIGENCE_ORCHESTRATION_VERSION,
    continuity_spine: {
      version: continuityRuntime?.spine?.spine_version || null,
      status: continuityRuntime?.status || 'NO_CONTINUITY_ROOT',
      enabled: continuityRuntime?.enabled === true,
      continuity_root_id: continuityRuntime?.spine?.continuity_root_id || null,
      continuity_root_source: continuityRuntime?.spine?.continuity_root_source || effectiveContinuityRootId || null,
      worldline_id: continuityRuntime?.spine?.worldline_id || null,
      node_count: continuityRuntime?.nodes?.length || 0,
      last_event_id: continuityRuntime?.spine?.last_event_id || null,
    },
    governed_signal: clone(governedSignal),
    materiality_review:materialityReview,
    intelligence: clone(modelResult),
    reliability: clone(reliabilityWithExtraction),
    authority: {
      granted: false,
      execution_authorized: false,
      principle: 'MODEL_OUTPUT_IS_NOT_AUTHORITY',
    },
    execution: {
      status: 'NOT_EXECUTED',
      reason: 'INTELLIGENCE_AND_PLANNING_ONLY',
    },
    context: { universe: { status: universeContext.status, count: universeContext.count }, continuity: {
      root_id: effectiveContinuityRootId,
      discovery: continuityDiscovery,
      status: persistedContinuity?.status || 'NO_CONTINUITY_ROOT',
      rehydrated: persistedContinuity?.continuation_available === true,
      prior_state: persistedContinuity?.latest_state || null,
      current_state: continuityEvent?.next_state || null,
      event_id: continuityEvent?.continuity_event_id || null,
    } },
    situation: clone(situation),
    learning: {
      training_experience: trainingExperience,
      training_experiment: trainingExperiment,
      principle: 'REALITY_OWNS_INTELLIGENCE_AND_GOVERNANCE',
    },
  };

  if (materiality !== 'ACTION_CANDIDATE') {
    return {
      ...base,
      mode: materiality,
      governance: 'NO_ACTION_GOVERNANCE',
      work: null,
    };
  }

  const githubIssueProposal = extractGitHubIssueProposal(modelResult?.answer);
  const isGitHubIssueAction = Boolean(githubIssueProposal) && /\bGitHub\b/i.test(message);

  const intent = createIntentRecord({
    requestedBy,
    statement: message,
    desiredOutcome: 'Complete the requested consequential goal only after explicit authorization and independent verification.',
    trigger: 'live_model_interpretation',
  });

  const workflow = structureIntent(intent, {
    objective: message,
    requiredConnectors: isGitHubIssueAction ? ['github'] : ['TO_BE_DETERMINED'],
    successConditions: ['External result is independently verified before completion.'],
  });

  const item = createWorkItem({
    workflowId: workflow.workflow_id,
    action: message,
    connector: isGitHubIssueAction ? 'github' : 'TO_BE_DETERMINED',
    operation: isGitHubIssueAction ? 'create_issue' : 'external_send',
    inputs: isGitHubIssueAction
      ? [{ repository: 'maloney2323/Reality', title: githubIssueProposal.title, body: githubIssueProposal.body }]
      : [],
    consequential: true,
    authorityRequired: ['EXPLICIT_USER_AUTHORIZATION'],
    expectedEffect: 'External effect only after matching authorization.',
    verificationMethod: 'Independent observation of the resulting GitHub issue state.',
    successConditions: isGitHubIssueAction
      ? ['GitHub issue is created in maloney2323/Reality.', 'Fresh GitHub readback independently verifies issue number, title, and open state.']
      : [],
  });

  const finalWorkflow = Object.freeze({ ...workflow, work_items: [item] });
  const preflight = buildPreflightPackage({
    intent,
    workflow: finalWorkflow,
    risks: ['External side effect requested by signal.'],
    verificationPlan: [item.verification_method],
  });
  const authorizationRequest = buildAuthorizationRequest({
    workflow: finalWorkflow,
    preflight,
    principal: requestedBy,
    scope: [{ connector: item.connector, operation: item.operation, work_item_id: item.work_item_id }],
  });
  const run = createWorkflowRun({ workflow: finalWorkflow, intent });

  if (continuityRuntime?.enabled && continuityRuntime?.appendStage) {
    await continuityRuntime.appendStage({
      stage: 'WORK',
      entityId: item.work_item_id,
      evidenceRefs: [governedSignal?.packet?.packet_id, governedSignal?.transformation_receipt?.receipt_id].filter(Boolean),
      transformationReceiptId: governedSignal?.transformation_receipt?.receipt_id || null,
      epistemicStatus: 'PROPOSED',
      payload: {
        work_item_id: item.work_item_id,
        workflow_id: workflow.workflow_id,
        connector: item.connector,
        operation: item.operation,
        consequential: item.consequential === true,
        authority_required: item.authority_required,
      },
      provenance: { source: 'reality_governed_work_runtime' },
    });
    await continuityRuntime.appendStage({
      stage: 'AUTHORITY',
      entityId: authorizationRequest.authorization_request_id || workflow.workflow_id,
      evidenceRefs: [item.work_item_id],
      epistemicStatus: 'PROPOSED',
      payload: {
        authorization_request_id: authorizationRequest.authorization_request_id || null,
        granted: false,
        status: 'REQUIRES_EXPLICIT_AUTHORIZATION',
        production_merge_permitted: false,
      },
      provenance: { source: 'reality_governed_authorization_request' },
    });
  }

  return {
    ...base,
    mode: 'ACTION_CANDIDATE',
    governance: 'PROPORTIONAL_ACTION_GOVERNANCE',
    work: {
      intent,
      workflow: finalWorkflow,
      preflight,
      authorization_request: authorizationRequest,
      run,
    },
  };
}

