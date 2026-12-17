import {readExactCalendarEvidence} from './reality-calendar-evidence-feed-v1.js';
import {stimulateStandaloneUniverse} from './reality-governed-auto-trigger-v1.0.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-calendar-evidence-queue-binding-v1.js';

// This only connects the queue to the already shared reasoning path. The
// Ledger grants at most its existing evidence-only budget, and records only
// an advisory. No assignments, objectives or CEO participation are needed.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readScopedProviderAccess,fetchImpl=fetch,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function')
  throw Error('EXTERNAL_UNIVERSE_QUEUE_NOT_CONFIGURED');
 return queue.handleNodeCallback(async(delivery,metadata)=>{
  if(metadata?.topicName!==EXTERNAL_UNIVERSE_EVIDENCE_TOPIC||delivery?.kind!=='EXTERNAL_BUSINESS_OBSERVATION')
   return {status:'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED',execution_authorized:false};
  return stimulateStandaloneUniverse({delivery,now,review,selectEvidence,
   claimExact:async scope=>{
    const receipt=await invokeLedger('claim',typeof readScopedProviderAccess==='function'?
     {...scope,fresh_calendar_available:true}:scope);
    if(receipt?.status==='UNIVERSE_EXTERNAL_INQUIRY_BUSY')throw Error(receipt.status);
    return receipt;
   },
   readExact:async request=>{
    const result=await invokeLedger('read',request);
    if(result?.status!=='UNIVERSE_FRESH_READ_REQUIRED')return result;
    if(typeof readScopedProviderAccess!=='function'||request.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||
       result.claim_id!==request.claim_id||result.owner_id!==request.owner_id||result.event_id!==request.event_id)return null;
    const {kind,...selected}=request;
    const exact=(phase,op)=>invokeLedger(phase,{...op,kind});
    const receipt=await readExactCalendarEvidence({request:selected,now,fetchImpl,
     claimRead:op=>exact('fresh_reserve',op),recheckClaim:op=>exact('fresh_current',op),
     readAccess:async op=>{
      const privateLocator=await exact('fresh_access',op);
      if(privateLocator?.status!=='CALENDAR_EXACT_PRIVATE_LOCATOR'||
        !Object.keys(op).every(k=>op[k]===privateLocator[k]))return null;
      return readScopedProviderAccess(op,privateLocator.provider_event_id);
     },commitRead:op=>exact('fresh_commit',op)});
    if(receipt.status!=='CALENDAR_EXACT_READ_RECORDED')return null;
    const saved=await invokeLedger('read',request);
    return saved?.selected_observation?.observation_receipt_sha256===receipt.observation_receipt_sha256?saved:null;
   },
   recordExact:({decision,...request})=>invokeLedger('record',{...request,decision_text:JSON.stringify(decision)})});
 },{retry:()=>({afterSeconds:35})});
}
