// OSC intent in the existing release controller and Preview installer.
// No provider choice, release scheduling, new Work, or spend authority here.
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const dpl=/^dpl_[A-Za-z0-9_-]{8,96}$/;
const deny=status=>({status,model_spend_authorized:false,execution_authorized:false});
const safe=r=>r?.model_spend_authorized===false&&r.execution_authorized===false;
const project='txqgqqievsttobujcsli', providerProject='prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8';
const goodRef=r=>uuid.test(r?.request_id??'')&&sha.test(r?.proposal_fingerprint??'');
// The owner Chat surface needs only the owner JWT port; it never gets an
// installer, external verifier, database-admin token, or provider API key.
export function bindStandaloneOscOwnerAction({ownerRpc,origin}={}){
 if(typeof ownerRpc!=='function'||!/^https:\/\/[a-zA-Z0-9.-]+$/.test(origin??''))
   throw Error('OSC_EXISTING_OWNER_SESSION_RPC_REQUIRED');
 return async ({req,session}={})=>{
  const b=req?.body;
  if(!uuid.test(session?.user_id??'')||!session?.access_token||req.method!=='POST'||
   req.headers?.origin!==origin||req.headers?.['sec-fetch-site']==='cross-site'||
   !/^application\/json(?:;|$)/i.test(req.headers?.['content-type']??'')||
   Object.keys(b??{}).sort().join(',')!=='intent,proposal_fingerprint,request_id'||
   !goodRef(b))return deny('OSC_EXACT_OWNER_CHAT_CLICK_REQUIRED');
  const action={OWNER_READ_STANDALONE_OSC_INSTALL:'read',OWNER_APPROVE_STANDALONE_OSC_INSTALL:'approve',
   OWNER_REVOKE_STANDALONE_OSC_INSTALL:'revoke'}[b.intent];
  if(!action)return deny('OSC_EXACT_OWNER_CHAT_CLICK_REQUIRED');
  const r=await ownerRpc(session,'reality_owner_standalone_osc_install_v1',{
   p_action:action,p_request:b.request_id,p_fingerprint:b.proposal_fingerprint});
  return safe(r)&&r.request_id===b.request_id?r:deny('OSC_OWNER_DECISION_UNCONFIRMED');
 };
}
export function bindStandaloneOscReleaseController({ownerRpc,existingInstaller,observeAlias,claim,recheck,
 verify,prepareReasoningReview,origin,env=process.env}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project)return null;
 if(![ownerRpc,existingInstaller,observeAlias,claim,recheck,verify,prepareReasoningReview].every(f=>typeof f==='function')
  ||!/^https:\/\/[a-zA-Z0-9.-]+$/.test(origin??''))throw Error('OSC_EXISTING_RELEASE_PORTS_REQUIRED');
 const ownerAction=bindStandaloneOscOwnerAction({ownerRpc,origin});
 const continueInstall=async (packet,operation='install')=>{
  if(!goodRef(packet)||packet.project!==project||!['install','rollback'].includes(operation)||
    !/^[a-z0-9-]{6,145}[.]vercel[.]app$/.test(packet.alias??''))return deny('OSC_EXACT_INSTALL_SCOPE_REQUIRED');
  const seen=await observeAlias({alias:packet.alias,project,providerProject});
  if(seen?.project!==project||seen.provider_project!==providerProject||seen.preview_only!==true||seen.alias!==packet.alias||!dpl.test(seen.deployment??''))
   return deny('OSC_EXACT_CURRENT_PREVIEW_UNCONFIRMED');
  const r=await claim(packet,operation,seen);
  if(r?.status==='OSC_OBSERVE_ONLY_NO_REPLAY')return deny(r.status);
  if(r?.status!=='OSC_EXACT_SWITCH_CLAIMED_ONCE'||!safe(r)||r.operation!==operation||r.project!==project||r.provider_project!==providerProject||
     r.alias!==packet.alias||r.expected_deployment!==seen.deployment||!uuid.test(r.claim??'')||
     !dpl.test(r.target_deployment??'')||r.target_deployment===r.expected_deployment)
   return deny('OSC_EXACT_INSTALL_CLAIM_UNCONFIRMED');
  if(await recheck(packet.request_id,r.claim,operation)!==true)return deny('OSC_REVOKED_OR_EXPIRED_BEFORE_SWITCH');
  // This port must enforce the precondition at the preview writer, and never
  // use same-authority response as independent verification. Ambiguity is a
  // read-only reconciliation; no claim/writer retries.
  try{
   await existingInstaller({project,providerProject,alias:r.alias,claim:r.claim,operation,
    expectedDeployment:r.expected_deployment,targetDeployment:r.target_deployment,
    passive:true,execution_authorized:false,model_spend_authorized:false});
  }catch{return deny('OSC_INSTALL_OUTCOME_UNCERTAIN_READ_BACK_NO_REPLAY');}
  return deny('OSC_SWITCH_SUBMITTED_AWAITING_INDEPENDENT_READBACK');
 };
 const independentlyObserved=async (request,claimId,proof)=>{
  if(!uuid.test(request??'')||!uuid.test(claimId??''))return deny('OSC_INSTALL_READBACK_UNCONFIRMED');
  const r=await verify(request,claimId,proof);
  if(!safe(r)||r.request_id!==request||!sha.test(r.receipt??''))return deny('OSC_INSTALL_READBACK_UNCONFIRMED');
  if(r.status==='OSC_VERIFIED_INSTALL_PREPARE_SEPARATE_REASONING_REVIEW'&&r.activation_authorized===false){
   const staged=await prepareReasoningReview({request_id:request,verified_install_receipt:r.receipt,idempotency_key:r.receipt,
    execution_authorized:false,model_spend_authorized:false});
   return {...r,reasoning_review_prepared:staged?.status==='OSC_SEPARATE_REASONING_REVIEW_STAGED'&&
    staged.verified_install_receipt===r.receipt&&safe(staged)};
  }
  return r;
 };
 return Object.freeze({ownerAction,continueInstall,independentlyObserved});
}
