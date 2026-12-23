import {createHash} from 'node:crypto';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const states=['BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION','BACKLOG_READ_ONLY_REVIEW_READY',
 'BACKLOG_READ_ONLY_CONSENT_RECORDED','BACKLOG_READ_ONLY_CONSENT_REVOKED'];
export async function exactBacklogBatchConsent({session,db,env=process.env,action,fingerprint=null,call}={}){
 const owner=session?.user_id;
 if(!uuid.test(owner??'')||env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||!/^dpl_[A-Za-z0-9]{8,96}$/.test(env.VERCEL_DEPLOYMENT_ID??'')||
    db?.strictSecrets!==true||db.project!==project||db.url!=='https://'+project+'.supabase.co'||!db.secretKey||
    !['read','approve','revoke'].includes(action)||(action==='read'?fingerprint!==null:!sha.test(fingerprint??''))||
    typeof call!=='function')return null;
 let sessionHash;
 try{
  const parts=String(session.access_token??'').split('.');
  if(parts.length!==3||!parts[2]||!parts[1]||parts[1].length>16000)return null;
  const x=JSON.parse(Buffer.from(parts[1],'base64url').toString('utf8'));
  if(x.sub!==owner||!uuid.test(x.session_id??''))return null;
  sessionHash='sha256:'+createHash('sha256').update('work-backlog-review|'+project+'|'+owner+'|'+x.session_id).digest('hex');
 }catch{return null;}
 const r=await call(db,'reality_isolate_work_backlog_batch_consent_v1',{p_owner:owner,p_deployment:env.VERCEL_DEPLOYMENT_ID,
  p_session:sessionHash,p_action:action,p_fingerprint:fingerprint},{timeoutMs:3500});
 const approved=r?.status==='BACKLOG_READ_ONLY_CONSENT_RECORDED';
 if(!states.includes(r?.status)||!sha.test(r.inventory_sha256??'')||!sha.test(r.scope_fingerprint??'')||
    !Number.isSafeInteger(r.finding_count)||r.finding_count<1||r.finding_count>1000||
    !Number.isSafeInteger(r.source_count)||r.source_count<1||r.source_count>r.finding_count||
    !Number.isSafeInteger(r.settled_no_replay_count)||r.settled_no_replay_count<0||r.settled_no_replay_count>r.finding_count||
    r.max_read_intents!==r.finding_count*2||r.read_only!==true||r.independent_verification_in_scope!==true||
    !['model_spend_authorized','job_started','shift_authorized','installation_authorized','external_writes_authorized'].every(k=>r[k]===false)||
    (r.status==='BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'?r.binding_expires_at!==null:!Number.isFinite(Date.parse(r.binding_expires_at)))||
    (approved?(!sha.test(r.receipt??'')||!Number.isFinite(Date.parse(r.consent_expires_at))||
     Date.parse(r.consent_expires_at)>Date.parse(r.binding_expires_at)):r.receipt!==null)||
    (action!=='read'&&r.scope_fingerprint!==fingerprint)||(action==='approve'&&!approved)||
    (action==='revoke'&&r.status!=='BACKLOG_READ_ONLY_CONSENT_REVOKED'))return null;
 return {status:r.status,inventory_sha256:r.inventory_sha256,scope_fingerprint:r.scope_fingerprint,
  finding_count:r.finding_count,source_count:r.source_count,settled_no_replay_count:r.settled_no_replay_count,
  max_read_intents:r.max_read_intents,binding_expires_at:r.binding_expires_at,consent_expires_at:r.consent_expires_at,
  receipt:r.receipt,read_only:true,independent_verification_in_scope:true,model_spend_authorized:false,
  job_started:false,shift_authorized:false,installation_authorized:false,external_writes_authorized:false};
}
