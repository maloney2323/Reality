import {inspectInternalSignalTransfer} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
export const EXTERNAL_OUTCOME_TOPIC='reality-universe-independent-outcome-v1';
// Runs only inside the existing independently controlled Verifier. The
// caller provides a private Ledger connection and approved source bindings.
// There is intentionally no HTTP handler for a model, webhook or browser.
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const provider=/^[a-z][a-z0-9-]{1,63}$/;
const fields=['owner_id','target_observation_id','target_receipt_sha256'];
const sourceFields=['source_grant_id','source_system','source_ref','target_claim_sha256'];
const time=v=>typeof v==='string'?Date.parse(v):NaN;
const matches=(r,s,keys)=>keys.every(k=>r?.[k]===s[k]);
const confined=r=>r?.read_only===true&&r.execution_authorized===false;
const held=status=>Object.freeze({status,execution_authorized:false});
const unresolvedReasons=new Set(['SOURCE_PENDING','SOURCE_INCONCLUSIVE','SOURCE_RECORD_AMBIGUOUS']);

export function bindIndependentExternalOutcomeReadback({ledger,readCurrentAllowance,sourceReaders,withLockedAllowance,recordUnderAllowance,readPriorOutcome,now=Date.now}={}){
 const atomicWrite=typeof recordUnderAllowance==='function'&&withLockedAllowance===undefined;
 const transactionWrite=typeof withLockedAllowance==='function'&&recordUnderAllowance===undefined;
 if(typeof ledger?.query!=='function'||typeof readCurrentAllowance!=='function'||!(atomicWrite||transactionWrite)||
    (readPriorOutcome!==undefined&&typeof readPriorOutcome!=='function')||
    !(sourceReaders instanceof Map)||
    [...sourceReaders].some(([k,v])=>!provider.test(k)||typeof v!=='function')||typeof now!=='function')
  throw Error('EXTERNAL_OUTCOME_VERIFIER_BINDINGS_REQUIRED');
 const readers=new Map(sourceReaders);
 const readTarget=async s=>(await ledger.query(
  'select reality_internal.read_external_outcome_verification_target_v1($1,$2,$3) as value',
  fields.map(k=>s[k])))?.rows?.[0]?.value;
 return async function verifyExactOutcome(notice){
  if(!notice||Object.keys(notice).length!==fields.length||
     !fields.every(k=>Object.hasOwn(notice,k))||
     !uuid.test(notice.owner_id??'')||!uuid.test(notice.target_observation_id??'')||
     !sha.test(notice.target_receipt_sha256??''))return held('EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
  // Notifications contain no source selector, evidence, authority or result.
  const scope=Object.freeze(Object.fromEntries(fields.map(k=>[k,notice[k]])));
  const currentTarget=t=>matches(t,scope,fields)&&confined(t)&&
   t.status==='EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT'&&sha.test(t.target_claim_sha256??'')&&
   provider.test(t.target_source_system??'')&&typeof t.target_source_ref==='string'&&
   Number.isFinite(time(t.target_known_at))&&time(t.target_known_at)<=now();
  const target=await readTarget(scope);
  if(!currentTarget(target))return held('EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
  const authorized=a=>matches(a,scope,fields)&&confined(a)&&
   a.status==='CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE'&&a.source_read_authorized===true&&
   uuid.test(a.source_grant_id??'')&&a.target_claim_sha256===target.target_claim_sha256&&
   a.source_system!==target.target_source_system&&readers.has(a.source_system)&&
   typeof a.source_ref==='string'&&a.source_ref.length>=12&&a.source_ref.length<=1024&&
   !/[\x00-\x1f\x7f]/.test(a.source_ref)&&a.source_ref.startsWith('provider:'+a.source_system+':')&&a.source_ref!==target.target_source_ref&&
   Number.isFinite(time(a.expires_at))&&time(a.expires_at)>now();
  const allowance=await readCurrentAllowance(scope);
  if(!authorized(allowance))return held('EXTERNAL_OUTCOME_SOURCE_NOT_AUTHORIZED');
  const exact=Object.freeze({...scope,...Object.fromEntries(sourceFields.map(k=>[k,allowance[k]]))});
  // Deliveries can be repeated after a lost response. A prior verified
  // outcome is already the learning record, not a request to reread a provider.
  if(readPriorOutcome){
   const prior=await readPriorOutcome(scope,allowance);
   if(prior?.status==='EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED'&&matches(prior,exact,[...fields,...sourceFields])&&
      confined(prior)&&uuid.test(prior.verification_id??'')&&sha.test(prior.receipt_sha256??'')){
    return Object.freeze({status:'EXTERNAL_OUTCOME_VERIFICATION_RECORDED',verification_id:prior.verification_id,
     receipt_sha256:prior.receipt_sha256,recovered:true,execution_authorized:false});
   }
   if(prior?.status==='EXTERNAL_OUTCOME_VERDICT_SUPERSEDED'&&confined(prior)&&
      matches(prior,exact,[...fields,...sourceFields]))return held('EXTERNAL_OUTCOME_VERDICT_SUPERSEDED');
   if(prior?.status!=='EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'||!confined(prior)||
      !matches(prior,exact,[...fields,...sourceFields]))return held('EXTERNAL_OUTCOME_NOT_OPEN_FOR_VERIFICATION');
  }
  const proof=await readers.get(exact.source_system)(exact);
  // An authenticated source may return a bounded reason it could not
  // establish the claim. It is not evidence of success, failure or absence.
  if(proof?.schema==='reality-independent-source-assessment-v1'){
   if(!confined(proof)||!matches(proof,exact,[...fields,...sourceFields])||
      !unresolvedReasons.has(proof.reason)||!Number.isFinite(time(proof.assessed_at))||
      time(proof.assessed_at)<time(target.target_known_at)||time(proof.assessed_at)>now())
    return held('EXTERNAL_OUTCOME_NOT_ESTABLISHED');
   const current=await readCurrentAllowance(scope);
   const freshTarget=await readTarget(scope);
   if(!currentTarget(freshTarget)||!matches(freshTarget,target,[
      'target_claim_sha256','target_source_system','target_source_ref','target_known_at'])||
      !authorized(current)||!matches(current,exact,sourceFields)||current.expires_at!==allowance.expires_at)
    return held('EXTERNAL_OUTCOME_READ_BASIS_CHANGED');
   const assessment=Object.freeze({...held('EXTERNAL_OUTCOME_NOT_ESTABLISHED'),reason:proof.reason});
   inspectInternalSignalTransfer({inputs:[{source:'PROVIDER_OBSERVATION',sourceRef:exact.source_ref,value:{
    target_receipt_sha256:scope.target_receipt_sha256,source_ref:proof.source_ref,
    assessed_at:proof.assessed_at,reason:proof.reason}}],output:assessment,
    outputSource:'OPERATIONAL_CONTINUITY_READBACK',outputRef:scope.target_receipt_sha256,observedAt:proof.assessed_at});
   return assessment;
  }
  // A reported event, future expectation, unavailable source, or mere
  // same-provider echo cannot produce an independently checked outcome.
  if(!confined(proof)||!matches(proof,exact,[...fields,...sourceFields])||
     proof.schema!=='reality-independent-outcome-source-readback-v1'||proof.source_read_authorized!==true||
     !['MATCH','CONTRADICTS'].includes(proof.outcome_check)||
     !sha.test(proof.source_receipt_sha256??'')||proof.source_receipt_sha256===scope.target_receipt_sha256||
     !Number.isFinite(time(proof.verified_at))||time(proof.verified_at)<time(target.target_known_at)||
     time(proof.verified_at)>now()||
     (Object.hasOwn(proof,'actual_event_at')&&
      (exact.source_system!=='github-actions'||typeof proof.actual_event_at!=='string'||
       !Number.isFinite(time(proof.actual_event_at))||time(proof.actual_event_at)>time(proof.verified_at))))
   return held('EXTERNAL_OUTCOME_NOT_ESTABLISHED');
  const proposed=Object.freeze({
   schema:proof.schema,...scope,target_claim_sha256:exact.target_claim_sha256,
   source_system:exact.source_system,source_ref:exact.source_ref,
   source_receipt_sha256:proof.source_receipt_sha256,verified_at:proof.verified_at,outcome_check:proof.outcome_check,
   ...(proof.actual_event_at===undefined?{}:{actual_event_at:proof.actual_event_at}),
   read_only:true,source_read_authorized:true,execution_authorized:false
  });
  const inputs=[{source:'PROVIDER_OBSERVATION',sourceRef:exact.source_ref,value:proposed},
    {source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:target.target_source_ref,value:{
     target_receipt_sha256:scope.target_receipt_sha256,target_claim_sha256:target.target_claim_sha256,
     target_known_at:target.target_known_at}}];
  inspectInternalSignalTransfer({inputs,output:proposed,outputSource:'OPERATIONAL_CONTINUITY_READBACK',
   outputRef:scope.target_receipt_sha256,observedAt:proof.verified_at});
  // The verifier host must atomically lock the actual approved source
  // allowance and use that same transaction for the private receipt write.
  const committed=atomicWrite?
   await recordUnderAllowance({proof:proposed,allowance}):
   await withLockedAllowance(exact,async({lockedAllowance,query})=>{
   if(typeof query!=='function'||!authorized(lockedAllowance)||!matches(lockedAllowance,exact,sourceFields)||
      lockedAllowance.expires_at!==allowance.expires_at)return null;
   // The private write also revalidates the observation identity, current
   // watch revision and discovery grant while writing the receipt.
   return {receipt:(await query(
    'select reality_internal.record_independent_external_outcome_v1($1,$2,$3::jsonb) as value',
    [scope.owner_id,scope.target_observation_id,JSON.stringify(proposed)]))?.rows?.[0]?.value};
  });
  if(!committed)return held('EXTERNAL_OUTCOME_READ_BASIS_CHANGED');
  const {receipt}=committed;
  if(!confined(receipt)||!matches(receipt,proposed,[...fields,'target_claim_sha256','source_system',
   'source_ref','source_receipt_sha256'])||receipt.standing!=='CURRENT_VERIFIED'||receipt.source_read_authorized!==true||
   receipt.schema!=='reality-independent-external-outcome-readback-v1'||
   !uuid.test(receipt.verification_id??'')||!sha.test(receipt.receipt_sha256??'')||
   receipt.disposition!==(proposed.outcome_check==='MATCH'?'CONFIRMED':'DISPROVEN')||
   time(receipt.verified_at)!==time(proposed.verified_at)||
   (proposed.actual_event_at===undefined?receipt.actual_event_at!=null:
    time(receipt.actual_event_at)!==time(proposed.actual_event_at)))
   return held('EXTERNAL_OUTCOME_VERIFICATION_NOT_RECORDED');
  // Inspect the exact independently written finding, not inferred success
  // from a model. The private receipt remains the authority on disposition.
  inspectInternalSignalTransfer({inputs,output:{verification_id:receipt.verification_id,
   receipt_sha256:receipt.receipt_sha256,disposition:receipt.disposition,verified_at:receipt.verified_at,
   source_receipt_sha256:receipt.source_receipt_sha256,execution_authorized:false,
   ...(receipt.actual_event_at==null?{}:{actual_event_at:receipt.actual_event_at})},
   outputSource:'OPERATIONAL_CONTINUITY_READBACK',outputRef:receipt.receipt_sha256,observedAt:proof.verified_at});
  return Object.freeze({status:'EXTERNAL_OUTCOME_VERIFICATION_RECORDED',
   verification_id:receipt.verification_id,receipt_sha256:receipt.receipt_sha256,
   execution_authorized:false});
 };
}

// Use the existing private Ledger in the verifier host. No external source
// or credential is provisioned here. SQL rechecks and locks its own current
// source allowance at the write, including revocation after the source read.
export function bindLedgerIndependentExternalOutcomeReadback({ledger,sourceReaders,now=Date.now}={}){
 if(typeof ledger?.query!=='function')throw Error('EXTERNAL_OUTCOME_VERIFIER_LEDGER_REQUIRED');
 return bindIndependentExternalOutcomeReadback({ledger,sourceReaders,now,
  async readCurrentAllowance(scope){
   return (await ledger.query(
    'select reality_internal.read_exact_external_outcome_allowance_v1($1,$2,$3) as value',
    fields.map(k=>scope[k])))?.rows?.[0]?.value;
  },
  async readPriorOutcome(scope,allowance){
   return (await ledger.query(
    'select reality_internal.read_external_outcome_verifier_replay_v1($1,$2,$3,$4::jsonb) as value',
    [...fields.map(k=>scope[k]),JSON.stringify(allowance)]))?.rows?.[0]?.value;
  },
  async recordUnderAllowance({proof,allowance}){
   const result=await ledger.query(
    'select reality_internal.record_external_outcome_under_allowance_v1($1,$2,$3::jsonb,$4::jsonb) as value',
    [proof.owner_id,proof.target_observation_id,JSON.stringify(proof),JSON.stringify(allowance)]);
   const receipt=result?.rows?.[0]?.value;
   return receipt?{receipt}:null;
  }
 });
}

