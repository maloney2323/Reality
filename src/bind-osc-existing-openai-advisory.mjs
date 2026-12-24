import {createHash} from 'node:crypto';
const SHA=/^sha256:[a-f0-9]{64}$/;
const digest=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const sort=x=>Array.isArray(x)?x.map(sort):x&&typeof x==='object'?
 Object.fromEntries(Object.keys(x).sort().map(k=>[k,sort(x[k])])):x;

export function bindOscExistingOpenAIAdvisory({gateway,readExactReasoningPermit,runNativeMeteredResponseOnce}={}){
 const nonShift=typeof gateway?.readOnlyOperationalAdvisory==='function';
 if((!nonShift&&typeof gateway?.readOnlyShiftAdvisory!=='function')||
  typeof readExactReasoningPermit!=='function'||typeof runNativeMeteredResponseOnce!=='function')
    throw Error('OSC_EXISTING_GOVERNED_OPENAI_PORT_REQUIRED');
 return async function runMeteredOpenAI({scope,key,request,requestDigest}){
  const p=await readExactReasoningPermit({scope,key,requestDigest});
  if(p?.status!=='EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'||p.approved!==true||
   p.read_only!==true||p.execution_authorized!==false||p.installation_authorized!==false||p.provider!=='OPENAI'||
   p.owner!==scope.owner||p.root!==scope.root||p.worldline!==scope.worldline||p.obligation!==scope.obligation||
   p.head!==scope.head||p.revision!==scope.revision||p.authorityDoc!==scope.authorityDoc||p.ledgerScope!==scope.ledgerScope||
   p.key!==key||p.requestDigest!==requestDigest||!SHA.test(p.permitReceipt??'')||
   p.model!==request.model||!Number.isSafeInteger(p.capCents)||p.capCents<=0||
   !Number.isSafeInteger(p.expiresAt)||p.expiresAt<=Date.now()||
   digest(sort(request))!==requestDigest||request.tool_choice!=='none'||Object.hasOwn(request,'tools')||
   (!nonShift&&(p.shiftScope?.owner_id!==scope.owner||p.shiftScope?.read_only!==true)))
   return {status:'OWNER_REASONING_PERMIT_REQUIRED'};
  // Existing native meter must recheck permit/expiry, reserve exact cost,
  // call at most once, persist provider result, and recover a lost reply.
  // A missing meter or ambiguous debit must never fall back to a second call.
  return runNativeMeteredResponseOnce({scope,key,requestDigest,permit:p,maxOutputTokens:request.max_output_tokens,requestBytes:Buffer.byteLength(JSON.stringify(request),'utf8'),request}, async admitted=>{
   if(admitted?.status!=='EXACT_NATIVE_METER_INVOKE_ONCE'||admitted.key!==key||
     admitted.permitReceipt!==p.permitReceipt||admitted.requestDigest!==requestDigest)
     throw Error('OSC_NATIVE_PROVIDER_RESERVATION_REQUIRED');
   if(nonShift)return gateway.readOnlyOperationalAdvisory({admission:admitted,request});
   return gateway.readOnlyShiftAdvisory({scope:p.shiftScope,request});
  });
 };
}
