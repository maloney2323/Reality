import {REPOSITORY_BASELINE_KIND} from './reality-isolate-repository-baseline-v1.js';
import {EMPLOYEE_SAVE_KIND} from './reality-isolated-employee-save-continuation-v1.js';
import {EMPLOYEE_PUBLICATION_KIND} from './reality-isolated-exact-employee-delivery-v1.js';
import {GITHUB_CAPTURE_KIND} from './reality-isolate-github-discovery-intake-v1.js';
import {randomUUID} from 'node:crypto';
import {EXTERNAL_OUTCOME_TOPIC} from './reality-independent-external-outcome-readback-v1.js';
import {stimulateStandaloneUniverse,dispatchGovernedVerifierRechecks,routeGovernedVerifierRecheck,VERIFIER_RECHECK_WAKE_KIND,routeGovernedStandingCapabilityInquiry,STANDING_INQUIRY_WAKE_KIND,routeGovernedStandingScheduleCommit,STANDING_SCHEDULE_COMMIT_KIND,recoverGovernedStandingScheduleParent} from './reality-governed-auto-trigger-v1.0.js';

export const EXTERNAL_UNIVERSE_EVIDENCE_TOPIC='reality-universe-external-evidence-v1';

// Queue delivery is only stimulation. The private Ledger decides admission,
// lists the exact available options, and validates the result before recording.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readFreshEvidence,judgeVerifierRecheck,standingInquiry,githubEvidenceIntake,repositoryBaselineIntake,draftReview,admitReasoning,publishEmployeeEvidence,employeeSaveContinuation,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function'||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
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
  if(metadata?.topicName===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC&&delivery?.kind===REPOSITORY_BASELINE_KIND){
   if(typeof repositoryBaselineIntake?.capture!=='function')
    return {status:'REPOSITORY_BASELINE_NOT_ADMITTED',execution_authorized:false};
   return repositoryBaselineIntake.capture(delivery);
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
  const invoke=(phase,scope)=>invokeLedger(phase,correction?{...scope,affected_event_id}:scope);
  const advisory=await stimulateStandaloneUniverse({delivery:wake,now,review,admitReasoning,selectEvidence,readFreshEvidence,
   ...(draftReview?{reviewDraft:draftReview.review,claimReconsideration:draftReview.claim,recheckReconsideration:draftReview.current}:{}),
   claimExact:async scope=>{
    const receipt=await invoke('claim',scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    return receipt;
   },
   readExact:request=>invoke('read',request),
   recordExact:({decision,...request})=>invoke('record',{...request,decision_text:JSON.stringify(decision)})});
  // No additional inquiry on an inventory record check or its redelivery.
  if(correction||advisory.record_check_only)return advisory;
  // An independent, already committed parent may need publication recovery
  // even when there is no fresh claim. Never create new work from that denial.
  const recorded=advisory.status==='UNIVERSE_WAKE_DECISION_RECORDED';
  // The independently useful discovery receipt must already be durable.
  // A downstream outage is retried on this same delivery, which now
  // recovers the existing advisory instead of sending the model again.
  let downstreamError=null;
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
