import {createHash,timingSafeEqual} from 'node:crypto';

const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha=/^sha256:[a-f0-9]{64}$/;
const string=(v,max)=>typeof v==='string'&&v.length>0&&v.length<=max&&!/[\x00-\x1f\x7f]/.test(v);
const digest=v=>'sha256:'+createHash('sha256').update(JSON.stringify(v)).digest('hex');
const secretDigest=v=>'sha256:'+createHash('sha256').update(v).digest('hex');
const sameSecret=(a,b)=>sha.test(a||'')&&sha.test(b||'')&&timingSafeEqual(Buffer.from(a),Buffer.from(b));
const flags=Object.freeze({read_only:true,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false});
const safe=(status,extra={})=>Object.freeze({status,...flags,...extra});
const confined=r=>!!r&&Object.keys(flags).every(k=>r[k]===flags[k]);
const shape=['kind','owner_id','connection_id','channel_id','resource_id','message_number','channel_revision','wake_sha256'];
export const isVerifiedCalendarEvidenceWake=w=>!!w&&Object.keys(w).length===shape.length&&shape.every(k=>Object.hasOwn(w,k))&&
 w.kind==='GOOGLE_CALENDAR_EVIDENCE_WAKE'&&[w.owner_id,w.connection_id,w.channel_id].every(x=>uuid.test(x||''))&&
 string(w.resource_id,256)&&/^[1-9][0-9]{0,19}$/.test(w.message_number||'')&&sha.test(w.channel_revision||'')&&
 w.wake_sha256===digest([w.kind,w.owner_id,w.connection_id,w.channel_id,w.resource_id,w.message_number,w.channel_revision]);

// For the authenticated ingress server. A Google watch callback contains no
// event data; only an exact current stored channel can admit a durable wake.
// Do not acknowledge a transient read or queue failure as delivery.
export async function acceptCalendarEvidenceNotification({headers,readChannel,enqueueExact,now=Date.now}={}){
 if(!headers||typeof readChannel!=='function'||typeof enqueueExact!=='function')return safe('CALENDAR_NOTIFICATION_UNVERIFIED');
 const channel=headers['x-goog-channel-id'],resource=headers['x-goog-resource-id'];
 const token=headers['x-goog-channel-token'],state=headers['x-goog-resource-state'];
 const number=headers['x-goog-message-number'];
 if(!uuid.test(channel||'')||!string(resource,256)||!string(token,256)||typeof number!=='string'||
    !/^[1-9][0-9]{0,19}$/.test(number)||!['sync','exists','not_exists'].includes(state))
  return safe('CALENDAR_NOTIFICATION_UNVERIFIED');
 const r=await readChannel(channel),at=now();
 if(!confined(r)||r.status!=='CURRENT_OWNER_CALENDAR_WATCH'||r.channel_id!==channel||
    r.resource_id!==resource||r.provider!=='google-calendar'||!uuid.test(r.owner_id||'')||!uuid.test(r.connection_id||'')||
    !sha.test(r.channel_revision||'')||!Number.isFinite(at)||!Number.isFinite(Date.parse(r.expires_at))||
    Date.parse(r.expires_at)<=at||!sameSecret(secretDigest(token),r.channel_token_sha256))
  return safe('CALENDAR_NOTIFICATION_UNVERIFIED');
 // Initial sync and resource disappearance are not event outcomes.
 if(state!=='exists')return safe(state==='sync'?'CALENDAR_WATCH_SYNC_ACK':'CALENDAR_WATCH_RECHECK_REQUIRED');
 const kind='GOOGLE_CALENDAR_EVIDENCE_WAKE';
 const wake=Object.freeze({kind,owner_id:r.owner_id,connection_id:r.connection_id,channel_id:channel,
  resource_id:resource,message_number:number,channel_revision:r.channel_revision,
  wake_sha256:digest([kind,r.owner_id,r.connection_id,channel,resource,number,r.channel_revision])});
 // The outbox must recheck channel revision/revocation and deduplicate this
 // identity in the same durable transaction. No tokens go onto the queue.
 const accepted=await enqueueExact(wake);
 if(confined(accepted)&&accepted.status==='CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED'&&
    shape.every(key=>accepted[key]===wake[key])&&sha.test(accepted.baseline_hold_receipt_sha256??''))
  return safe(accepted.status,{wake_sha256:wake.wake_sha256,baseline_hold_receipt_sha256:accepted.baseline_hold_receipt_sha256});
 if(!confined(accepted)||!['CALENDAR_WAKE_RECORDED','CALENDAR_WAKE_ALREADY_RECORDED'].includes(accepted.status)||
    accepted.owner_id!==wake.owner_id||accepted.connection_id!==wake.connection_id||
    accepted.wake_sha256!==wake.wake_sha256)throw Error('CALENDAR_WAKE_ACCEPTANCE_UNCONFIRMED');
 return safe(accepted.status,{wake_sha256:wake.wake_sha256});
}

const timeInstant=v=>typeof v==='string'&&/^\d{4}-\d\d-\d\dT/.test(v)&&/(Z|[+-]\d\d:\d\d)$/i.test(v)&&
 Number.isFinite(Date.parse(v))?new Date(Date.parse(v)).toISOString():null;
const eventTime=v=>timeInstant(v?.dateTime)??(typeof v?.date==='string'&&/^\d{4}-\d\d-\d\d$/.test(v.date)?v.date:null);
function normalizeEvent(item,scope,known){
 if(!string(item?.id,1024)||!['confirmed','tentative','cancelled'].includes(item.status))return null;
 const start=eventTime(item.start),end=eventTime(item.end);
 const updated=timeInstant(item.updated);
 // Cancelled recurring instances may contain only identifying fields. Do
 // not infer that delivery/work did not happen or make up its schedule.
 const content={event_status:item.status,calendar_title:typeof item.summary==='string'?
  item.summary.replace(/[\x00-\x1f\x7f]/g,' ').slice(0,320):null,calendar_start:start,calendar_end:end,provider_updated_at:updated};
 const source_ref='provider:google-calendar:'+digest([scope.owner_id,scope.connection_id,item.id]).slice(7);
 return Object.freeze({owner_id:scope.owner_id,source_ref,
  provider_revision_sha256:digest([source_ref,string(item.etag,256)?item.etag:null,content]),
  known_at:known,effective_at:timeInstant(item.start?.dateTime),observation:JSON.stringify(content)});
}


// A private Ledger adapter must reserve the read for an existing Universe
// claim before providing access. No caller/model may supply a URL, calendar
// selector, provider event ID, or token in the inquiry request.
export async function readExactCalendarEvidence({request,claimRead,readAccess,recheckClaim,commitRead,fetchImpl=fetch,now=Date.now}={}){
 const hold=()=>safe('CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
 const keys=['owner_id','event_id','claim_id','source_ref','evidence_receipt_sha256','evidence_option_id','evidence_option_sha256'];
 if(!request||Object.keys(request).length!==keys.length||!keys.every(k=>Object.hasOwn(request,k))||
    ![request.owner_id,request.event_id,request.claim_id].every(x=>uuid.test(x||''))||
    !/^provider:google-calendar:[a-f0-9]{64}$/.test(request.source_ref||'')||
    !/^read_[1-4]$/.test(request.evidence_option_id||'')||
    ![request.evidence_receipt_sha256,request.evidence_option_sha256].every(x=>sha.test(x||''))||
    [claimRead,readAccess,recheckClaim,commitRead,fetchImpl,now].some(x=>typeof x!=='function'))return hold();
 const scope=Object.freeze({...request});
 const matches=(r,obj)=>confined(r)&&Object.keys(obj).every(k=>r[k]===obj[k]);
 const lease=await claimRead(scope);
 if(!matches(lease,scope)||lease.status!=='CALENDAR_EXACT_READ_RESERVED'||
    ![lease.connection_id,lease.channel_id,lease.read_id].every(x=>uuid.test(x||''))||
    !sha.test(lease.channel_revision||''))return hold();
 const op=Object.freeze({...scope,connection_id:lease.connection_id,channel_id:lease.channel_id,
  channel_revision:lease.channel_revision,read_id:lease.read_id});
 const current=async()=>{const r=await recheckClaim(op);return matches(r,op)&&r.status==='CALENDAR_EXACT_READ_CURRENT';};
 if(!await current())return hold();
 const access=await readAccess(op);
 const segment=(v,max)=>string(v,max)&&v!=='.'&&v!=='..'&&!/[/?#\\]/.test(v);
 if(!matches(access,op)||access.status!=='CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS'||
    access.scope!=='https://www.googleapis.com/auth/calendar.events.readonly'||
    !segment(access.calendar_id,512)||access.calendar_id==='primary'||!segment(access.provider_event_id,1024)||
    !string(access.access_token,4096)||
    'provider:google-calendar:'+digest([scope.owner_id,op.connection_id,access.provider_event_id]).slice(7)!==scope.source_ref)
  return hold();
 if(!await current())return hold();
 const url=new URL('https://www.googleapis.com/calendar/v3/calendars/'+encodeURIComponent(access.calendar_id)+
  '/events/'+encodeURIComponent(access.provider_event_id));
 url.searchParams.set('fields','id,etag,status,summary,start,end,updated');
 const response=await fetchImpl(url.toString(),{method:'GET',redirect:'error',cache:'no-store',
  signal:AbortSignal.timeout(6000),headers:{Authorization:'Bearer '+access.access_token,Accept:'application/json'}});
 // Provider silence, missing records, and denied access are not proof of cancellation.
 if(!response?.ok)return hold();
 const item=await response.json();
 const known=now();
 if(item?.id!==access.provider_event_id||!Number.isFinite(known)||!await current())return hold();
 const observation=normalizeEvent(item,op,new Date(known).toISOString());
 if(!observation||observation.source_ref!==scope.source_ref)return hold();
 const saved=await commitRead(Object.freeze({...op,observation}));
 if(!matches(saved,op)||saved.status!=='CALENDAR_EXACT_READ_RECORDED'||
    saved.provider_revision_sha256!==observation.provider_revision_sha256||
    !sha.test(saved.observation_receipt_sha256||'')||
    saved.observation_receipt_sha256===scope.evidence_receipt_sha256)return hold();
 return safe(saved.status,{observation_receipt_sha256:saved.observation_receipt_sha256,
  provider_revision_sha256:observation.provider_revision_sha256});
}

// Called only by the existing authenticated queue consumer, never directly
// on a callback body. The lease must be backed by the exact stored wake.
// One incremental page at a time; the durable commit must advance its cursor
// and append generic observation wakes atomically, or neither may advance.
export async function consumeCalendarEvidencePage({wake,leaseExact,readAccess,commitExact,recordCursorHold,fetchImpl=fetch,now=Date.now}={}){
 if(!isVerifiedCalendarEvidenceWake(wake)||[leaseExact,readAccess,commitExact,fetchImpl].some(f=>typeof f!=='function'))
  return safe('CALENDAR_EVIDENCE_SCOPE_UNVERIFIED');
 const lease=await leaseExact(Object.freeze({...wake}));
 if(!confined(lease)||!shape.every(k=>lease[k]===wake[k]))return safe('CALENDAR_EVIDENCE_NOT_ADMITTED');
 if(lease.status==='CALENDAR_EVIDENCE_LEASE_BUSY')return safe(lease.status);
 if(lease.status==='CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED')return sha.test(lease.baseline_hold_receipt_sha256||'')?
  safe(lease.status,{baseline_hold_receipt_sha256:lease.baseline_hold_receipt_sha256}):safe('CALENDAR_EVIDENCE_NOT_ADMITTED');
 if(lease.status==='CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED')
  return sha.test(lease.page_receipt_sha256||'')?safe(lease.status,{page_receipt_sha256:lease.page_receipt_sha256}):
   safe('CALENDAR_EVIDENCE_NOT_ADMITTED');
 if(lease.status!=='CALENDAR_EVIDENCE_PAGE_LEASED'||!uuid.test(lease.claim_id||'')||
    !sha.test(lease.cursor_basis_sha256||'')||!string(lease.sync_token,4096)||
    (lease.page_token!==null&&!string(lease.page_token,4096)))return safe('CALENDAR_EVIDENCE_NOT_ADMITTED');
 const operation=Object.freeze({...wake,claim_id:lease.claim_id,cursor_basis_sha256:lease.cursor_basis_sha256});
 const access=await readAccess(operation);
 if(!confined(access)||access.status!=='CURRENT_OWNER_CALENDAR_READ_ACCESS'||
    !shape.every(k=>access[k]===wake[k])||access.claim_id!==lease.claim_id||
    access.cursor_basis_sha256!==lease.cursor_basis_sha256||access.scope!=='https://www.googleapis.com/auth/calendar.events.readonly'||
    !string(access.access_token,4096)||!string(access.calendar_id,512)||
    access.calendar_id==='primary'||/[/?#\\]/.test(access.calendar_id)||['.','..'].includes(access.calendar_id))
  return safe('CALENDAR_READ_ACCESS_UNVERIFIED');
 const url=new URL('https://www.googleapis.com/calendar/v3/calendars/'+encodeURIComponent(access.calendar_id)+'/events');
 url.searchParams.set('syncToken',lease.sync_token);
 url.searchParams.set('maxResults','25');
 url.searchParams.set('fields','items(id,etag,status,summary,start(date,dateTime),end(date,dateTime),updated),nextPageToken,nextSyncToken');
 if(lease.page_token!==null)url.searchParams.set('pageToken',lease.page_token);
 const response=await fetchImpl(url.toString(),{method:'GET',redirect:'error',cache:'no-store',
  signal:AbortSignal.timeout(6000),headers:{Authorization:'Bearer '+access.access_token,Accept:'application/json'}});
 // Never invent removals, silently discard history, or full-sync with broad
 // credentials when the saved cursor expires.
 if(response.status===410){
  if(typeof recordCursorHold!=='function')return safe('CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED');
  const held=await recordCursorHold(operation);
  if(!confined(held)||held.status!=='CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED'||
    !Object.keys(operation).every(k=>held[k]===operation[k])||!sha.test(held.baseline_hold_receipt_sha256||''))
   throw Error('CALENDAR_CURSOR_HOLD_UNCONFIRMED');
  return safe(held.status,{baseline_hold_receipt_sha256:held.baseline_hold_receipt_sha256});
 }
 if(!response.ok)throw Error('CALENDAR_PROVIDER_READ_UNAVAILABLE');
 const page=await response.json(),at=now();
 const next=page?.nextPageToken??null,sync=page?.nextSyncToken??null,items=page?.items??[];
 if(!page||!Number.isFinite(at)||!Array.isArray(items)||items.length>25||
    (next===null) === (sync===null)||
    (next!==null&&(!string(next,4096)||next===lease.page_token))||(sync!==null&&!string(sync,4096)))
  return safe('CALENDAR_PROVIDER_PAGE_UNVERIFIED');
 const known=new Date(at).toISOString(),observations=items.map(x=>{
  const normalized=normalizeEvent(x,wake,known);
  if(!normalized)return null;
  // The exact locator is private to the transactional intake; it never goes
  // on the Universe delivery or into the normalized observation.
  return /^[A-Za-z0-9_-]{1,1024}$/.test(x.id)?
   Object.freeze({...normalized,private_provider_event_id:x.id}):normalized;
 });
 if(observations.some(x=>x===null)||new Set(observations.map(x=>x.source_ref)).size!==observations.length)
  return safe('CALENDAR_PROVIDER_PAGE_UNVERIFIED');
 // Persistence must CAS the lease, grant, channel revision and old cursor.
 // It deduplicates (owner, source, revision), writes evidence-only outbox
 // deliveries and stages any page continuation in one transaction.
 const saved=await commitExact({...operation,previous_page_token:lease.page_token,
  next_page_token:next,next_sync_token:sync,observations});
 if(!confined(saved)||saved.status!=='CALENDAR_EVIDENCE_PAGE_COMMITTED'||
    saved.owner_id!==wake.owner_id||saved.connection_id!==wake.connection_id||
    saved.wake_sha256!==wake.wake_sha256||saved.cursor_basis_sha256!==lease.cursor_basis_sha256||
    !sha.test(saved.page_receipt_sha256||'')||saved.more_pages_queued!==(next!==null)||
    !Array.isArray(saved.deliveries)||saved.deliveries.length>observations.length||
    new Set(saved.deliveries.map(x=>x?.event_id)).size!==saved.deliveries.length||
    saved.deliveries.some(x=>!x||Object.keys(x).length!==5||!uuid.test(x.event_id||'')||
     x.owner_id!==wake.owner_id||x.kind!=='EXTERNAL_BUSINESS_OBSERVATION'||!sha.test(x.evidence_receipt_sha256||'')||
     !observations.some(o=>o.source_ref===x.source_ref)))
  throw Error('CALENDAR_EVIDENCE_PAGE_COMMIT_UNCONFIRMED');
 return safe(saved.status,{page_receipt_sha256:saved.page_receipt_sha256,
  durable_observation_count:saved.deliveries.length,more_pages_queued:saved.more_pages_queued});
}
