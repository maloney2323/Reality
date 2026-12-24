const exactIsolate='https://txqgqqievsttobujcsli.supabase.co';
const phases=new Set(['target','allowance','replay','record']);
export function bindExactWorkLedger({url,publishableKey,getVerifierAccessToken,fetchImpl=fetch,readJson}={}){
 // The public client key identifies the project. The distinct short-lived
 // verifier session is the identity. No service-role fallback.
 if(url!==exactIsolate||!/^sb_publishable_[a-zA-Z0-9_-]{8,}$/.test(publishableKey??'')||
  typeof getVerifierAccessToken!=='function'||typeof fetchImpl!=='function'||typeof readJson!=='function')return null;
 return async(exact,capability,phase,payload={})=>{
  if(!phases.has(phase)||!exact||!/^[a-f0-9]{64}$/.test(capability??''))return null;
  const token=await getVerifierAccessToken();
  if(typeof token!=='string'||!/^eyJ[a-zA-Z0-9_-]*\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+$/.test(token)||token===publishableKey)return null;
  const endpoint=url+'/rest/v1/rpc/reality_exact_work_verifier_ledger_v1';
  const r=await fetchImpl(endpoint,{method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:publishableKey,authorization:'Bearer '+token,'content-type':'application/json'},
   body:JSON.stringify({p_capability:capability,p_owner:exact.owner_id,p_target:exact.target_observation_id,
    p_receipt:exact.target_receipt_sha256,p_phase:phase,p_payload:payload})});
  if(!r?.ok||r.redirected||r.url!==endpoint)throw Error('EXACT_WORK_VERIFIER_LEDGER_UNAVAILABLE');
  return readJson(r,262144);
 };
}

// No login attempt until a hosted queue message selects the Work profile.
export async function acquireExactVerifierSession({url,env,expectedMachineId,fetchImpl=fetch}={}){
 const email=env?.REALITY_WORK_VERIFIER_MACHINE_EMAIL;
 const password=env?.REALITY_WORK_VERIFIER_MACHINE_PASSWORD;
 const apikey=env?.REALITY_WORK_VERIFIER_PUBLIC_KEY;
 if(url!==exactIsolate||!/^sb_publishable_[a-zA-Z0-9_-]{8,}$/.test(apikey??'')||
  !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(expectedMachineId??'')||typeof email!=='string'||typeof password!=='string'||!email||password.length<24)return null;
 const endpoint=url+'/auth/v1/token?grant_type=password';
 const r=await fetchImpl(endpoint,{method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
  headers:{apikey,'content-type':'application/json'},body:JSON.stringify({email,password})});
 if(!r?.ok||r.redirected||r.url!==endpoint)return null;
 const data=await r.json();
 return data?.token_type==='bearer'&&data?.user?.id===expectedMachineId&&data?.user?.role==='authenticated'
  ?data.access_token:null;
}
