import {bindExactApprovedWorkArchiveWake} from './exact-approved-work-archive.mjs';
import {bindBenchmarkWorkArchiveRead} from './request-exact-benchmark-work-archive.mjs';
import {bindApprovedWorkHistoricalReceipts} from './bind-approved-work-historical-receipts.mjs';

const source='https://txqgqqievsttobujcsli.supabase.co';
const readRpc='reality_read_exact_work_archive_dispatch_v1';
const stageRpc='reality_stage_exact_work_archive_response_v1';
const dispatchRpc='reality_prepare_exact_work_archive_dispatch_v1';
const noEffect=x=>x?.execution_authorized===false&&x.provider_fresh_read_authorized===false&&
 x.model_spend_authorized===false&&x.shift_authorized===false;
const params=x=>({p_owner:x.owner_id,p_inventory:x.inventory_sha256,p_deployment:x.deployment_id,
 p_approval:x.approval_receipt_sha256});

// Called only through the existing Work queue. The queue can never pass an
// arbitrary URL, historical receipt ID, source-read permission or workload.
export function bindVerifiedWorkArchiveQueue({
 env=process.env,owner,db,fetchImpl=fetch,now=Date.now
}={}){
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
    env.REALITY_ISOLATE_SIGNED_WORK_BATCH_QUEUE!=='1'||env.REALITY_ISOLATE_EXACT_ARCHIVE_HANDOFF!=='1'||
    db?.url!==source||db?.project!=='txqgqqievsttobujcsli'||db.strictSecrets!==true||!db.secretKey)return null;
 const invoke=async(name,body)=>{
  if(![readRpc,stageRpc,dispatchRpc].includes(name))throw Error('EXACT_ARCHIVE_RPC_NOT_ADMITTED');
  const response=await fetchImpl(source+'/rest/v1/rpc/'+name,{method:'POST',cache:'no-store',redirect:'error',
   signal:AbortSignal.timeout(name===dispatchRpc?12000:6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify(body)});
  if(!response?.ok)throw Error('EXACT_ARCHIVE_NATIVE_HANDOFF_UNAVAILABLE');
  const raw=await response.text();
  if(Buffer.byteLength(raw,'utf8')>16384)throw Error('EXACT_ARCHIVE_RECEIPT_OVERSIZED');
  const result=JSON.parse(raw);
  if(result!==null&&(!noEffect(result)||Object.hasOwn(result,'members')||Object.hasOwn(result,'payload')))
   throw Error('EXACT_ARCHIVE_NATIVE_RECEIPT_INVALID');
  return result;
 };
 const prepareArchive=bindBenchmarkWorkArchiveRead({
  db,preview:env.VERCEL_DEPLOYMENT_ID,now,fetchImpl,publishableKey:env.REALITY_ISOLATE_ARCHIVE_SOURCE_PUBLISHABLE_KEY,
  nativeStage:(name,body)=>invoke(name,body)
 });
 const prepareHistorical=bindApprovedWorkHistoricalReceipts({db,now,fetchImpl,publishableKey:env.REALITY_ISOLATE_ARCHIVE_SOURCE_PUBLISHABLE_KEY});
 if(!prepareArchive||!prepareHistorical)return null;
 return bindExactApprovedWorkArchiveWake({owner,preview:env.VERCEL_DEPLOYMENT_ID,prepareArchive,now,
  readCurrentDispatchState:scope=>invoke(readRpc,params(scope)),
  prepareSignedDispatch:async scope=>{
   await prepareHistorical(scope);
   return invoke(dispatchRpc,{...params(scope),p_archive_receipt:scope.archive_receipt_sha256,
    p_manifest:scope.manifest_sha256});
  }
 });
}
