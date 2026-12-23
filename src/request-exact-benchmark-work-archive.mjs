const benchmark='https://hvkfreoagbrphwghjajw.supabase.co';
const isolate='https://txqgqqievsttobujcsli.supabase.co';
const sourcePath='/rest/v1/rpc/reality_work_archive_export_v1';
const mintRpc='reality_mint_exact_work_archive_export_request_v1';
const receiveRpc='reality_stage_exact_work_archive_response_v1';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const deployment=/^dpl_[a-zA-Z0-9]{8,96}$/;
const hex=/^[0-9a-f]{64}$/;
const fields=['owner_id','inventory_sha256','deployment_id','approval_receipt_sha256'];
const requestFields=['p_phase','p_owner','p_inventory','p_deployment','p_manifest','p_key_id','p_approval','p_nonce','p_expires','p_mac'];
const unavailable=code=>Object.assign(Error(code),{code});
async function boundedJson(response,maximum){
 if(!response?.ok||!response.body||!/^application\/json(?:;|$)/i.test(response.headers?.get('content-type')??''))
  throw unavailable('WORK_ARCHIVE_TRANSPORT_UNAVAILABLE');
 const reader=response.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});
 let length=0,body='';
 try{
  for(;;){
   const {value,done}=await reader.read();
   if(done)break;
   length+=value.byteLength;
   if(length>maximum)throw unavailable('WORK_ARCHIVE_RESPONSE_OVERSIZED');
   body+=decoder.decode(value,{stream:true});
  }
  return JSON.parse(body+decoder.decode());
 }finally{await reader.cancel().catch(()=>{});}
}
// The app relay gets no source DB secret. Native isolate mints authorization
// only from a current exact owner consent and verifies the donor response.
// No endpoint or token from the queue, model, or donor body is ever used.
export function bindBenchmarkWorkArchiveRead({
 db,preview,publishableKey,nativeStage,fetchImpl=fetch,now=Date.now
}={}){
 if(db?.url!==isolate||db.project!=='txqgqqievsttobujcsli'||db.strictSecrets!==true||!db.secretKey||
    !deployment.test(preview??'')||!/^sb_publishable_[A-Za-z0-9_-]{10,180}$/.test(publishableKey??'')||
    typeof nativeStage!=='function')return null;
 const rpc=async(name,body)=>boundedJson(await fetchImpl(db.url+'/rest/v1/rpc/'+name,{
  method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(6500),
  headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
  body:JSON.stringify(body)
 }),524288);
 return async locator=>{
  if(!locator||Object.keys(locator).length!==4||!fields.every(key=>Object.hasOwn(locator,key))||
     !uuid.test(locator.owner_id??'')||locator.deployment_id!==preview||
     !sha.test(locator.inventory_sha256??'')||!sha.test(locator.approval_receipt_sha256??''))return null;
  const p={p_owner:locator.owner_id,p_inventory:locator.inventory_sha256,
   p_deployment:preview,p_approval:locator.approval_receipt_sha256};
  const permit=await rpc(mintRpc,p);
  const args=permit?.rpc_args;
  const lifetime=args?.p_expires-Math.floor(now()/1000);
  if(permit?.status!=='EXACT_WORK_ARCHIVE_EXPORT_REQUEST_READY'||
     permit.endpoint!==benchmark+sourcePath||!args||typeof args!=='object'||Array.isArray(args)||
     Object.keys(args).length!==requestFields.length||!requestFields.every(k=>Object.hasOwn(args,k))||
     args.p_phase!=='export'||Object.keys(p).some(k=>args[k]!==p[k])||
     !sha.test(args.p_manifest??'')||!hex.test(args.p_mac??'')||!uuid.test(args.p_nonce??'')||
     !uuid.test(args.p_key_id??'')||!Number.isSafeInteger(args.p_expires)||lifetime<1||lifetime>45)return null;
  const donor=await boundedJson(await fetchImpl(benchmark+sourcePath,{
   method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(7500),
   headers:{apikey:publishableKey,'content-type':'application/json'},
   body:JSON.stringify(args)
  }),524288);
  if(!donor||typeof donor!=='object'||Array.isArray(donor))return null;
  // Atomically stage only in the native writer. Verification and commit must
  // be in that same transaction, so an app-side read is not authorization.
  return nativeStage(receiveRpc,{...p,p_response:donor});
 };
}
