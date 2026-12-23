const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const deployment=/^dpl_[a-zA-Z0-9]{8,96}$/;
const provider=/^provider:reality-independent-work-review:[a-f0-9]{64}$/;
const topic='reality-universe-independent-outcome-v1';
const hold=reason=>({status:'WAITING_FOR_SEPARATE_SOURCE',reason,execution_authorized:false,independently_verified:false});
const exactKeys=['owner_id','original_event_id','target_observation_id','target_receipt_sha256'];
const scopes=['owner_id','target_observation_id','target_receipt_sha256'];
const auth=/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const endpoint=region=>'https://'+region+'.vercel-queue.com/api/v3/topic/'+topic;

// Pin creative/discovery and verification to different deployments. profile
// and verifiedTransport originate in private deployment configuration and
// the existing authenticated no-data challenge, never an inquiry notice.
export function bindExactWorkVerifierDispatch({
 profile,verifiedTransport,invokeIssuer,getVercelOidcToken,fetchImpl=fetch,now=Date.now
}={}){
 if(profile?.environment!=='preview'||!/^[a-z]{3}[1-9][0-9]?$/.test(profile.region??'')||
    !deployment.test(profile.work_deployment_id??'')||!deployment.test(profile.verifier_deployment_id??'')||
    profile.work_deployment_id===profile.verifier_deployment_id||!provider.test(profile.source_ref??'')||
    !uuid.test(profile.owner_id??'')||typeof getVercelOidcToken!=='function'||typeof invokeIssuer!=='function'||
    typeof fetchImpl!=='function'||typeof now!=='function')return null;
 const proof=verifiedTransport;
 if(proof?.status!=='EXACT_WORK_INDEPENDENT_REVIEW_TRANSPORT_VERIFIED'||
    !['owner_id','source_ref','work_deployment_id','verifier_deployment_id','inventory_sha256','manifest_sha256']
    .every(k=>proof[k]===profile[k])||
    ![proof.inventory_sha256,proof.manifest_sha256,proof.probe_receipt_sha256,profile.readiness_sha256]
    .every(v=>sha.test(v??''))||
    proof.business_record_read!==false||proof.verification_authorized!==false||proof.execution_authorized!==false||
    !Number.isInteger(proof.probed_at_unix)||!Number.isFinite(Date.parse(profile.expires_at)))return null;
 const fixed=Object.freeze({...profile,probe_receipt_sha256:proof.probe_receipt_sha256,checked:proof.probed_at_unix*1000});
 const end=Date.parse(fixed.expires_at);
 const current=()=>fixed.checked<=now()+5000&&now()-fixed.checked<=1200000&&now()<end;
 if(!current())return null;
 return async request=>{
  if(!request||Object.keys(request).length!==exactKeys.length||!exactKeys.every(k=>Object.hasOwn(request,k))||
     request.owner_id!==fixed.owner_id||!uuid.test(request.original_event_id??'')||!uuid.test(request.target_observation_id??'')||
     request.original_event_id===request.target_observation_id||!sha.test(request.target_receipt_sha256??'')||!current())return hold('EXACT_SCOPE_UNAVAILABLE');
  const {owner_id,original_event_id,target_observation_id,target_receipt_sha256}=request;
  const notice={owner_id,target_observation_id,target_receipt_sha256};
  const ready=await invokeIssuer({p_owner:owner_id,p_original:original_event_id,p_target:target_observation_id,p_target_receipt:target_receipt_sha256});
  if(ready?.status!=='EXACT_WORK_VERIFIER_SCOPE_RECORDED'||!scopes.every(k=>ready[k]===notice[k])||
     ready.source_ref!==fixed.source_ref||ready.readiness_sha256!==fixed.readiness_sha256||
     ready.probe_receipt_sha256!==fixed.probe_receipt_sha256||!uuid.test(ready.source_grant_id??'')||
     ready.read_only!==true||ready.execution_authorized!==false||ready.independently_qualified!==false||
     !(Date.parse(ready.expires_at)>now())||!current())return hold('EXACT_SOURCE_NOT_AUTHORIZED');
  const token=await getVercelOidcToken();
  if(typeof token!=='string'||token.length>16000||!auth.test(token)||!current()||!(Date.parse(ready.expires_at)>now()))
   return hold('VERIFIER_QUEUE_IDENTITY_UNAVAILABLE');
  const ret=await fetchImpl(endpoint(fixed.region),{method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5500),
   headers:{authorization:'Bearer '+token,'content-type':'application/json',
    'Vqs-Deployment-Id':fixed.verifier_deployment_id,
    'Vqs-Idempotency-Key':'work-independent-review:'+target_observation_id+':'+target_receipt_sha256},
   body:JSON.stringify(notice)});
  if(ret?.status!==201||ret.redirected||ret.url!==endpoint(fixed.region))
   throw Error('EXACT_WORK_VERIFIER_QUEUE_NOT_ACCEPTED');
  if(!ret.body?.getReader||!/^application\/json(?:;|$)/i.test(ret.headers?.get('content-type')??''))
   throw Error('EXACT_WORK_VERIFIER_QUEUE_RECEIPT_UNCONFIRMED');
  const rd=ret.body.getReader(), decoder=new TextDecoder('utf-8',{fatal:true});
  let parsed, raw='', length=0;
  try{
   for(;;){
    const {done,value}=await rd.read();
    if(done)break;
    if((length+=value.byteLength)>4096)throw Error('receipt exceeds bound');
    raw+=decoder.decode(value,{stream:true});
   }
   parsed=JSON.parse(raw+decoder.decode());
  }catch{throw Error('EXACT_WORK_VERIFIER_QUEUE_RECEIPT_UNCONFIRMED')}
  finally{await rd.cancel().catch(()=>{});}
  if(!/^msg_[A-Za-z0-9_-]{4,180}$/.test(parsed?.messageId??''))
   throw Error('EXACT_WORK_VERIFIER_QUEUE_RECEIPT_UNCONFIRMED');
  return {status:'EXACT_INDEPENDENT_WORK_REVIEW_ENQUEUED',...notice,
   verification_received:false,execution_authorized:false,independently_verified:false};
 };
}
