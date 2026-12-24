import {bindExactIndependentWorkReview} from './bind-exact-independent-work-review.mjs';
import {bindExactWorkVerifierNativeWakePorts} from './bind-exact-work-verifier-wake-ports.mjs';

const endpoint='/api/reality/universe-independent-outcome-queue?mode=work-wake';
const ingressHost=/^[a-z0-9][a-z0-9-]{0,120}\.vercel\.app$/;
const limit=8192;

// Existing Vercel protection still applies. No auth bypass, admin or verifier
// credentials cross environments. Failure to reach the receiver leaves a retry
// receipt and never counts as verifier admission or independent evidence.
export function bindExactWorkVerifierSender({owner,env=process.env,invokeNative,fetchImpl=fetch,now=Date.now}={}){
 let route;
 try{route=JSON.parse(env.REALITY_ISOLATE_WORK_VERIFIER_WAKE_ROUTE??'null');}catch{return null;}
 if(!route||route.owner!==owner||!ingressHost.test(route.receiver_host??'')||
  typeof invokeNative!=='function'||typeof fetchImpl!=='function')return null;
 const routing={owner:route.owner,sender:route.sender,recipient:route.recipient,policy:route.policy,
  noticeKey:env.REALITY_ISOLATE_WORK_VERIFIER_WAKE_NOTICE_KEY};
 const ports=bindExactWorkVerifierNativeWakePorts({routing,invokeNative,env});
 if(!ports)return null;
 const sendSigned=async payload=>{
  const r=await fetchImpl('https://'+route.receiver_host+endpoint,{
   method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5000),
   headers:{'content-type':'application/json'},body:JSON.stringify(payload)});
  if(!r?.ok||!r.body?.getReader)return null;
  const reader=r.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});
  let count=0,json='';
  try{
   for(;;){const {done,value}=await reader.read();if(done)break;
    count+=value.byteLength;
    if(count>limit){await reader.cancel();return null;}
    json+=decoder.decode(value,{stream:true});
   }
   return JSON.parse(json+decoder.decode());
  }finally{reader.releaseLock();}
 };
 return bindExactIndependentWorkReview({...ports,sourceRef:route.source_ref,routing,sendSigned,now,
  invokeIssuer:p=>invokeNative('reality_request_exact_work_verifier_scope_v1',p)});
}
