import {bindWorkBatchMeteredResponsesTransport} from './work-metered-responses-transport.mjs';

const model='gpt-5.4-2026-03-05';
const sha=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const held=status=>({status,execution_authorized:false,independently_verified:false});

// The installed gateway projects temporal metadata before constructing its
// request. Compare that exact projection, not a loose allowlist of IDs.
export function projectedWorkGatewayEvidence(rows,horizon){
 if(!horizon)return rows;
 const has=(list,id)=>Array.isArray(list)&&list.includes(id);
 return rows.map(({id,observation})=>{
  let source;
  try{source=JSON.parse(observation);}catch{return {id,observation};}
  if(!source||typeof source!=='object'||Array.isArray(source))return {id,observation};
  return {id,effective_period:has(horizon.future?.future_effective_claims,id)?'FUTURE':
   has(horizon.past?.earlier_effective_time,id)?'PAST':
   has(horizon.present?.effective_time_unknown,id)?'UNKNOWN':'AT_ANCHOR',
   knowledge_period:has(horizon.past?.known_before_anchor,id)?'KNOWN_BEFORE_ANCHOR':'KNOWN_AT_OR_AFTER_ANCHOR',source};
 });
}

// Ports must share a native checkpoint. None of the passed model functions
// may pick a URL, grant an allowance, or certify its own advice.
export function bindFundedWorkAdaptive({
 stimulate,readFundedClaim,ledgerPorts,selectExisting,reviewExisting,reviewDraftExisting,
 invokePermit,stagePreShiftTarget,requestExistingIndependentReview,discoveryOnly=false,apiKey,providerProject=null,fetchImpl=fetch,now=Date.now
}={}){
 if([stimulate,readFundedClaim,ledgerPorts,selectExisting,reviewExisting,reviewDraftExisting,
  invokePermit].some(f=>typeof f!=='function')||
  typeof discoveryOnly!=='boolean'||(!discoveryOnly&&[stagePreShiftTarget,requestExistingIndependentReview].some(f=>typeof f!=='function'))||
  typeof apiKey!=='string'||!apiKey.trim())return null;
 const handoff=async(out,delivery)=>{
  if(out?.status!=='UNIVERSE_WAKE_DECISION_RECORDED'||out.execution_authorized!==false||
    !sha.test(out.decision_receipt_sha256??''))return out;
  if(discoveryOnly)return {...out,independently_verified:false};
  const notice={owner_id:delivery.owner_id,event_id:delivery.event_id};
  const pending=await stagePreShiftTarget(notice);
  if(!pending)return out; // A defer/hold/no useful check does not create work.
  if(pending.status!=='EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED'||pending.event_id!==delivery.event_id||
     !uuid.test(pending.target_event_id??'')||pending.target_event_id===delivery.event_id||
     !sha.test(pending.target_evidence_receipt_sha256??'')||pending.verification_pending!==true||
     pending.independently_qualified!==false||pending.execution_authorized!==false)
   throw Error('FUNDED_WORK_VERIFIER_TARGET_UNCONFIRMED');
  // The existing verifier port must require separately scoped proof. This
  // receipt is not proof and may never be shown as independent approval.
  const dispatch=await requestExistingIndependentReview({owner_id:delivery.owner_id,original_event_id:delivery.event_id,target_observation_id:pending.target_event_id,
   target_receipt_sha256:pending.target_evidence_receipt_sha256});
  return {...out,independent_verification:dispatch?.status==='EXACT_INDEPENDENT_WORK_REVIEW_ENQUEUED'&&
   dispatch.owner_id===delivery.owner_id&&
   dispatch.target_observation_id===pending.target_event_id&&dispatch.target_receipt_sha256===pending.target_evidence_receipt_sha256&&
   dispatch.verification_received===false&&dispatch.independently_verified===false&&
   dispatch.execution_authorized===false?'ENQUEUED_AWAITING_VERIFIER':'WAITING_FOR_SEPARATE_SOURCE',independently_verified:false};
 };
 return async ({scope,delivery}={})=>{
  if(!scope||!uuid.test(scope.trial_id??'')||!sha.test(scope.approval_receipt_sha256??'')||
   scope.owner_id!==delivery?.owner_id||!uuid.test(delivery?.event_id??'')||
   !sha.test(delivery?.evidence_receipt_sha256??''))return held('FUNDED_WORK_SCOPE_NOT_ADMITTED');
  const grant=await readFundedClaim(scope,delivery);
  if(grant?.status==='FUNDED_DISCOVERY_RECOVERED'){
   const saved=grant.receipt;
   if(saved?.funded_discovery_approval_sha256!==scope.approval_receipt_sha256||
    !sha.test(saved.funded_question_basis_sha256??'')||!sha.test(saved.decision_basis_archive_sha256??''))
    return held('FUNDED_WORK_RECOVERY_BASIS_UNVERIFIED');
   // Use the same existing trigger's receipt validator rather than accepting
   // a worker status as proof of a recorded finding.
   const out=await stimulate({delivery,now,claimExact:async()=>saved,readExact:async()=>null,recordExact:async()=>null});
   // The only retry after a committed result is a currently authorized
   // exact handoff. Enqueue is still not a receiver receipt or a verdict.
   return handoff(out,delivery);
  }
  if(grant?.status!=='EXACT_FUNDED_WORK_MEMBER_CONTINUATION'||grant.trial_id!==scope.trial_id||
   !['owner_id','event_id','evidence_receipt_sha256'].every(k=>grant[k]===delivery[k])||
   !uuid.test(grant.claim_id??'')||!sha.test(grant.snapshot_sha256??'')||
   !sha.test(grant.funded_question_basis_sha256??'')||!(Date.parse(grant.expires_at)>now())||
   grant.read_only!==true||grant.execution_authorized!==false||grant.new_source_access_authorized!==false||
   grant.independently_verified!==false||!Array.isArray(grant.collective_questions)||
   !grant.collective_questions.length||grant.collective_questions.length>4)
   return held('FUNDED_WORK_QUESTION_NOT_ADMITTED');
  const ports=await ledgerPorts({scope,delivery,grant});
  if(!ports||['claimExact','readExact','recordExact','readFreshEvidence','admitReasoning'].some(f=>typeof ports[f]!=='function'))
   return held('FUNDED_WORK_EVIDENCE_PORTS_NOT_READY');
  // Fresh reads and grant rechecks are owned by the existing scoped ports.
  // The existing Auto Trigger chooses, reads, rechecks, revises and records.
  const run=(stage,invoke)=>(ctx)=>{
   if(!Array.isArray(ctx?.evidence)||!(Date.parse(grant.expires_at)>now()))return null;
   const expectedEvidence=stage==='revise'?
    projectedWorkGatewayEvidence(ctx.evidence,ctx.universePPF?.evidence_horizons):ctx.evidence;
   const send=bindWorkBatchMeteredResponsesTransport({scope:{...grant,deployment_id:scope.deployment_id,capability:scope.capability},
    memberStage:stage,invokePermit,apiKey,providerProject,expectedEvidence,fetchImpl});
   return send?invoke({...ctx,model,apiKey,fetchImpl:send,
    ...(stage==='select'||stage==='revise'?{fundedWorkQuestions:grant.collective_questions}:{})}):null;
  };
  const out=await stimulate({...ports,delivery,now,enablePreShiftWorkFormation:!discoveryOnly,
   claimExact:async input=>{
    const claim=await ports.claimExact(input);
    return claim?.claim_id===grant.claim_id?claim:null;
   },
   selectEvidence:run('select',selectExisting),review:run('revise',reviewExisting),
   reviewDraft:run('review',reviewDraftExisting)});
  return handoff(out,delivery);
 };
}
