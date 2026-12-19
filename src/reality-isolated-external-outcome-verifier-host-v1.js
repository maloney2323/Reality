import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-external-universe-inquiry-queue-v1.js';
import {bindGitHubActionsTestOutcome,preflightPublicPpfGitHubJob,PUBLIC_PPF_RELEASE_JOB_REF} from './reality-github-actions-test-outcome-v1.js';
import {returnVerifiedReleaseExperience} from './reality-governed-auto-trigger-v1.0.js';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindLedgerIndependentExternalOutcomeReadback} from './reality-independent-external-outcome-readback-v1.js';

const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[0-9a-f]{64}$/;
const provider=/^[a-z][a-z0-9-]{1,63}$/;
export const EXTERNAL_OUTCOME_TOPIC='reality-universe-independent-outcome-v1';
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
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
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
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)throw unavailable();
 let configured;
 try{configured=JSON.parse(env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER||'null');}
 catch{throw unavailable();}
 // Keep the original single-target form. A deployment can also carry a
 // bounded set of separately attested scopes, without rebinding it for each
 // outcome. The notice can only select an already configured exact target.
 const bindings=Array.isArray(configured)?configured:[configured];
 if(bindings.length===0||bindings.length>16)throw unavailable();
 const auth=privateChatConfig(env);
 const byTarget=new Map();
 for(const cfg of bindings){
  const binding=bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable});
  if(byTarget.has(binding.key))throw unavailable();
  byTarget.set(binding.key,binding);
 }
 const queue=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient();
 return {callback:queue.handleNodeCallback((notice,metadata)=>{
  if(metadata?.topicName!==EXTERNAL_OUTCOME_TOPIC||!uuid.test(notice?.owner_id??'')||
     !uuid.test(notice?.target_observation_id??'')||!sha.test(notice?.target_receipt_sha256??''))
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  const binding=byTarget.get(targetKey(notice.owner_id,notice.target_observation_id));
  if(!binding||binding.receipt!==notice.target_receipt_sha256||binding.until<=now())
   return noEffect('EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
  return binding.run(notice,queue);
 },{retry:()=>({afterSeconds:35})})};
}

const targetKey=(owner,target)=>owner+':'+target;
function bindExactTarget(cfg,{auth,env,fetchImpl,now,readDatabase,unavailable}){
 const github=cfg?.source_system==='github-actions';
 const publicPpf=cfg?.public_ppf_release_job===true;
 if(publicPpf&&(!github||cfg.source_ref!==PUBLIC_PPF_RELEASE_JOB_REF||cfg.access_token!=null))throw unavailable();
 let url;
 if(github&&cfg.proof_url!=null)throw unavailable();
 if(!github){try{url=new URL(cfg?.proof_url);}catch{throw unavailable();}}
 const {owner,target,receipt,allowance,source_system,source_ref,attestation,access_token}=cfg;
 const until=Date.parse(cfg.expires_at);
 if(!uuid.test(owner)||!uuid.test(target)||!sha.test(receipt)||!uuid.test(allowance)||
    !(/^[a-f0-9]{64}$/).test(attestation)||!provider.test(source_system)||source_system==='google-calendar'||
    typeof source_ref!=='string'||source_ref.length>1024||/[\x00-\x1f\x7f]/.test(source_ref)||
    !source_ref.startsWith('provider:'+source_system+':')||source_ref.length<=10+source_system.length||
    (!github&&(url.protocol!=='https:'||url.username||url.password||url.hash))||
    (!publicPpf&&(typeof access_token!=='string'||!(/^[\x21-\x7e]{1,4096}$/).test(access_token)))||
    !Number.isFinite(until))throw unavailable();
 const db=readDatabase({user_id:owner,config:auth},env);
 if(db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey||
    (!github&&url.origin===new URL(auth.url).origin))throw unavailable();
 const ledger={async query(sql,args){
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
  return {rows:[{value:await readLedger(phase,payload)}]};
 }};
 async function readLedger(phase,payload){
  const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_owner:owner,p_target:target,p_receipt:receipt,p_phase:phase,p_payload:payload})
  });
  if(!r?.ok)throw Error('EXTERNAL_OUTCOME_VERIFIER_LEDGER_UNAVAILABLE');
  return json(r,16384);
 }
 const githubReader=github?bindGitHubActionsTestOutcome({sourceRef:source_ref,
  expectedConclusion:cfg.github_expected_conclusion,accessToken:access_token,publicPpf,fetchImpl,now,json}):null;
 if(github&&!githubReader)throw unavailable();
 const readers=new Map([[source_system,async scope=>{
  if(scope.owner_id!==owner||scope.target_observation_id!==target||scope.target_receipt_sha256!==receipt||
     scope.source_grant_id!==allowance||scope.source_system!==source_system||scope.source_ref!==source_ref||
     until<=now())return null;
  if(githubReader)return githubReader(scope);
  const r=await fetchImpl(url.href,{
   method:'GET',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{authorization:'Bearer '+access_token,accept:'application/json'}
  });
  if(!r?.ok){
   if([401,403,404,410].includes(r?.status))return null;
   throw Error('INDEPENDENT_OUTCOME_SOURCE_UNAVAILABLE');
  }
  return json(r,8192);
 }]]);
 const verify=bindLedgerIndependentExternalOutcomeReadback({ledger,sourceReaders:readers,now});
 const publish=cfg.publish_correction_wakes===true?async(queue,receipt_sha256)=>{
  for(let page=0;page<8;page++){
   if(until<=now())return;
   const batch=await readLedger('dispatch',{receipt_sha256});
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
    const ack=await readLedger('ack',{receipt_sha256,wake_id:wake.event_id});
    if(ack?.status!=='CORRECTION_WAKE_PUBLISHED')throw Error('CORRECTION_WAKE_ACK_UNCONFIRMED');
   }
  }
  throw Error('CORRECTION_WAKE_BATCH_REMAINING');
 }:null;
 const run=async (notice,queue)=>{
  const result=await verify(notice);
  if(result.status!=='EXTERNAL_OUTCOME_VERIFICATION_RECORDED')return result;
  if(publish)await publish(queue,result.receipt_sha256);
  if(!publicPpf)return result;
  const reference={verification_id:result.verification_id,receipt_sha256:result.receipt_sha256};
  const experience=await returnVerifiedReleaseExperience({result,owner,target,receipt,sourceRef:source_ref,now,
   readExact:()=>until>now()?readLedger('ppf_experience',reference):null});
  if(experience.ppf_disposition!=='DISPROVEN'||until<=now())return experience;
  const hold=await readLedger('ppf_reconsideration',reference);
  if(hold?.status!=='PPF_EXACT_RELEASE_HOLD_RECORDED'||hold.target_observation_id!==target||
     hold.target_receipt_sha256!==receipt||hold.verification_receipt_sha256!==result.receipt_sha256||
     hold.verification_id!==result.verification_id||!sha.test(hold.decision_receipt_sha256??'')||
     hold.execution_authorized!==false||hold.installation_authorized!==false||
     hold.original_job_completed!==false||hold.production_changed!==false)return experience;
  return Object.freeze({...experience,ppf_reconsideration:hold.status,
   ppf_decision_receipt_sha256:hold.decision_receipt_sha256});
 };
 return {key:targetKey(owner,target),receipt,until,run};
}
