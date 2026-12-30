// Provider evidence only. A verified observation never grants execution authority.
// The signed receipt binds the logical effect, attempt, frozen reservation and
// fresh challenge; the public key is supplied by a trusted installed adapter.
import {createHash,createPublicKey,verify} from 'node:crypto';
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
const HASH=/^sha256:[a-f0-9]{64}$/;
const WORK=/^work:[a-f0-9]{32}$/;
const PROVIDER=/^[a-z][a-z0-9_-]{2,63}$/;
const SCOPE=['provider_id','owner_id','shift_id','original_work_id','reservation_receipt_sha256','effect_id','attempt_nonce','payload_sha256'];
const FIELDS=['schema',...SCOPE,'challenge','state','sequence','effect_count','committed_attempt_nonce','observed_at'];
export const providerDigest=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
export function validProviderOutcomeScope(s){
 return !!s&&PROVIDER.test(s.provider_id||'')&&UUID.test(s.owner_id||'')&&UUID.test(s.shift_id||'')&&
 WORK.test(s.original_work_id||'')&&HASH.test(s.reservation_receipt_sha256||'')&&
 UUID.test(s.effect_id||'')&&UUID.test(s.attempt_nonce||'')&&HASH.test(s.payload_sha256||'');
}
export function canonicalProviderOutcomeReceipt(r){
 if(!r||Object.keys(r).length!==FIELDS.length||FIELDS.some(k=>!Object.hasOwn(r,k)))throw Error('EXACT_PROVIDER_RECEIPT_FIELDS_REQUIRED');
 return JSON.stringify(FIELDS.map(k=>r[k]));
}
const hold=reason=>Object.freeze({status:'PROVIDER_OUTCOME_UNRESOLVED',reason,
 provider_outcome_verified:false,provider_nonexecution_verified:false,prior_attempt_cannot_commit:false,
 execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,original_job_completed:false,production_changed:false});
// The verifier accepts only independently signed facts. A signed open slot,
// timeout, absent object or stale nonce is not proof of non-execution.
export function verifyIndependentProviderOutcome({envelope,expected,challenge,trustedPublicKey,now=Date.now()}={}){
 try{
  if(!validProviderOutcomeScope(expected)||!UUID.test(challenge||'')||!Number.isFinite(now))
   return hold('EXACT_PROVIDER_SCOPE_REQUIRED');
  if(!envelope||Object.keys(envelope).sort().join(',')!=='receipt,signature'||
    typeof envelope.signature!=='string'||!(/^[A-Za-z0-9+/]{86}==$/.test(envelope.signature)))
   return hold('SIGNED_PROVIDER_ENVELOPE_REQUIRED');
  const r=envelope.receipt;
  const bytes=canonicalProviderOutcomeReceipt(r);
  const key=createPublicKey(trustedPublicKey);
  if(key.asymmetricKeyType!=='ed25519'||!verify(null,Buffer.from(bytes),key,Buffer.from(envelope.signature,'base64')))
   return hold('PROVIDER_SIGNATURE_UNVERIFIED');
  if(r.schema!=='reality-provider-attempt-observation-v1'||SCOPE.some(k=>r[k]!==expected[k])||r.challenge!==challenge||
   !Number.isSafeInteger(r.sequence)||r.sequence<0||![0,1].includes(r.effect_count)||
   !Number.isFinite(Date.parse(r.observed_at))||Math.abs(now-Date.parse(r.observed_at))>30000)
   return hold('PROVIDER_OBSERVATION_SCOPE_OR_FRESHNESS_UNVERIFIED');
  const committed=r.state==='COMMITTED'&&r.effect_count===1&&r.committed_attempt_nonce===expected.attempt_nonce;
  const fenced=r.state==='FENCED_UNCOMMITTED'&&r.effect_count===0&&r.committed_attempt_nonce===null;
  if(!committed&&!fenced)return hold('PROVIDER_TERMINAL_OUTCOME_NOT_ESTABLISHED');
  return Object.freeze({status:committed?'PROVIDER_EFFECT_COMMITTED_VERIFIED':'PROVIDER_NONEXECUTION_FENCED_VERIFIED',
   ...Object.fromEntries(SCOPE.map(k=>[k,r[k]])),provider_sequence:r.sequence,
   provider_receipt_sha256:providerDigest(bytes),provider_effect_count:r.effect_count,
   provider_outcome_verified:true,provider_nonexecution_verified:fenced,prior_attempt_cannot_commit:true,
   execution_authorized:false,replay_authorized:false,new_attempt_authorized:false,
   original_job_completed:false,production_changed:false});
 }catch{return hold('PROVIDER_EVIDENCE_VALIDATION_FAILED');}
}
