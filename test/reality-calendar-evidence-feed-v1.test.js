import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {acceptCalendarEvidenceNotification,consumeCalendarEvidencePage} from '../src/reality-calendar-evidence-feed-v1.js';
import {stimulateStandaloneUniverse} from '../src/reality-governed-auto-trigger-v1.0.js';

const id=x=>x.repeat(8)+'-'+x.repeat(4)+'-4'+x.repeat(3)+'-8'+x.repeat(3)+'-'+x.repeat(12);
const a=id('a'),b=id('b'),c=id('c'),d=id('d'),e=id('e');
const sha=c=>'sha256:'+c.repeat(64),at='2026-12-16T19:00:00Z';
const rflags={read_only:true,execution_authorized:false,external_actions_authorized:false,installation_authorized:false,production_changed:false};
const token='calendar-watch-token';
const headers={'x-goog-channel-id':c,'x-goog-resource-id':'opaque-resource','x-goog-channel-token':token,
 'x-goog-message-number':'90071992547409930','x-goog-resource-state':'exists',
 'x-goog-resource-uri':'https://invalid.example/should-never-be-used'};
function fixture(){
 let wake,queued=0;
 const channel={...rflags,status:'CURRENT_OWNER_CALENDAR_WATCH',owner_id:a,connection_id:b,channel_id:c,
  resource_id:'opaque-resource',provider:'google-calendar',channel_revision:sha('1'),expires_at:'2026-12-17T12:00:00Z',
  channel_token_sha256:'sha256:'+createHash('sha256').update(token).digest('hex')};
 return {channel,ingress:{
  headers,now:()=>Date.parse(at),readChannel:async id=>{assert.equal(id,c);return channel;},
  enqueueExact:async w=>{
   assert.ok(!JSON.stringify(w).includes(token));
   const status=wake?.wake_sha256===w.wake_sha256?'CALENDAR_WAKE_ALREADY_RECORDED':'CALENDAR_WAKE_RECORDED';
   if(status==='CALENDAR_WAKE_RECORDED')queued++;
   wake=w;
   return {...rflags,status,owner_id:w.owner_id,connection_id:w.connection_id,wake_sha256:w.wake_sha256};
  }
 },get wake(){return wake;},get queued(){return queued;}};
}
function processor(wake,{page={},pageToken=null}={}){
 const observed=[];let outbox,fetches=0,commits=0;
 const base={...rflags,...wake,claim_id:d,cursor_basis_sha256:sha('2')};
 const event={id:'calendar-event-a',etag:'"fixture-v1"',status:'confirmed',summary:'Moved customer handover',
  start:{dateTime:'2026-12-18T09:00:00-05:00'},end:{dateTime:'2026-12-18T09:30:00-05:00'},
  updated:'2026-12-16T18:00:00Z',description:'not collected',attendees:[{email:'not-collected@example.test'}]};
 return {args:{wake,now:()=>Date.parse(at),
  async leaseExact(req){assert.deepEqual(req,wake);return {...base,status:'CALENDAR_EVIDENCE_PAGE_LEASED',
   sync_token:'saved-incremental-cursor',page_token:pageToken};},
  async readAccess(req){assert.equal(req.claim_id,d);return {...base,status:'CURRENT_OWNER_CALENDAR_READ_ACCESS',
   scope:'https://www.googleapis.com/auth/calendar.events.readonly',calendar_id:'scope@example.test',access_token:'provider-access-token'};},
  async fetchImpl(url,req){
   fetches++;
   assert.equal(new URL(url).origin,'https://www.googleapis.com');
   assert.match(url,/scope%40example.test/);
   assert.equal(new URL(url).searchParams.get('syncToken'),'saved-incremental-cursor');
   assert.equal(new URL(url).searchParams.get('pageToken'),pageToken);
   assert.equal(req.redirect,'error');
   assert.equal(req.method,'GET');
   assert.equal(req.headers.Authorization,'Bearer provider-access-token');
   return {ok:true,json:async()=>({items:[event],nextSyncToken:'new-incremental-cursor',...page})};
  },
  async commitExact(req){
   commits++;
   assert.ok(!JSON.stringify(req).includes('provider-access-token'));
   observed.push(...req.observations);
   outbox=req.observations.map(o=>({event_id:e,kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:o.owner_id,
    source_ref:o.source_ref,evidence_receipt_sha256:sha('3')}));
   return {...base,status:'CALENDAR_EVIDENCE_PAGE_COMMITTED',page_receipt_sha256:sha('4'),
    more_pages_queued:req.next_page_token!==null,deliveries:outbox};
  }},observed,get deliveries(){return outbox;},get fetches(){return fetches;},get commits(){return commits;}};
}

test('authenticate exact watch channel and durably deduplicate repeated delivery',async()=>{
 const f=fixture();
 assert.equal((await acceptCalendarEvidenceNotification(f.ingress)).status,'CALENDAR_WAKE_RECORDED');
 const repeat=await acceptCalendarEvidenceNotification(f.ingress);
 assert.equal(repeat.status,'CALENDAR_WAKE_ALREADY_RECORDED');
 assert.equal(repeat.wake_sha256,f.wake.wake_sha256);
 assert.equal(f.wake.message_number,headers['x-goog-message-number']);
 assert.equal(f.queued,1);
 for(const bad of [{'x-goog-channel-token':'wrong'},{'x-goog-resource-id':'another'},{'x-goog-message-number':['7','8']}])
  assert.equal((await acceptCalendarEvidenceNotification({...f.ingress,headers:{...headers,...bad}})).status,'CALENDAR_NOTIFICATION_UNVERIFIED');
 assert.equal((await acceptCalendarEvidenceNotification({...f.ingress,headers:{...headers,'x-goog-resource-state':'sync'}})).status,'CALENDAR_WATCH_SYNC_ACK');
 const expired=await acceptCalendarEvidenceNotification({...f.ingress,now:()=>Date.parse('2026-12-18T19:00:00Z')});
 assert.equal(expired.status,'CALENDAR_NOTIFICATION_UNVERIFIED');
 assert.equal(f.queued,1);
});

test('an incremental Calendar change reaches the ordinary objective-free Universe path',async()=>{
 const f=fixture();await acceptCalendarEvidenceNotification(f.ingress);
 const g=processor(f.wake);
 const result=await consumeCalendarEvidencePage(g.args);
 assert.equal(result.status,'CALENDAR_EVIDENCE_PAGE_COMMITTED');
 assert.equal(result.durable_observation_count,1);
 assert.equal(result.execution_authorized,false);
 const [o]=g.observed,[delivery]=g.deliveries;
 assert.equal(o.effective_at,'2026-12-18T14:00:00.000Z');
 assert.equal(o.known_at,'2026-12-16T19:00:00.000Z');
 assert.doesNotMatch(o.observation,/attendees|not collected|not-collected@example/);
 let reviewed=0;
 const inference=await stimulateStandaloneUniverse({delivery,now:()=>Date.parse(at),
  claimExact:async s=>({...s,...rflags,claim_id:d,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
   scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true}),
  readExact:async s=>({...s,...rflags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
   observations:[{...o,source_read_authorized:true,observation_receipt_sha256:delivery.evidence_receipt_sha256,
    evidence_basis_sha256:o.provider_revision_sha256}]}),
  async review(ctx){
   reviewed++;
   assert.equal(ctx.standalone,true);
   assert.equal(ctx.universePPF.course_comparison.existing_objective_required,false);
   assert.deepEqual(ctx.universePPF.evidence_horizons.future.future_effective_claims,['evidence_1']);
   assert.match(ctx.evidence[0].observation,/Moved customer handover/);
   return {mode:'defer',next_step:'',reason:'The scheduled handover is observed; the outcome is not.',evidence_ids:['evidence_1']};
  },
  recordExact:async s=>({...s,...rflags,status:'UNIVERSE_WAKE_DECISION_RECORDED',decision_receipt_sha256:sha('5'),
   model_inquiry_authorized:false})
 });
 assert.equal(reviewed,1);
 assert.equal(inference.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(inference.execution_authorized,false);
});
test('bind bearer access, keep cursor on errors, and continue through the same durable mechanism',async()=>{
 const f=fixture();await acceptCalendarEvidenceNotification(f.ingress);
 const g=processor(f.wake);
 assert.equal((await consumeCalendarEvidencePage({...g.args,wake:{...f.wake,owner_id:d}})).status,'CALENDAR_EVIDENCE_SCOPE_UNVERIFIED');
 assert.equal((await consumeCalendarEvidencePage({...g.args,readAccess:async req=>({...await g.args.readAccess(req),owner_id:d})})).status,'CALENDAR_READ_ACCESS_UNVERIFIED');
 assert.equal(g.fetches,0);
 const expired=await consumeCalendarEvidencePage({...g.args,fetchImpl:async()=>({status:410,ok:false})});
 assert.equal(expired.status,'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED');
 assert.equal(g.commits,0);
 const p=processor(f.wake,{page:{nextPageToken:'next',nextSyncToken:null}});
 assert.equal((await consumeCalendarEvidencePage(p.args)).more_pages_queued,true);
 const next=processor(f.wake,{pageToken:'next'});
 assert.equal((await consumeCalendarEvidencePage(next.args)).more_pages_queued,false);
 await assert.rejects(consumeCalendarEvidencePage({...g.args,commitExact:async req=>({...await g.args.commitExact(req),owner_id:e})}),/COMMIT_UNCONFIRMED/);
});

test('cancellation and all-day dates preserve source meaning without claiming a missed outcome',async()=>{
 const f=fixture();await acceptCalendarEvidenceNotification(f.ingress);
 const g=processor(f.wake,{page:{items:[{id:'cancelled-event',status:'cancelled'}]}});
 assert.equal((await consumeCalendarEvidencePage(g.args)).status,'CALENDAR_EVIDENCE_PAGE_COMMITTED');
 const [o]=g.observed;
 assert.equal(o.effective_at,null);
 assert.deepEqual(JSON.parse(o.observation),{event_status:'cancelled',calendar_title:null,calendar_start:null,calendar_end:null,provider_updated_at:null});
 const h=processor(f.wake,{page:{items:[{id:'all-day',status:'confirmed',start:{date:'2026-12-18'}}]}});
 await consumeCalendarEvidencePage(h.args);
 assert.equal(h.observed[0].effective_at,null);
 assert.equal(JSON.parse(h.observed[0].observation).calendar_start,'2026-12-18');
});