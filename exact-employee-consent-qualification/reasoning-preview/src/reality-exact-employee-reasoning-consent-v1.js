import {createHash} from 'node:crypto';
import {exactEmployeeEvidenceConsent} from './reality-exact-employee-evidence-consent-v1.js';
const sha=/^sha256:[0-9a-f]{64}$/;
const digest=value=>'sha256:'+createHash('sha256').update(value).digest('hex');

export async function exactEmployeeReasoningConsent({session,db,action,fingerprint=null,call,env=process.env}={}){
 const capability=env.REALITY_ISOLATE_EXACT_EMPLOYEE_REASONING_CAPABILITY;
 if(typeof call!=='function'||!['read','approve'].includes(action)||!(/^[0-9a-f]{64}$/.test(capability??''))||
    (action==='read'?fingerprint!==null:!sha.test(fingerprint??'')))return null;
 const evidence=await exactEmployeeEvidenceConsent({session,db,action:'read',env,call});
 if(evidence?.status!=='APPROVED_EXACT_SOURCE_PENDING_PUBLICATION'||evidence.publication_status!=='PUBLISHED')return null;

 const rpcSessionId=JSON.parse(Buffer.from(session.access_token.split('.')[1],'base64url').toString('utf8')).session_id;
 const response=await call(db,'reality_isolate_exact_employee_reasoning_consent_v1',{
  p_owner:session.user_id,p_deployment:env.VERCEL_DEPLOYMENT_ID,
  p_session_sha256:digest(db.project+'|employee-evidence|'+session.user_id+'|'+rpcSessionId),
  p_action:action,p_fingerprint:fingerprint,p_capability_sha256:digest(capability)},{timeoutMs:3500});
 const approved=response?.status==='APPROVED_EXACT_REASONING';
 if((approved? !sha.test(response.model_approval_receipt_sha256??''):
    response?.status!=='PENDING_EXACT_REASONING'||response.model_approval_receipt_sha256!==null)||
    response.model_authorized!==approved||response.execution_authorized!==false||response.installation_authorized!==false||
    response.checkpoint_id!==evidence.checkpoint_id||response.source_ref!==evidence.source_ref||
    !sha.test(response.fingerprint??'')||(action==='approve'&&(!approved||response.fingerprint!==fingerprint))||
    !Number.isFinite(Date.parse(response.expires_at??''))||Date.parse(response.expires_at)>Date.parse(evidence.expires_at))return null;
 return {status:response.status,checkpoint_id:evidence.checkpoint_id,source_ref:evidence.source_ref,
  fingerprint:response.fingerprint,expires_at:response.expires_at,model_approval_receipt_sha256:response.model_approval_receipt_sha256,
  model_authorized:approved,maximum_usd:'1.00',maximum_calls:8,
  execution_authorized:false,installation_authorized:false};
}
