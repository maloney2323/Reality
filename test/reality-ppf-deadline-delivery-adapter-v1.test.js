import test from 'node:test';
import assert from 'node:assert/strict';
import { createDeadlineQualificationAdapter, DEADLINE_TOPIC } from '../src/reality-ppf-deadline-delivery-adapter-v1.js';

const id = '17a91142-b897-4270-b724-e76771f6deb0';
const ownerId = 'fb4d874d-639c-49bb-82d8-4955b2656349';
const continuityRootId = '7e66b93d-4afb-4d36-ac00-1b09107362d2';
const sha = ch => 'sha256:' + ch.repeat(64);
const baseline = Date.parse('2026-12-16T01:00:00.000Z');
const metadata = { topicName: DEADLINE_TOPIC };

function fixture({ due = 1300, publish = null, clock = null } = {}) {
 const state = {
  expectationId:id, ownerId, continuityRootId, continuityHead:sha('a'), revision:1,
  kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE', expectationReceipt:sha('b'),
  dueAt:new Date((clock ? clock() : baseline) + due).toISOString()
 };
 const saved = new Map();
 const messages = [];
 let time = baseline;
 let unavailable = false;
 let interrupt = null;
 const bindings = {
  environment:'preview', enabled:true, now:clock ?? (() => time),
  async send(topic, payload, options) {
   messages.push({ topic, payload, options });
   return publish ? publish(payload, options) : { messageId:'qualified-fixture' };
  },
  async readExactExpectation(key) {
   assert.equal(key, id);
   return unavailable ? {status:'UNAVAILABLE'} : {status:'CURRENT',expectation:{...state}};
  },
  async reconsiderExactExpectation({expectationId,binding}) {
   assert.equal(expectationId,id);
   if (interrupt === 'before-commit') throw new Error('interrupted before commit');
   if (saved.has(binding)) return { status:'OBSERVATION_ALREADY_RECORDED', executionAuthorized:false, receipt:saved.get(binding) };
   saved.set(binding,sha('c'));
   if (interrupt === 'after-commit') throw new Error('response lost after commit');
   return { status:'OBSERVATION_RECORDED', executionAuthorized:false, receipt:sha('c') };
  }
 };
 return {
  state, messages, saved, bindings, fresh:() => createDeadlineQualificationAdapter(bindings),
  advance(ms) { time += ms; }, unavailable(value) { unavailable = value; },
  interrupt(value) { interrupt = value; }
 };
}

test('preview only; lease expiration, missing deadline and distant deadline cannot arm the queue',async () => {
 const f = fixture();
 assert.throws(() => createDeadlineQualificationAdapter({...f.bindings, environment:'production'}), /DISABLED/);
 assert.throws(() => createDeadlineQualificationAdapter({...f.bindings, enabled:false}), /DISABLED/);
 const adapter = f.fresh();
 f.state.kind = 'SIGNED_ATTEMPT_LEASE_CHECKPOINT';
 assert.equal((await adapter.schedule(id)).status,'UNESTABLISHED_EXPECTATION');
 f.state.kind = 'OWNER_CONFIRMED_BUSINESS_DEADLINE';
 f.state.dueAt = null;
 assert.equal((await adapter.schedule(id)).status,'UNESTABLISHED_EXPECTATION');
 f.state.dueAt = new Date(baseline + 7 * 86_400_000).toISOString();
 assert.equal((await adapter.schedule(id)).status,'DEADLINE_BEYOND_DELIVERY_WINDOW');
 assert.equal(f.messages.length,0);
});

test('one transport timer alone reaches the recorder; repeated provider delivery returns the same observation',async () => {
 let finished;
 const observed = new Promise(resolve => { finished = resolve; });
 const f = fixture({due:700,clock:Date.now,publish(payload, options) {
  setTimeout(() => finished(f.fresh().deliver(payload, metadata)), options.delaySeconds * 1000);
  return {messageId:'timer-fixture'};
 }});
 assert.equal((await f.fresh().schedule(id)).status,'DELIVERY_ACCEPTED_NOT_OBSERVED');
 const [{topic,payload,options}] = f.messages;
 assert.equal(topic,DEADLINE_TOPIC);
 assert.equal(options.delaySeconds,1);
 assert.equal(options.retentionSeconds,86401);
 assert.deepEqual(Object.keys(payload).sort(),['binding','expectationId','schema']);
 assert.equal(f.saved.size,0);
 assert.equal((await observed).status,'OBSERVATION_RECORDED');
 assert.equal((await f.fresh().deliver(payload,metadata)).status,'OBSERVATION_ALREADY_RECORDED');
 assert.equal(f.saved.size,1);
});

test('ambiguous publish is not treated as confirmed; retries reuse the same idempotency key', async () => {
 let calls = 0;
 const f = fixture({publish:() => ++calls === 1 ? {messageId:null} : {messageId:'confirmed'}});
 await assert.rejects(f.fresh().schedule(id), /PUBLISH_UNCONFIRMED/);
 await f.fresh().schedule(id);
 assert.equal(f.messages[0].options.idempotencyKey,f.messages[1].options.idempotencyKey);
 assert.equal(f.saved.size,0);
});

test('early, foreign-topic, modified-scope and superseded events never write a decision',async () => {
 const f = fixture(), a = f.fresh();
 await a.schedule(id);
 const [{payload}] = f.messages;
 await assert.rejects(a.deliver(payload,metadata), /NOT_YET_DUE/);
 f.advance(2000);
 assert.equal((await a.deliver(payload,{topicName:'foreign'})).status,'DELIVERY_REJECTED');
 assert.equal((await a.deliver({...payload,executionAuthorized:true},metadata)).status,'DELIVERY_REJECTED');
 f.state.revision++;
 assert.equal((await a.deliver(payload,metadata)).status,'EXPECTATION_NO_LONGER_CURRENT');
 assert.equal(f.saved.size,0);
});

test('unavailable Ledger or interrupted commit is retried; lost reply after commit does not replay the observation',async () => {
 const f = fixture();
 await f.fresh().schedule(id);
 const [{payload}] = f.messages;
 f.advance(2000);
 f.unavailable(true);
 await assert.rejects(f.fresh().deliver(payload,metadata), /LEDGER_UNAVAILABLE/);
 f.unavailable(false);
 f.interrupt('before-commit');
 await assert.rejects(f.fresh().deliver(payload,metadata), /before commit/);
 assert.equal(f.saved.size,0);
 f.interrupt('after-commit');
 await assert.rejects(f.fresh().deliver(payload,metadata), /after commit/);
 f.interrupt(null);
 assert.equal((await f.fresh().deliver(payload,metadata)).status,'OBSERVATION_ALREADY_RECORDED');
 assert.equal(f.saved.size,1);
});

test('invalid or authority-bearing recorder result never acknowledges the delivery', async () => {
 const f = fixture();
 await f.fresh().schedule(id);
 f.advance(2000);
 for (const result of [
  {status:'OBSERVATION_RECORDED',executionAuthorized:true,receipt:sha('c')},
  {status:'OBSERVATION_RECORDED',executionAuthorized:false}
 ]) {
  const adapter = createDeadlineQualificationAdapter({...f.bindings,reconsiderExactExpectation:async () => result});
  await assert.rejects(adapter.deliver(f.messages[0].payload,metadata), /RECONSIDERATION_UNCONFIRMED/);
 }
});

test('a standalone due wake carries elapsed time but does not invent a missed outcome',async()=>{
 const f=fixture();
 Object.assign(f.state,{kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE',sourceId:continuityRootId});
 const observedAt=new Date(baseline+2_000).toISOString();
 let first=true;
 const adapter=createDeadlineQualificationAdapter({...f.bindings,
  async reconsiderExactExpectation({ownerId:owner,expectationReceipt}){
   assert.equal(owner,ownerId);
   assert.equal(expectationReceipt,sha('b'));
   const status=first?'OBSERVATION_RECORDED':'OBSERVATION_ALREADY_RECORDED';
   first=false;
   return {status,observedAt,receipt:sha('c'),executionAuthorized:false,sourceCurrent:true};
  }
 });
 await adapter.schedule(id);
 const [{payload}]=f.messages;
 await assert.rejects(adapter.deliver(payload,metadata),/NOT_YET_DUE/);
 f.advance(2000);
 const original=await adapter.deliver(payload,metadata);
 assert.equal(original.temporal_evidence.kind,'EXPECTED_OBSERVATION_WINDOW_ELAPSED');
 assert.equal(original.temporal_evidence.known_at,observedAt);
 assert.equal(original.temporal_evidence.due_at,f.state.dueAt);
 assert.equal(original.temporal_evidence.actual_event_at,null);
 assert.equal(original.temporal_evidence.non_occurrence_verified,false);
 assert.equal(original.temporal_evidence.outcome_status,'UNKNOWN');
 assert.equal(original.temporal_evidence.execution_authorized,false);
 f.advance(700);
 const replay=await adapter.deliver(payload,metadata);
 assert.deepEqual(replay.temporal_evidence,original.temporal_evidence);
 f.state.continuityHead=sha('d');
 assert.deepEqual(await adapter.deliver(payload,metadata),{status:'EXPECTATION_NO_LONGER_CURRENT'});
});

test('owner Universe keeps observed, missing and superseded deadlines distinct', async()=>{
 const {projectOwnerUniverseTimeObservations}=await import('../src/reality-ppf-deadline-delivery-adapter-v1.js');
 const common={owner_id:ownerId,source_id:continuityRootId,expectation_id:id,
  source_head_sha256:sha('a'),expectation_receipt_sha256:sha('b'),
  due_at:'2026-12-16T00:30:00.000Z',source_current:true,
  observation_receipt_sha256:sha('c'),known_at:'2026-12-16T00:35:00.000Z'};
 const project=(...observations)=>projectOwnerUniverseTimeObservations({
  status:'OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY',owner_id:ownerId,
  execution_authorized:false,model_inquiry_authorized:false,observations
 },{ownerId,now:baseline});
 const observed=project(common).observations[0];
 assert.equal(observed.standing,'DUE_OBSERVED_OUTCOME_UNKNOWN');
 assert.equal(observed.reconsider_source_dependent_conclusions,true);
 assert.equal(observed.non_occurrence_verified,false);
 assert.equal(observed.actual_event_at,null);
 const pending=project({...common,known_at:null,observation_receipt_sha256:null}).observations[0];
 assert.equal(pending.standing,'DUE_OBSERVATION_MISSING');
 assert.equal(pending.reconsider_source_dependent_conclusions,false);
 const future=project({...common,due_at:'2026-12-16T01:45:00.000Z',
  known_at:null,observation_receipt_sha256:null}).observations[0];
 assert.equal(future.standing,'NOT_YET_DUE');
 const old=project({...common,source_current:false}).observations[0];
 assert.equal(old.standing,'HISTORICAL_SOURCE_SUPERSEDED');
 assert.equal(old.known_at,observed.known_at);
 assert.equal(old.reconsider_source_dependent_conclusions,false);
 for(const altered of [
  {...common,owner_id:continuityRootId},
  {...common,known_at:'2026-12-16T00:20:00.000Z'},
  {...common,known_at:'2026-12-16T01:35:00.000Z'},
  {...common,observation_receipt_sha256:null}
 ])assert.equal(project(altered),null);
 assert.equal(project(common,common),null);
});
