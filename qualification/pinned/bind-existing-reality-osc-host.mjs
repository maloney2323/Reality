// Registration candidate for the existing isolate host, not a public endpoint.
// No legacy shift handler or Work budget is used. The host supplies separately
// authenticated ports for Trigger intake and the existing Reality Chat issuer.
import {bindOscSignedWorker} from './bind-osc-signed-worker.mjs';
import {bindOscNativeLedger} from './bind-osc-native-ledger.mjs';
import {bindOscTriggerIngress,bindOscChatIssuerPorts} from './bind-osc-trigger-and-chat.mjs';
import {bindOscRealityChatApproval} from './bind-osc-reality-chat-approval.mjs';
import {createRealityGovernedOpenAIGateway} from './reality-governed-openai-gateway-with-osc.js';
export function bindExistingRealityOscHost({env=process.env,model,apiKey,verifyTriggerDelivery,
 readScopedProjection,callWakeIntake,callPrivateLedger,callChatIssuer,readConfirmedOwnerDecision,
 fetchImpl,now=Date.now}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 if(typeof callWakeIntake!=='function'||callWakeIntake===callPrivateLedger||
  callWakeIntake===callChatIssuer||callChatIssuer===callPrivateLedger)
   throw Error('OSC_DISTINCT_EXISTING_AUTHORITY_PORTS_REQUIRED');
 const native=bindOscNativeLedger({callPrivateLedger});
 const openAIGateway=createRealityGovernedOpenAIGateway({model,apiKey,fetchImpl,readCurrentOscInvocation:native.readCurrentInvocation});
 const runWorker=bindOscSignedWorker({env,model,native,openAIGateway,now});
 const onGovernedObservation=bindOscTriggerIngress({verifyTriggerDelivery,readScopedProjection,deployment:env.VERCEL_DEPLOYMENT_ID,
  runWorker,now,writeVerifiedWake:({grantId,signedScope,projection})=>
    callWakeIntake('reality_osc_ingest_verified_wake_v1',{grant_id:grantId,s:signedScope,projection_argument:projection})});
 const onOwnerChatAction=bindOscRealityChatApproval({...bindOscChatIssuerPorts({callChatIssuer,readConfirmedOwnerDecision}),now});
 return Object.freeze({onGovernedObservation,onOwnerChatAction,runWorker});
}
