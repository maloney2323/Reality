import {createHash,randomUUID} from 'node:crypto';
import {bindPpfOpenAiTrial} from './reality-isolate-ppf-openai-trial-v1.js';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const sha=/^sha256:[0-9a-f]{64}$/;
const scope='txqgqqievsttobujcsli';
const draftFlag='REALITY_ISOLATE_ORDINARY_CHAT_REVIEW';
const digest=s=>'sha256:'+createHash('sha256').update(s).digest('hex');
const subset=(value,allowed)=>value&&typeof value==='object'&&!Array.isArray(value)&&Object.keys(value).every(k=>allowed.includes(k));
const fields=['conversation_id','request_id','message'];

export function trialChatRoute({method,query,body,owner,trial,isDiscovery}={}){
 if(method!=='POST'||!trial)return 'unchanged';
 if(owner!==trial.owner||!subset(query??{},fields.slice(0,2))||
    !Object.entries(query??{}).every(([k,v])=>v===body?.[k]))return 'denied';
 if(subset(body,[...fields,'discovery_question'])&&Object.hasOwn(body,'discovery_question')&&
    body.discovery_question&&isDiscovery===true)return 'selected';
 return subset(body,fields)&&isDiscovery===false?'ordinary':'denied';
}

export async function ordinaryChatConsent({env=process.env,session,db,trial,call,
 conversationId,requestId,action,fingerprint=null,sourceRef=null}={}){
 const owner=session?.user_id;
 if(env[draftFlag]!=='1'||!trial||trial.owner!==owner||!uuid.test(owner??'')||
  env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!=='reality/isolated-openai-governance-gateway-20261108'||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==scope||env.REALITY_ISOLATE_GITHUB_DISCOVERY!=='1'||
  trial.deployment!==env.VERCEL_DEPLOYMENT_ID||!/^dpl_[A-Za-z0-9]{8,96}$/.test(trial.deployment??'')||
  db?.strictSecrets!==true||db.project!==scope||db.url!=='https://'+scope+'.supabase.co'||!db.secretKey||
  !uuid.test(conversationId??'')||!uuid.test(requestId??'')||!['read','approve','claim'].includes(action)||
  (action==='approve'?!sha.test(fingerprint??''):fingerprint!==null)||
  (action==='claim'?!/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i.test(sourceRef??''):sourceRef!==null)||
  typeof call!=='function')return null;
 let sessionId;
 try{
  const parts=String(session.access_token??'').split('.');
  if(parts.length!==3||!parts[2]||parts[1].length>16000)return null;
  const claims=JSON.parse(Buffer.from(parts[1],'base64url').toString('utf8'));
  if(claims.sub!==owner||!uuid.test(claims.session_id??''))return null;
  sessionId=claims.session_id;
 }catch{return null;}
 const lease=action==='claim'?randomUUID():null;
 const reply=await call(db,'reality_isolate_ordinary_chat_consent_v1',{
  p_owner:owner,p_deployment:trial.deployment,p_session_sha256:digest('exact-ordinary-chat|'+scope+'|'+owner+'|'+sessionId),
  p_conversation:conversationId,p_request:requestId,p_action:action,p_fingerprint:fingerprint,
  p_message:sourceRef?.split(':').at(-1)??null,p_lease:lease},{timeoutMs:3500});
 if(!reply||reply.conversation_id!==conversationId||reply.request_id!==requestId||
  reply.execution_authorized!==false||reply.installation_authorized!==false||reply.external_actions_authorized!==false||
  !sha.test(reply.fingerprint??'')||!Number.isFinite(Date.parse(reply.expires_at??'')))return null;
 if(action==='claim'){
  if(reply.status!=='ORDINARY_CHAT_CLAIMED'||reply.lease_id!==lease||!uuid.test(reply.consent_id??''))return null;
  // The shared cap is checked natively before any provider request. This
  // distinct credential scope reuses the verified project, not GitHub consent.
  return bindPpfOpenAiTrial({trial:{...trial,trial:reply.consent_id},db,owner,lane:'chat',
   ordinaryChat:{lease}});
 }
 if(!['ORDINARY_CHAT_APPROVAL_REQUIRED','ORDINARY_CHAT_APPROVED','ORDINARY_CHAT_ALREADY_STARTED'].includes(reply.status)||
  (action==='approve'&&(reply.status!=='ORDINARY_CHAT_APPROVED'||reply.fingerprint!==fingerprint)))return null;
 return {status:reply.status,conversation_id:conversationId,request_id:requestId,
  fingerprint:reply.fingerprint,expires_at:reply.expires_at,maximum_usd:'1.00',maximum_calls:8,
  execution_authorized:false,installation_authorized:false,external_actions_authorized:false};
}
