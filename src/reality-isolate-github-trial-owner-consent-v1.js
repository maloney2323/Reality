import {createHash} from 'node:crypto';
import {githubTrialSourceExclusive,readPpfOpenAiTrial,PPF_TRIAL_MODEL} from './reality-isolate-ppf-openai-trial-v1.js';
export const GITHUB_OWNER_TRIAL_SCOPE='PPF-GITHUB-OWNER-TRIAL-01';
const exactReview='REVIEW_EXACT_CAPTURE_V1';
const project='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const ownSessionDigest=session=>{
 // The private Chat route validates this token with the existing Auth provider
 // first. Read only its verified session ID; never decode a browser-supplied token.
 try{
  const [,payload,signature]=String(session.access_token??'').split('.');
  if(!signature||!payload||payload.length>16000)return null;
  const verified=JSON.parse(Buffer.from(payload,'base64url').toString('utf8'));
  if(verified.sub!==session.user_id||!uuid.test(verified.session_id??''))return null;
  return 'sha256:'+createHash('sha256').update(project+'|'+session.user_id+'|'+verified.session_id).digest('hex');
 }catch{return null;}
};
export async function githubOwnerTrialConsent({session,db,action,fingerprint=null,call,env=process.env}={}){
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==project||
  !/^dpl_[A-Za-z0-9]{8,96}$/.test(env.VERCEL_DEPLOYMENT_ID??'')||
  !uuid.test(session?.user_id??'')||db?.project!==project||db?.url!=='https://'+project+'.supabase.co'||
  db.strictSecrets!==true||typeof call!=='function'||
  !['read','approve','revoke'].includes(action)||(action==='read'?fingerprint!==null:!sha.test(fingerprint??'')))return null;
 const sessionHash=ownSessionDigest(session);
 if(!sessionHash)return null;
 const state=await call(db,'reality_isolate_github_trial_owner_consent_v1',{
  p_owner:session.user_id,p_deployment:env.VERCEL_DEPLOYMENT_ID,p_session_sha256:sessionHash,p_action:action,p_fingerprint:fingerprint
 },{timeoutMs:4000});
 if(!state||!sha.test(state.scope_fingerprint??'')||!['PENDING','APPROVED','REVOKED'].includes(state.state)||
  !Number.isFinite(Date.parse(state.expires_at))||
  (state.approval_receipt!==null&&!sha.test(state.approval_receipt??'')))return null;
 return Object.freeze({kind:GITHUB_OWNER_TRIAL_SCOPE,repository:'maloney2323/Reality',repository_id:'1388852445',
  model:PPF_TRIAL_MODEL,maximum_usd:'1.00',scope_fingerprint:state.scope_fingerprint,
  advisory_review_scope:state.advisory_review_scope===exactReview?exactReview:null,
  expires_at:state.expires_at,state:state.state,approval_receipt:state.approval_receipt,
  trial_started:false,provider_called:false,installation_authorized:false});
}

// This explicit start is separate from consent. No locator comes from the browser.
export async function githubOwnerTrialFirstPublish({session,db,fingerprint,mode,call,configureHost,
 env=process.env}={}){
 if(env.REALITY_ISOLATE_PPF_DRAFT_REVIEW!=='1'||!['read','start'].includes(mode)||!sha.test(fingerprint??'')||
  typeof call!=='function'||db?.project!==project||db.url!=='https://'+project+'.supabase.co'||
  db.strictSecrets!==true||!uuid.test(session?.user_id??''))return null;
 const boundSession=ownSessionDigest(session);
 if(!boundSession)return null;
 let trial;
 try{
  if(!githubTrialSourceExclusive(env))return null;
  trial=readPpfOpenAiTrial(env);
 }catch{return null;}
 if(trial?.owner!==session.user_id)return null;
 const resolve=phase=>call(db,'reality_isolate_github_trial_first_publish_v1',{
  p_owner:session.user_id,p_deployment:trial.deployment,p_trial:trial.trial,
  p_session_sha256:boundSession,p_fingerprint:fingerprint,p_mode:phase
 },{timeoutMs:4000});
 const reply=status=>Object.freeze({status,provider_called:false,installation_authorized:false});
 const scoped=await resolve(mode);
 if(scoped?.status==='QUEUED')return reply('QUEUED');
 if(mode==='read')return scoped?.status==='READY'?reply('READY'):null;
 if(scoped?.status!=='READY_FOR_SEND'||!uuid.test(scoped.capture_id??'')||
  typeof configureHost!=='function')return null;
 try{
  const host=await configureHost({env});
  const delivered=await host.enqueueGitHubCapture(scoped.capture_id);
  if(delivered?.status!=='EXACT_GITHUB_CAPTURE_ENQUEUED')return reply('NOT_ADMITTED');
  const committed=await resolve('confirm');
  return reply(committed?.status==='QUEUED'?'QUEUED':'QUEUE_SEND_UNCONFIRMED');
 }catch{
  return reply('QUEUE_SEND_UNCONFIRMED');
 }
}
