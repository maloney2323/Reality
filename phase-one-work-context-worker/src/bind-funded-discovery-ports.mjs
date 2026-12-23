const hash=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const github=/^https:\/\/github\.com\/maloney2323\/Reality\/(issues|pull)\/[1-9][0-9]{0,8}$/;
const exact=(v,d)=>['owner_id','event_id','source_ref','evidence_receipt_sha256'].every(k=>v?.[k]===d?.[k]);
const restricted=(v)=>v?.execution_authorized===false&&v.read_only===true&&
 v.external_actions_authorized===false&&v.installation_authorized===false&&v.production_changed===false;

export function bindFundedDiscoveryPorts({invokeNative,readProvider,now=Date.now}={}){
 if(typeof invokeNative!=='function'||typeof readProvider!=='function'||typeof now!=='function')return null;
 const step=(phase,locator,delivery,p)=>invokeNative('reality_funded_discovery_step_v1',{
  ...locator,p_phase:phase,p_event:delivery.event_id,p_evidence:delivery.evidence_receipt_sha256,p
 });
 return {
  readClaim:(locator,delivery)=>step('claim',locator,delivery,{}),
  ports:({locator,delivery,grant})=>{
   let contextDigest=null;
   const scoped=fn=>async req=>exact(req,delivery)&&req.claim_id===grant.claim_id?
    fn({...req,snapshot_sha256:grant.snapshot_sha256,...(contextDigest?{ppf_context_sha256:contextDigest}:{})}):null;
   const readExact=scoped(async p=>{
    const r=await step('read',locator,delivery,p);
    if(r?.status==='UNIVERSE_FRESH_READ_REQUIRED')return contextDigest?r:null;
    const c=r?.ppf_context;
    if(!restricted(r)||!exact(r,delivery)||r.claim_id!==grant.claim_id||
      r.status!=='UNIVERSE_EVIDENCE_WAKE_CURRENT'||c?.status!=='EXACT_FUNDED_PPF_CONTEXT_CURRENT'||
      !exact(c,delivery)||c.claim_id!==grant.claim_id||c.snapshot_sha256!==grant.snapshot_sha256||
      c.approval_receipt_sha256!==locator.p_approval||c.read_only!==true||c.execution_authorized!==false||
      c.new_source_access_authorized!==false||!hash.test(c.context_sha256??'')||
      (contextDigest&&contextDigest!==c.context_sha256)||
      Date.parse(c.as_known_at)!==Date.parse(r.observations?.[0]?.known_at)||
      !Array.isArray(c.external_experiences)||c.external_experiences.length>3||
      c.forecast_offer!==null||!Object.hasOwn(c,'prior_findings')||
      (c.external_experiences.length?!hash.test(c.experience_basis_sha256??''):c.experience_basis_sha256!==null))return null;
    contextDigest=c.context_sha256;
    const {ppf_context:_,...current}=r;
    return {...current,ppf_context_sha256:contextDigest,prior_findings:c.prior_findings,
     external_experiences:c.external_experiences,experience_basis_sha256:c.experience_basis_sha256};
   });
   return {
    claimExact:async req=>{
     if(!exact(req,delivery))return null;
     const current=await readExact({...req,claim_id:grant.claim_id});
     if(!restricted(current)||!exact(current,delivery)||current.claim_id!==grant.claim_id||
      current.status!=='UNIVERSE_EVIDENCE_WAKE_CURRENT'||current.model_inquiry_authorized!==true)return null;
     return {...current,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
      follow_up_model_reserved:current.authorized_read_options?.length>0};
    },
    readExact,
    contextDigest:()=>contextDigest,
    admitReasoning:async req=>{
     const live=await readExact(req);
     return restricted(live)&&exact(live,delivery)&&live.claim_id===grant.claim_id&&
      live.status==='UNIVERSE_EVIDENCE_WAKE_CURRENT'&&live.model_inquiry_authorized===true;
    },
    readFreshEvidence:scoped(async p=>{
     if(!contextDigest)return null;
     const access=await step('access',locator,delivery,p);
     if(!restricted(access)||!exact(access,delivery)||access.claim_id!==grant.claim_id)return null;
     if(access.status==='FUNDED_DISCOVERY_SOURCE_ALREADY_RECORDED')
      return hash.test(access.observation_receipt_sha256??'')?access.observation_receipt_sha256:null;
     if(access.status!=='FUNDED_DISCOVERY_EXACT_SOURCE_CURRENT'||!github.test(access.source_url??'')||
      !uuid.test(access.read_id??'')||!(Date.parse(grant.expires_at)>now()))return null;
     // The existing provider reader receives only the native locator, not a URL
     // from the model, queue, browser, or archived issue body. Public evidence only.
     let current;
     try{current=await readProvider(access.source_url);}catch(e){
      if(['EXACT_CURRENT_SOURCE_PROOF_MISSING','SOURCE_PROVIDER_READ_UNVERIFIED'].some(code=>String(e?.code??e?.message).endsWith(code)))return null;
      throw e; // Transient transport failure may retry the same durable read.
     }
     if(!current||typeof current.source_title!=='string'||typeof current.source_body!=='string'||current.source_ref!==access.source_url||!hash.test(current.provider_proof_sha256??'')||
      !Number.isFinite(Date.parse(current.checked_at))||!Number.isFinite(Date.parse(current.provider_updated_at))||
      !(Date.parse(grant.expires_at)>now()))return null;
     const observation=JSON.stringify({kind:'CURRENT_EXACT_REPOSITORY_RECORD',
      title:current.source_title.slice(0,180),state:current.current_state,
      provider_updated_at:current.provider_updated_at,
      excerpt:Array.from(current.source_body).slice(0,170).join(''),
      independently_verified:false});
     const saved=await step('commit',locator,delivery,{...p,read_id:access.read_id,remote:{
      source_url:access.source_url,provider_proof_sha256:current.provider_proof_sha256,
      checked_at:current.checked_at,effective_at:current.provider_updated_at,observation
     }});
     return exact(saved,delivery)&&restricted(saved)&&saved.claim_id===grant.claim_id&&
      ['FUNDED_DISCOVERY_SOURCE_RECORDED','FUNDED_DISCOVERY_SOURCE_ALREADY_RECORDED'].includes(saved.status)&&
      hash.test(saved.observation_receipt_sha256??'')?saved.observation_receipt_sha256:null;
    }),
    recordExact:scoped(({decision,...p})=>contextDigest?step('record',locator,delivery,{...p,decision_text:JSON.stringify(decision)}):null)
   };
  }
 };
}
