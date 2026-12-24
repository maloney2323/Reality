// Existing Reality Chat supplies the already verified session. This port is
// not the one-time external bootstrap and cannot publish or run a release.
import {bindStandaloneOscOwnerAction} from './bind-standalone-osc-release-controller.mjs';

const isolate='txqgqqievsttobujcsli';
const endpoint='https://'+isolate+'.supabase.co';
const failure=http=>({http,body:{ok:false,installation_authorized:false,
  model_spend_authorized:false,execution_authorized:false}});
export async function handleOscOwnerInstallChat({req,session,env=process.env,fetchImpl=fetch}={}){
 const hostname=env.VERCEL_URL;
 if(env.VERCEL_ENV!=='preview'||env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||
    env.REALITY_OSC_STANDALONE_OWNER_ROUTE!=='true'||
    !/^[a-z0-9-]+\.vercel\.app$/.test(hostname??'')||
    req?.query?.osc_install!=='1'||Object.keys(req.query).length!==1||
    session?.config?.url!==endpoint||typeof session.config.key!=='string'||
    typeof session.access_token!=='string'||session.access_token.length<20)return failure(404);
 const origin='https://'+hostname;
 try{
  const decision=await bindStandaloneOscOwnerAction({origin,
   ownerRpc:async (verified,operation,args)=>{
    if(operation!=='reality_owner_standalone_osc_install_v1'||verified!==session)return null;
    const r=await fetchImpl(endpoint+'/rest/v1/rpc/'+operation,{
     method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
     headers:{apikey:verified.config.key,authorization:'Bearer '+verified.access_token,
       'content-type':'application/json'},body:JSON.stringify(args)
    });
    return r.ok?await r.json():null;
   }
  })({req,session});
  if(!['OSC_PASSIVE_INSTALL_READY_FOR_OWNER','OSC_PASSIVE_INSTALL_APPROVED','OSC_INSTALL_REVOKED'].includes(decision?.status))
   return failure(409);
  return {http:200,body:{ok:true,...decision}};
 }catch{return failure(503);}
}
