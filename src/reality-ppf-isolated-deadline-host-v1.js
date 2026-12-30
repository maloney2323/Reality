import {bindSavedWorkCalendarFreshEvidence} from './reality-calendar-evidence-queue-binding-v1.js';
import {createHmac} from 'node:crypto';
import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindRecoverableDeadlineIngress} from './reality-ppf-deadline-recoverable-ingress-v1.js';
import {DEADLINE_TOPIC} from './reality-ppf-deadline-delivery-adapter-v1.js';

const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const commands=new Map([
 ['saved-work-fresh','fresh'],
 ['select reality_internal.read_exact_ppf_saved_request_deadline_v1($1) as value','read'],
 ['select reality_internal.observe_ppf_saved_request_deadline_v1($1,$2) as value','observe'],
 ['select reality_internal.ppf_saved_request_universe_inquiry_v1($1,$2,$3,$4,$5,$6,$7,$8) as value','universe']
]);

// A delivery-only isolate: a pre-existing exact saved expectation and
// evidence-only grant remain necessary. This host cannot create either.
export async function configureIsolatedUniverseDeadline({
 env=process.env,fetchImpl=fetch,now=Date.now,makeQueue,readDatabase=resolvePrivateConversationDatabase
}={}){
 const unavailable=()=>Error('UNIVERSE_DEADLINE_DELIVERY_NOT_CONFIGURED');
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
    env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)throw unavailable();
 let config;
 try{config=JSON.parse(env.REALITY_ISOLATE_UNIVERSE_DEADLINE_DELIVERY||'{}')}catch{throw unavailable()}
 const {owner,attestation}=config??{};
 if(!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(owner??'')||
    !/^[0-9a-f]{64}$/.test(attestation??''))throw unavailable();
 const auth=privateChatConfig(env);
 const db=readDatabase({user_id:owner,config:auth},env);
 if(db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey)throw unavailable();
 const provider=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient();
 const queue={
  async send(){throw Error('UNIVERSE_DEADLINE_DELIVERY_IS_NOT_A_PUBLISHER');},
  handleNodeCallback(fn){
   return provider.handleNodeCallback((data,metadata)=>metadata?.topicName===DEADLINE_TOPIC?
    fn(data,metadata):{status:'UNIVERSE_DEADLINE_TOPIC_REJECTED'},{retry:()=>({afterSeconds:10})});
  }
 };
 const ledger={async query(sql,args){
  const operation=commands.get(sql);
  if(!operation)throw unavailable();
  const r=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_universe_deadline_delivery_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_owner:owner,p_op:operation,p_args:args})
  });
  if(!r?.ok)throw Error('UNIVERSE_DEADLINE_LEDGER_UNAVAILABLE');
  return {rows:[{value:await r.json()}]};
 }};
 const apiKey=String(env.REALITY_STANDALONE_OPENAI_API_KEY||'').trim();
 const review=apiKey?async context=>{
  const {reviewExactEmployeeInquiry}=await import('./reality-model-gateway-v0.1.js');
  return reviewExactEmployeeInquiry({...context,apiKey,fetchImpl});
 }:undefined;
 // Separate isolated transport credential; a deadline or learning link is
 // not authority to read a provider. The native gate still requires exact approval.
 let exactAccess;
 try{exactAccess=JSON.parse(env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS??'null')}catch{throw unavailable();}
 const transport=apiKey?bindSavedWorkCalendarFreshEvidence({owner,access:exactAccess,fetchImpl,now,
  invokeLedger:async(phase,payload)=>(await ledger.query('saved-work-fresh',[phase,payload])).rows[0].value}):undefined;
 const standaloneUniverseFresh=transport?{...transport,selectEvidence:async context=>{
  const {selectStandaloneUniverseEvidence}=await import('./reality-model-gateway-v0.1.js');
  return selectStandaloneUniverseEvidence({...context,apiKey,fetchImpl});
 }}:undefined;
 const ingress=bindRecoverableDeadlineIngress({environment:'preview',enabled:true,
  scope:'saved-request',standaloneUniverseBindings:apiKey?true:null,standaloneUniverseReview:review,standaloneUniverseFresh,
  deploymentId:env.VERCEL_DEPLOYMENT_ID,
  attestationKey:createHmac('sha256',attestation).update('isolated-universe-deadline-v1').digest(),ledger,queue,now});
 return {callback:ingress.queueCallback};
}
