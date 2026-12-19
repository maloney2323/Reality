import {acceptCalendarEvidenceNotification,readExactCalendarEvidence,consumeCalendarEvidencePage,isVerifiedCalendarEvidenceWake} from './reality-calendar-evidence-feed-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from './reality-external-universe-inquiry-queue-v1.js';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const confined=r=>r?.read_only===true&&r.execution_authorized===false&&r.installation_authorized===false&&
 r.external_actions_authorized===false&&r.production_changed===false;
const matches=(r,wake)=>confined(r)&&Object.keys(wake).every(k=>r[k]===wake[k]);
const accepted=r=>typeof r?.messageId==='string'&&r.messageId.length>0;

export const CALENDAR_EVIDENCE_TOPIC='reality-calendar-evidence-delivery-v1';
export {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};

// Transport only. The host must supply its private Ledger connection and exact,
// already approved credential reader. No handler below registers a watch,
// expands scope, or calls a model/worker that can execute business actions.
export function bindCalendarEvidenceQueue({invokeLedger,queue,readScopedProviderAccess,fetchImpl=fetch,now=Date.now}={}){
 if(typeof invokeLedger!=='function'||typeof readScopedProviderAccess!=='function'||typeof queue?.send!=='function'||
   typeof queue?.handleNodeCallback!=='function')throw Error('CALENDAR_EVIDENCE_QUEUE_NOT_CONFIGURED');
 const call=(phase,record)=>invokeLedger(phase,record.channel_id,record);
 async function publish(topic,payload,key){
  const result=await queue.send(topic,payload,{idempotencyKey:key,retentionSeconds:86400});
  if(!accepted(result))throw Error('CALENDAR_EVIDENCE_QUEUE_RECEIPT_UNCONFIRMED');
 }
 async function notify(headers){
  return acceptCalendarEvidenceNotification({headers,now,
   readChannel:channel=>invokeLedger('read',channel,{}),
   enqueueExact:async wake=>{
    const saved=await call('enqueue',wake);
    if(!matches(saved,wake)||!['CALENDAR_WAKE_RECORDED','CALENDAR_WAKE_ALREADY_RECORDED'].includes(saved.status))
     return saved;
    try{await publish(CALENDAR_EVIDENCE_TOPIC,wake,wake.wake_sha256);}
    catch(firstFailure){
     // The transactional wake is already present. One immediate retry
     // revalidates the original watch/delegation and uses the exact same
     // idempotency key, including when only the first response was lost.
     // Persistent errors still return 503 so the provider can redeliver.
     const current=await call('enqueue',wake);
     if(!matches(current,wake)||current.status!=='CALENDAR_WAKE_ALREADY_RECORDED')throw firstFailure;
     await publish(CALENDAR_EVIDENCE_TOPIC,wake,wake.wake_sha256);
    }
    return saved;
   }});
 }
 async function publishObservations(wake){
  const batch=await call('dispatch',wake);
  if(batch===null)return false;
  if(!matches(batch,wake)||batch.status!=='CALENDAR_DURABLE_OBSERVATIONS_READY'||!Array.isArray(batch.deliveries)||
    batch.deliveries.length>25||batch.deliveries.some(d=>d?.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||
     Object.keys(d).length!==5||d.owner_id!==wake.owner_id||!uuid.test(d.event_id??'')||
     !sha.test(d.evidence_receipt_sha256??'')||!/^provider:google-calendar:[a-f0-9]{64}$/.test(d.source_ref??'')))
   throw Error('CALENDAR_EVIDENCE_OUTBOX_UNVERIFIED');
  for(const observation of batch.deliveries){
   // Recheck exact authority just before each send. The downstream Universe
   // consumer must still check its own authority at claim/read/record time.
   const current=await call('dispatch',wake);
   if(current===null)return false;
   if(!matches(current,wake)||current.status!=='CALENDAR_DURABLE_OBSERVATIONS_READY'||!Array.isArray(current.deliveries))
    throw Error('CALENDAR_EVIDENCE_OUTBOX_UNVERIFIED');
   if(!current.deliveries.some(d=>d.event_id===observation.event_id&&d.evidence_receipt_sha256===observation.evidence_receipt_sha256))continue;
   await publish(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC,observation,observation.event_id);
   const ack=await call('ack',{...wake,event_id:observation.event_id,evidence_receipt_sha256:observation.evidence_receipt_sha256});
   if(ack===null)return false;
   if(!matches(ack,wake)||ack.status!=='CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED'||ack.event_id!==observation.event_id||
     ack.evidence_receipt_sha256!==observation.evidence_receipt_sha256)throw Error('CALENDAR_EVIDENCE_OUTBOX_ACK_UNCONFIRMED');
  }
  return true;
 }
 const callback=queue.handleNodeCallback(async(wake,meta)=>{
  if(meta?.topicName!==CALENDAR_EVIDENCE_TOPIC||!isVerifiedCalendarEvidenceWake(wake))return {status:'CALENDAR_EVIDENCE_QUEUE_INPUT_REJECTED'};
  // A previous page may already have committed before the queue call failed.
  // Recover its unpublished observations before reading another page.
  if(!await publishObservations(wake))return {status:'CALENDAR_DURABLE_WAKE_NOT_CURRENT'};
  const page=await consumeCalendarEvidencePage({wake,now,fetchImpl,leaseExact:w=>call('lease',w),
   readAccess:async op=>{
    const current=await call('access',op);
    if(!matches(current,op)||current.status!=='CALENDAR_PAGE_READ_FENCE_CURRENT')return null;
    const secrets=await readScopedProviderAccess(op);
    if(!matches(secrets,op)||secrets.status!=='CURRENT_OWNER_CALENDAR_READ_ACCESS')return null;
    const fence=await call('access',op);
    return matches(fence,op)&&fence.status==='CALENDAR_PAGE_READ_FENCE_CURRENT'?secrets:null;
   },
   recordCursorHold:op=>call('cursor_expired',op),commitExact:op=>call('commit',op)});
  if(['CALENDAR_EVIDENCE_LEASE_BUSY','CALENDAR_READ_ACCESS_UNVERIFIED','CALENDAR_PROVIDER_PAGE_UNVERIFIED'].includes(page.status))
   throw Error(page.status);
  if(page.status!=='CALENDAR_EVIDENCE_PAGE_COMMITTED')return page;
  if(!await publishObservations(wake))return {status:'CALENDAR_DURABLE_WAKE_NOT_CURRENT'};
  if(page.more_pages_queued)throw Error('CALENDAR_EVIDENCE_NEXT_PAGE_PENDING');
  return page;
 },{retry:error=>({afterSeconds:error?.message==='CALENDAR_EVIDENCE_NEXT_PAGE_PENDING'?1:35})});
 return {notify,callback};
}

// The isolated Calendar binding preserves the existing database grant and
// watch contract. Neither the common queue nor a model supplies a locator.
export function bindCalendarUniverseInquiry({invokeLedger,readScopedProviderAccess,fetchImpl=fetch,now=Date.now}={}){
 if(typeof invokeLedger!=='function')throw Error('CALENDAR_UNIVERSE_LEDGER_UNAVAILABLE');
 const call=(phase,request)=>invokeLedger(phase,phase==='claim'&&readScopedProviderAccess&&
  request?.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&/^provider:google-calendar:[a-f0-9]{64}$/.test(request.source_ref??'')?
  {...request,fresh_calendar_available:true}:request);
 const readFreshEvidence=typeof readScopedProviderAccess==='function'?async request=>{
  if(request.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||!/^provider:google-calendar:[a-f0-9]{64}$/.test(request.source_ref??''))return null;
    const {kind,...selected}=request;
    const exact=(phase,op)=>invokeLedger(phase,{...op,kind});
    const receipt=await readExactCalendarEvidence({request:selected,now,fetchImpl,
     claimRead:op=>exact('fresh_reserve',op),recheckClaim:op=>exact('fresh_current',op),
     readAccess:async op=>{
      const privateLocator=await exact('fresh_access',op);
      if(privateLocator?.status!=='CALENDAR_EXACT_PRIVATE_LOCATOR'||
        !Object.keys(op).every(k=>op[k]===privateLocator[k]))return null;
      return readScopedProviderAccess(op,privateLocator.provider_event_id);
     },commitRead:op=>exact('fresh_commit',op)});
    return receipt.status==='CALENDAR_EXACT_READ_RECORDED'?receipt.observation_receipt_sha256:null;
 }:undefined;
 return {invokeLedger:call,readFreshEvidence};
}

// Translate the saved work trigger identity to the provider identity only
// from the trusted freshly reserved Ledger envelope; not from the model.
export function bindSavedWorkCalendarFreshEvidence({invokeLedger,access,owner,fetchImpl=fetch,now=Date.now}={}){
 const readonly='https://www.googleapis.com/auth/calendar.events.readonly';
 const current=()=>uuid.test(owner??'')&&access?.owner_id===owner&&
  uuid.test(access.channel_id??'')&&uuid.test(access.connection_id??'')&&sha.test(access.channel_revision??'')&&
  access.scope===readonly&&Date.parse(access.expires_at)>now()&&
  typeof access.calendar_id==='string'&&typeof access.access_token==='string';
 if(typeof invokeLedger!=='function'||!current())return undefined;
 const admitted=r=>current()&&r?.owner_id===owner&&['SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION'].includes(r.kind);
 const call=(phase,request)=>admitted(request)?invokeLedger(phase,request):null;
 return {
  claimExact:r=>call('claim',r),
  readExact:r=>call('read',r),
  async readFreshEvidence(request){
   const reserved=await call('fresh_reserve',request);
   if(!confined(reserved)||reserved.status!=='CALENDAR_EXACT_READ_RESERVED'||reserved.owner_id!==owner||
    reserved.claim_id!==request.claim_id||reserved.event_id!==(request.request_id??request.event_id)||
    reserved.evidence_option_id!==request.evidence_option_id||
    reserved.evidence_option_sha256!==request.evidence_option_sha256||
    reserved.connection_id!==access.connection_id||reserved.channel_id!==access.channel_id||
    reserved.channel_revision!==access.channel_revision)return null;
   const providerKeys=['owner_id','event_id','claim_id','source_ref','evidence_receipt_sha256',
    'evidence_option_id','evidence_option_sha256'];
   const provider=Object.freeze(Object.fromEntries(providerKeys.map(k=>[k,reserved[k]])));
   const operation=(phase,op)=>call(phase,{...request,read_id:op.read_id,
    connection_id:op.connection_id,channel_id:op.channel_id,channel_revision:op.channel_revision,
    ...(op.observation?{observation:op.observation}:{})});
   const result=await readExactCalendarEvidence({request:provider,now,fetchImpl,
    claimRead:()=>reserved,recheckClaim:op=>operation('fresh_current',op),
    readAccess:async op=>{
     const locator=await operation('fresh_access',op);
     if(!current()||locator?.status!=='CALENDAR_EXACT_PRIVATE_LOCATOR'||!matches(locator,op))return null;
     return {...op,...Object.fromEntries(['read_only','execution_authorized','installation_authorized','external_actions_authorized','production_changed']
      .map(k=>[k,locator[k]])),status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',
      scope:readonly,calendar_id:access.calendar_id,access_token:access.access_token,provider_event_id:locator.provider_event_id};
    },
    commitRead:op=>operation('fresh_commit',op)});
   return result.status==='CALENDAR_EXACT_READ_RECORDED'?result.observation_receipt_sha256:null;
  }
 };
}
