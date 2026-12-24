import {inspectSignalIntegrity} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {projectStandaloneInquiryHorizons} from './reality-universe-cognition-v0.1.js';
import {bindUniverseOscAdvisory} from './bind-universe-osc-advisory.mjs';
import {bindOscExistingOpenAIAdvisory} from './bind-osc-existing-openai-advisory.mjs';

// Optional, default-off adapter for the existing signed non-executing Universe
// worker. Registration must occur in that worker, after its ledger event
// admission. Nothing here invokes a wake, publishes Chat, or opens a shift.
export function bindExistingUniverseOscIsolate({existing,env=process.env,model}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 const {governedTrigger,continuitySpine,permitIssuer,openAIGateway,nativeMeter}=existing??{};
 if([governedTrigger?.readSignedOperationalAdvisoryScope,continuitySpine?.readAuthorizedOperationalProjection,
   continuitySpine?.readExactOperationalAdvisory,continuitySpine?.appendExactOperationalAdvisoryOnce,
   permitIssuer?.readExactReasoningPermit,nativeMeter?.runNativeMeteredResponseOnce].some(x=>typeof x!=='function'))
    throw Error('OSC_SIGNED_CONTINUITY_AND_METER_BINDINGS_REQUIRED');
 const runMeteredOpenAI=bindOscExistingOpenAIAdvisory({gateway:openAIGateway,
  readExactReasoningPermit:x=>permitIssuer.readExactReasoningPermit(x),
  runNativeMeteredResponseOnce:(x,c)=>nativeMeter.runNativeMeteredResponseOnce(x,c)});
 return bindUniverseOscAdvisory({
  readCurrentScope:x=>governedTrigger.readSignedOperationalAdvisoryScope(x),
  readScopedContinuity:x=>continuitySpine.readAuthorizedOperationalProjection(x),
  readExistingDecision:x=>continuitySpine.readExactOperationalAdvisory(x),
  saveAdvisoryOnce:x=>continuitySpine.appendExactOperationalAdvisoryOnce(x),
  inspectSignalIntegrity,projectStandaloneInquiryHorizons,runMeteredOpenAI,model,
  ownerConversation:env.REALITY_UNIVERSE_OSC_CHAT_CONVERSATION_READY==='true'
 });
}
