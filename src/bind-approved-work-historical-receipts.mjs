const source='https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_work_verifier_receipt_v1';
const isolate='https://txqgqqievsttobujcsli.supabase.co';
const sha=/^sha256:[0-9a-f]{64}$/;
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const receiptSafe=x=>x?.job_readiness_verified===false&&x.execution_authorized===false&&
 x.replay_authorized===false&&sha.test(x.source_receipt_sha256??'')&&
 ['EXACT_HISTORICAL_RECEIPT_RECORDED','HISTORICAL_RECEIPT_HOLD'].includes(x.status);
const fields=['p_phase','p_owner','p_inventory','p_deployment','p_manifest','p_key_id','p_approval',
 'p_nonce','p_expires','p_member','p_original','p_receipt','p_mac'];
async function parsed(r){
 if(!r?.ok||!r.body||!/^application\/json(?:;|$)/i.test(r.headers?.get('content-type')??''))
  throw Error('SIGNED_HISTORICAL_RECEIPT_CONNECTION_UNAVAILABLE');
 const reader=r.body.getReader();const decoder=new TextDecoder('utf-8',{fatal:true});
 let raw='',n=0;
 try{
  while(true){
   const {done,value}=await reader.read();if(done)break;
   n+=value.byteLength;if(n>16384)throw Error('SIGNED_HISTORICAL_RECEIPT_RESPONSE_TOO_LARGE');
   raw+=decoder.decode(value,{stream:true});
  }
  return JSON.parse(raw+decoder.decode());
 } finally{await reader.cancel().catch(()=>{});}
}
export function bindApprovedWorkHistoricalReceipts({db,publishableKey,fetchImpl=fetch,now=Date.now}={}){
 if(db?.strictSecrets!==true||db.project!=='txqgqqievsttobujcsli'||db.url!==isolate||!db.secretKey||
 !/^sb_publishable_[a-zA-Z0-9_-]{10,180}$/.test(publishableKey??''))return null;
 const call=(url,headers,body)=>fetchImpl(url,{method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(7500),
  headers:{...headers,'content-type':'application/json'},body:JSON.stringify(body)}).then(parsed);
 const rpc=(name,body)=>call(isolate+'/rest/v1/rpc/'+name,{apikey:db.secretKey,authorization:'Bearer '+db.secretKey},body);
 return async locator=>{
  const p={p_owner:locator.owner_id,p_inventory:locator.inventory_sha256,p_deployment:locator.deployment_id,p_approval:locator.approval_receipt_sha256};
  const list=await rpc('reality_read_exact_work_historical_members_v1',p);
  if(list?.status!=='HISTORICAL_MEMBER_SCOPES_CURRENT'||list.execution_authorized!==false||
   list.replay_authorized!==false||list.archive_receipt_sha256!==locator.archive_receipt_sha256||
   list.owner_id!==p.p_owner||list.inventory_sha256!==p.p_inventory||
   list.deployment_id!==p.p_deployment||list.approval_receipt_sha256!==p.p_approval||
   !Array.isArray(list.members)||list.members.length>128||new Set(list.members).size!==list.members.length||
   !list.members.every(m=>sha.test(m)))throw Error('HISTORICAL_MEMBER_SCOPE_UNCONFIRMED');
  // Preserve historical results before active dispatch, but never replay their
  // work. Each native exchange records a supported historical receipt or HOLD.
  for(let i=0;i<list.members.length;i+=8)await Promise.all(list.members.slice(i,i+8).map(async member=>{
   const base={...p,p_member:member};
   const mint=await rpc('reality_exact_work_historical_receipt_worker_v1',{
    ...base,p_action:'mint',p_response:null
   });
   if(receiptSafe(mint))return;
   const a=mint?.rpc_args;
   if(mint?.status!=='EXACT_HISTORICAL_RECEIPT_REQUEST_READY'||mint.endpoint!==source||!a||
    Object.keys(a).length!==fields.length||!fields.every(k=>Object.hasOwn(a,k))||
    Object.keys(base).some(key=>a[key]!==base[key])||a.p_phase!=='resolve'||a.p_original!==null||a.p_receipt!==null||
    a.p_manifest!==locator.manifest_sha256||!uuid.test(a.p_nonce??'')||!uuid.test(a.p_key_id??'')||
    !/^[a-f0-9]{64}$/.test(a.p_mac??'')||!Number.isSafeInteger(a.p_expires)||
    a.p_expires<=Math.floor(now()/1000)||a.p_expires>Math.floor(now()/1000)+45)
    throw Error('NATIVE_HISTORICAL_RECEIPT_SCOPE_UNCONFIRMED');
   const signedReply=await call(source,{apikey:publishableKey},a);
   const recorded=await rpc('reality_exact_work_historical_receipt_worker_v1',{
    ...base,p_action:'accept',p_response:signedReply
   });
   if(!receiptSafe(recorded))throw Error('SIGNED_HISTORICAL_RECEIPT_NOT_RECORDED');
  }));
  return {historical_member_count:list.members.length,execution_authorized:false};
 };
}
