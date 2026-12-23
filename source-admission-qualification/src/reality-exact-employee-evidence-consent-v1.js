import {createHash} from 'node:crypto';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const source=/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/[1-9][0-9]{0,7}$/;
const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
export async function exactEmployeeEvidenceConsent({session,db,action,fingerprint=null,call,configureHost,env=process.env}={}){
 const owner=session?.user_id;
 if(env.REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW!=='1'||(env.REALITY_ISOLATE_GITHUB_DISCOVERY!==undefined&&
     (env.REALITY_ISOLATE_GITHUB_DISCOVERY!=='1'||env.REALITY_ISOLATE_SHARED_WORK_EVIDENCE_ONLY!=='1'))||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL!==undefined||env.VERCEL_ENV!=='preview'||
    env.VERCEL_GIT_COMMIT_REF!==branch||env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||
    !/^dpl_[A-Za-z0-9]{8,96}$/.test(env.VERCEL_DEPLOYMENT_ID??'')||!uuid.test(owner??'')||
    db?.strictSecrets!==true||db.project!==project||db.url!=='https://'+project+'.supabase.co'||!db.secretKey||
    typeof call!=='function'||!['read','approve','withdraw'].includes(action)||
    (action==='read'?fingerprint!==null:!sha.test(fingerprint??'')))return null;
 // Only this app's already authenticated session gets here. Bind approval
 // to its verified session ID, not an ID in the browser's POST body.
 let sid;
 try{
   const [,payload,signature]=String(session.access_token??'').split('.');
   if(!signature||!payload||payload.length>16000)return null;
   const x=JSON.parse(Buffer.from(payload,'base64url').toString('utf8'));
   if(x.sub!==owner||!uuid.test(x.session_id??''))return null;
   sid='sha256:'+createHash('sha256').update(project+'|employee-evidence|'+owner+'|'+x.session_id).digest('hex');
 }catch{return null;}
 const r=await call(db,'reality_isolate_employee_evidence_consent_v1',{p_owner:owner,p_deployment:env.VERCEL_DEPLOYMENT_ID,
   p_session_sha256:sid,p_action:action,p_fingerprint:fingerprint},{timeoutMs:3500});
 if(!uuid.test(r?.checkpoint_id??'')||!source.test(r.source_ref??'')||!sha.test(r.fingerprint??'')||
    (action!=='read'&&r.fingerprint!==fingerprint)||!Number.isFinite(Date.parse(r.expires_at))||
    !['PENDING','STALE_EVIDENCE','TRANSPORT_NOT_READY','EXPIRED','WITHDRAWN','APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'].includes(r.status)||
    r.evidence_only!==true||r.model_authorized!==false||r.execution_authorized!==false||r.installation_authorized!==false||
    (r.status==='APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'&&!sha.test(r.approval_receipt_sha256??'')))return null;
 let publication=r.status==='APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'?
  (r.publication_status==='PUBLISHED'?'PUBLISHED':'PENDING'):undefined;
 const event=r.delivery;
 const scopeKeys=['kind','owner_id','source_ref','event_id','evidence_receipt_sha256'];
 if(action==='approve'&&publication==='PENDING'&&typeof configureHost==='function'&&
    event&&Object.keys(event).length===scopeKeys.length&&scopeKeys.every(k=>Object.hasOwn(event,k))&&
    event.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&event.owner_id===owner&&uuid.test(event.event_id??'')&&
    /^provider:reality-employee-work:[0-9a-f]{64}$/.test(event.source_ref??'')&&sha.test(event.evidence_receipt_sha256??'')){
  // The authenticated SQL reply is the sole locator; the public POST never
  // supplies it. Native publish rechecks current consent before each attempt.
  try{
   const host=await configureHost({env});
   if(typeof host?.publishEmployeeEvidence==='function')for(let attempt=0;attempt<2;attempt++){
    try{
     const ack=await host.publishEmployeeEvidence(event);
     if(ack?.status==='EXACT_EMPLOYEE_EVENT_PUBLISHED'&&ack.execution_authorized===false&&
        Object.keys(ack.delivery??{}).length===5&&scopeKeys.every(k=>ack.delivery[k]===event[k])){
      publication='PUBLISHED';
     }
     break;
    }catch{ /* Receipt may have committed. Retry exactly the same event once. */ }
   }
  }catch{ /* Durable approval and outbox remain pending; don't report a send. */ }
 }
 return {status:r.status,...(publication?{publication_status:publication}:{}),checkpoint_id:r.checkpoint_id,fingerprint:r.fingerprint,
  source_ref:r.source_ref,expires_at:r.expires_at,approval_receipt_sha256:r.approval_receipt_sha256??null,
  evidence_only:true,model_authorized:false,execution_authorized:false,installation_authorized:false};
}
