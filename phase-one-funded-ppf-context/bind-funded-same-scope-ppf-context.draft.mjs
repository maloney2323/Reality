// Prototype only. Existing ordinary PPF slot types, with a separate exact
// scope context fence for native prepare/reserve/commit. Not a grant issuer.
const hash=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const fields=['owner_id','event_id','source_ref','evidence_receipt_sha256','claim_id'];
const exact=(r,x)=>fields.every(k=>r?.[k]===x[k]);
const isObject=v=>v!=null&&typeof v==='object'&&!Array.isArray(v);
const known=t=>typeof t==='string'?Date.parse(t):NaN;
const immutable=source=>JSON.stringify(source);

export function bindFundedSameScopePpfContext({scope,delivery,claim,readNativeCurrentContext,projectExperience,now=Date.now}={}){
 if(!scope||!delivery||!claim||!['owner_id','event_id'].every(k=>uuid.test(delivery[k]??''))||
    scope.owner_id!==delivery.owner_id||typeof delivery.source_ref!=='string'||!delivery.source_ref.trim()||
    ![scope.approval_receipt_sha256,claim.snapshot_sha256,delivery.evidence_receipt_sha256].every(v=>hash.test(v??''))||
    !uuid.test(claim.claim_id??'')||typeof now!=='function'||typeof readNativeCurrentContext!=='function'||
    typeof projectExperience!=='function')return null;
 const target=Object.freeze({...Object.fromEntries(fields.slice(0,4).map(k=>[k,delivery[k]])),
  claim_id:claim.claim_id,snapshot_sha256:claim.snapshot_sha256,approval_receipt_sha256:scope.approval_receipt_sha256});
 let fence=null;
 const load=async req=>{
  if(!exact(req,target))return null;
  const r=await readNativeCurrentContext(target);
  if(!r||r.status!=='EXACT_FUNDED_PPF_CONTEXT_CURRENT'||!exact(r,target)||
     r.snapshot_sha256!==target.snapshot_sha256||r.approval_receipt_sha256!==target.approval_receipt_sha256||
     r.read_only!==true||r.execution_authorized!==false||r.new_source_access_authorized!==false||
     !hash.test(r.context_sha256??'')||!hash.test(r.durable_experience_stamp_sha256??'')||
     !Number.isFinite(known(r.as_known_at))||known(r.as_known_at)>now()||
     !Array.isArray(r.external_experiences)||r.external_experiences.length>3||
     (r.external_experiences.length?!hash.test(r.experience_basis_sha256??''):r.experience_basis_sha256!==null)||
     !Object.hasOwn(r,'prior_findings')||!Object.hasOwn(r,'forecast_offer'))return null;
  const prior=r.prior_findings;
  if(prior!==null&&(!isObject(prior)||prior.owner_id!==target.owner_id||prior.source_ref!==target.source_ref||
    prior.read_only!==true||prior.execution_authorized!==false||prior.independently_verified!==false||
    !hash.test(prior.anchor_receipt_sha256??'')||prior.anchor_receipt_sha256===target.evidence_receipt_sha256||
    !hash.test(prior.decision_receipt_sha256??'')||!Number.isFinite(known(prior.known_at))||known(prior.known_at)>=known(r.as_known_at)||
    !Array.isArray(prior.findings)||prior.findings.length>2))return null;
  const verified=new Set();
  for(const e of r.external_experiences){
   // Invoke the existing Learning Chain projector, not an inferred verdict.
   // Preserve original typed item for the existing Auto Trigger PPF slot.
   const projected=projectExperience({...e,ownerId:target.owner_id,asOf:known(r.as_known_at)});
   if(!projected||projected.observation_receipt_sha256===target.evidence_receipt_sha256||
      verified.has(projected.verification_id))return null;
   verified.add(projected.verification_id);
  }
  const offer=r.forecast_offer;
  if(offer!==null&&(!isObject(offer)||Object.keys(offer).length!==5||offer.evidence_id!=='evidence_1'||
    offer.execution_authorized!==false||!hash.test(offer.offer_ref??'')||typeof offer.outcome_claim!=='string'||
    !offer.outcome_claim.trim()||!(known(offer.available_until)>now())))return null;
  // Cash/ledger still compares the same native hash transactionally. The
  // repeated shape here also catches inconsistent server projections over
  // a single worker pass (the previously authorized payload cannot drift).
  const content=immutable([r.context_sha256,r.as_known_at,prior,r.external_experiences,r.experience_basis_sha256,
   r.durable_experience_stamp_sha256,offer]);
  return {r,content};
 };
 return Object.freeze({
  async projectRead(request,currentEvidence){
   if(!exact(currentEvidence,target)||currentEvidence.read_only!==true||
      currentEvidence.execution_authorized!==false)return null;
   const loaded=await load(request);if(!loaded)return null;
   const {r,content}=loaded;
   if(fence!==null&&fence.content!==content)return null;
   if(currentEvidence.status==='UNIVERSE_FRESH_READ_REQUIRED')return fence?currentEvidence:null;
   const first=currentEvidence.observations?.[0];
   if(currentEvidence.status!=='UNIVERSE_EVIDENCE_WAKE_CURRENT'||currentEvidence.model_inquiry_authorized!==true||
      first?.owner_id!==target.owner_id||first?.source_ref!==target.source_ref||
      first?.observation_receipt_sha256!==target.evidence_receipt_sha256||
      known(first.known_at)!==known(r.as_known_at)||first.source_read_authorized!==true||
      (r.forecast_offer!==null&&r.forecast_offer.outcome_claim!==first.observation)||
      (request.evidence_option_id!=null&&fence===null))return null;
   fence={content,digest:r.context_sha256};
   return Object.freeze({...currentEvidence,prior_findings:r.prior_findings,external_experiences:r.external_experiences,
    experience_basis_sha256:r.experience_basis_sha256,
    ...(r.forecast_offer===null?{}:{forecast_offer:r.forecast_offer})});
  },
  async currentNativeFence(request){
   const loaded=await load(request);
   if(!loaded||fence===null||fence.content!==loaded.content)return null;
   return Object.freeze({ppf_context_sha256:fence.digest,snapshot_sha256:target.snapshot_sha256,claim_id:target.claim_id});
  }
 });
}
