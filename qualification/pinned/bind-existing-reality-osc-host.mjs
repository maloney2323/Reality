// Registration candidate for the existing isolate host, not a public endpoint.
// No legacy shift handler or Work budget is used. The host supplies separately
// authenticated ports for Trigger intake and the existing Reality Chat issuer.
import {bindOscSignedWorker} from './bind-osc-signed-worker.mjs';
import {bindOscNativeLedger} from './bind-osc-native-ledger.mjs';
import {bindOscTriggerIngress,bindOscChatIssuerPorts} from './bind-osc-trigger-and-chat.mjs';
import {bindOscRealityChatApproval} from './bind-osc-reality-chat-approval.mjs';
import {createRealityGovernedOpenAIGateway} from './reality-governed-openai-gateway-v1.js';
import {bindOscApprovalObservation} from './bind-osc-approval-observation.mjs';
import {bindOscExactOpenAIQuote} from './bind-osc-exact-openai-quote.mjs';
export function bindExistingRealityOscHost({env=process.env,model,apiKey,verifyTriggerDelivery,
 readScopedProjection,callWakeIntake,callPrivateLedger,callChatIssuer,readConfirmedOwnerDecision,publishPendingApproval,
 queue,owner,fetchImpl,now=Date.now}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 if(typeof callWakeIntake!=='function'||callWakeIntake===callPrivateLedger||
  callWakeIntake===callChatIssuer||callChatIssuer===callPrivateLedger)
   throw Error('OSC_DISTINCT_EXISTING_AUTHORITY_PORTS_REQUIRED');
 if(typeof publishPendingApproval!=='function')throw Error('OSC_EXISTING_CHAT_PUBLICATION_REQUIRED');
 const native=bindOscNativeLedger({callPrivateLedger});
 const openAIGateway=createRealityGovernedOpenAIGateway({model,apiKey,fetchImpl,readCurrentOscInvocation:native.readCurrentInvocation});
 const ensureExactQuote=bindOscExactOpenAIQuote({apiKey,fetchImpl,readCurrentPermit:native.readPermit,
  bindIssuerQuote:p=>callPrivateLedger('reality_osc_issuer_bind_exact_quote_v1',{p})});
 const runWorker=bindOscSignedWorker({env,model,native,openAIGateway,publishPendingApproval,ensureExactQuote,now});
 const onGovernedObservation=bindOscTriggerIngress({verifyTriggerDelivery,readScopedProjection,deployment:env.VERCEL_DEPLOYMENT_ID,
  runWorker,now,writeVerifiedWake:({grantId,signedScope,projection})=>
    callWakeIntake('reality_osc_ingest_verified_wake_v1',{grant_id:grantId,s:signedScope,projection_argument:projection})});
 const approvalObservation=bindOscApprovalObservation({queue,owner,deployment:env.VERCEL_DEPLOYMENT_ID,
  readExactOutcome:p=>callWakeIntake('reality_osc_read_exact_approval_observation_v1',{p}),runWorker,now});
 if(!approvalObservation)throw Error('OSC_EXISTING_TRIGGER_APPROVAL_READBACK_REQUIRED');
 const onOwnerChatAction=bindOscRealityChatApproval({...bindOscChatIssuerPorts({callChatIssuer,readConfirmedOwnerDecision}),
  armApprovalObservation:approvalObservation.arm,now});
 return Object.freeze({onGovernedObservation,onOwnerChatAction,runWorker,
  onApprovedObservation:approvalObservation.deliverAuthenticated});
}
