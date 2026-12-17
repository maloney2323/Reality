import {stimulateStandaloneUniverse} from './reality-governed-auto-trigger-v1.0.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-calendar-evidence-queue-binding-v1.js';

// This only connects the queue to the already shared reasoning path. The
// Ledger grants at most its existing evidence-only budget, and records only
// an advisory. No assignments, objectives or CEO participation are needed.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function')
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
  if(metadata?.topicName!==EXTERNAL_UNIVERSE_EVIDENCE_TOPIC||delivery?.kind!=='EXTERNAL_BUSINESS_OBSERVATION')
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  return stimulateStandaloneUniverse({delivery,now,review,selectEvidence,
   claimExact:async scope=>{
    const receipt=await invokeLedger('claim',scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    return receipt;
   },
   readExact:request=>invokeLedger('read',request),
   recordExact:({decision,...request})=>invokeLedger('record',{...request,decision_text:JSON.stringify(decision)})});
 },{retry:()=>({afterSeconds:35})});
}
