// Bind only inside the existing authenticated owner Chat handler, after its
// session and origin checks. The browser can never provide the trusted owner.
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const digest=/^sha256:[a-f0-9]{64}$/;
const failure=(http)=>({http,body:{ok:false}});
const validCard=c=>c?.approval_surface==='REALITY_CHAT'&&c.approved===false&&c.maximumCalls===1&&
 uuid.test(c.requestId??'')&&digest.test(c.fingerprint??'')&&Number.isInteger(c.ownerPolicyMaxCents)&&c.ownerPolicyMaxCents>0;
export function bindOscRealityChatRoute({onOwnerChatAction,listExactPending,listExactConversations,origin}={}){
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
   const lookup={owner:authenticatedOwner,channelId:conversation};
   const [approvalRows,advisoryRows]=await Promise.allSettled([
    Promise.resolve().then(()=>listExactPending(lookup)),
    Promise.resolve().then(()=>typeof listExactConversations==='function'?listExactConversations(lookup):[])
   ]);
   const refs=approvalRows.status==='fulfilled'?approvalRows.value:null;
   const validRefs=Array.isArray(refs)&&refs.length<=8&&refs.every(x=>uuid.test(x??''));
   if(!validRefs&&typeof listExactConversations!=='function')return failure(503);
   const exactCards=validRefs?await Promise.allSettled(refs.map(read)):[];
   const cards=exactCards.filter(x=>x.status==='fulfilled').map(x=>x.value).filter(validCard).map(c=>({
    requestId:c.requestId,fingerprint:c.fingerprint,title:c.title,scope:c.scope,
    maximum_spend_cents:Math.min(100,c.ownerPolicyMaxCents),expiresAt:c.expiresAt,maximum_calls:1,
    execution_authorized:false,installation_authorized:false,new_source_access_authorized:false}));
   // Reading the existing conversation never runs Universe or spends credits.
   const rows=advisoryRows.status==='fulfilled'?advisoryRows.value:[];
   const conversations=Array.isArray(rows)&&rows.length<=8?rows.filter(x=>
    x?.kind==='OSC_GOVERNED_ADVISORY'&&x.channel_id===conversation&&x.owner_id===authenticatedOwner&&
    digest.test(x.receipt??'')&&typeof x.message==='string'&&x.message.trim()&&x.message.length<=2600&&
    typeof x.why_contact_now==='string'&&x.why_contact_now.length<=700&&
    Array.isArray(x.evidence)&&x.evidence.length>0&&x.evidence.length<=30&&
    x.evidence.every(id=>typeof id==='string'&&id.length<=512)&&
    x.independently_verified===false&&x.execution_authorized===false&&x.installation_authorized===false
   ).map(({owner_id,...r})=>r):[];
   return {http:200,body:{ok:true,cards,conversations}};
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
