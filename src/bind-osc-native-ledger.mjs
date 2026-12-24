// Isolate-internal calls only. No generic table, role or URL is exposed to
// Universe, Chat, the model, or the signed wake's external sender.
const calls={
 readSignedWake:'scope',readProjection:'projection',readAdvisory:'read_advisory',
 appendAdvisoryIfCurrent:'append_advisory',stageReasoningRequestIfCurrent:'prepare_reasoning',
 readPermit:'read_permit',reserveIfCurrent:'reserve',recordResponseIfCurrent:'record_response',
 readCurrentInvocation:'check_invocation',
};
export function bindOscNativeLedger({callPrivateLedger}={}){
 if(typeof callPrivateLedger!=='function')throw Error('OSC_ISOLATE_PRIVATE_LEDGER_TRANSPORT_REQUIRED');
 return Object.freeze(Object.fromEntries(Object.entries(calls).map(([method,phase])=>[method,
  payload=>callPrivateLedger('reality_osc_exact_advisory_ledger_v1',{p_phase:phase,p:phase==='check_invocation'?{...payload,...payload.binding}:payload})
 ])));
}
