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
export function bindOscSignedWorker({native,openAIGateway,env=process.env,model,now=Date.now}={}){
 if(env.VERCEL_ENV!=='preview'||env.REALITY_UNIVERSE_OSC_ADVISORY_READY!=='true')return null;
 const dep=env.VERCEL_DEPLOYMENT_ID;
 if(typeof openAIGateway?.readOnlyOperationalAdvisory!=='function'||!deployment.test(dep??'')||!['readSignedWake','readProjection','readAdvisory','appendAdvisoryIfCurrent',
  'stageReasoningRequestIfCurrent','readPermit','reserveIfCurrent','recordResponseIfCurrent'].every(k=>typeof native?.[k]==='function'))
  throw Error('OSC_EXACT_NATIVE_WORKER_BINDINGS_REQUIRED');
 async function handler(locator){
  if(!locator||Object.keys(locator).length!==2||!uuid.test(locator.eventId??'')||!uuid.test(locator.deliveryNonce??''))
   return safe('OSC_EXACT_DELIVERY_LOCATOR_REQUIRED');
  const loc=Object.freeze({eventId:locator.eventId,deliveryNonce:locator.deliveryNonce,deployment:dep});
  let pinned=null;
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
       await native.appendAdvisoryIfCurrent({...bind(x.scope),key:x.key,input:x.input,output:x.output,
        first:x.first,final:x.final,advisory:x.advisory,responseId:x.response_id,originalRemainsOpen:true});
       // Read after the transaction; a successful write response alone is not proof.
       const r=await native.readAdvisory({...bind(x.scope),key:x.key});
       return expected(x,r)&&r.input===x.input&&r.output===x.output&&oscDigest(r.advisory)===oscDigest(x.advisory)?r:null;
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
      await native.stageReasoningRequestIfCurrent({...permitFor(x),channelId:x.scope.channelId,
       effect:'READ_ONLY_OPERATIONAL_ADVISORY',provider:'OPENAI'});
      return null;
    }},
    openAIGateway,nativeMeter:{runNativeMeteredResponseOnce:async (x,call)=>{
      const base={...permitFor(x),permitReceipt:x.permit.permitReceipt};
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
  return run(loc);
 }
 return handler;
}
