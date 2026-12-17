import {stimulateStandaloneUniverse} from './reality-governed-auto-trigger-v1.0.js';

export const EXTERNAL_UNIVERSE_EVIDENCE_TOPIC='reality-universe-external-evidence-v1';
const receiptHash=/^sha256:[a-f0-9]{64}$/;

// Queue delivery is only stimulation. The private Ledger decides admission,
// lists the exact available options, and validates the result before recording.
export function bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,selectEvidence,readFreshEvidence,now=Date.now}={}){
 if(typeof queue?.handleNodeCallback!=='function'||typeof invokeLedger!=='function'||
    (readFreshEvidence!==undefined&&typeof readFreshEvidence!=='function'))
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
   readExact:async request=>{
    const result=await invokeLedger('read',request);
    if(result?.status!=='UNIVERSE_FRESH_READ_REQUIRED')return result;
    if(!readFreshEvidence||result.claim_id!==request.claim_id||result.owner_id!==request.owner_id||
       result.event_id!==request.event_id||result.source_ref!==request.source_ref||
       result.evidence_receipt_sha256!==request.evidence_receipt_sha256)return null;
    const hash=await readFreshEvidence(request);
    if(!receiptHash.test(hash??''))return null;
    // Only return the authoritative receipt reread from Ledger, not provider
    // data or a receipt attested only by the injected source adapter.
    const saved=await invokeLedger('read',request);
    return saved?.selected_observation?.observation_receipt_sha256===hash?saved:null;
   },
   recordExact:({decision,...request})=>invokeLedger('record',{...request,decision_text:JSON.stringify(decision)})});
 },{retry:()=>({afterSeconds:35})});
}
