// Only the exact owner-approved Responses request reaches token counting.
// This reuses the same OpenAI token-count endpoint as the existing Work meter,
// but never takes Work authority or a Work budget.
import {oscDigest} from './bind-osc-signed-worker.mjs';
const model='gpt-5.4-2026-03-05';
const rate='openai-gpt54-standard-short-regional-ceiling-v1';
const maxInput=250000;
const bindings=['requestId','requestDigest','permitReceipt','capCents','key','model','fingerprint'];
const good=(p,x)=>p?.status==='EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'&&
 p.approved===true&&p.approval_surface==='REALITY_CHAT'&&p.execution_authorized===false&&p.installation_authorized===false&&
 bindings.every(k=>Object.hasOwn(p,k)&&p[k]===x[k])&&p.expiresAt>Date.now();
export function bindOscExactOpenAIQuote({apiKey,readCurrentPermit,bindIssuerQuote,fetchImpl=fetch}={}){
 if(typeof apiKey!=='string'||!apiKey.trim()||typeof readCurrentPermit!=='function'||typeof bindIssuerQuote!=='function')
  throw Error('OSC_SCOPED_OPENAI_QUOTE_PORT_REQUIRED');
 return async ({request,permit,base}={})=>{
  if(!request||request.model!==model||permit?.model!==model||request.store!==false||request.tool_choice!=='none'||
     Object.keys(request).sort().join(',')!=='input,max_output_tokens,model,store,text,tool_choice'||
     !Array.isArray(request.input)||request.input.length!==2||
     request.input[0]?.role!=='system'||request.input[1]?.role!=='user'||
     !request.input.every(x=>Object.keys(x).sort().join(',')==='content,role'&&typeof x.content==='string')||
     request.text?.format?.name!=='osc_advisory'||request.text.format.strict!==true||request.text.format.type!=='json_schema'||
     !Number.isSafeInteger(request.max_output_tokens)||request.max_output_tokens<1||request.max_output_tokens>1200||
     Buffer.byteLength(JSON.stringify(request),'utf8')>14000||
     base?.requestDigest!==oscDigest(request)||permit.requestDigest!==base.requestDigest||
     base.key!==permit.key||base.permitReceipt!==permit.permitReceipt)return false;
  const before=await readCurrentPermit(base);
  if(!good(before,permit))return false;
  if(before.verified_quote)return before.verified_quote.priceBasis===rate&&
   before.verified_quote.requestDigest===base.requestDigest&&before.verified_quote.permitReceipt===base.permitReceipt;
  const {model:m,input,text,tool_choice}=request;
  let out;
  try{
   const r=await fetchImpl('https://api.openai.com/v1/responses/input_tokens',{
    method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(15000),
    headers:{authorization:'Bearer '+apiKey,'content-type':'application/json'},
    body:JSON.stringify({model:m,input,text,tool_choice})});
   if(!r?.ok||!/^application\/json(?:;|$)/i.test(r.headers?.get('content-type')??'')||!r.body)return false;
   const rd=r.body.getReader();const d=new TextDecoder('utf-8',{fatal:true});let bytes=0,s='';
   try{while(true){const {done,value}=await rd.read();if(done)break;
     if((bytes+=value.byteLength)>8192)return false;
     s+=d.decode(value,{stream:true});
    }out=JSON.parse(s+d.decode());}finally{await rd.cancel().catch(()=>{});}
  }catch{return false;}
  if(out?.object!=='response.input_tokens'||!Number.isSafeInteger(out.input_tokens)||
     out.input_tokens<1||out.input_tokens>maxInput)return false;
  // USD per million converts directly to micro-USD per token. Count
  // all input at uncached price, the full output limit, and 10% headroom.
  const cost=Math.ceil((25*out.input_tokens+150*request.max_output_tokens)*11/100);
  if(cost>permit.capCents*10000||!good(await readCurrentPermit(base),permit))return false;
  const quote={requestId:permit.requestId,requestDigest:permit.requestDigest,model,permitReceipt:permit.permitReceipt,
   priceBasis:rate,inputTokens:out.input_tokens,maxOutputTokens:request.max_output_tokens,
   reserved_microusd:cost,authority_current:true};
  return await bindIssuerQuote({...quote,quoteReceipt:oscDigest(quote)})===true;
 };
}
