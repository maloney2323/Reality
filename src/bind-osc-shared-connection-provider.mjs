// Server-only binding adapter. The read port must receive independently
// attested role-connection evidence, never a request body or env assertion.
const project='txqgqqievsttobujcsli';
const roles=Object.freeze({
 trigger:'reality_osc_trigger_runtime',
 worker:'reality_osc_worker_runtime',
 issuer:'reality_osc_issuer_runtime',
 verifier:'reality_osc_verifier_runtime',
 chat:'REALITY_CHAT_AUTHENTICATED_OWNER'
});
const required={
 trigger:['verifyTriggerDelivery','readScopedProjection','callWakeIntake'],
 worker:['callPrivateLedger','reasoningGateway','ensureExactQuote'],
 issuer:['callChatIssuer'],
 verifier:['readIndependentFinding'],
 chat:['readConfirmedOwnerDecision']
};
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const digest=/^sha256:[0-9a-f]{64}$/;
const deployment=/^dpl_[a-zA-Z0-9]{8,96}$/;
const rev=/^[0-9a-f]{40}$/;
const same=(a,b,keys)=>keys.every(k=>a?.[k]===b?.[k]);
const immutable=['project','deployment','revision','owner','authorityReceipt'];
const laneNames=Object.keys(roles);
const laneFields=['identity','role','connectionReceipt','separatelyAuthenticated','readOnlyProof'];
const rpc={
 callWakeIntake:new Set(['reality_osc_ingest_verified_wake_v1','reality_osc_read_exact_approval_observation_v1']),
 callPrivateLedger:new Set(['reality_osc_exact_advisory_ledger_v1','reality_osc_publish_exact_chat_pointer_v1']),
 callChatIssuer:new Set(['reality_osc_chat_exact_card_v1','reality_osc_chat_confirm_exact_cap_v1',
   'reality_osc_list_exact_chat_pointers_v1','reality_osc_list_current_conversation_v1'])
};
export function bindOscSharedConnectionProvider({revision,readIndependentRuntimeEvidence,openExistingScopedPorts,now=Date.now}={}){
 if(!rev.test(revision??'')||typeof readIndependentRuntimeEvidence!=='function'||typeof openExistingScopedPorts!=='function')
  throw Error('OSC_CURRENT_SCOPED_CONNECTION_READER_REQUIRED');
 return async where=>{
  if(where?.project!==project||!deployment.test(where?.deployment??''))return null;
  const locator=Object.freeze({project,deployment:where.deployment,revision});
  const eligible=e=>same(e,locator,['project','deployment','revision'])&&e?.status==='INDEPENDENT_OSC_CONNECTIONS_CURRENT'&&
   e.previewOnly===true&&e.revoked===false&&digest.test(e.authorityReceipt??'')&&uuid.test(e.owner??'')&&
   Number.isSafeInteger(e.expiresAt)&&e.expiresAt>now()&&e.execution_authorized===false&&e.installation_authorized===false&&
   e.separateProviderApprovalRequired===true&&laneNames.every(k=>{
    const l=e.lanes?.[k];
    return l?.role===roles[k]&&uuid.test(l.identity??'')&&digest.test(l.connectionReceipt??'')&&
      l.separatelyAuthenticated===true&&l.readOnlyProof===true;
   })&&new Set(laneNames.map(k=>e.lanes[k].identity)).size===laneNames.length&&
      new Set(laneNames.map(k=>e.lanes[k].connectionReceipt)).size===laneNames.length;
  const before=await readIndependentRuntimeEvidence(locator);
  if(!eligible(before))return null;
  const snapshot=structuredClone(before);
  const open={};
  for(const k of laneNames.filter(k=>k!=='verifier')){
   // Independent finding credentials are never handed to this worker-facing provider.
   const proof=Object.freeze({...snapshot.lanes[k]});
   const current=await openExistingScopedPorts(Object.freeze({...locator,owner:snapshot.owner,lane:k,proof}));
   if(!same(current,proof,['identity','role','connectionReceipt'])||current?.legacyCredential===true||
      !required[k].every(op=>typeof current?.[op]==='function'))return null;
   open[k]=current;
  }
  if(typeof open.worker.model!=='string'||!open.worker.model)return null;
  const current=async()=>{
   const e=await readIndependentRuntimeEvidence(locator);
   return eligible(e)&&same(e,snapshot,immutable)&&laneNames.every(k=>same(e.lanes[k],snapshot.lanes[k],laneFields));
  };
  if(!await current())return null;
  const wrap=(k,name)=>(...args)=>Promise.resolve().then(async()=>{
   if(rpc[name]&&!rpc[name].has(args[0]))throw Error('OSC_SCOPE_OPERATION_NOT_ALLOWED');
   if(!await current())throw Error('OSC_SCOPED_CONNECTION_NO_LONGER_CURRENT');
   return open[k][name](...args);
  });
  return Object.freeze({status:'CURRENT_INDEPENDENT_OSC_RUNTIME_PORTS',...locator,owner:snapshot.owner,
   model:open.worker.model,distinctAuthorityIdentities:true,execution_authorized:false,installation_authorized:false,
   verifyTriggerDelivery:wrap('trigger','verifyTriggerDelivery'),readScopedProjection:wrap('trigger','readScopedProjection'),
   callWakeIntake:wrap('trigger','callWakeIntake'),callPrivateLedger:wrap('worker','callPrivateLedger'),
   workerGateway:Object.freeze({readOnlyOperationalAdvisory:wrap('worker','reasoningGateway')}),
   ensureExactQuote:wrap('worker','ensureExactQuote'),callChatIssuer:wrap('issuer','callChatIssuer'),
   readConfirmedOwnerDecision:wrap('chat','readConfirmedOwnerDecision')});
 };
}
