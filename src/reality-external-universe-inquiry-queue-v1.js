import {randomUUID} from 'node:crypto';
import {stimulateStandaloneUniverse,routeGovernedStandingCapabilityInquiry,STANDING_INQUIRY_WAKE_KIND,routeGovernedStandingScheduleCommit,STANDING_SCHEDULE_COMMIT_KIND} from './reality-governed-auto-trigger-v1.0.js';

export const EXTERNAL_UNIVERSE_EVIDENCE_TOPIC='reality-universe-external-evidence-v1';

// Queue delivery is only stimulation. The private Ledger decides admission,
// lists the exact available options, and validates the result before recording.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readFreshEvidence,standingInquiry,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function'||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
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
  const correction=delivery?.kind==='VERIFIED_VERDICT_CORRECTION';
  const {affected_event_id,...wake}=delivery??{};
  if(metadata?.topicName!==EXTERNAL_UNIVERSE_EVIDENCE_TOPIC||
     (!correction&&delivery?.kind!=='EXTERNAL_BUSINESS_OBSERVATION')||
     (correction&&!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(affected_event_id??''))||
     (!correction&&Object.hasOwn(delivery,'affected_event_id')))
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  const invoke=(phase,scope)=>invokeLedger(phase,correction?{...scope,affected_event_id}:scope);
  return stimulateStandaloneUniverse({delivery:wake,now,review,selectEvidence,readFreshEvidence,
   claimExact:async scope=>{
    const receipt=await invoke('claim',scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    return receipt;
   },
   readExact:request=>invoke('read',request),
   recordExact:({decision,...request})=>invoke('record',{...request,decision_text:JSON.stringify(decision)})});
 },{retry:()=>({afterSeconds:35})});
}
