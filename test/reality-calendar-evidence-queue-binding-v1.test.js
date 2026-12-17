import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindCalendarEvidenceQueue,CALENDAR_EVIDENCE_TOPIC,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-calendar-evidence-queue-binding-v1.js';

const uuid=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const token='synthetic-token';
const time=Date.parse('2026-03-01T01:00:00Z');
const flags={read_only:true,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const channel={channel_id:uuid(1),connection_id:uuid(2),owner_id:uuid(3),resource_id:'test-res',
 channel_revision:sha('a'),channel_token_sha256:'sha256:'+createHash('sha256').update(token).digest('hex'),
 expires_at:'2026-03-01T02:00:00Z'};
const headers={'x-goog-channel-id':channel.channel_id,'x-goog-resource-id':channel.resource_id,'x-goog-channel-token':token,
 'x-goog-message-number':'1234','x-goog-resource-state':'exists'};

function make({pages=1,expired=false}={}){
 const sends=[],phases=[],requests=[],acks=[];
 let wake,delivery,page=0,failTopic=null,active=true,freed=false,held=false;
 const queue={handleNodeCallback:fn=>fn,async send(topic,payload,options){
  if(failTopic===topic){failTopic=null;throw Error('SYNTHETIC_PUBLISH_LOST');}
  sends.push({topic,payload,options});return {messageId:'test-message'};
 }};
 const invokeLedger=async(phase,id,payload)=>{
  phases.push(phase);assert.equal(id,channel.channel_id);
  if(!active)return null;
  if(phase==='read')return {...flags,...channel,provider:'google-calendar',status:'CURRENT_OWNER_CALENDAR_WATCH'};
  if(phase==='enqueue'){
   const exists=!!wake;wake=payload;
   return {...flags,...wake,status:exists?'CALENDAR_WAKE_ALREADY_RECORDED':'CALENDAR_WAKE_RECORDED'};
  }
  assert.equal(payload.wake_sha256,wake.wake_sha256);
  if(phase==='dispatch')return {...flags,...wake,status:'CALENDAR_DURABLE_OBSERVATIONS_READY',deliveries:delivery?[delivery]:[]};
  if(phase==='cursor_expired'){
   held=true;
   return {...flags,...payload,status:'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED',baseline_hold_receipt_sha256:sha('b')};
  }
  if(phase==='lease'&&held)return {...flags,...wake,status:'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED',baseline_hold_receipt_sha256:sha('b')};
  if(phase==='lease')return {...flags,...wake,status:freed?'CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED':'CALENDAR_EVIDENCE_PAGE_LEASED',
   page_receipt_sha256:sha('e'),claim_id:uuid(4),cursor_basis_sha256:sha('c'),sync_token:'baseline',page_token:page?'second':null};
  if(phase==='access')return {...flags,...payload,status:'CALENDAR_PAGE_READ_FENCE_CURRENT'};
  if(phase==='commit'){
   page++;
   const observed=payload.observations[0];assert.equal(observed.owner_id,wake.owner_id);
   delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:uuid(page+5),owner_id:wake.owner_id,
    source_ref:observed.source_ref,evidence_receipt_sha256:sha('d')};
   freed=page===pages;
   return {...flags,...wake,status:'CALENDAR_EVIDENCE_PAGE_COMMITTED',deliveries:[delivery],more_pages_queued:!freed,
    cursor_basis_sha256:payload.cursor_basis_sha256,page_receipt_sha256:sha('e')};
  }
  if(phase==='ack'){
   assert.equal(payload.event_id,delivery.event_id);assert.equal(payload.evidence_receipt_sha256,delivery.evidence_receipt_sha256);
   acks.push(payload.event_id);delivery=null;
   return {...flags,...payload,status:'CALENDAR_DURABLE_OBSERVATION_ACKNOWLEDGED'};
  }
  throw Error(phase);
 };
 const bound=bindCalendarEvidenceQueue({queue,invokeLedger,now:()=>time,
  readScopedProviderAccess:async operation=>({...flags,...operation,status:'CURRENT_OWNER_CALENDAR_READ_ACCESS',
   scope:'https://www.googleapis.com/auth/calendar.events.readonly',access_token:'synthetic-bearer',calendar_id:'bounded@example.invalid'}),
  fetchImpl:async(url,options)=>{
   const params=new URL(url).searchParams;assert.equal(params.get('pageToken'),page?'second':null);
   assert.equal(options.headers.Authorization,'Bearer synthetic-bearer');requests.push(url);
   if(expired)return {status:410,ok:false};
   return {ok:true,json:async()=>({items:[{id:'event-'+page,status:'confirmed',summary:'Test observation'}],
    ...(page+1===pages?{nextSyncToken:'completed'}:{nextPageToken:'second'})})};
  }});
 return {...bound,sends,phases,requests,acks,fail(topic){failTopic=topic;},revoke(){active=false;},
  work:(topic=CALENDAR_EVIDENCE_TOPIC)=>bound.callback(wake,{topicName:topic})};
}
test('authentic notifications durably accept only scoped metadata and repeat the same queue key',async()=>{
 const h=make();h.fail(CALENDAR_EVIDENCE_TOPIC);
 await assert.rejects(h.notify(headers),/SYNTHETIC_PUBLISH_LOST/);
 assert.equal((await h.notify(headers)).status,'CALENDAR_WAKE_ALREADY_RECORDED');
 const [m]=h.sends;
 assert.equal(m.options.idempotencyKey,m.payload.wake_sha256);
 assert.equal(JSON.stringify(m.payload).includes(token),false);
 assert.equal(h.requests.length,0);
 assert.equal((await h.work('wrong')).status,'CALENDAR_EVIDENCE_QUEUE_INPUT_REJECTED');
});
test('an unpublished committed observation survives delivery failure without rereading Calendar',async()=>{
 const h=make();await h.notify(headers);h.fail(EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
 await assert.rejects(h.work(),/SYNTHETIC_PUBLISH_LOST/);
 assert.deepEqual(h.acks,[]);assert.equal(h.requests.length,1);
 assert.equal((await h.work()).status,'CALENDAR_EVIDENCE_PAGE_ALREADY_COMMITTED');
 assert.equal(h.requests.length,1);assert.equal(h.acks.length,1);
 const d=h.sends.find(s=>s.topic===EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
 assert.equal(d.options.idempotencyKey,d.payload.event_id);
 assert.deepEqual(Object.keys(d.payload).sort(),['event_id','evidence_receipt_sha256','kind','owner_id','source_ref']);
});
test('a second page is advanced by the same queue callback, with no polling job',async()=>{
 const h=make({pages:2});await h.notify(headers);
 await assert.rejects(h.work(),/CALENDAR_EVIDENCE_NEXT_PAGE_PENDING/);
 assert.equal((await h.work()).status,'CALENDAR_EVIDENCE_PAGE_COMMITTED');
 assert.equal(h.requests.length,2);assert.equal(h.acks.length,2);
});
test('revoked authority does not fetch or publish an observation',async()=>{
 const h=make();await h.notify(headers);h.revoke();
 assert.equal((await h.work()).status,'CALENDAR_DURABLE_WAKE_NOT_CURRENT');
 assert.equal(h.requests.length,0);assert.equal(h.sends.length,1);
});

test('a provider-expired cursor is held durably and redelivery never rereads it',async()=>{
 const h=make({expired:true});await h.notify(headers);
 const first=await h.work(),replayed=await h.work();
 assert.equal(first.status,'CALENDAR_EXACT_BASELINE_RECHECK_REQUIRED');
 assert.deepEqual(replayed,first);
 assert.equal(h.requests.length,1);
 assert.equal(h.phases.filter(p=>p==='cursor_expired').length,1);
 assert.equal(h.phases.includes('commit'),false);
 assert.equal(h.sends.length,1);
});
