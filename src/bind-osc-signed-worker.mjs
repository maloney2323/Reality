// Run behind the existing Governed Auto Trigger's authenticated server callback.
// The callback supplies ONLY an event locator. The authoritative Ledger resolves
// the registered signed wake, current issuer grant, and scoped projection.
import {createHash} from 'node:crypto';
import {bindExistingUniverseOscIsolate} from './bind-existing-universe-osc-isolate.mjs';
const hash=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const deployment=/^dpl_[a-zA-Z0-9]{8,96}$/;
const tidy=x=>Array.isArray(x)?x.map(tidy):x&&typeof x==='object'?
 Object.fromEntries(Object.keys(x).sort().map(k=>[k,tidy(x[k])])):x;
export const oscDigest=x=>'sha256:'+createHash('sha256').update(JSON.stringify(tidy(x))).digest('hex');
const safe=status=>({status,execution_authorized:false,installation_authorized:false,original_job_completed:false});
const scopeFields=['owner','root','worldline','obligation','head','revision','authorityDoc','ledgerScope','wake','observedAt'];
export const oscIdentity=s=>Object.fromEntries(scopeFields.map(k=>[k,s[k]]));
const equalScope=(a,b)=>a&&b&&scopeFields.every(k=>a[k]===b[k]);
const traceOK=(a,b)=>a?.schema==='reality-signal-integrity-receipt-v1'&&
 b?.schema===a.schema&&a.source==='OPERATIONAL_CONTINUITY_READBACK'&&b.source==='MODEL_INVESTIGATION'&&
 a.parent_packet_id===null&&b.parent_packet_id===a.packet_id&&
 a.semantic_accuracy_verified===false&&b.semantic_accuracy_verified===false&&
 a.execution_authorized===false&&b.execution_authorized===false;
export function bindOscSignedWorker({native,openAIGateway,publishPendingApproval,ensureExactQuote,env=process.env,model,now=Date.now}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 const dep=env.VERCEL_DEPLOYMENT_ID;
 if(typeof openAIGateway?.readOnlyOperationalAdvisory!=='function'||!deployment.test(dep??'')||!['readSignedWake','readProjection','readAdvisory','appendAdvisoryIfCurrent',
  'stageReasoningRequestIfCurrent','readPermit','reserveIfCurrent','recordResponseIfCurrent'].every(k=>typeof native?.[k]==='function'))
  throw Error('OSC_EXACT_NATIVE_WORKER_BINDINGS_REQUIRED');
 async function handler(locator){
  if(!locator||Object.keys(locator).length!==2||!uuid.test(locator.eventId??'')||!uuid.test(locator.deliveryNonce??''))
   return safe('OSC_EXACT_DELIVERY_LOCATOR_REQUIRED');
  const loc=Object.freeze({eventId:locator.eventId,deliveryNonce:locator.deliveryNonce,deployment:dep});
  let pinned=null, pending=null;
  const current=async()=>{
   const r=await native.readSignedWake(loc);
   if(r?.status!=='CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE'||r.eventId!==loc.eventId||
     r.deliveryNonce!==loc.deliveryNonce||r.deployment!==loc.deployment||r.verified_signed_delivery!==true||
     r.effect!=='READ_ONLY_OPERATIONAL_ADVISORY'||r.current!==true||r.scope_verified!==true||
     r.read_only!==true||r.execution_authorized!==false||r.installation_authorized!==false||
     (r.obligationOpen!==true&&r.subjectKind!=='SYSTEM_SCOPE')||!hash.test(r.projectionDigest??'')||
     !hash.test(r.deliveryReceipt??'')||!uuid.test(r.channelId??'')||
     r.wake!==loc.eventId||!Number.isFinite(Date.parse(r.expiresAt??''))||Date.parse(r.expiresAt)<=now())return null;
   if(pinned&&(!equalScope(pinned,r)||['projectionDigest','deliveryReceipt','channelId','expiresAt','subjectKind'].some(k=>pinned[k]!==r[k])))return null;
   pinned??=Object.freeze({...r}); return pinned;
  };
  const scopeLocator=s=>({loc,scope:oscIdentity(s),projectionDigest:s.projectionDigest,deliveryReceipt:s.deliveryReceipt});
  const bind=s=>scopeLocator(s);
  const expected=(x,r)=>r?.key===x.key&&r.head===x.scope.head&&r.obligation===x.scope.obligation&&
     r.projectionDigest===x.scope.projectionDigest&&hash.test(r.receipt??'');
  const permitFor=x=>({...bind(x.scope),key:x.key,requestDigest:x.requestDigest,model});
  const run=bindExistingUniverseOscIsolate({env,model,existing:{
    governedTrigger:{readSignedOperationalAdvisoryScope:current},
    continuitySpine:{
      readAuthorizedOperationalProjection:async s=>{
       const p=await native.readProjection(bind(s));
       return p&&oscDigest(p)===s.projectionDigest?p:null;
      },
      readExactOperationalAdvisory:async x=>{
       const r=await native.readAdvisory({...bind(x.scope),key:x.key});
       return r===null?null:expected(x,r)?r:{status:'UNVERIFIED_SAVED_ADVISORY'};
      },
      appendExactOperationalAdvisoryOnce:async x=>{
       if(!traceOK(x.first,x.final)||x.first.raw_content_digest!==x.input||x.final.raw_content_digest!==x.output||
          oscDigest(JSON.stringify(tidy(x.advisory)))!==x.output||x.obligationRemainsOpen!==true)return null;
       const exact=Object.freeze({...bind(x.scope),key:x.key});
       try{
        await native.appendAdvisoryIfCurrent({...exact,input:x.input,output:x.output,
         first:x.first,final:x.final,advisory:x.advisory,responseId:x.response_id,originalRemainsOpen:true});
       }catch{
        // The write may have committed. Recover with an exact read, never by
        // writing again or trusting an exception as evidence of failure.
       }
       if(!await current())return null;
       const r=await native.readAdvisory(exact);
       return expected(x,r)&&r.input===x.input&&r.output===x.output&&
        r.durable===true&&r.original_job_completed===false&&r.independently_verified===false&&
        r.execution_authorized===false&&traceOK(r.first,r.final)&&
        oscDigest(r.first)===oscDigest(x.first)&&oscDigest(r.final)===oscDigest(x.final)&&
        oscDigest(r.advisory)===oscDigest(x.advisory)&&await current()?r:null;
      }
    },
    permitIssuer:{readExactReasoningPermit:async x=>{
      const p=await native.readPermit(permitFor(x));
      if(p?.status==='EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT'&&
        p.approval_surface==='REALITY_CHAT'&&p.channelId===x.scope.channelId&&
        p.projectionDigest===x.scope.projectionDigest&&p.deliveryReceipt===x.scope.deliveryReceipt&&p.deployment===dep)
        return p;
      // Store the exact pending decision basis. This neither issues a permit
      // nor sends a chat message, and the cap is selected by the owner.
      const staged=await native.stageReasoningRequestIfCurrent({...permitFor(x),channelId:x.scope.channelId,
       effect:'READ_ONLY_OPERATIONAL_ADVISORY',provider:'OPENAI'});
      if(staged?.status==='OSC_EXACT_REQUEST_STAGED_NOT_APPROVED'&&staged.owner===x.scope.owner&&
        staged.channelId===x.scope.channelId&&staged.requestDigest===x.requestDigest&&
        staged.effect==='READ_ONLY_OPERATIONAL_ADVISORY'&&staged.execution_authorized===false&&
        staged.installation_authorized===false&&staged.new_source_access_authorized===false&&
        uuid.test(staged.requestId??'')&&hash.test(staged.fingerprint??'')&&
        Date.parse(staged.expiresAt??'')===Date.parse(x.scope.expiresAt))pending=staged;
      return null;
    }},
    openAIGateway,nativeMeter:{runNativeMeteredResponseOnce:async (x,call)=>{
      const base={...permitFor(x),permitReceipt:x.permit.permitReceipt};
      if(typeof ensureExactQuote==='function'&&!await ensureExactQuote({request:x.request,permit:x.permit,base}))
       return {status:'OSC_METER_HOLD'};
      const r=await native.reserveIfCurrent({...base,maxOutputTokens:x.maxOutputTokens,requestBytes:x.requestBytes});
      if(r?.key!==x.key||r.requestDigest!==x.requestDigest||r.permitReceipt!==base.permitReceipt)
        return {status:'OSC_METER_HOLD'};
      if(r.status==='OSC_NATIVE_RESPONSE_RECOVERED')return r.response;
      if(r.status!=='EXACT_NATIVE_METER_INVOKE_ONCE'||!uuid.test(r.invocationId??''))return {status:'OSC_METER_HOLD'};
      const result=await call(r);
      if(result?.status!=='UNTRUSTED_ADVISORY_ONLY')return result;
      const stored=await native.recordResponseIfCurrent({...base,invocationId:r.invocationId,response:result});
      return stored?.status==='OSC_NATIVE_RESPONSE_RECORDED'&&stored.invocationId===r.invocationId?
        result:{status:'OSC_METER_HOLD'};
    }}
  }});
  const result=await run(loc);
  if(typeof publishPendingApproval==='function'&&result?.status==='OSC_OPENAI_REASONING_APPROVAL_REQUIRED'){
   if(!pending||!await current())return safe('OSC_PENDING_CHAT_APPROVAL_NOT_CURRENT');
   // Server-only publication through existing Reality Chat. Only the exact
   // request locator is sent, never its evidence, budget permit or model input.
   const pointer={owner:pending.owner,channelId:pending.channelId,requestId:pending.requestId,
    fingerprint:pending.fingerprint,kind:'OSC_EXACT_REASONING_APPROVAL'};
   const posted=await publishPendingApproval(Object.freeze({...pointer}));
   if(posted?.status!=='OSC_EXACT_CHAT_APPROVAL_POSTED_OR_RECOVERED'||
      !['owner','channelId','requestId','fingerprint','kind'].every(k=>pointer[k]===posted[k])||
      !hash.test(posted.receipt??'')||posted.execution_authorized!==false||posted.installation_authorized!==false||
      posted.new_source_access_authorized!==false)throw Error('OSC_CHAT_APPROVAL_PUBLICATION_UNCONFIRMED');
  }
  return result;
 }
 return handler;
}
