// This runs only inside the existing authenticated, same-origin Reality Chat
// owner approval handler. Reading a card never authorizes or sends anything.
// Chat dispatch must route the confirmed human action to approve through its
// existing issuer, NOT this adapter or the signed worker's service role.
const sha=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const forbidden=(r)=>r?.execution_authorized!==false||r?.installation_authorized!==false||
 r?.new_source_access_authorized!==false;
export function bindOscRealityChatApproval({readExactPending,approveWithExistingIssuer,armApprovalObservation,now=Date.now}={}){
 if(typeof readExactPending!=='function'||typeof approveWithExistingIssuer!=='function')
  throw Error('OSC_REALITY_CHAT_OWNER_ISSUER_REQUIRED');
 const validBasis=(r,s,requestId)=>r?.status==='OSC_EXACT_REASONING_REQUEST_CURRENT'&&!forbidden(r)&&
  r.owner===s.userId&&r.channelId===s.channelId&&r.requestId===requestId&&
  ['fingerprint','requestDigest','projectionDigest','head','authorityDoc','deliveryReceipt'].every(k=>sha.test(r[k]??''))&&
  r.effect==='READ_ONLY_OPERATIONAL_ADVISORY'&&r.provider==='OPENAI'&&r.maximumCalls===1&&
  typeof r.model==='string'&&Number.isSafeInteger(r.ownerPolicyMaxCents)&&r.ownerPolicyMaxCents>0&&
  Number.isFinite(Date.parse(r.expiresAt??''))&&Date.parse(r.expiresAt)>now();
 return async ({ownerSession:s,requestId,action='read',fingerprint,capCents}={})=>{
  // The trusted, existing server-side Chat session adapter supplies these
  // assertions. Never use values decoded from a client request body.
  if(s?.authenticated!==true||s?.sameOrigin!==true||!uuid.test(s.userId??'')||
    !uuid.test(s.channelId??'')||!uuid.test(requestId??'')||!['read','approve'].includes(action))return null;
  const scope={owner:s.userId,channelId:s.channelId,requestId};
  const r=await readExactPending(scope);
  if(!validBasis(r,s,requestId))return null;
  if(action==='read')return {title:'Reality · OSC reasoning qualification',requestId,fingerprint:r.fingerprint,
    scope:'One read-only OpenAI reasoning call over the exact reviewed evidence. No new data access, execution or installation.',
    model:r.model,expiresAt:r.expiresAt,maximumCalls:1,ownerPolicyMaxCents:r.ownerPolicyMaxCents,
    selectedCapCents:null,approval_surface:'REALITY_CHAT',approved:false};
  if(s.explicitOwnerAction!==true||fingerprint!==r.fingerprint||
     !Number.isSafeInteger(capCents)||capCents<1||capCents>r.ownerPolicyMaxCents)return null;
  const basis={...scope,fingerprint,capCents,requestDigest:r.requestDigest};
  if(typeof armApprovalObservation==='function'){
   const armed=await armApprovalObservation(basis,r.expiresAt);
   if(armed?.status!=='OSC_APPROVAL_OBSERVATION_ARMED'||forbidden(armed))return null;
  }
  const a=await approveWithExistingIssuer(basis);
  // Issuer must check and record the exact action atomically. Do not return
  // internal permit locators/credentials in the Chat view.
  if(a?.status!=='OSC_OWNER_REASONING_APPROVED'||forbidden(a)||a.owner!==s.userId||
    a.channelId!==s.channelId||a.requestId!==requestId||a.fingerprint!==fingerprint||
    a.requestDigest!==r.requestDigest||a.capCents!==capCents||a.approval_surface!=='REALITY_CHAT'||
    a.effect!==r.effect||a.provider!=='OPENAI'||!sha.test(a.receipt??''))return null;
  return {status:a.status,requestId,capCents,maximumCalls:1,approved:true,
   approval_surface:'REALITY_CHAT',execution_authorized:false,installation_authorized:false};
 };
}
