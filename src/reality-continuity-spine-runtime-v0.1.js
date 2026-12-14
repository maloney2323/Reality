import {
  createContinuitySpine,
  appendContinuityNode,
  advanceSpine,continuityUuidFromSource,
} from './reality-continuity-spine-v2.0.js';
import {inspectSignalIntegrity,createRawSignalPacket,cleanFragmentedSignal,assertFinalChatSignal,assertAuthenticatedChatOrigin} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {createHash} from 'node:crypto';
import {trackConversationalDriftAccumulation} from './reality-conversation-drift-integrity-v0.1.js';
import {createEvidenceWarrant,verifyEvidenceWarrant} from './reality-evidence-warrant-v1.0.js';
import { createUniversePostgresPersistence } from './reality-universe-postgres-persistence-v0.1.js';
import { orderContinuityHistory } from './reality-continuous-reliability-v0.1.js';
import { resolveReliabilityBenchmarkDb } from './reality-reliability-db-boundary-v0.1.js';

export const REALITY_CONTINUITY_RUNTIME_VERSION = 'reality-continuity-runtime-v0.1';

function enabled() {
  return process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED === 'true';
}

export async function startContinuityRuntime({
  continuityRootSource,
  worldlineSource = 'reality:primary',
  subjectId,
  signal,
  // Server-attested prior fork; it is an observation, never inherited authority.
  recoveryAudit = null,
  observedAt = new Date().toISOString(),
  fetchImpl = fetch,
} = {}) {
  if (!continuityRootSource || !subjectId || !signal?.packet?.packet_id) {
    return Object.freeze({ status: 'NO_CONTINUITY_ROOT', enabled: false, nodes: [] });
  }

  let spine = createContinuitySpine({
    continuityRootId: continuityRootSource,
    worldlineId: worldlineSource,
    subjectId,
  });
  const persistenceEnabled = enabled();
  const isolated = resolveReliabilityBenchmarkDb();
  const persistence = persistenceEnabled ? createUniversePostgresPersistence({
    fetchImpl, ...(isolated||{}),
  }) : null;
  const nodes = [];
  // Share the same integrity verifier with the historical backcheck.
  let priorEventCount = 0;
  let verifiedPrior=[];
  const sourceBound=Boolean(signal.packet.origin_source_ref);
  if(sourceBound)assertAuthenticatedChatOrigin({origin:signal,message:signal.packet.raw_content,
   requestId:signal.packet.origin_request_id,sourceRef:signal.packet.origin_source_ref});
  if (persistence) {
    try {
      const history = await persistence.reconstruct({
        continuityRootId: spine.continuity_root_id,
        worldlineId: spine.worldline_id,
      });
      const ordered = orderContinuityHistory(history);
      priorEventCount = ordered.length;
      verifiedPrior=ordered;
      const tail = ordered.at(-1);
      if (tail) {
        spine = Object.freeze({
          ...spine, last_event_id: tail.event_id,
          last_lineage_hash: tail.lineage_hash,
          current_stage: tail.event_kind,
        });
      }
    } catch (error) {
      const failure = new Error('CONTINUITY_REHYDRATION_FAILED:' + (error?.message || 'UNKNOWN'));
      failure.code = 'CONTINUITY_REHYDRATION_FAILED';
      failure.cause = error;
      throw failure;
    }
  }

  async function appendStage({
    stage,
    entityId,
    eventId = null,
    evidenceRefs = [],
    transformationReceiptId = null,
    epistemicStatus = 'OBSERVED',
    payload = {},
    provenance = {},
    effectiveTime = observedAt,
    assertionTime = observedAt,
  } = {}) {
    // On source-bound re-entry, reuse only the exact already hash-verified
    // intake stages. Never rebase a prior authority or execution record.
    if(sourceBound&&['RAW_SIGNAL','TRANSFORMATION','OBSERVATION'].includes(stage)&&eventId){
     const prior=verifiedPrior.find(x=>x.event_id===continuityUuidFromSource(eventId));
     if(prior){
      const stable=x=>x===null||typeof x!=='object'?x:Array.isArray(x)?x.map(stable):Object.fromEntries(Object.keys(x).sort().map(k=>[k,stable(x[k])]));
      if(prior.event_kind!==stage||prior.continuity_root_id!==spine.continuity_root_id||prior.worldline_id!==spine.worldline_id||
       JSON.stringify(stable(prior.payload))!==JSON.stringify(stable(payload)))throw Error('CONTINUITY_ORIGIN_REENTRY_MISMATCH');
      return prior;
     }
    }
    const node = appendContinuityNode({
      spine,
      stage,
      entityId,
      eventId,
      parentEventId: spine.last_event_id || null,
      evidenceRefs,
      transformationReceiptId,
      effectiveTime,
      assertionTime,
      epistemicStatus,
      payload,
      priorLineageHash: spine.last_lineage_hash || null,
      provenance: {
        ...provenance,
        continuity_runtime_version: REALITY_CONTINUITY_RUNTIME_VERSION,
      },
    });

    let committed = node;
    if (persistence) {
      try {
        committed = await persistence.appendEvent(node);
      } catch (error) {
        // The isolated DB now enforces one successor per parent and one
        // genesis event per scope. Two concurrent readers can pass a stale
        // tail check, but the second INSERT fails atomically (no new fork).
        // For ordinary intake only, recheck the entire integrity chain and
        // retry once against its freshly verified tail. Never silently
        // rebase authority, execution, installed outcomes or approvals.
        const collision=/UNIVERSE_POSTGRES_HTTP_409/.test(String(error?.message||'')) &&
          /reality_universe_single_(successor|genesis)_preview_v1/.test(String(error?.message||''));
        const canRebase=['RAW_SIGNAL','TRANSFORMATION','OBSERVATION'].includes(stage);
        if(collision&&canRebase){
          try{
            const rows=await persistence.reconstruct({
              continuityRootId:spine.continuity_root_id,
              worldlineId:spine.worldline_id,
            });
            const verified=orderContinuityHistory(rows);
            const tail=verified.at(-1);
            if(!tail||tail.event_id===node.parent_event_id)
              throw Error('CONTINUITY_ATOMIC_APPEND_COLLISION_NOT_ADVANCED');
            const rebased=appendContinuityNode({
              spine,stage,entityId,eventId,
              parentEventId:tail.event_id,
              evidenceRefs,transformationReceiptId,
              effectiveTime,assertionTime,epistemicStatus,
              payload,priorLineageHash:tail.lineage_hash,
              provenance:{
                ...provenance,
                continuity_runtime_version:REALITY_CONTINUITY_RUNTIME_VERSION,
              },
            });
            committed=await persistence.appendEvent(rebased);
          }catch(retryError){
            const failure=new Error('CONTINUITY_ATOMIC_APPEND_RETRY_UNVERIFIED:'+
              (retryError?.message||'UNKNOWN'));
            failure.code='CONTINUITY_ATOMIC_APPEND_RETRY_UNVERIFIED';
            failure.cause=retryError;
            throw failure;
          }
        }else{
          const failure = new Error('CONTINUITY_PERSISTENCE_REQUIRED:' + (error?.message || error?.code || 'UNKNOWN'));
          failure.code = 'CONTINUITY_PERSISTENCE_REQUIRED';
          failure.cause = error;
          throw failure;
        }
      }
    }

    spine = advanceSpine(spine, committed);
    nodes.push(committed);
    return committed;
  }

  await appendStage({
    stage: 'RAW_SIGNAL',
    entityId: signal.packet.packet_id,
    evidenceRefs: recoveryAudit?.status==='TWO_IMMUTABLE_TERMINAL_SIBLINGS_INDEPENDENTLY_VERIFIED'?
      recoveryAudit.independent_tip_hashes.map(x=>x.event_id):[], 
    eventId: `root:${spine.continuity_root_id}:world:${spine.worldline_id}:raw:${signal.packet.packet_id}`,
    payload: {
      packet_id: signal.packet.packet_id,
      source: signal.packet.source,
      observed_at: signal.packet.observed_at,
      raw_content_digest: signal.packet.raw_content_digest,
      ...(sourceBound?{origin_source_ref:signal.packet.origin_source_ref,origin_request_id:signal.packet.origin_request_id}:{}),
      fork_recovery_audit: recoveryAudit || null,
    },
    provenance: { source: 'reality_governed_raw_signal' },
  });

  await appendStage({
    stage: 'TRANSFORMATION',
    entityId: signal.transformation_receipt.receipt_id,
    eventId: `root:${spine.continuity_root_id}:world:${spine.worldline_id}:transform:${signal.transformation_receipt.receipt_id}`,
    evidenceRefs: [signal.packet.packet_id],
    transformationReceiptId: signal.transformation_receipt.receipt_id,
    payload: {
      receipt_id: signal.transformation_receipt.receipt_id,
      input_digest: signal.transformation_receipt.input_digest,
      output_digest: signal.transformation_receipt.output_digest,
      cleaner_version: signal.transformation_receipt.cleaner_version,
      fragment_count: signal.transformation_receipt.fragment_count,
      meaning_change_claimed: signal.transformation_receipt.meaning_change_claimed === true,
      typed_intake_projection_digest:signal.typed_epistemic_intake?.projection_digest||null,
      typed_clause_count:signal.typed_epistemic_intake?.clause_count??null,
    },
    provenance: { source: 'reality_governed_signal_cleaner' },
  });

  await appendStage({
    stage: 'OBSERVATION',
    entityId: signal.packet.packet_id + ':observation',
    eventId: `root:${spine.continuity_root_id}:world:${spine.worldline_id}:observation:${signal.packet.packet_id}`,
    evidenceRefs: signal.fragments.map((fragment) => fragment.fragment_id),
    transformationReceiptId: signal.transformation_receipt.receipt_id,
    payload: {
      packet_id: signal.packet.packet_id,
      fragment_ids: signal.fragments.map((fragment) => fragment.fragment_id),
      fragment_count: signal.fragments.length,
      typed_signal_manifest:signal.typed_epistemic_intake?{
        version:signal.typed_epistemic_intake.version,
        projection_digest:signal.typed_epistemic_intake.projection_digest,
        source_digest:signal.typed_epistemic_intake.source_digest,
        status:'INTERPRETATION_CANDIDATES_NOT_GROUND_TRUTH',
        execution_authorized:false,
        clauses:signal.typed_epistemic_intake.clauses.map(c=>({
          clause_id:c.clause_id,fragment_id:c.fragment_id,
          source_span:c.source_span,source_text_digest:c.source_text_digest,
          kind:c.kind,modalities:c.epistemic_modalities,
          agency_candidate:c.agency.candidate,
          candidate_dependency:c.candidate_dependency,
          candidate_relations:c.candidate_relations,
          epistemic_status:'UNVERIFIED_INTAKE',
        })),
        unresolved_conditions:signal.typed_epistemic_intake.unresolved_conditions,
        correction_candidates:signal.typed_epistemic_intake.correction_candidates,
      }:null,
    },
    provenance: { source: 'reality_live_intelligence_orchestration' },
  });

  return Object.freeze({
    status: persistenceEnabled ? 'PERSISTED' : 'IN_MEMORY_ONLY',
    enabled: persistenceEnabled,
    // The runtime advances after its initial three stages; expose the live tail.
    get spine() { return spine; },
    get nodes() { return Object.freeze(nodes.slice()); },
    prior_event_count: priorEventCount,
    readback: persistence ? async () => persistence.reconstruct({continuityRootId:spine.continuity_root_id,worldlineId:spine.worldline_id}) : null,
    appendStage,
  });
}


// Existing Spine, one compact post-publication lineage observation per
// exact independently read saved turn. No new knowledge store, goal
// transition, external truth promotion, or operational job.
export async function recordPublishedConversationSignalLineage({
 scopedRoot,conversationId,requestId,sourceRef,assistantRef,userText,answer,
 exactReadback,persistence,finalSignal=null,originSignal=null,discrepancy=null,observedAt=new Date().toISOString()
}={}){
 const uuid=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
 const source=/^supabase:reality_chat_messages:[0-9a-f-]{36}$/i;
 const fail=()=>{throw Error('CONVERSATIONAL_SIGNAL_LINEAGE_UNVERIFIED')};
 if(typeof scopedRoot!=='string'||!scopedRoot.startsWith('personal:chat:')||
    !uuid.test(conversationId||'')||!uuid.test(requestId||'')||
    !source.test(sourceRef||'')||!source.test(assistantRef||'')||sourceRef===assistantRef||
    exactReadback?.status!=='AUTHENTICATED_EXACT_REQUEST_RLS_READBACK'||
    exactReadback.conversation_id!==conversationId||exactReadback.request_id!==requestId||
    !Array.isArray(exactReadback.messages)||exactReadback.messages.length!==2||
    !exactReadback.messages.some(x=>x.role==='user'&&x.request_id===requestId&&x.source_ref===sourceRef&&x.text===userText)||
    !exactReadback.messages.some(x=>x.role==='assistant'&&x.request_id===requestId&&x.source_ref===assistantRef&&x.text===answer)||
    typeof persistence?.reconstruct!=='function'||typeof persistence?.appendEvent!=='function')
  fail();
 const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
 if(finalSignal)assertFinalChatSignal({receipt:finalSignal,message:userText,answer,requestId,sourceRef});
 const input=finalSignal?.input||inspectSignalIntegrity({message:userText,source:'AUTHENTICATED_SAVED_USER_MESSAGE',sourceRef,observedAt});
 const origin=originSignal?assertAuthenticatedChatOrigin({origin:originSignal,message:userText,requestId,sourceRef}):null;
 if(origin&&(finalSignal?.origin_packet_id!==origin.packet.packet_id||
    finalSignal.input.transformation_receipt_id!==origin.transformation_receipt.receipt_id||
    !exactReadback.messages.some(x=>x.role==='user'&&x.source_ref===sourceRef&&
     Date.parse(x.created_at)===Date.parse(origin.packet.observed_at))))fail();
 const typed=origin?.typed_epistemic_intake||cleanFragmentedSignal({packet:createRawSignalPacket({message:userText,
  source:'AUTHENTICATED_SAVED_USER_MESSAGE',observedAt})}).typed_epistemic_intake;
 const knowledgeCandidates=typed.clauses.filter(c=>c.exact_source_text.length<=1200).slice(0,16).map(c=>({
  source_ref:sourceRef,source_span:c.source_span,source_text_digest:c.source_text_digest,
  exact_source_text:c.exact_source_text,kind:c.kind,modalities:c.epistemic_modalities,
  candidate_relations:c.candidate_relations,epistemic_status:'USER_STATEMENT_INTERPRETATION_CANDIDATE',
  external_truth_verified:false,execution_authorized:false}));
 const output=finalSignal?.output||inspectSignalIntegrity({message:answer,source:'MODEL_RELEASED_RESPONSE',
  sourceRef:assistantRef,parentPacketId:input?.packet_id,observedAt});
 if(input?.raw_content_digest!==hash(userText)||output?.raw_content_digest!==hash(answer))fail();
 let spine=createContinuitySpine({continuityRootId:scopedRoot,worldlineId:scopedRoot,subjectId:conversationId});
 const scope={continuityRootId:spine.continuity_root_id,worldlineId:spine.worldline_id};
 const eventId=continuityUuidFromSource('published-chat-signal-lineage:'+scope.continuityRootId+':'+requestId);
 const read=async()=>{
  const rows=await persistence.reconstruct(scope);
  if(!Array.isArray(rows)||rows.length>1000||rows.some(e=>e.continuity_root_id!==scope.continuityRootId||e.worldline_id!==scope.worldlineId))fail();
  return orderContinuityHistory(rows);
 };
 const matches=e=>e?.event_id===eventId&&e.payload?.event_type==='AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE'&&
  e.payload.request_id===requestId&&e.payload.user_source_ref===sourceRef&&e.payload.assistant_source_ref===assistantRef&&
  e.payload.input_signal?.raw_content_digest===input.raw_content_digest&&
  e.payload.return_signal?.raw_content_digest===output.raw_content_digest&&
  e.payload.semantic_accuracy_verified===false&&e.payload.execution_authorized===false&&
  e.epistemic_status==='UNVERIFIED';
 const before=await read();
 const prior=before.find(e=>e.event_id===eventId);
 if(prior){
  if(!matches(prior)||(origin&&prior.payload.final_publication_signal?.origin_packet_id&&
   prior.payload.final_publication_signal.origin_packet_id!==origin.packet.packet_id))fail();
  return Object.freeze({status:'CONVERSATIONAL_LINEAGE_ALREADY_RECORDED',receipt_id:eventId,readback_verified:true,
   origin_lineage_verified:Boolean(origin&&prior.payload.final_publication_signal?.origin_packet_id===origin.packet.packet_id),
   semantic_accuracy_verified:false});
 }
 if(before.length>=1000)fail();
 let diagnostic=null,warrant=null;
 if(discrepancy){
  if(!origin||discrepancy.schema!=='reality-signal-discrepancy-v1'||
   discrepancy.origin_packet_id!==origin.packet.packet_id||discrepancy.origin_digest!==input.raw_content_digest||
   discrepancy.origin_transformation_receipt_id!==input.transformation_receipt_id||
   discrepancy.answer_digest!==output.raw_content_digest||discrepancy.request_id!==requestId||
   discrepancy.origin_source_ref!==sourceRef||discrepancy.execution_authorized!==false||
   discrepancy.policy_mutation_authorized!==false||discrepancy.semantic_accuracy_verified!==false)fail();
  diagnostic=trackConversationalDriftAccumulation({priorReceipts:before,assessment:discrepancy,turn:before.length+1});
  if(diagnostic.coverage.candidate_count>0||diagnostic.findings.length>0||
     (diagnostic.coverage.separate_comparison_required===true&&diagnostic.coverage.separate_comparison_available===false&&diagnostic.coverage.pending_source_passage_count>0))
   warrant=createEvidenceWarrant({warrantId:'signal-discrepancy:'+eventId,
    observationRefs:[origin.packet.packet_id],evidenceRefs:[sourceRef,assistantRef],
    transformationReceiptRefs:[input.transformation_receipt_id,output.transformation_receipt_id],
    epistemicAssessment:{state:diagnostic.state,coverage:diagnostic.coverage,
     findings:diagnostic.findings.map(f=>({occurrence_id:f.occurrence_id,classification:f.classification,state:f.state})),
     independently_adjudicated:false,actual_execution_receipt_verified:false},
    frictionDecision:{status:'DIAGNOSTIC_ONLY',no_authority_granted:true},
    learningProposal:null});
 }
 const tail=before.at(-1);
 const node=appendContinuityNode({spine,stage:tail?'OBSERVATION':'RAW_SIGNAL',
  entityId:'published-chat-signal:'+requestId,eventId,parentEventId:tail?.event_id||null,
  priorLineageHash:tail?.lineage_hash||null,evidenceRefs:[sourceRef,assistantRef],
  transformationReceiptId:output.transformation_receipt_id,
  effectiveTime:observedAt,assertionTime:observedAt,epistemicStatus:'UNVERIFIED',
  payload:{event_type:'AUTHENTICATED_CONVERSATIONAL_SIGNAL_LINEAGE',request_id:requestId,
   user_source_ref:sourceRef,assistant_source_ref:assistantRef,input_signal:input,return_signal:output,
   final_publication_signal:finalSignal||null,
   ...(diagnostic?{signal_discrepancy:diagnostic,
    // Keep exact warrant serialization: the existing hash commits to key order;
    // PostgreSQL JSONB may reorder object keys on readback.
    signal_evidence_warrant_json:warrant?JSON.stringify(warrant):null}:{}),
   knowledge_candidates:knowledgeCandidates,knowledge_candidate_coverage:'BOUNDED_TYPED_USER_SIGNAL_ONLY',
   inspection_kind:finalSignal?'PREPUBLICATION_SIGNAL_BOUND_TO_EXACT_SAVED_BYTES':'POST_PUBLICATION_EXACT_SAVED_BYTES_REINSPECTED',
   semantic_accuracy_verified:false,external_truth_verified:false,execution_authorized:false},
  provenance:{source:'EXACT_AUTHENTICATED_SAVED_CHAT_READBACK'}});
 await persistence.appendEvent(node);
 const after=await read();
 if(!after.some(e=>matches(e)&&e.lineage_hash===node.lineage_hash&&
   (!warrant||(typeof e.payload.signal_evidence_warrant_json==='string'&&
    verifyEvidenceWarrant(JSON.parse(e.payload.signal_evidence_warrant_json)).valid===true&&
    JSON.parse(e.payload.signal_evidence_warrant_json).warrant_hash===warrant.warrant_hash))&&
   (!finalSignal||e.payload.final_publication_signal?.output?.transformation_receipt_id===finalSignal.output.transformation_receipt_id)))fail();
 return Object.freeze({status:'CONVERSATIONAL_LINEAGE_RECORDED',receipt_id:eventId,readback_verified:true,
  final_signal_bound_to_saved_exchange:Boolean(finalSignal),origin_lineage_verified:Boolean(origin),
  signal_discrepancy_recorded:Boolean(diagnostic),semantic_accuracy_verified:false});
}
