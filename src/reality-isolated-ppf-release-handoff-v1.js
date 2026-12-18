import {directIsolatedPpfReleaseEvidenceScope} from './reality-isolated-rehearsal-review-v1.js';
import {EXTERNAL_OUTCOME_TOPIC} from './reality-isolated-external-outcome-verifier-host-v1.js';

const sha=/^sha256:[a-f0-9]{64}$/;
const capability=/^[a-f0-9]{64}$/;
const uuid=/^[0-9a-f]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const guard=Object.freeze({model_inquiry_authorized:false,execution_authorized:false,
 installation_authorized:false,shift_started:false,production_changed:false});

export async function handoffIsolatedPpfReleaseEvidence({
 session,db,body,call,queueFactory,env=process.env,now=Date.now,readScope=directIsolatedPpfReleaseEvidenceScope
}={}){
 const pin=readScope({session,env});
 const serverKey=env.REALITY_ISOLATE_PPF_RELEASE_CHAT_ATTESTATION;
 if(!pin||!capability.test(serverKey??'')||db?.strictSecrets!==true||
  db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||db.url!==session.config.url||!db.secretKey||
  typeof call!=='function'||!body||Object.keys(body).sort().join(',')!=='action,scope_fingerprint'||
  !['inspect','approve','read','revoke'].includes(body.action)||!sha.test(body.scope_fingerprint??''))return null;
 const invoke=action=>call(db,'reality_isolate_ppf_release_handoff_v1',{
  p_capability:serverKey,p_owner:session.user_id,p_fingerprint:body.scope_fingerprint,p_action:action
 },{timeoutMs:4500});
 let result;
 try{result=await invoke(body.action);}
 catch(error){
  if(body.action!=='approve')throw error;
  // A lost database reply may already have committed. Recover the notice;
  // never repeat the write just to get a response.
  result=await invoke('read');
  if(!result)throw error;
 }
 if(!result||result.review_id!==pin.review_id||result.scope_fingerprint!==body.scope_fingerprint||
  Object.keys(guard).some(k=>result[k]!==false))return null;
 const report={review_id:pin.review_id,scope_fingerprint:body.scope_fingerprint,...guard};
 if(body.action==='inspect')return result.status==='EXACT_RELEASE_CONSENT_READINESS'&&
  typeof result.owner_approval_ready==='boolean'?{...report,status:result.status,owner_approval_ready:result.owner_approval_ready}:null;
 if(['REVOKED','EXPIRED'].includes(result.status))return {...report,status:result.status};
 const notice=result.notice,until=Date.parse(result.expires_at);
 if(body.action==='revoke'||result.status!=='EXACT_RELEASE_VERIFIER_HANDOFF_SAVED'||
  !sha.test(result.idempotency_key??'')||notice?.owner_id!==session.user_id||
  !uuid.test(notice.target_observation_id??'')||!sha.test(notice.target_receipt_sha256??'')||
  !Number.isFinite(until)||until<=now())return null;

 // Only the Ledger can choose the exact target. The browser cannot supply
 // queue data; retries submit the same notice with the same idempotency key.
 try{
  const queue=queueFactory?await queueFactory():new (await import('@vercel/queue')).QueueClient();
  const payload={owner_id:notice.owner_id,target_observation_id:notice.target_observation_id,
   target_receipt_sha256:notice.target_receipt_sha256};
  for(let attempt=0;attempt<2;attempt++){
   if(now()>=until)break;
   try{
    await queue.send(EXTERNAL_OUTCOME_TOPIC,payload,{idempotencyKey:result.idempotency_key,retentionSeconds:86400});
    return {...report,status:'EXACT_RELEASE_VERIFIER_NOTICE_SENT',verification_complete:false};
   }catch{ /* A retry uses the same Ledger key; never mint another grant. */ }
  }
 }catch{ /* An uncertain transport must not be reported as delivery. */ }
 return {...report,status:'EXACT_RELEASE_VERIFIER_DELIVERY_UNCONFIRMED',verification_complete:false};
}
