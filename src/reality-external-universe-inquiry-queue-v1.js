import {stimulateStandaloneUniverse} from './reality-governed-auto-trigger-v1.0.js';

export const EXTERNAL_UNIVERSE_EVIDENCE_TOPIC='reality-universe-external-evidence-v1';

// Queue delivery is only stimulation. The private Ledger decides admission,
// lists the exact available options, and validates the result before recording.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readFreshEvidence,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function'||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
  if(metadata?.topicName!==EXTERNAL_UNIVERSE_EVIDENCE_TOPIC||!['EXTERNAL_BUSINESS_OBSERVATION','VERIFIED_VERDICT_CORRECTION'].includes(delivery?.kind))
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  const correction=delivery.kind==='VERIFIED_VERDICT_CORRECTION';
  const {affected_event_id,...identity}=delivery;
  if((!correction&&affected_event_id!==undefined)||(correction&&affected_event_id!==undefined&&
   !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(affected_event_id)))
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  const invoke=(phase,request)=>invokeLedger(phase,affected_event_id===undefined?request:{...request,affected_event_id});
  return stimulateStandaloneUniverse({delivery:identity,now,review,selectEvidence,readFreshEvidence,
   claimExact:async scope=>{
    const receipt=await invoke('claim',scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    return receipt;
   },
   readExact:request=>invoke('read',request),
   recordExact:({decision,...request})=>invoke('record',{...request,decision_text:JSON.stringify(decision)})});
 },{retry:()=>({afterSeconds:35})});
}

