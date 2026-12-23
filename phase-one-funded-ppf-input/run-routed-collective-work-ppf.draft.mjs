import {buildCollectiveWorkInquiryPacket} from '../phase-one-recovery-lineage/build-collective-work-inquiry.mjs';
import {bindWorkBatchMeteredResponsesTransport} from './routed-work-metered-responses-transport.draft.mjs';
import {projectCollectivePacketRouteSidecar} from './collective-packet-route-binding.mjs';

const unverified=(status)=>({status,execution_authorized:false,job_readiness_verified:false});
// Calls the existing PPF review with a new evidence packet, not new reasoning
// rules. The caller provides native exact scope readback, never a queue claim.
export function bindCollectiveWorkPpf({
 readNativeSnapshot,invokeRoutedPermit,inspect,validateDecision,existingPpfReview,apiKey,providerProject=null,fetchImpl=fetch
}={}){
 if([readNativeSnapshot,invokeRoutedPermit,inspect,validateDecision,existingPpfReview].some(f=>typeof f!=='function')||
    typeof apiKey!=='string'||!apiKey.trim())return null;
 return async currentScope=>{
  const snapshot=await readNativeSnapshot(currentScope);
  if(snapshot?.approval_receipt_sha256!==currentScope.approval_receipt_sha256)
   return unverified('COLLECTIVE_SCOPE_NOT_ADMITTED');
  const packet=buildCollectiveWorkInquiryPacket({snapshot,observedAt:snapshot?.observed_at,inspect});
  if(!packet)return unverified('COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
  const meterScope={...currentScope,archive_receipt_sha256:packet.archive_receipt_sha256,snapshot_sha256:packet.snapshot_sha256};
  let route=null;
  const transport=bindWorkBatchMeteredResponsesTransport({
   scope:meterScope,invokePermit:invokeRoutedPermit,apiKey,providerProject,expectedEvidence:packet.evidence,fetchImpl,
   routeBindingProvider:requestBody=>{
    const next=projectCollectivePacketRouteSidecar({scope:meterScope,snapshot,packet,requestBody});
    if(!next||(route&&next.route_sha256!==route.route_sha256))return null;
    route=next;
    return route;
   }
  });
  if(!transport)return unverified('COLLECTIVE_FUNDED_SCOPE_NOT_ADMITTED');
  // The existing workflow may propose lines of inquiry. Never route its prose
  // or index-page citations to a verifier or an execution action.
  const candidate=await existingPpfReview({evidence:packet.evidence,...packet.model_options,
   model:'gpt-5.4-2026-03-05',apiKey,fetchImpl:transport});
  if(!route||!candidate||!Array.isArray(candidate.findings)||Object.hasOwn(candidate,'pre_shift_proposal'))
   return unverified('COLLECTIVE_ADVISORY_NOT_AVAILABLE');
  const advisory=validateDecision(candidate,id=>packet.evidence.some(row=>row.id===id));
  if(!advisory||typeof advisory!=='object'||Array.isArray(advisory)||Object.hasOwn(advisory,'pre_shift_proposal')||
     Object.hasOwn(advisory,'execution_authorized')||Object.hasOwn(advisory,'job_readiness_verified')||
     Buffer.byteLength(JSON.stringify(advisory),'utf8')>24000)
   return unverified('COLLECTIVE_ADVISORY_NOT_AVAILABLE');
  const signal=inspect({message:JSON.stringify(advisory),source:'MODEL_INVESTIGATION',observedAt:snapshot.observed_at});
  if(!signal||signal.execution_authorized!==false||signal.semantic_accuracy_verified!==false)
   return unverified('COLLECTIVE_ADVISORY_HELD');
  return {...unverified('COLLECTIVE_INDEX_ADVISORY_UNVERIFIED'),packet_sha256:packet.packet_sha256,
   snapshot_sha256:packet.snapshot_sha256,request_sha256:route.request_sha256,route_sha256:route.route_sha256,
   advisory,signal_receipt:signal,resolved_originals:0};
 };
}
