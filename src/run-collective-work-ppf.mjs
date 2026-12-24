import {buildCollectiveWorkInquiryPacket,readCollectiveWorkContext} from './build-collective-work-inquiry.mjs';
import {createRawSignalPacket} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {bindWorkBatchMeteredResponsesTransport} from './work-metered-responses-transport.mjs';

const unverified=(status)=>({status,execution_authorized:false,job_readiness_verified:false});
// Calls the existing PPF review with a new evidence packet, not new reasoning
// rules. The caller provides native exact scope readback, never a queue claim.
export function bindCollectiveWorkPpf({
 readNativeSnapshot,invokePermit,requireContext=false,inspect,validateDecision,existingPpfReview,apiKey,providerProject=null,fetchImpl=fetch
}={}){
 if([readNativeSnapshot,invokePermit,inspect,validateDecision,existingPpfReview].some(f=>typeof f!=='function')||
    typeof requireContext!=='boolean'||typeof apiKey!=='string'||!apiKey.trim())return null;
 return async currentScope=>{
  const snapshot=await readNativeSnapshot(currentScope);
  if(snapshot?.approval_receipt_sha256!==currentScope.approval_receipt_sha256)
   return unverified('COLLECTIVE_SCOPE_NOT_ADMITTED');
  const useContext=requireContext||snapshot.ppf_context!=null;
  const packet=buildCollectiveWorkInquiryPacket({snapshot,observedAt:snapshot?.observed_at,inspect,
   scope:useContext?currentScope:null});
  if(!packet)return unverified('COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
  const transport=bindWorkBatchMeteredResponsesTransport({
   scope:{...currentScope,archive_receipt_sha256:packet.archive_receipt_sha256,snapshot_sha256:packet.snapshot_sha256},
   invokePermit:useContext?p=>invokePermit({...p,p_ppf_context_sha256:packet.ppf_context_sha256}):invokePermit,apiKey,providerProject,expectedEvidence:packet.evidence,fetchImpl
  });
  if(!transport)return unverified('COLLECTIVE_FUNDED_SCOPE_NOT_ADMITTED');
  // The existing workflow may propose lines of inquiry. Never route its prose
  // or index-page citations to a verifier or an execution action.
  const candidate=await existingPpfReview({evidence:packet.evidence,...packet.model_options,
   model:'gpt-5.4-2026-03-05',apiKey,fetchImpl:transport});
  if(!candidate||!Array.isArray(candidate.findings)||Object.hasOwn(candidate,'pre_shift_proposal'))
   return unverified('COLLECTIVE_ADVISORY_NOT_AVAILABLE');
  const advisory=validateDecision(candidate,id=>packet.evidence.some(row=>row.id===id));
  if(!advisory||typeof advisory!=='object'||Array.isArray(advisory)||Object.hasOwn(advisory,'pre_shift_proposal')||
     Object.hasOwn(advisory,'execution_authorized')||Object.hasOwn(advisory,'job_readiness_verified')||
     Buffer.byteLength(JSON.stringify(advisory),'utf8')>24000)
   return unverified('COLLECTIVE_ADVISORY_NOT_AVAILABLE');
  const output={message:JSON.stringify(advisory),source:'MODEL_INVESTIGATION',observedAt:snapshot.observed_at};
  const original=createRawSignalPacket(output);
  const signal=inspect(output);
  if(!signal||signal.execution_authorized!==false||signal.semantic_accuracy_verified!==false||
    signal.raw_content_digest!==original.raw_content_digest||signal.packet_id!==original.packet_id||
    !/^tr:[a-f0-9]{32}$/.test(signal.transformation_receipt_id??''))
   return unverified('COLLECTIVE_ADVISORY_HELD');
  // Never return a proposal based on a grant that changed after generation.
  if(useContext){
   const refreshed=await readNativeSnapshot(currentScope);
   const context=readCollectiveWorkContext(refreshed,currentScope,refreshed?.observed_at);
   if(!context||context.digest!==packet.ppf_context_sha256||
      refreshed.snapshot_sha256!==packet.snapshot_sha256)
    return unverified('COLLECTIVE_PPF_CONTEXT_CHANGED');
  }
  return {...unverified('COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'),packet_sha256:packet.packet_sha256,
   ...(useContext?{ppf_context_sha256:packet.ppf_context_sha256}:{}),
   snapshot_sha256:packet.snapshot_sha256,advisory,signal_receipt:signal,resolved_originals:0};
 };
}
