import {createHash,createPublicKey,randomBytes,verify} from 'node:crypto';
const mode='independent-work-review-exact-read-v1';
const sha=/^sha256:[a-f0-9]{64}$/;
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const src=/^provider:reality-independent-work-review:[a-f0-9]{64}$/;
const deployment=/^dpl_[A-Za-z0-9]{8,96}$/;
const hex=/^[a-f0-9]+$/;
const profileMatches=(p,expected)=>src.test(p?.source_ref??'')&&p.source_ref===expected.source_ref&&
 p.verifier_deployment_id===expected.verifier_deployment_id&&deployment.test(p.verifier_deployment_id??'');
const digest=value=>'sha256:'+createHash('sha256').update(value,'utf8').digest('hex');

// Private deployment diagnostic, no authenticated owner business record or
// target read. Only a no-data HEAD challenge on an already configured endpoint.
export async function verifyIndependentWorkReviewTransport({profile,expected,fetchImpl=fetch,now=Date.now,makeNonce=()=>randomBytes(32).toString('hex')}={}){
 if(!expected||!profileMatches(profile,expected)||!uuid.test(expected.owner_id??'')||
  !deployment.test(expected.work_deployment_id??'')||expected.work_deployment_id===expected.verifier_deployment_id||
  !sha.test(expected.inventory_sha256??'')||!sha.test(expected.manifest_sha256??'')||
  !sha.test(expected.probe_key_sha256??'')||typeof fetchImpl!=='function')return null;
 let url,key;
 try{
  url=new URL(profile.proof_url);
  key=createPublicKey(profile.probe_public_key);
 }catch{return null;}
 if(url.protocol!=='https:'||url.username||url.password||url.hash||url.origin===expected.donor_origin||
 url.origin===expected.work_origin||url.origin===expected.ledger_origin||key.asymmetricKeyType!=='ed25519'||
 'sha256:'+createHash('sha256').update(key.export({type:'spki',format:'der'})).digest('hex')!==expected.probe_key_sha256||
 !/^[\x21-\x7e]{1,4096}$/.test(profile.transport_probe_token??''))return null;
 const nonce=makeNonce();
 if(typeof nonce!=='string'||nonce.length!==64||!hex.test(nonce))return null;
 const before=Math.floor(now()/1000);
 // The recipient gets a random challenge only, not owner/manifest/target.
 const r=await fetchImpl(url.href,{
  method:'HEAD',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(5500),
  headers:{authorization:'Bearer '+profile.transport_probe_token,'x-reality-work-review-mode':'transport-challenge-v1',
   'x-reality-work-review-challenge':nonce}
 });
 if(r?.status!==204||r?.redirected||r?.url!==url.href||r.headers?.get('x-reality-work-review-capability')!==mode||
 r.headers?.get('x-reality-work-review-challenge')!==nonce||
 r.headers?.get('x-reality-work-review-source')!==profile.source_ref||
 r.headers?.get('x-reality-work-review-no-record-read')!=='true')return null;
 const ts=r.headers.get('x-reality-work-review-issued-at')??'';
 const sig=r.headers.get('x-reality-work-review-signature')??'';
 const after=Math.floor(now()/1000);
 if(!/^\d{10}$/.test(ts)||Number(ts)<before-5||Number(ts)>after+5||after-before>15||
  sig.length!==128||!hex.test(sig))return null;
 const packet=['reality-independent-work-review-transport-proof-v1',nonce,url.href,profile.source_ref,mode,
  ts,'no-record-read'].join('\n');
 if(!verify(null,Buffer.from(packet,'utf8'),key,Buffer.from(sig,'hex')))return null;
 // This digest is evidence of source capability only. Staging must bind it
 // with the independently authenticated archive capability, exact batch, and
 // deployment, in the existing private SQL handoff. It is never a verdict.
 const scoped=['reality-independent-work-review-scoped-transport-proof-v1',expected.owner_id,
  expected.inventory_sha256,expected.manifest_sha256,expected.work_deployment_id,expected.verifier_deployment_id,
  expected.probe_key_sha256,digest(packet),sig].join('\n');
 return Object.freeze({status:'EXACT_WORK_INDEPENDENT_REVIEW_TRANSPORT_VERIFIED',
  owner_id:expected.owner_id,inventory_sha256:expected.inventory_sha256,manifest_sha256:expected.manifest_sha256,
  work_deployment_id:expected.work_deployment_id,verifier_deployment_id:expected.verifier_deployment_id,
  source_ref:profile.source_ref,probe_receipt_sha256:digest(scoped),probed_at_unix:Number(ts),
  business_record_read:false,verification_authorized:false,execution_authorized:false});
}
