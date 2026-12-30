import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readExactCalendarEvidence} from '../src/reality-calendar-evidence-feed-v1.js';

const uuid=x=>x.repeat(8)+'-'+x.repeat(4)+'-4'+x.repeat(3)+'-8'+x.repeat(3)+'-'+x.repeat(12);
const sha=x=>'sha256:'+x.repeat(64);
const now=()=>Date.parse('2026-12-17T02:00:00.000Z');
const owner=uuid('a'),connection=uuid('b'),channel=uuid('c'),event='handover-event';
const source='provider:google-calendar:'+createHash('sha256').update(JSON.stringify([owner,connection,event])).digest('hex');
const flags={read_only:true,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const request={owner_id:owner,event_id:uuid('d'),claim_id:uuid('e'),source_ref:source,
 evidence_receipt_sha256:sha('1'),evidence_option_id:'read_1',evidence_option_sha256:sha('2')};
const eventData={id:event,status:'confirmed',summary:'Handover moved',description:'sensitive note',updated:'2026-12-17T01:59:00Z',
 start:{dateTime:'2026-12-18T18:00:00Z'},attendees:[{email:'private@example.test'}]};

function fixture({stopAt=0,accessExtra={},body=eventData,http=200,savedExtra={}}={}){
 const calls=[];
 let fence=0;
 const args={request,now,
  async claimRead(p){calls.push('claim');assert.deepEqual(p,request);return {...p,...flags,status:'CALENDAR_EXACT_READ_RESERVED',
   connection_id:connection,channel_id:channel,channel_revision:sha('3'),read_id:uuid('f')};},
  async readAccess(op){calls.push('access');return {...op,...flags,status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',
   scope:'https://www.googleapis.com/auth/calendar.events.readonly',calendar_id:'business@example.test',
   provider_event_id:event,access_token:'private-token',...accessExtra};},
  async recheckClaim(op){calls.push('fence');return ++fence===stopAt?null:{...op,...flags,status:'CALENDAR_EXACT_READ_CURRENT'};},
  async fetchImpl(url,opts){calls.push('fetch');const target=new URL(url);
   assert.equal(target.origin,'https://www.googleapis.com');
   assert.equal(target.pathname,'/calendar/v3/calendars/business%40example.test/events/handover-event');
   assert.equal(target.searchParams.get('fields'),'id,etag,status,summary,start,end,updated');
   assert.equal(opts.method,'GET');assert.equal(opts.redirect,'error');assert.equal(opts.cache,'no-store');
   assert.equal(opts.headers.Authorization,'Bearer private-token');
   return {ok:http===200,status:http,json:async()=>body};
  },
  async commitRead(p){calls.push('commit');
   assert.equal(p.observation.owner_id,owner);
   assert.equal(p.observation.source_ref,source);
   assert.equal(p.observation.effective_at,'2026-12-18T18:00:00.000Z');
   assert.equal(p.observation.known_at,'2026-12-17T02:00:00.000Z');
   assert.match(p.observation.observation,/Handover moved/);
   assert.doesNotMatch(JSON.stringify(p),/private-token|sensitive note|private@example/);
   return {...p,...flags,status:'CALENDAR_EXACT_READ_RECORDED',
    observation_receipt_sha256:sha('4'),provider_revision_sha256:p.observation.provider_revision_sha256,...savedExtra};
  }};
 return {args,calls};
}

test('selected exact source performs a fresh read and returns only the durable evidence identity',async()=>{
 const f=fixture(),r=await readExactCalendarEvidence(f.args);
 assert.deepEqual(f.calls,['claim','fence','access','fence','fetch','fence','commit']);
 assert.equal(r.status,'CALENDAR_EXACT_READ_RECORDED');
 assert.equal(r.observation_receipt_sha256,sha('4'));
 assert.equal(r.execution_authorized,false);
 assert.doesNotMatch(JSON.stringify(r),/Handover|private-token|independently_verified/);
});
test('no caller-provided routing, foreign credentials, altered scope or replacement identity reaches Google',async()=>{
 const changed=fixture();
 assert.equal((await readExactCalendarEvidence({...changed.args,request:{...request,url:'https://example.test'}})).status,
  'CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
 assert.deepEqual(changed.calls,[]);
 for(const accessExtra of [{owner_id:uuid('b')},{scope:'write'},{calendar_id:'primary'},
  {provider_event_id:'different'},{provider_event_id:'..'},{channel_revision:sha('9')}]) {
  const f=fixture({accessExtra});
  assert.equal((await readExactCalendarEvidence(f.args)).status,'CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
  assert.equal(f.calls.includes('fetch'),false);
 }
});
test('revocation before request or during read never records evidence',async()=>{
 for(const stopAt of [1,2,3]){
  const f=fixture({stopAt});
  assert.equal((await readExactCalendarEvidence(f.args)).status,'CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
  assert.equal(f.calls.includes('fetch'),stopAt===3);
  assert.equal(f.calls.includes('commit'),false);
 }
});
test('unavailable provider evidence and changed response identity do not establish an outcome',async()=>{
 for(const options of [{http:404},{http:403},{http:429},{body:{...eventData,id:'unexpected-event'}}]){
  const f=fixture(options);
  assert.equal((await readExactCalendarEvidence(f.args)).status,'CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
  assert.equal(f.calls.includes('commit'),false);
 }
 const f=fixture({savedExtra:{observation_receipt_sha256:request.evidence_receipt_sha256}});
 assert.equal((await readExactCalendarEvidence(f.args)).status,'CALENDAR_EXACT_EVIDENCE_UNVERIFIED');
});
