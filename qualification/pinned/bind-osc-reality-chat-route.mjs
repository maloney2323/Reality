// Bind only inside the existing authenticated owner Chat handler, after its
// session and origin checks. The browser can never provide the trusted owner.
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const digest=/^sha256:[a-f0-9]{64}$/;
const failure=(http)=>({http,body:{ok:false}});
const validCard=c=>c?.approval_surface==='REALITY_CHAT'&&c.approved===false&&c.maximumCalls===1&&
 uuid.test(c.requestId??'')&&digest.test(c.fingerprint??'')&&Number.isInteger(c.ownerPolicyMaxCents)&&c.ownerPolicyMaxCents>0;
export function bindOscRealityChatRoute({onOwnerChatAction,listExactPending,origin}={}){
 if(typeof onOwnerChatAction!=='function'||typeof listExactPending!=='function'||!/^https:\/\/[A-Za-z0-9.-]+$/.test(origin??''))
  throw Error('OSC_EXISTING_TRUSTED_CHAT_ROUTE_REQUIRED');
 return async ({request:r,authenticatedOwner}={})=>{
  const conversation=r?.query?.conversation_id;
  if(!uuid.test(authenticatedOwner??'')||!uuid.test(conversation??'')||
     r.query.osc_reasoning!=='1'||Object.keys(r.query).sort().join(',')!=='conversation_id,osc_reasoning'||
     r.headers?.['sec-fetch-site']==='cross-site')return failure(404);
  const session={authenticated:true,sameOrigin:true,userId:authenticatedOwner,channelId:conversation};
  const read=(requestId)=>onOwnerChatAction({ownerSession:session,requestId,action:'read'});
  if(r.method==='GET'){
   const refs=await listExactPending({owner:authenticatedOwner,channelId:conversation});
   if(!Array.isArray(refs)||refs.length>8||refs.some(x=>!uuid.test(x??'')))return failure(503);
   const cards=(await Promise.all(refs.map(read))).filter(validCard).map(c=>({
    requestId:c.requestId,fingerprint:c.fingerprint,title:c.title,scope:c.scope,
    maximum_spend_cents:Math.min(100,c.ownerPolicyMaxCents),expiresAt:c.expiresAt,maximum_calls:1,
    execution_authorized:false,installation_authorized:false,new_source_access_authorized:false}));
   return {http:200,body:{ok:true,cards}};
  }
  const b=r.body;
  if(r.method!=='POST'||r.headers?.origin!==origin||
     !/^application\/json(?:;|$)/i.test(r.headers?.['content-type']??'')||
     Object.keys(b??{}).sort().join(',')!=='action,cap_cents,fingerprint,request_id'||
     b.action!=='approve'||!uuid.test(b.request_id??'')||!digest.test(b.fingerprint??''))return failure(404);
  const refs=await listExactPending({owner:authenticatedOwner,channelId:conversation});
  if(!Array.isArray(refs)||!refs.includes(b.request_id))return failure(409);
  const card=await read(b.request_id);
  if(!validCard(card)||card.fingerprint!==b.fingerprint||b.cap_cents!==Math.min(100,card.ownerPolicyMaxCents))return failure(409);
  const decision=await onOwnerChatAction({ownerSession:{...session,explicitOwnerAction:true},requestId:b.request_id,
   fingerprint:b.fingerprint,capCents:b.cap_cents,action:'approve'});
  if(decision?.approved!==true||decision.requestId!==b.request_id||
     decision.capCents!==b.cap_cents||decision.execution_authorized!==false||decision.installation_authorized!==false)
   return failure(409);
  return {http:200,body:{ok:true,decision}};
 };
}
