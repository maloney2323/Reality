import {privateChatConfig} from './reality-private-chat-auth-v0.1.js';
import {resolvePrivateConversationDatabase} from './reality-private-chat-store-v0.1.js';
import {bindCalendarUniverseInquiry} from './reality-calendar-evidence-queue-binding-v1.js';
import {bindExternalUniverseEvidenceQueue} from './reality-external-universe-inquiry-queue-v1.js';
import {reviewExactEmployeeInquiry,selectStandaloneUniverseEvidence} from './reality-model-gateway-v0.1.js';

const isolate='txqgqqievsttobujcsli';
const branch='reality/isolated-openai-governance-gateway-20261108';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const phases=new Set(['claim','read','record','fresh_reserve','fresh_current','fresh_access','fresh_commit']);

// Consumption only. This route cannot configure Calendar, accept a Google
// notification, publish a queue message, approve work or set up authority.
export async function configureIsolatedExternalUniverse({
 env=process.env,fetchImpl=fetch,now=Date.now,makeQueue,readDatabase=resolvePrivateConversationDatabase
}={}){
 const unavailable=()=>Error('ISOLATED_EXTERNAL_UNIVERSE_NOT_CONFIGURED');
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==branch||
    env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!==isolate||!env.VERCEL_DEPLOYMENT_ID||
    !env.OPENAI_API_KEY||env.REALITY_ISOLATE_CEO_REVIEW_REHEARSAL)throw unavailable();
 let config;
 try{config=JSON.parse(env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY||'{}')}catch{throw unavailable()}
 const {owner,channel,attestation}=config??{};
 if(!uuid.test(owner??'')||!uuid.test(channel??'')||!(/^[0-9a-f]{64}$/).test(attestation??''))throw unavailable();
 const auth=privateChatConfig(env);
 const db=readDatabase({user_id:owner,config:auth},env);
 if(db?.strictSecrets!==true||db.project!==isolate||db.url!==auth.url||!db.secretKey)throw unavailable();
 // A dedicated, short-lived credential for this consented watch is optional.
 // Never fall back to a generic Google credential or a calendar selected by the model.
 let calendarAccess;
 try{calendarAccess=JSON.parse(env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS||'null')}catch{throw unavailable()}
 const readScopedProviderAccess=calendarAccess?.owner_id===owner&&calendarAccess.channel_id===channel&&
  uuid.test(calendarAccess.connection_id??'')&&typeof calendarAccess.calendar_id==='string'&&
  typeof calendarAccess.access_token==='string'&&calendarAccess.scope==='https://www.googleapis.com/auth/calendar.events.readonly'&&
  Date.parse(calendarAccess.expires_at)>now()?async(op,provider_event_id)=>{
   if(op.owner_id!==owner||op.channel_id!==channel||op.connection_id!==calendarAccess.connection_id||
      op.channel_revision!==calendarAccess.channel_revision||Date.parse(calendarAccess.expires_at)<=now())return null;
   return {...op,status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',provider_event_id,
    calendar_id:calendarAccess.calendar_id,access_token:calendarAccess.access_token,scope:calendarAccess.scope,
    read_only:true,execution_authorized:false,external_actions_authorized:false,installation_authorized:false,production_changed:false};
  }:undefined;
 const queue=makeQueue?await makeQueue():new (await import('@vercel/queue')).QueueClient();
 const invokeLedger=async(phase,payload)=>{
  if(!phases.has(phase)||payload?.owner_id!==owner||!uuid.test(payload?.event_id??''))return null;
  const response=await fetchImpl(auth.url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1',{
   method:'POST',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(6500),
   headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,'content-type':'application/json'},
   body:JSON.stringify({p_capability:attestation,p_channel:channel,p_owner:owner,p_path:'universe',p_phase:phase,p_payload:payload})
  });
  if(!response?.ok)throw Error('ISOLATED_EXTERNAL_UNIVERSE_LEDGER_UNAVAILABLE');
  return response.json();
 };
 const calendar=bindCalendarUniverseInquiry({invokeLedger,now,fetchImpl,readScopedProviderAccess});
 return {callback:bindExternalUniverseEvidenceQueue({queue,...calendar,now,
  selectEvidence:context=>selectStandaloneUniverseEvidence({...context,apiKey:env.OPENAI_API_KEY,fetchImpl}),
  review:context=>reviewExactEmployeeInquiry({...context,apiKey:env.OPENAI_API_KEY,fetchImpl})})};
}
