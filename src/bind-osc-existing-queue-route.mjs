// Register at the existing authenticated Universe queue callback. Do not start
// an OSC scheduler, accept general work notices, or change other queue lanes.
import {OSC_APPROVAL_OBSERVATION_KIND} from './bind-osc-approval-observation.mjs';
const topic='reality-universe-external-evidence-v1';
const signedObservation='REALITY_OSC_OBSERVATION_V1';
export const isOscQueueDelivery=d=>[OSC_APPROVAL_OBSERVATION_KIND,signedObservation].includes(d?.kind);
export async function routeOscQueueDelivery({osc,delivery,metadata}={}){
 if(!isOscQueueDelivery(delivery)||metadata?.topicName!==topic||!osc)
  return {status:'OSC_QUEUE_DELIVERY_NOT_ADMITTED',execution_authorized:false,installation_authorized:false};
 const method=delivery.kind===signedObservation?'onGovernedObservation':'onApprovedObservation';
 if(typeof osc[method]!=='function')return {status:'OSC_QUEUE_DELIVERY_NOT_ADMITTED',execution_authorized:false,installation_authorized:false};
 return osc[method](delivery,metadata);
}
