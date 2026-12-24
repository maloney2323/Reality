import {bindConfiguredExactWorkVerifierLocalWake} from './bind-exact-work-verifier-wake-ports.mjs';
import {isIsolatedWorkVerifierRuntime} from './reality-exact-work-verifier-runtime-isolation-v1.mjs';
import {bindExactWorkLedger,acquireExactVerifierSession} from './reality-exact-work-verifier-scoped-ledger-v1.mjs';
import {bindWorkVerifierExactScope} from './reality-exact-work-verifier-binding-v1.mjs';
import {inspectInternalSignalTransfer} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {dispatchGovernedVerifierFollowup} from './reality-governed-auto-trigger-v1.0.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-external-universe-inquiry-queue-v1.js';
import {bindGitHubActionsTestOutcome,preflightPublicPpfGitHubJob,PUBLIC_PPF_RELEASE_JOB_REF} from './reality-github-actions-test-outcome-v1.js';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindLedgerIndependentExternalOutcomeReadback,EXTERNAL_OUTCOME_TOPIC} from './reality-independent-external-outcome-readback-v1.js';

const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const provider=/^[a-z][a-z0-9-]{1,63}$/;
export {EXTERNAL_OUTCOME_TOPIC};
import {returnVerifiedReleaseExperience} from './reality-governed-auto-trigger-v1.0.js';
const queries=new Map([
 ['select reality_internal.read_external_outcome_verification_target_v1($1,$2,$3) as value','target'],
 ['select reality_internal.read_exact_external_outcome_allowance_v1($1,$2,$3) as value','allowance'],
 ['select reality_internal.read_external_outcome_verifier_replay_v1($1,$2,$3,$4::jsonb) as value','replay'],
 ['select reality_internal.record_external_outcome_under_allowance_v1($1,$2,$3::jsonb,$4::jsonb) as value','record']
]);
const noEffect=status=>({status,execution_authorized:false});
const json=async(r,limit)=>{
 if(typeof r?.body?.getReader!=='function')throw Error('OUTCOME_READBACK_UNAVAILABLE');
 const reader=r.body.getReader();const decoder=new TextDecoder('utf-8',{fatal:true});
 let count=0,out='';
 try{
  for(;;){
   const {done,value}=await reader.read();
   if(done)break;
   if((count+=value.byteLength)>limit)throw Error('OUTCOME_READBACK_TOO_LARGE');
   out+=decoder.decode(value,{stream:true});
  }
  return JSON.parse(out+decoder.decode());
 }finally{void reader.cancel().catch(()=>{});}
};

// The outcome source is preconfigured on the independently controlled
// verifier deployment. The exact HTTPS read endpoint and scoped credential
// never come from a notice, the model, Calendar or an observation.
let publicProbe;
export async function checkIsolatedPublicPpfGitHubTransport({env=process.env,fetchImpl=fetch,now=Date.now}={}){
 if(env.REALITY_ISOLATE_GITHUB_DISCOVERY!==undefined||
  env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
  env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
  env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)return null;
 if(!publicProbe||publicProbe.until<=now()){
  publicProbe={until:now()+60000,
   result:preflightPublicPpfGitHubJob({fetchImpl,now,json}).catch(()=>null)};
 }
 return publicProbe.result;
}
export async function configureIsolatedIndependentOutcomeVerifier({
 env=process.env,fetchImpl=fetch,now=Date.now,makeQueue,readDatabase=resolvePrivateConversationDatabase
}={}){
 const unavailable=()=>Error('ISOLATED_EXTERNAL_OUTCOME_VERIFIER_NOT_CONFIGURED');
 if(env.REALITY_ISOLATE_GITHUB_DISCOVERY!==undefined||
    env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)throw unavailable();
 let configured,workProfile;
 try{
  configured=JSON.parse(env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER||'null');
  workProfile=JSON.parse(env.REALITY_ISOLATE_WORK_INDEPENDENT_VERIFIER_PROFILE||'null');
 }catch{throw unavailable();}
 // A Work profile runs only on its own isolated verifier deployment. Keep
 // its key and source separate from the legacy release/GitHub trial.
 if(workProfile&&(configured||!isIsolatedWorkVerifierRuntime(env,workProfile.verifier_deployment_id)))throw unavailable();
 const bindings=workProfile?[]:Array.isArray(configured)?configured:[configured];
 if((!workProfile&&bindings.length===0)||bindings.length>16)throw unavailable();
 const auth=workProfile?{url:'https://'+isolate+'.supabase.co'}:privateChatConfig(env);
 if(workProfile&&env.REALITY_WORK_VERIFIER_SUPABASE_URL!==auth.url)throw unavailable();
 let resolveWork, workLedger;
 if(workProfile){
  let proofOrigin;
  try{proofOrigin=new URL(workProfile.proof_url).origin;}catch{throw unavailable();}
  if(!env.VERCEL_URL||workProfile.verifier_deployment_id!==env.VERCEL_DEPLOYMENT_ID||
     proofOrigin==='https://'+env.VERCEL_URL||proofOrigin===new URL(auth.url).origin)throw unavailable();
  workLedger=bindExactWorkLedger({url:auth.url,publishableKey:env.REALITY_WORK_VERIFIER_PUBLIC_KEY,
   getVerifierAccessToken:()=>acquireExactVerifierSession({url:auth.url,env,expectedMachineId:workProfile.machine_id,fetchImpl}),
   fetchImpl,readJson:json});
  if(!workLedger)throw unavailable();
  resolveWork=bindWorkVerifierExactScope({profile:workProfile,now,
   invokeAllowance:(exact,capability)=>workLedger(exact,capability,'allowance')});
  if(!resolveWork)throw unavailable();
 }
 const byTarget=new Map(),byRound=new Map();
 for(const cfg of bindings){
  if(cfg?.source_system==='reality-independent-work-review'||cfg?.exact_work_review===true)throw unavailable();
  const binding=bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable});
  const map=binding.round?byRound:byTarget;
  const key=binding.round?binding.key+':'+binding.round:binding.key;
  if(map.has(key))throw unavailable();
  map.set(key,binding);
 }
 const queue=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient();
 const workWake=resolveWork?bindConfiguredExactWorkVerifierLocalWake({env,verifierProfile:workProfile,resolveExactVerifierScope:resolveWork,queue,now}):null;
 return {workWake,callback:queue.handleNodeCallback(async(notice,metadata)=>{
  if(metadata?.topicName!==EXTERNAL_OUTCOME_TOPIC||!uuid.test(notice?.owner_id??'')||
     !uuid.test(notice?.target_observation_id??'')||!sha.test(notice?.target_receipt_sha256??''))
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  const target=targetKey(notice.owner_id,notice.target_observation_id);
  const adaptive=notice.kind==='VERIFIER_ADAPTIVE_EXACT_CHECK';
  if(adaptive && (Object.keys(notice).length!==6 || !uuid.test(notice.trigger_event_id??'') ||
     !sha.test(notice.verdict_receipt_sha256??'')))
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  let binding=(adaptive?byRound.get(target+':'+notice.trigger_event_id+':'+notice.verdict_receipt_sha256):null)??byTarget.get(target);
  if(!binding&&!adaptive&&resolveWork){
   const exact=await resolveWork(notice);
   if(exact)binding=bindExactTarget({...exact,exact_work_review:true},{auth,env,fetchImpl,now,readDatabase,unavailable,workLedger});
  }
  if(!binding||binding.receipt!==notice.target_receipt_sha256||binding.until<=now()||(adaptive&&!binding.runAdaptive))
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  const result=adaptive?binding.runAdaptive(notice):binding.run(notice);
  return result.then(async outcome=>{
   if(binding.publish&&outcome.status==='EXTERNAL_OUTCOME_VERIFICATION_RECORDED')await binding.publish(queue,outcome.receipt_sha256);
   // A recovered outcome uses the same receipt and existing queue dedupe key.
   if(!adaptive&&binding.publishForecast&&outcome.status==='EXTERNAL_OUTCOME_VERIFICATION_RECORDED')
    await binding.publishForecast(queue,outcome.receipt_sha256);
   if(adaptive&&binding.publishFollowup&&['ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED'].includes(outcome.status))
    await binding.publishFollowup(queue,notice);
   return !adaptive&&binding.projectPublicResult?binding.projectPublicResult(outcome):outcome;
  });
 },{retry:()=>({afterSeconds:35})})};
}

const targetKey=(owner,target)=>owner+':'+target;
function bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable,workLedger}){
 const github=cfg?.source_system==='github-actions';
 const work=cfg?.exact_work_review===true;
 if(work!==(cfg?.source_system==='reality-independent-work-review'))throw unavailable();
 const publicPpf=cfg?.public_ppf_release_job===true;
 if(publicPpf&&(!github||cfg.source_ref!==PUBLIC_PPF_RELEASE_JOB_REF||cfg.access_token!=null||cfg.adaptive_rechecks===true))throw unavailable();
 let url;
 if(github&&cfg.proof_url!=null)throw unavailable();
 if(!github){try{url=new URL(cfg?.proof_url);}catch{throw unavailable();}}
 const {owner,target,receipt,allowance,source_system,source_ref,attestation,access_token}=cfg;
 const until=Date.parse(cfg.expires_at);
 const roundConfigured=cfg.trigger_event_id!=null||cfg.verdict_receipt_sha256!=null;
 if(roundConfigured&&(cfg.adaptive_rechecks!==true||!uuid.test(cfg.trigger_event_id??'')||
    !sha.test(cfg.verdict_receipt_sha256??'')))throw unavailable();
 const round=roundConfigured?cfg.trigger_event_id+':'+cfg.verdict_receipt_sha256:null;
 if(!uuid.test(owner)||!uuid.test(target)||!sha.test(receipt)||!uuid.test(allowance)||
    !(/^[a-f0-9]{64}$/).test(attestation)||(!work&&!provider.test(source_system))||source_system==='google-calendar'||
    typeof source_ref!=='string'||source_ref.length>1024||/[\x00-\x1f\x7f]/.test(source_ref)||
    !source_ref.startsWith('provider:'+source_system+':')||source_ref.length<=10+source_system.length||
    (!github&&(url.protocol!=='https:'||url.username||url.password||url.hash))||
    (!publicPpf&&(typeof access_token!=='string'||!(/^[\x21-\x7e]{1,4096}$/).test(access_token)))||
    !Number.isFinite(until))throw unavailable();
 if(!github&&url.origin===new URL(auth.url).origin)throw unavailable();
 const db=work?null:readDatabase({user_id:owner,config:auth},env);
 if(work?typeof workLedger!=='function':
    db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey)throw unavailable();
 const call=async(phase,p_payload)=>{
  if(work)return workLedger({owner_id:owner,target_observation_id:target,target_receipt_sha256:receipt},
    attestation,phase,p_payload);
  const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_owner:owner,p_target:target,p_receipt:receipt,p_phase:phase,p_payload})
  });
  if(!r?.ok)throw Error('EXTERNAL_OUTCOME_VERIFIER_LEDGER_UNAVAILABLE');
  return json(r,16384);
 };
 const bindLedger=invoke=>({async query(sql,args){
  const phase=queries.get(sql);
  if(!phase||args[0]!==owner||args[1]!==target||until<=now())return {rows:[]};
  let payload={};
  if(phase==='record'){
   const proof=JSON.parse(args[2]),current=JSON.parse(args[3]);
   if(proof.target_receipt_sha256!==receipt||current.source_grant_id!==allowance)return {rows:[]};
   payload={proof,allowance:current};
  }else{
   if(args[2]!==receipt)return {rows:[]};
   if(phase==='replay'){
    payload=JSON.parse(args[3]);
    if(payload.source_grant_id!==allowance)return {rows:[]};
   }
  }
  return {rows:[{value:await invoke(phase,payload)}]};
 }});
 const githubReader=github?bindGitHubActionsTestOutcome({sourceRef:source_ref,
  expectedConclusion:cfg.github_expected_conclusion,accessToken:access_token,publicPpf,fetchImpl,now,json}):null;
 if(github&&!githubReader)throw unavailable();
 if(cfg.historical_ppf_acceptance===true)throw unavailable();
 const readers=new Map([[source_system,async scope=>{
  if(scope.owner_id!==owner||scope.target_observation_id!==target||scope.target_receipt_sha256!==receipt||
     scope.source_grant_id!==allowance||scope.source_system!==source_system||scope.source_ref!==source_ref||
     until<=now())return null;
  if(githubReader)return githubReader(scope);
  // In Work mode the approved endpoint sees only the exact read locator
  // from native allowance, never the proposal text, model, or credentials
  // for the primary store. Fixed endpoint; no body and no redirects.
  const headers={authorization:'Bearer '+access_token,accept:'application/json'};
  if(work){
   headers['x-reality-work-review-mode']='exact-read-v1';
   headers['x-reality-review-owner']=scope.owner_id;
   headers['x-reality-review-target']=scope.target_observation_id;
   headers['x-reality-review-target-receipt']=scope.target_receipt_sha256;
   headers['x-reality-review-grant']=scope.source_grant_id;
   headers['x-reality-review-claim']=scope.target_claim_sha256;
  }
  const r=await fetchImpl(url.href,{
   method:'GET',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),headers
  });
  if(work&&(r?.redirected||r?.url!==url.href))throw Error('INDEPENDENT_WORK_REVIEW_ENDPOINT_MISMATCH');
  if(!r?.ok){
   if([401,403,404,410].includes(r?.status))return null;
   throw Error('INDEPENDENT_OUTCOME_SOURCE_UNAVAILABLE');
  }
  return json(r,8192);
 }]]);
 const bindRun=invoke=>bindLedgerIndependentExternalOutcomeReadback({ledger:bindLedger(invoke),sourceReaders:readers,now});
 const run=bindRun(call);
 const runAdaptive=cfg.adaptive_rechecks===true?async notice=>{
  const exact={owner_id:notice.owner_id,target_observation_id:notice.target_observation_id,
   target_receipt_sha256:notice.target_receipt_sha256};
  const identity={trigger_event_id:notice.trigger_event_id,verdict_receipt_sha256:notice.verdict_receipt_sha256};
  const inspectResult=result=>{
   if(['ADAPTIVE_CHECK_UNRESOLVED','ADAPTIVE_CHECK_VERDICT_UNCHANGED'].includes(result?.status)){
    inspectInternalSignalTransfer({inputs:[{source:'OPERATIONAL_CONTINUITY_READBACK',sourceRef:identity.verdict_receipt_sha256,
     value:{...exact,...identity,ledger_result:result}}],output:result,outputSource:'OPERATIONAL_CONTINUITY_READBACK',
     outputRef:receipt,observedAt:new Date(result.known_at_ms??now()).toISOString()});
   }
   return result;
  };
  const admission=await call('adaptive_admit',identity);
  if(admission?.status==='ADAPTIVE_CHECK_RECOVERED')return {...inspectResult(admission.result),recovered:true,execution_authorized:false};
  if(admission?.status!=='ADAPTIVE_CHECK_LEASED'||!uuid.test(admission.check_lease_id??''))
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  const envelope={...identity,check_lease_id:admission.check_lease_id};
  let terminal;
  const result=await bindRun(async(phase,operation)=>{
   const value=await call('adaptive_'+phase,{...envelope,operation});
   if(['ADAPTIVE_CHECK_SAME_VERDICT','ADAPTIVE_CHECK_RESULT_RECORDED'].includes(value?.status)){terminal=value.result;return null;}
   return value;
  })(exact);
  if(terminal)return inspectResult(terminal);
  if(result.status==='EXTERNAL_OUTCOME_NOT_ESTABLISHED'||result.status==='EXTERNAL_OUTCOME_READ_BASIS_CHANGED'){
   const recorded=await call('adaptive_unresolved',{...envelope,operation:{status:result.status,
    ...(result.reason?{reason:result.reason}:{})}});
   if(recorded?.status==='ADAPTIVE_CHECK_UNRESOLVED')return inspectResult(recorded);
  }
  return result;
 }:null;
 const publish=cfg.publish_correction_wakes===true?async(queue,receipt_sha256)=>{
  for(let page=0;page<8;page++){
   if(until<=now())return;
   const batch=await call('dispatch',{receipt_sha256});
   if(batch===null)return;
   if(batch.status!=='CORRECTION_WAKES_READY'||batch.receipt_sha256!==receipt_sha256||
     batch.execution_authorized!==false||!Array.isArray(batch.wakes)||batch.wakes.length>16)throw unavailable();
   if(batch.wakes.length===0)return;
   for(const wake of batch.wakes){
    if(wake?.kind!=='VERIFIED_VERDICT_CORRECTION'||wake.owner_id!==owner||wake.evidence_receipt_sha256!==receipt_sha256||
     !uuid.test(wake.event_id??'')||!uuid.test(wake.affected_event_id??'')||Object.keys(wake).length!==6||typeof wake.source_ref!=='string'||
     !wake.source_ref.length||wake.source_ref.length>1024)throw unavailable();
    const sent=await queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,wake,{
      idempotencyKey:'verified-correction:'+wake.event_id,retentionSeconds:86400
    });
    if(typeof sent?.messageId!=='string'||!sent.messageId)throw Error('CORRECTION_QUEUE_RECEIPT_UNCONFIRMED');
    const ack=await call('ack',{receipt_sha256,wake_id:wake.event_id});
    if(ack?.status!=='CORRECTION_WAKE_PUBLISHED')throw Error('CORRECTION_WAKE_ACK_UNCONFIRMED');
   }
  }
  throw Error('CORRECTION_WAKE_BATCH_REMAINING');
 }:null;
 const publishFollowup=cfg.publish_adaptive_followup===true?async(queue,notice)=>{
  const trigger=notice.trigger_event_id,verdict=notice.verdict_receipt_sha256;
  const ready=await call('adaptive_followup',{trigger_event_id:trigger,verdict_receipt_sha256:verdict});
  await dispatchGovernedVerifierFollowup({ready,owner,trigger,verdict,
   publish:(next,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,next,options)});
 }:null;
 const publishForecast=cfg.publish_forecast_rechecks===true?async(queue,receipt_sha256)=>{
  if(until<=now() || !sha.test(receipt_sha256??''))return;
  const ready=await call('forecast_recheck_ready',{receipt_sha256});
  await dispatchGovernedVerifierFollowup({ready,owner,trigger:target,verdict:receipt_sha256,
   publish:(next,options)=>queue.send(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,next,options)});
 }:null;
 const projectPublicResult=publicPpf?async result=>{
  if(result.status!=='EXTERNAL_OUTCOME_VERIFICATION_RECORDED')return result;
  const reference={verification_id:result.verification_id,receipt_sha256:result.receipt_sha256};
  const experience=await returnVerifiedReleaseExperience({result,owner,target,receipt,sourceRef:source_ref,now,
   readExact:()=>until>now()?call('ppf_experience',reference):null});
  if(experience.ppf_disposition!=='DISPROVEN'||until<=now())return experience;
  const hold=await call('ppf_reconsideration',reference);
  if(hold?.status!=='PPF_EXACT_RELEASE_HOLD_RECORDED'||hold.target_observation_id!==target||
     hold.target_receipt_sha256!==receipt||hold.verification_receipt_sha256!==result.receipt_sha256||
     hold.verification_id!==result.verification_id||!sha.test(hold.decision_receipt_sha256??'')||
     hold.execution_authorized!==false||hold.installation_authorized!==false||
     hold.original_job_completed!==false||hold.production_changed!==false)return experience;
  return Object.freeze({...experience,ppf_reconsideration:hold.status,
   ppf_decision_receipt_sha256:hold.decision_receipt_sha256});
 }:null;
 return {key:targetKey(owner,target),round,receipt,until,run,runAdaptive,publish,publishFollowup,publishForecast,projectPublicResult};
}
