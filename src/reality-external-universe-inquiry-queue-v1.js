import {isOscQueueDelivery,routeOscQueueDelivery} from './bind-osc-existing-queue-route.mjs';
import {PROBE_KIND} from './reality-isolate-work-transport-probe-v1.mjs';
import {APPROVED_WORK_BATCH_WAKE_KIND,FUNDED_WORK_APPROVAL_OBSERVATION_KIND} from './reality-isolated-approved-work-batch-queue-v1.js';
import {inspectSignalIntegrity} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {EMPLOYEE_SAVE_KIND} from './reality-isolated-employee-save-continuation-v1.js';
import {EMPLOYEE_PUBLICATION_KIND} from './reality-isolated-exact-employee-delivery-v1.js';
import {GITHUB_CAPTURE_KIND,GITHUB_COLLECTION} from './reality-isolate-github-discovery-intake-v1.js';
import {randomUUID} from 'node:crypto';
import {EXTERNAL_OUTCOME_TOPIC} from './reality-independent-external-outcome-readback-v1.js';
import {stimulateStandaloneUniverse,dispatchGovernedVerifierRechecks,routeGovernedVerifierRecheck,VERIFIER_RECHECK_WAKE_KIND,routeGovernedStandingCapabilityInquiry,STANDING_INQUIRY_WAKE_KIND,routeGovernedStandingScheduleCommit,STANDING_SCHEDULE_COMMIT_KIND,recoverGovernedStandingScheduleParent} from './reality-governed-auto-trigger-v1.0.js';

export const EXTERNAL_UNIVERSE_EVIDENCE_TOPIC='reality-universe-external-evidence-v1';

// Queue delivery is only stimulation. The private Ledger decides admission,
// lists the exact available options, and validates the result before recording.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readFreshEvidence,judgeVerifierRecheck,standingInquiry,githubEvidenceIntake,draftReview,admitReasoning,publishEmployeeEvidence,employeeSaveContinuation,stagePreShiftTarget,approvedWorkBatch,workTransportProbe,runFundedDiscovery,exactEmployeeCheckpointOnly=false,independentlyAdmitWork=false,osc,onlyOsc=false,now=Date.now}={}){
 if(independentlyAdmitWork&&!exactEmployeeCheckpointOnly)throw Error('SHARED_QUEUE_REQUIRES_EVIDENCE_ONLY_WORK');
 if(typeof queue?.handleNodeCallback!=='function'||(!onlyOsc&&typeof invokeLedger!=='function')||(onlyOsc&&!osc)||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
  if(isOscQueueDelivery(delivery))return routeOscQueueDelivery({osc,delivery,metadata});
  if(onlyOsc)return {status:'EXTERNAL_UNIVERSE_LEGACY_LANE_NOT_ADMITTED',execution_authorized:false};
  if(delivery?.kind===PROBE_KIND){
   if(typeof workTransportProbe?.deliverAuthenticated!=='function')
    return {status:'WORK_TRANSPORT_PROBE_NOT_ADMITTED',execution_authorized:false};
   return workTransportProbe.deliverAuthenticated(delivery,metadata);
  }
  if(delivery?.kind===FUNDED_WORK_APPROVAL_OBSERVATION_KIND){
   if(typeof approvedWorkBatch?.deliverFundedObservation!=='function')
    return {status:'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED',execution_authorized:false};
   return approvedWorkBatch.deliverFundedObservation(delivery,metadata);
  }
  if(delivery?.kind===APPROVED_WORK_BATCH_WAKE_KIND){
   if(typeof approvedWorkBatch?.deliverAuthenticated!=='function')
    return {status:'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED',execution_authorized:false};
   return approvedWorkBatch.deliverAuthenticated(delivery,metadata);
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===EMPLOYEE_SAVE_KIND){
   if(typeof employeeSaveContinuation?.deliverAuthenticated!=='function')
    return {status:'EMPLOYEE_SAVE_NOT_ADMITTED',execution_authorized:false};
   return employeeSaveContinuation.deliverAuthenticated(delivery,metadata);
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===EMPLOYEE_PUBLICATION_KIND){
   if(typeof publishEmployeeEvidence!=='function')return {status:'EMPLOYEE_EVIDENCE_PUBLICATION_NOT_ADMITTED',execution_authorized:false};
   const result=await publishEmployeeEvidence({...delivery,kind:'EXTERNAL_BUSINESS_OBSERVATION'});
   return result?{status:result.status,execution_authorized:false}:
    {status:'EMPLOYEE_EVIDENCE_PUBLICATION_NOT_ADMITTED',execution_authorized:false};
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===GITHUB_CAPTURE_KIND){
   if(typeof githubEvidenceIntake?.capture!=='function')return {status:'EXACT_GITHUB_CAPTURE_NOT_ADMITTED',execution_authorized:false};
   return githubEvidenceIntake.capture(delivery);
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===STANDING_SCHEDULE_COMMIT_KIND&&
    typeof standingInquiry?.invokeIntent==='function'&&typeof standingInquiry?.publishInquiry==='function'){
   if(standingInquiry.admitsOwner&&!standingInquiry.admitsOwner(delivery.owner_id))
    return {status:'STANDING_SCHEDULE_COMMIT_REJECTED',execution_authorized:false};
   return routeGovernedStandingScheduleCommit({delivery,...standingInquiry});
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===STANDING_INQUIRY_WAKE_KIND&&
     typeof standingInquiry?.invokeLedger==='function'&&typeof standingInquiry?.run==='function'){
   if(standingInquiry.admitsOwner&&!standingInquiry.admitsOwner(delivery.owner_id))
    return {status:'STANDING_INQUIRY_DELIVERY_REJECTED',execution_authorized:false};
   return routeGovernedStandingCapabilityInquiry({delivery,...standingInquiry,workerLeaseId:randomUUID()});
  }
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===VERIFIER_RECHECK_WAKE_KIND)
   return routeGovernedVerifierRecheck({delivery,invokeLedger,judge:judgeVerifierRecheck,now,
    publishCheck:(notice,options)=>queue.send(EXTERNAL_OUTCOME_TOPIC,notice,options)});
  const correction=delivery?.kind==='VERIFIED_VERDICT_CORRECTION';
  const {affected_event_id,...wake}=delivery??{};
  if(metadata?.topicName!==EXTERNAL_UNIVERSE_EVIDENCE_TOPIC||
     (!correction&&delivery?.kind!=='EXTERNAL_BUSINESS_OBSERVATION')||
     (correction&&!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(affected_event_id??''))||
     (!correction&&Object.hasOwn(delivery,'affected_event_id')))
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  const workWake=!correction&&wake?.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&
   /^provider:reality-employee-work:[0-9a-f]{64}$/.test(wake.source_ref??'');
  const githubWake=!correction&&wake?.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&wake.source_ref===GITHUB_COLLECTION;
  if(independentlyAdmitWork&&!workWake&&!githubWake)
   return {status:'SHARED_QUEUE_SOURCE_NOT_ADMITTED',execution_authorized:false};
  const laborCheckpointOnly=exactEmployeeCheckpointOnly&&(!independentlyAdmitWork||workWake);
  const invoke=(phase,scope)=>invokeLedger(phase,correction?{...scope,affected_event_id}:scope);
  let exactCheckpoint=null;
  const advisory=await stimulateStandaloneUniverse({delivery:wake,now,review,admitReasoning,selectEvidence,readFreshEvidence,
   enablePreShiftWorkFormation:workWake&&typeof stagePreShiftTarget==='function',
   ...(draftReview?{reviewDraft:draftReview.review,claimReconsideration:draftReview.claim,recheckReconsideration:draftReview.current}:{}),
   claimExact:async scope=>{
    const receipt=await invoke('claim',scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    if(!correction&&['UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_LEASED','UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'].includes(receipt?.status)){
     const same=(r)=>r?.read_only===true&&r.model_inquiry_authorized===false&&r.execution_authorized===false&&
      r.installation_authorized===false&&r.external_actions_authorized===false&&r.production_changed===false&&
      /^provider:reality-employee-work:[0-9a-f]{64}$/.test(scope.source_ref)&&
      ['kind','owner_id','event_id','source_ref','evidence_receipt_sha256'].every(k=>r[k]===scope[k]);
     if(!same(receipt))throw Error('EXACT_EMPLOYEE_CHECKPOINT_SCOPE_UNCONFIRMED');
     if(receipt.status==='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'){
      const s=receipt.intake_signal;
      if(!/^rsp:[0-9a-f]{32}$/.test(s?.packet_id??'')||
         !/^tr:[0-9a-f]{32}$/.test(s?.transformation_receipt_id??'')||
         !/^sha256:[0-9a-f]{64}$/.test(s?.raw_content_digest??''))
       throw Error('EXACT_EMPLOYEE_INTAKE_SIGNAL_NOT_RECORDED');
      exactCheckpoint=receipt;
     }
     else {
      if(!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(receipt.claim_id??''))
       throw Error('EXACT_EMPLOYEE_CHECKPOINT_CLAIM_UNCONFIRMED');
      const request={...scope,claim_id:receipt.claim_id};
      const current=await invoke('read',request);
      if(!same(current)||current.status!=='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CURRENT'||
       current.claim_id!==receipt.claim_id||current.checkpoint_id!==receipt.checkpoint_id||
       !/^sha256:[0-9a-f]{64}$/.test(current.snapshot_sha256??''))
       throw Error('EXACT_EMPLOYEE_CHECKPOINT_READ_UNCONFIRMED');
      if(!Number.isFinite(Date.parse(current.known_at??''))||typeof current.observation!=='string'||current.observation.length>1600)
       throw Error('EXACT_EMPLOYEE_EVIDENCE_SHAPE_UNCONFIRMED');
      const signal=inspectSignalIntegrity({message:current.observation,source:'PROVIDER_OBSERVATION',
        sourceRef:scope.source_ref,observedAt:current.known_at});
      if(!signal||signal.execution_authorized!==false||signal.semantic_accuracy_verified!==false)
       throw Error('EXACT_EMPLOYEE_INTAKE_SIGNAL_UNCONFIRMED');
      const intake_signal={packet_id:signal.packet_id,transformation_receipt_id:signal.transformation_receipt_id,
       raw_content_digest:signal.raw_content_digest};
      exactCheckpoint=await invoke('record',{...request,snapshot_sha256:current.snapshot_sha256,intake_signal});
      if(Object.keys(exactCheckpoint?.intake_signal??{}).length!==3||
         Object.keys(intake_signal).some(k=>exactCheckpoint.intake_signal[k]!==intake_signal[k]))
       throw Error('EXACT_EMPLOYEE_INTAKE_SIGNAL_NOT_RECORDED');
      if(!same(exactCheckpoint)||exactCheckpoint.status!=='UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED'||
       exactCheckpoint.checkpoint_id!==receipt.checkpoint_id||exactCheckpoint.snapshot_sha256!==current.snapshot_sha256)
       throw Error('EXACT_EMPLOYEE_CHECKPOINT_RECORD_UNCONFIRMED');
     }
     // This path is evidence staging. Never supply it to a model or a standing trigger.
     return null;
    }
    // A same-original, already saved Work advisory can be checked by the
    // existing receipt validator, even in the shared evidence-only lane.
    // A lease is never passed through this exception.
    if(laborCheckpointOnly&&!(workWake&&typeof stagePreShiftTarget==='function'&&
     receipt?.status==='UNIVERSE_WAKE_DECISION_RECORDED'))return null;
    return receipt;
   },
   readExact:request=>laborCheckpointOnly?null:invoke('read',request),
   recordExact:({decision,...request})=>laborCheckpointOnly?null:invoke('record',{...request,decision_text:JSON.stringify(decision)})});
  // The checkpoint itself has no model allowance. The funded resolver
  // rechecks exact current approval. Also call it on receipt recovery, where
  // the legacy evidence-only claim intentionally returns no new checkpoint.
  if(workWake&&typeof runFundedDiscovery==='function'){
   const discovered=await runFundedDiscovery(wake);
   if(discovered)return discovered;
  }
  if(exactCheckpoint)return exactCheckpoint;
  // No additional inquiry on an inventory record check or its redelivery.
  if(correction||advisory.record_check_only)return advisory;
  // An independent, already committed parent may need publication recovery
  // even when there is no fresh claim. Never create new work from that denial.
  const recorded=advisory.status==='UNIVERSE_WAKE_DECISION_RECORDED';
  // The independently useful discovery receipt must already be durable.
  // A downstream outage is retried on this same delivery, which now
  // recovers the existing advisory instead of sending the model again.
  let downstreamError=null;
  if(recorded&&workWake&&typeof stagePreShiftTarget==='function'){
   try{await stagePreShiftTarget({owner_id:wake.owner_id,event_id:wake.event_id});}
   catch(error){downstreamError=error;}
  }
  // Mixed admission doesn't let a recovered Work receipt borrow GitHub
  // review, fresh-read, or standing schedule authority.
  if(laborCheckpointOnly){
   if(downstreamError)throw downstreamError;
   return advisory;
  }
  if(recorded&&typeof judgeVerifierRecheck==='function'){
   try{await dispatchGovernedVerifierRechecks({delivery:wake,invokeLedger,publish:(notice,options)=>
    queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options)});}
   catch(error){downstreamError=error;}
  }
  if(typeof standingInquiry?.readOriginalParent==='function'){
   try{
    const recovered=await recoverGovernedStandingScheduleParent({delivery:wake,readExact:standingInquiry.readOriginalParent,
     publish:(notice,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,notice,options)});
    if(recorded&&recovered===null&&typeof standingInquiry.produceForOriginalParent==='function')
     await standingInquiry.produceForOriginalParent(wake);
   }catch(error){downstreamError??=error;}
  }
  if(downstreamError)throw downstreamError;
  return advisory;
 },{retry:()=>({afterSeconds:35})});
}
