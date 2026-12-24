// Registration candidate for the existing isolate host, not a public endpoint.
// No legacy shift handler or Work budget is used. The host supplies separately
// authenticated ports for Trigger intake and the existing Reality Chat issuer.
import {bindOscSignedWorker} from './bind-osc-signed-worker.mjs';
import {bindOscNativeLedger} from './bind-osc-native-ledger.mjs';
import {bindOscTriggerIngress,bindOscChatIssuerPorts} from './bind-osc-trigger-and-chat.mjs';
import {bindOscRealityChatApproval} from './bind-osc-reality-chat-approval.mjs';
import {bindOscApprovalObservation} from './bind-osc-approval-observation.mjs';
import {bindOscRealityChatRoute} from './bind-osc-reality-chat-route.mjs';
export function bindExistingRealityOscHost({env=process.env,model,workerGateway,ensureExactQuote,verifyTriggerDelivery,
 readScopedProjection,callWakeIntake,callPrivateLedger,callChatIssuer,readConfirmedOwnerDecision,
 queue,owner,now=Date.now}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 if(typeof callWakeIntake!=='function'||callWakeIntake===callPrivateLedger||
  callWakeIntake===callChatIssuer||callChatIssuer===callPrivateLedger)
   throw Error('OSC_DISTINCT_EXISTING_AUTHORITY_PORTS_REQUIRED');
 const publishPendingApproval=p=>callPrivateLedger('reality_osc_publish_exact_chat_pointer_v1',{p});
 const native=bindOscNativeLedger({callPrivateLedger});
 if(typeof workerGateway?.readOnlyOperationalAdvisory!=='function'||typeof ensureExactQuote!=='function')
   throw Error('OSC_SEPARATELY_BOUND_EXISTING_WORKER_GATEWAY_REQUIRED');
 const runWorker=bindOscSignedWorker({env,model,native,openAIGateway:workerGateway,publishPendingApproval,ensureExactQuote,now});
 const onGovernedObservation=bindOscTriggerIngress({verifyTriggerDelivery,readScopedProjection,deployment:env.VERCEL_DEPLOYMENT_ID,
  runWorker,now,writeVerifiedWake:({grantId,signedScope,projection})=>
    callWakeIntake('reality_osc_ingest_verified_wake_v1',{grant_id:grantId,s:signedScope,projection_argument:projection})});
 const approvalObservation=bindOscApprovalObservation({queue,owner,deployment:env.VERCEL_DEPLOYMENT_ID,
  readExactOutcome:p=>callWakeIntake('reality_osc_read_exact_approval_observation_v1',{p}),runWorker,now});
 if(!approvalObservation)throw Error('OSC_EXISTING_TRIGGER_APPROVAL_READBACK_REQUIRED');
 const onOwnerChatAction=bindOscRealityChatApproval({...bindOscChatIssuerPorts({callChatIssuer,readConfirmedOwnerDecision}),
  armApprovalObservation:approvalObservation.arm,now});
 const routeOwnerChat=bindOscRealityChatRoute({onOwnerChatAction,origin:'https://'+env.VERCEL_URL,
  ...(env.REALITY_UNIVERSE_OSC_CHAT_CONVERSATION_READY==='true'?{
   listExactConversations:({owner,channelId})=>callChatIssuer('reality_osc_list_current_conversation_v1',{p_owner:owner,p_channel:channelId})
  }:{}),
  listExactPending:({owner,channelId})=>callChatIssuer('reality_osc_list_exact_chat_pointers_v1',{p_owner:owner,p_channel:channelId})});
 return Object.freeze({onGovernedObservation,onOwnerChatAction,routeOwnerChat,runWorker,
  onApprovedObservation:approvalObservation.deliverAuthenticated});
}
