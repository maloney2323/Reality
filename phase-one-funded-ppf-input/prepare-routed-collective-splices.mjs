// Pure exact source splices: apply to the separately qualified app sources,
// not to an unrelated version; no deploy or filesystem mutation here.
const exact=(source,anchor,replacement)=>{
 if(typeof source!=='string'||source.split(anchor).length!==2)throw Error('ROUTED_COLLECTIVE_SOURCE_DRIFT');
 return source.replace(anchor,replacement);
};
export function spliceRoutedCollectiveHost(source){
 return exact(source,
  "     readNativeSnapshot:s=>fundedRpc('reality_read_funded_work_collective_snapshot_v1',workLocator(s)),\n"+
  "     invokePermit:p=>fundedRpc('reality_exact_work_batch_model_permit_v1',p)\n    });",
  "     readNativeSnapshot:s=>fundedRpc('reality_read_funded_work_collective_snapshot_v1',workLocator(s)),\n"+
  "     invokeRoutedPermit:p=>fundedRpc('reality_exact_routed_work_collective_permit_v1',p)\n    });");
}
export function spliceRoutedCollectiveTransport(source){
 let s=exact(source,'memberStage=null,fetchImpl=fetch','memberStage=null,routeBindingProvider=null,fetchImpl=fetch');
 s=exact(s," if(memberStage!==null&&!stage)return null;",
  " if((memberStage!==null&&!stage)||(routeBindingProvider!==null&&(stage!==null||typeof routeBindingProvider!=='function')))return null;");
 return exact(s,'  const base={...p,p_request:hash(options.body),p_output:b.max_output_tokens,p_attempt:null,p_input:null,p_response:null};',
`  const requestSha=hash(options.body);
  const sidecar=routeBindingProvider===null?null:routeBindingProvider(options.body);
  if(routeBindingProvider!==null&&(!sidecar||sidecar.request_sha256!==requestSha||sidecar.snapshot_sha256!==scope.snapshot_sha256||
     sidecar.archive_receipt_sha256!==scope.archive_receipt_sha256||sidecar.trial_id!==scope.trial_id||
     sidecar.owner_id!==scope.owner_id||sidecar.deployment_id!==scope.deployment_id))return noSend();
  const base={...p,p_request:requestSha,p_output:b.max_output_tokens,p_attempt:null,p_input:null,p_response:null,
    ...(sidecar===null?{}:{p_sidecar:sidecar})};`);
}
