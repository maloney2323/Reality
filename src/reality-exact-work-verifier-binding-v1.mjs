import {createHmac} from 'node:crypto';
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const seedHex=/^[a-f0-9]{64}$/;
const src=/^provider:reality-independent-work-review:[a-f0-9]{64}$/;
const keys=['owner_id','target_observation_id','target_receipt_sha256'];
const provider='reality-independent-work-review';
const shape=o=>o&&Object.keys(o).length===3&&keys.every(k=>Object.hasOwn(o,k));
const until=s=>Date.parse(s);

export function bindWorkVerifierExactScope({profile,invokeAllowance,now=Date.now}={}){
 const end=until(profile?.expires_at);
 let url;
 try{url=new URL(profile?.proof_url);}catch{return null;}
 if(!uuid.test(profile.owner??'')||!sha.test(profile.readiness_sha256??'')||!seedHex.test(profile.seed??'')
 || !src.test(profile.source_ref??'')||!Number.isFinite(end)||end<=now()||
 url.protocol!=='https:'||url.username||url.password||url.hash||
 typeof profile.access_token!=='string'||!/^[\x21-\x7e]{1,4096}$/.test(profile.access_token)||
 typeof invokeAllowance!=='function')return null;
 const trusted={owner:profile.owner,readiness:profile.readiness_sha256,seed:profile.seed,source:profile.source_ref,
  endpoint:url.href,token:profile.access_token};
 return async notice=>{
  if(!shape(notice)||notice.owner_id!==trusted.owner||!uuid.test(notice.target_observation_id??'')||
  !sha.test(notice.target_receipt_sha256??'')||end<=now())return null;
  const exact={...notice};
  const attestation=createHmac('sha256',Buffer.from(trusted.seed,'hex')).update([
   'reality-work-verifier-capability-v1',exact.owner_id,exact.target_observation_id,
   exact.target_receipt_sha256,trusted.readiness
  ].join('\n'),'utf8').digest('hex');
  // Adapter injected by the independently configured host. Only the existing
  // target/allowance RPC is allowed here, never a provider URL from the notice.
  const a=await invokeAllowance(Object.freeze(exact),attestation);
  const at=until(a?.expires_at);
  if(a?.status!=='CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE'||
   !keys.every(k=>a[k]===exact[k])||!uuid.test(a.source_grant_id??'')||!sha.test(a.target_claim_sha256??'')||
   a.source_system!==provider||a.source_ref!==trusted.source||a.read_only!==true||
   a.source_read_authorized!==true||a.execution_authorized!==false||
   !Number.isFinite(at)||at<=now()||at>end)return null;
  // Internal result for the existing bindExactTarget, not a Chat response or
  // queue notice. Existing native reader rechecks allowance/authority before
  // I/O and after proof read. Do not log or return it from an HTTP endpoint.
  return Object.freeze({owner:trusted.owner,target:exact.target_observation_id,receipt:exact.target_receipt_sha256,
   allowance:a.source_grant_id,source_system:provider,source_ref:trusted.source,attestation,
   proof_url:trusted.endpoint,access_token:trusted.token,expires_at:a.expires_at});
 };
}
