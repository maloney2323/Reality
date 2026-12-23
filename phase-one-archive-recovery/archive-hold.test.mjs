import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExactApprovedWorkArchiveWake} from './exact-approved-work-archive.mjs';
const hash=c=>'sha256:'+c.repeat(64);
const owner='11111111-1111-4111-8111-111111111111';
const preview='dpl_ArchiveRecoveryFixture';
const locator={owner_id:owner,deployment_id:preview,approval_receipt_sha256:hash('a'),inventory_sha256:hash('b')};
const wake={...locator,kind:'APPROVED_EXACT_WORK_BATCH_WAKE',after_event:null};
const topic={topicName:'reality-universe-external-evidence-v1'};
const now=Date.parse('2026-12-23T13:00:00Z');
const state={...locator,manifest_sha256:hash('c'),expires_at:new Date(now+60000).toISOString(),
 execution_authorized:false,provider_fresh_read_authorized:false,model_spend_authorized:false,shift_authorized:false};
function fixture({durable=true,already=false}={}){
 let held=already, reads=0, prepares=0, dispatches=0;
 const run=bindExactApprovedWorkArchiveWake({
  owner,preview,now:()=>now,
  readCurrentDispatchState:async()=>{reads++;return {...state,status:held?'ARCHIVE_EXACT_SNAPSHOT_HOLD':'ARCHIVE_PREPARATION_PENDING'}},
  prepareArchive:async()=>{prepares++;held=durable;return {status:'ARCHIVE_EXACT_SNAPSHOT_HOLD',execution_authorized:false}},
  prepareSignedDispatch:async()=>{dispatches++;throw Error('MUST_NOT_DISPATCH')}
 });
 return {run,calls:()=>({reads,prepares,dispatches})};
}
test('a durable hold stops before dispatch and redelivery does not read the source again',async()=>{
 const f=fixture();
 assert.equal((await f.run(wake,topic)).status,'ARCHIVE_EXACT_SNAPSHOT_HOLD');
 assert.equal((await f.run(wake,topic)).status,'ARCHIVE_EXACT_SNAPSHOT_HOLD');
 assert.deepEqual(f.calls(),{reads:3,prepares:1,dispatches:0});
});
test('unconfirmed hold is retryable, not mistaken for a durable stop',async()=>{
 const f=fixture({durable:false});
 await assert.rejects(f.run(wake,topic),/HOLD_NOT_DURABLE/);
 assert.equal(f.calls().dispatches,0);
});
test('wrong owner, topic or approval is not eligible',async()=>{
 const f=fixture({already:true});
 assert.equal((await f.run({...wake,owner_id:'22222222-2222-4222-8222-222222222222'},topic)).status,'ARCHIVE_WAKE_NOT_ADMITTED');
 assert.equal((await f.run(wake,{topicName:'wrong'})).status,'ARCHIVE_WAKE_NOT_ADMITTED');
 assert.equal((await f.run({...wake,approval_receipt_sha256:hash('e')},topic)).status,'ARCHIVE_WAKE_NOT_ADMITTED');
 assert.equal(f.calls().prepares,0);
});
