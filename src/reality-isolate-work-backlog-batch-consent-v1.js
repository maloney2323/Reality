import {createHash} from 'node:crypto';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const states=['BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION','BACKLOG_READ_ONLY_REVIEW_READY',
 'BACKLOG_READ_ONLY_CONSENT_RECORDED','BACKLOG_READ_ONLY_CONSENT_REVOKED'];
function approvedOwnerContext({session,db,env=process.env}={}){
 const owner=session?.user_id;
 if(!uuid.test(owner??'')||env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||!/^dpl_[A-Za-z0-9]{8,96}$/.test(env.VERCEL_DEPLOYMENT_ID??'')||
    db?.strictSecrets!==true||db.project!==project||db.url!=='https://'+project+'.supabase.co'||!db.secretKey)return null;
 let sessionHash;
 try{
  const parts=String(session.access_token??'').split('.');
  if(parts.length!==3||!parts[2]||!parts[1]||parts[1].length>16000)return null;
  const x=JSON.parse(Buffer.from(parts[1],'base64url').toString('utf8'));
  if(x.sub!==owner||!uuid.test(x.session_id??''))return null;
  sessionHash='sha256:'+createHash('sha256').update('work-backlog-review|'+project+'|'+owner+'|'+x.session_id).digest('hex');
 }catch{return null;}
 return {p_owner:owner,p_deployment:env.VERCEL_DEPLOYMENT_ID,p_session:sessionHash};
}
export function exactWorkFundedCapability(env=process.env){
 const capability=env.REALITY_ISOLATE_FUNDED_WORK_BATCH_CAPABILITY;
 return env.REALITY_ISOLATE_FUNDED_WORK_BATCH==='1'&&/^[a-f0-9]{64}$/.test(capability??'')?
  {capability,digest:'sha256:'+createHash('sha256').update(capability).digest('hex')}:null;
}
export async function exactFundedBacklogBatchConsent({session,db,env=process.env,action,fingerprint=null,capCents,call,now=Date.now}={}){
 const context=approvedOwnerContext({session,db,env});
 const cap=exactWorkFundedCapability(env);
 if(!context||!cap||typeof call!=='function'||!['prepare','approve'].includes(action)||
    (action==='prepare'?fingerprint!==null:!sha.test(fingerprint??''))||
    !Number.isSafeInteger(capCents)||capCents<1||capCents>10000)return null;
 const r=await call(db,'reality_isolate_work_batch_funded_consent_v1',{
  ...context,p_action:action,p_cap_cents:capCents,p_fingerprint:fingerprint,p_capability_sha256:cap.digest
 },{timeoutMs:3500});
 const expires=Date.parse(r?.expires_at);
 if(r?.cap_cents!==capCents||r.execution_authorized!==false||!Number.isFinite(expires)||expires<=now())return null;
 const safe={status:r.status,cap_cents:capCents,currency:'USD',expires_at:r.expires_at,
  model_spend_authorized:r.model_spend_authorized,execution_authorized:false};
 if(action==='prepare'){
  if(r.status!=='WORK_BATCH_FUNDED_REVIEW_READY'||r.model_spend_authorized!==false||r.currency!=='USD'||r.finding_count!==128||
     ![r.approval_fingerprint,r.inventory_sha256,r.manifest_sha256].every(x=>sha.test(x??'')))return null;
  const optional=r.optional_context??[];
  if(!Array.isArray(optional)||optional.length>4||
     optional.some(x=>!x||!['HISTORICAL_JUDGMENT','VERIFIED_LESSON','VERIFIED_SETTLEMENT_LESSON'].includes(x.kind)||
      typeof x.source_ref!=='string'||!x.source_ref.trim()||x.source_ref.length>240||
      /[\u0000-\u001f\u007f]/u.test(x.source_ref)||!sha.test(x.receipt??''))||
     new Set(optional.map(x=>x.receipt)).size!==optional.length)return null;
  return {...safe,finding_count:128,approval_fingerprint:r.approval_fingerprint,
   inventory_sha256:r.inventory_sha256,manifest_sha256:r.manifest_sha256,
   optional_context:optional.map(({kind,source_ref,receipt})=>({kind,source_ref,receipt}))};
 }
 if(r.status!=='WORK_BATCH_FUNDED_CONSENT_RECORDED'||r.model_spend_authorized!==true||
    !uuid.test(r.trial_id??'')||!sha.test(r.approval_receipt_sha256??''))return null;
 return {...safe,approval_receipt_sha256:r.approval_receipt_sha256};
}
export async function exactBacklogBatchConsent({session,db,env=process.env,action,fingerprint=null,call}={}){
 const context=approvedOwnerContext({session,db,env});
 if(!context||!['read','approve','revoke'].includes(action)||(action==='read'?fingerprint!==null:!sha.test(fingerprint??''))||
    typeof call!=='function')return null;
 const r=await call(db,'reality_isolate_work_backlog_batch_consent_v1',{...context,p_action:action,p_fingerprint:fingerprint},{timeoutMs:3500});
 const approved=r?.status==='BACKLOG_READ_ONLY_CONSENT_RECORDED';
 if(!states.includes(r?.status)||!sha.test(r.inventory_sha256??'')||!sha.test(r.manifest_sha256??'')||!sha.test(r.scope_fingerprint??'')||
    !Number.isSafeInteger(r.finding_count)||r.finding_count<1||r.finding_count>1000||
    !Number.isSafeInteger(r.source_count)||r.source_count<1||r.source_count>r.finding_count||
    !Number.isSafeInteger(r.settled_no_replay_count)||r.settled_no_replay_count<0||r.settled_no_replay_count>r.finding_count||
    !Number.isSafeInteger(r.not_current_count)||r.not_current_count<0||
    !Number.isSafeInteger(r.unresolved_count)||r.unresolved_count<0||
    r.unresolved_count+r.not_current_count+r.settled_no_replay_count!==r.finding_count||
    r.max_read_intents!==r.finding_count*2||r.read_only!==true||r.independent_verification_in_scope!==true||
    !['model_spend_authorized','job_started','shift_authorized','installation_authorized','external_writes_authorized'].every(k=>r[k]===false)||
    (r.status==='BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION'?r.binding_expires_at!==null:!Number.isFinite(Date.parse(r.binding_expires_at)))||
    (approved?(!sha.test(r.receipt??'')||!Number.isFinite(Date.parse(r.consent_expires_at))||
     Date.parse(r.consent_expires_at)>Date.parse(r.binding_expires_at)):r.receipt!==null)||
    (action!=='read'&&r.scope_fingerprint!==fingerprint)||(action==='approve'&&!approved)||
    (action==='revoke'&&r.status!=='BACKLOG_READ_ONLY_CONSENT_REVOKED'))return null;
 return {status:r.status,inventory_sha256:r.inventory_sha256,manifest_sha256:r.manifest_sha256,scope_fingerprint:r.scope_fingerprint,
  finding_count:r.finding_count,source_count:r.source_count,settled_no_replay_count:r.settled_no_replay_count,
  unresolved_count:r.unresolved_count,not_current_count:r.not_current_count,max_read_intents:r.max_read_intents,binding_expires_at:r.binding_expires_at,consent_expires_at:r.consent_expires_at,
  receipt:r.receipt,read_only:true,independent_verification_in_scope:true,model_spend_authorized:false,
  job_started:false,shift_authorized:false,installation_authorized:false,external_writes_authorized:false};
}
