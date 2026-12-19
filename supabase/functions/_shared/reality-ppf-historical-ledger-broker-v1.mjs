// A single exact source capability, never a database credential or query proxy.
const sha=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const codeSha=/^[a-f0-9]{40}$/;
const deploy=/^dpl_[A-Za-z0-9_-]{8,75}$/;
const token=/^[a-f0-9]{64}$/;
const isoHost=/^[a-z0-9][a-z0-9-]{6,180}\.vercel\.app$/;
const same=(a,b)=>{
 if(typeof a!=='string'||typeof b!=='string'||a.length!==b.length)return false;
 let result=0;for(let i=0;i<a.length;i++)result|=a.charCodeAt(i)^b.charCodeAt(i);return result===0;
};
const sameFields=(a,b)=>Object.entries(b).every(([key,value])=>a?.[key]===value);
const fail=status=>({status,read_only:true,effect_performed:false,original_reopened:false});
const granted=(r,expected,now)=>sameFields(r,expected)&&r.status==='CURRENT'&&
 r.read_only===true&&r.source_kind==='ledger'&&r.execution_authorized===false&&
 r.original_reopened===false&&Number.isFinite(Date.parse(r.expires_at))&&Date.parse(r.expires_at)>now();
export async function readPpfHistoricalLedgerViaBroker({
 body,authorization,pin,checkGrant,readExact,now=Date.now
}={}){
 if(!pin||!token.test(pin.transport_key??'')||!token.test(pin.callback_key??'')||
    pin.transport_key===pin.callback_key||!isoHost.test(pin.isolate_host??'')||
    !deploy.test(pin.qualification_deployment_id??'')||!codeSha.test(pin.qualification_revision??'')||
    !uuid.test(pin.owner_id??'')||!sha.test(pin.scope_fingerprint??'')||
    !sha.test(pin.review_fingerprint??'')||!Number.isFinite(Date.parse(pin.expires_at))||Date.parse(pin.expires_at)<=now()||
    !same(authorization,'Bearer '+pin.transport_key)||typeof checkGrant!=='function'||typeof readExact!=='function'||
    !body||Object.keys(body).sort().join(',')!=='grant_id,mode,scope_fingerprint'||
    body.mode!=='historical_ppf_ledger'||body.scope_fingerprint!==pin.scope_fingerprint||
    !uuid.test(body.grant_id??''))return fail('HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
 const wanted={owner_id:pin.owner_id,scope_fingerprint:pin.scope_fingerprint,
  review_fingerprint:pin.review_fingerprint,qualification_deployment_id:pin.qualification_deployment_id,
  qualification_revision:pin.qualification_revision,grant_id:body.grant_id};
 try{
  const before=await checkGrant(wanted);
  if(!granted(before,wanted,now))return fail('HISTORICAL_LEDGER_GRANT_NOT_CURRENT');
  const evidence=await readExact(wanted);
  if(evidence?.status!=='EXACT_HISTORICAL_PPF_LEDGER_READ'||evidence.read_only!==true||
     evidence.scope_fingerprint!==wanted.scope_fingerprint||evidence.qualification_deployment_id!==wanted.qualification_deployment_id||
     evidence.qualification_revision!==wanted.qualification_revision||evidence.evidence?.owner_id!==wanted.owner_id||
     evidence.original_reopened!==false||evidence.settlement_verified!==false||evidence.production_changed!==false||
     !sha.test(evidence.evidence_receipt_sha256??'')||Object.keys(evidence.evidence).sort().join(',')!==
     'obligation_recorded_at,original_work_id,owner_id,source_proof_sha256,source_ref,source_review_attempt_id,source_review_recorded_at')
   return fail('HISTORICAL_LEDGER_PROJECTION_UNVERIFIED');
  const after=await checkGrant(wanted);
  if(!granted(after,wanted,now)||after.expires_at!==before.expires_at||Date.parse(pin.expires_at)<=now())
   return fail('HISTORICAL_LEDGER_GRANT_NOT_CURRENT');
  return Object.freeze({status:evidence.status,scope_fingerprint:wanted.scope_fingerprint,
   evidence_receipt_sha256:evidence.evidence_receipt_sha256,evidence:Object.freeze({...evidence.evidence}),
   read_only:true,settlement_verified:false,original_reopened:false,production_changed:false});
 }catch{return fail('HISTORICAL_LEDGER_READ_UNAVAILABLE');}
}
