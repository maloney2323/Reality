// Exact replay-safe RPC selectors; IDs are not approval. The database
// re-reads the signed wake, live lease, original and owner warrant.
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const keys=['p_event_id','p_worker_run_id','p_lease_id'];
export function exactGeneralOriginalDeliveryRpcArgs(value){
 if(!value||Object.getPrototypeOf(value)!==Object.prototype||
    Object.keys(value).length!==keys.length||!keys.every(key=>typeof value[key]==='string'&&UUID.test(value[key])))
  return null;
 return {p_event_id:value.p_event_id,p_worker_run_id:value.p_worker_run_id,p_lease_id:value.p_lease_id};
}
export function parseExactGeneralOriginalDeliveryBody(raw,expectedAction){
 if(typeof raw!=='string'||raw.length>800)return null;
 let body;
 try{body=JSON.parse(raw)}catch{return null;}
 if(!body||Object.keys(body).length!==3||body.version!==2||body.action!==expectedAction)return null;
 return exactGeneralOriginalDeliveryRpcArgs(body.wake);
}
export function exactGeneralOriginalDeliveryBody(action,scope){
 const wake=exactGeneralOriginalDeliveryRpcArgs({p_event_id:scope?.event_id,
  p_worker_run_id:scope?.worker_run_id,p_lease_id:scope?.lease_id});
 return wake?JSON.stringify({version:2,action,wake}):null;
}
