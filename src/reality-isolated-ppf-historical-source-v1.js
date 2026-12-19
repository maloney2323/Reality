// Historical PPF source authority is private, exact and separately revocable.
import {timingSafeEqual} from 'node:crypto';
import {readIsolatedPpfHistoricalSourceReview} from './reality-isolated-rehearsal-review-v1.js';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';

const envKey='REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW';
const project='txqgqqievsttobujcsli';
const benchmarkBroker='https://hvkfreoagbrphwghjajw.supabase.co/functions/v1/reality-signed-maintenance-repair-source-broker-v1';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const isKey=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const same=(a,b)=>typeof a==='string'&&typeof b==='string'&&/^Bearer [a-f0-9]{64}$/.test(a)&&a.length===b.length&&
 timingSafeEqual(Buffer.from(a),Buffer.from(b));
const matched=(a,b)=>Object.entries(b).every(([key,value])=>a?.[key]===value);
const blocked=status=>Object.freeze({status,owner_approval_ready:false,read_only:true,
 performed_source_read:false,provider_read_authorized:false,source_read_authorized:false,
 model_inquiry_authorized:false,shift_started:false,approval_recorded:false,
 execution_authorized:false,installation_authorized:false,original_reopened:false,production_changed:false});
function config(env,kind){
 let cfg;
 try{cfg=JSON.parse(env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_ACCESS||'null');}catch{return null;}
 if(!cfg||cfg.qualification_deployment_id!==env.VERCEL_DEPLOYMENT_ID||
    cfg?.qualification_revision!==env.VERCEL_GIT_COMMIT_SHA)return null;
 if(kind==='ledger'){
  if(cfg.ledger?.broker_url!==benchmarkBroker||!isKey(cfg.ledger.transport_key)||
     !isKey(cfg.ledger.callback_key)||cfg.ledger.transport_key===cfg.ledger.callback_key||
     typeof cfg.ledger.platform_invocation_key!=='string'||
     !/^sb_publishable_[A-Za-z0-9_-]{12,100}$/.test(cfg.ledger.platform_invocation_key))return null;
  return cfg.ledger;
 }
 if(kind==='acceptance'&&cfg.acceptance?.existing_independent_verifier_only===true)return cfg.acceptance;
 return null;
}
function stateContext({env,kind,session,now}){
 if(!['ledger','acceptance'].includes(kind))return null;
 const transport=config(env,kind);
 if(!transport)return null;
 let owner,db;
 try{
  owner=JSON.parse(env[envKey]||'null')?.owner_id;
  if(!uuid.test(owner??''))return null;
  session??={user_id:owner,config:privateChatConfig(env)};
  db=resolvePrivateConversationDatabase(session,env);
 }catch{return null;}
 const review=readIsolatedPpfHistoricalSourceReview({env,session,now});
 if(!review||session.user_id!==owner||db?.project!==project||db.strictSecrets!==true||
    db.url!==session.config.url)return null;
 const facet=kind==='ledger'?review.ledger_scope:review.outcome_scope;
 if(transport.scope_fingerprint!==facet.scope_fingerprint)return null;
 if(kind==='acceptance'){
  const expected=sourceReference(facet);
  let links;
  try{links=JSON.parse(env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER||'null');}catch{return null;}
  links=(Array.isArray(links)?links:[links]).filter(x=>x?.owner===owner&&x.source_ref===expected);
  if(links.length!==1||links[0].historical_ppf_acceptance!==true||links[0].source_system!=='github-actions'||
     links[0].adaptive_rechecks===true||links[0].public_ppf_release_job===true||
     !uuid.test(links[0].allowance??'')||!uuid.test(links[0].target??'')||!isKey(links[0].attestation)||
     !/^sha256:[a-f0-9]{64}$/.test(links[0].receipt??'')||typeof links[0].access_token!=='string'||
     !/^[!-~]{1,4096}$/.test(links[0].access_token)||links[0].github_expected_conclusion!=='success'||
     !Number.isFinite(Date.parse(links[0].expires_at))||Date.parse(links[0].expires_at)<=now())return null;
 }
 return {transport,db,review,facet,scope:{
  owner_id:owner,review_fingerprint:review.scope_fingerprint,scope_fingerprint:facet.scope_fingerprint,
  qualification_deployment_id:env.VERCEL_DEPLOYMENT_ID,qualification_revision:env.VERCEL_GIT_COMMIT_SHA,source_kind:kind
 }};
}
async function getGrant(c,action,{call,fetchImpl,now}){
 const s=c.scope;
 const r=await call(c.db,'reality_isolate_ppf_historical_source_grant_v1',{
  p_owner:s.owner_id,p_review:s.review_fingerprint,p_scope:s.scope_fingerprint,
  p_deployment:s.qualification_deployment_id,p_revision:s.qualification_revision,p_kind:s.source_kind,p_action:action
 },{fetchImpl});
 if(!matched(r,s)||!['AVAILABLE','CURRENT','REVOKED','EXPIRED'].includes(r.status)||
    r.read_only!==true||r.performed_source_read!==false||r.execution_authorized!==false||
    r.installation_authorized!==false||r.original_reopened!==false||r.production_changed!==false)return null;
 if(r.status==='CURRENT'&&(!uuid.test(r.grant_id??'')||!Number.isFinite(Date.parse(r.expires_at))||
    Date.parse(r.expires_at)<=now()||Date.parse(r.expires_at)>now()+30*60*1000))return null;
 return r;
}
export async function historicalPpfChatScopeDecision({
 session,body,env=process.env,now=Date.now,call=shiftRpc,fetchImpl=fetch
}={}){
 if(!body||Object.keys(body).sort().join(',')!=='action,scope_fingerprint,source_kind'||
    !['inspect','approve','read','revoke'].includes(body.action)||!['ledger','acceptance'].includes(body.source_kind))
  return null;
 const review=readIsolatedPpfHistoricalSourceReview({env,session,now});
 const facet=body.source_kind==='ledger'?review?.ledger_scope:review?.outcome_scope;
 if(!facet||body.scope_fingerprint!==facet.scope_fingerprint)return null;
 const c=stateContext({env,kind:body.source_kind,session,now});
 const no=blocked('EXACT_HISTORICAL_PPF_SOURCE_TRANSPORT_UNAVAILABLE');
 if(!c)return no;
 let grant;
 try{grant=await getGrant(c,body.action,{call,fetchImpl,now});}
 catch{
  if(body.action!=='approve')return no;
  // Lost approval acknowledgement can recover but never republish the write.
  try{grant=await getGrant(c,'read',{call,fetchImpl,now});}catch{return no;}
 }
 if(!grant)return no;
 return Object.freeze({...no,status:grant.status,owner_approval_ready:grant.status==='AVAILABLE',
  source_kind:body.source_kind,scope_fingerprint:facet.scope_fingerprint,
  approval_recorded:grant.status==='CURRENT',expires_at:grant.expires_at});
}
export async function historicalPpfBrokerGrantCheck({
 authorization,body,env=process.env,now=Date.now,call=shiftRpc,fetchImpl=fetch
}={}){
 if(!body||Object.keys(body).sort().join(',')!=='grant_id,scope_fingerprint'||
    !uuid.test(body.grant_id??''))return null;
 const c=stateContext({env,kind:'ledger',now});
 if(!c||body.scope_fingerprint!==c.scope.scope_fingerprint||
    !same(authorization,'Bearer '+c.transport.callback_key))return null;
 try{
  const g=await getGrant(c,'read',{call,fetchImpl,now});
  return g?.status==='CURRENT'&&g.grant_id===body.grant_id?g:null;
 }catch{return null;}
}
export async function readHistoricalPpfLedgerEvidence({
 ownerId,scopeFingerprint,env=process.env,now=Date.now,call=shiftRpc,fetchImpl=fetch
}={}){
 const c=stateContext({env,kind:'ledger',now});
 if(!c||c.scope.owner_id!==ownerId||c.scope.scope_fingerprint!==scopeFingerprint)
  return blocked('HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
 try{
  const before=await getGrant(c,'read',{call,fetchImpl,now});
  if(before?.status!=='CURRENT')return blocked('HISTORICAL_LEDGER_GRANT_NOT_CURRENT');
  const r=await fetchImpl(benchmarkBroker,{method:'POST',redirect:'error',cache:'no-store',
   signal:AbortSignal.timeout(8000),headers:{apikey:c.transport.platform_invocation_key,
    'x-reality-source-mode':'historical_ppf_ledger',
    'x-reality-historical-capability':'Bearer '+c.transport.transport_key,'content-type':'application/json'},
   body:JSON.stringify({mode:'historical_ppf_ledger',grant_id:before.grant_id,scope_fingerprint:scopeFingerprint})});
  const x=r.ok?await r.json():null, evidence=x?.evidence;
  const dateMatches=(a,b)=>Number.isFinite(Date.parse(a))&&Date.parse(a)===Date.parse(b);
  if(x?.status!=='EXACT_HISTORICAL_PPF_LEDGER_READ'||x.scope_fingerprint!==scopeFingerprint||
     x.read_only!==true||x.settlement_verified!==false||x.original_reopened!==false||x.production_changed!==false||
     !/^sha256:[a-f0-9]{64}$/.test(x.evidence_receipt_sha256??'')||!evidence||
     Object.keys(evidence).sort().join(',')!==
       'obligation_recorded_at,original_work_id,owner_id,source_proof_sha256,source_ref,source_review_attempt_id,source_review_recorded_at'||
     !matched(evidence,{owner_id:ownerId,original_work_id:c.facet.original_work_id,
      source_review_attempt_id:c.facet.source_review_attempt_id,source_ref:c.facet.source_ref,
      source_proof_sha256:c.facet.source_proof_sha256})||
     !dateMatches(evidence.obligation_recorded_at,c.facet.obligation_recorded_at)||
     !dateMatches(evidence.source_review_recorded_at,c.facet.source_review_recorded_at))
   return blocked('HISTORICAL_LEDGER_PROJECTION_UNVERIFIED');
  const after=await getGrant(c,'read',{call,fetchImpl,now});
  if(after?.status!=='CURRENT'||after.grant_id!==before.grant_id||after.expires_at!==before.expires_at)
   return blocked('HISTORICAL_LEDGER_GRANT_NOT_CURRENT');
  return Object.freeze({...blocked(x.status),evidence_receipt_sha256:x.evidence_receipt_sha256,
   evidence:Object.freeze({...evidence}),performed_source_read:true,settlement_verified:false,
   epistemic_status:'PRE_OUTCOME_RECORD_IDENTITY_ONLY',
   causal_judgment:'NOT_ESTABLISHED',eligible_learning:false});
 }catch{return blocked('HISTORICAL_LEDGER_READ_UNAVAILABLE');}
}

const sourceReference=f=>['provider:github-actions',f.repository,f.run_id,f.run_attempt,f.job_id,f.revision].join(':');
export function isDeclaredHistoricalPpfAcceptance({ownerId,sourceRef,env=process.env}={}){
 try{
  const m=JSON.parse(env[envKey]||'null');
  return m?.owner_id===ownerId&&m.outcome&&sourceReference(m.outcome)===sourceRef;
 }catch{return false;}
}
export function fenceHistoricalPpfAcceptance({
 ownerId,sourceRef,providerRead,env=process.env,now=Date.now,call=shiftRpc,fetchImpl=fetch
}={}){
 const c=stateContext({env,kind:'acceptance',now});
 if(!c||c.scope.owner_id!==ownerId||typeof providerRead!=='function')return null;
 const f=c.facet;
 const exact=sourceReference(f);
 if(sourceRef!==exact)return null;
 return async requested=>{
  if(requested?.owner_id!==ownerId||requested.source_ref!==exact||
     requested.source_system!=='github-actions')return null;
  try{
   const before=await getGrant(c,'read',{call,fetchImpl,now});
   if(before?.status!=='CURRENT')return null;
   const proof=await providerRead(requested);
   const after=await getGrant(c,'read',{call,fetchImpl,now});
   return proof&&after?.status==='CURRENT'&&after.grant_id===before.grant_id&&
    after.expires_at===before.expires_at?proof:null;
  }catch{return null;}
 };
}

//
// The independent verifier uses this on every native phase. The database
// ties the historical grant lock to its existing evidence-only operation.
export function bindHistoricalPpfAcceptanceLedger({
 ownerId,sourceRef,env=process.env,now=Date.now,call=shiftRpc,fetchImpl=fetch
}={}){
 const c=stateContext({env,kind:'acceptance',now});
 if(!c||c.scope.owner_id!==ownerId||sourceRef!==sourceReference(c.facet))return null;
 return async (phase,payload,pins)=>{
  const grant=await getGrant(c,'read',{call,fetchImpl,now});
  if(grant?.status!=='CURRENT')return null;
  return call(c.db,'reality_isolate_ppf_historical_outcome_v1',{
   p_owner:c.scope.owner_id,p_review:c.scope.review_fingerprint,p_scope:c.scope.scope_fingerprint,
   p_deployment:c.scope.qualification_deployment_id,p_revision:c.scope.qualification_revision,
   p_grant:grant.grant_id,p_capability:pins.attestation,p_target:pins.target,p_receipt:pins.receipt,
   p_phase:phase,p_payload:payload
  },{fetchImpl});
 };
}
