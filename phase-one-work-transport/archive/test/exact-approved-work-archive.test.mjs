import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindExactApprovedWorkArchive} from '../src/exact-approved-work-archive.mjs';
const h=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const now=1_800_000_000_000;
const instant='2026-11-17T01:23:04.157791Z';
const locator={owner_id:'11111111-1111-1111-1111-111111111111',inventory_sha256:h('inventory'),
 deployment_id:'dpl_ExactFixture',approval_receipt_sha256:h('approval')};
const pin={...locator,manifest_sha256:h('manifest'),source_scope_sha256:h('exact donor scope')};
const noEffect={execution_authorized:false,provider_fresh_read_authorized:false,model_spend_authorized:false,shift_authorized:false};
const one={source_identity:'github:issue:188',evidence_sha256:h('original evidence'),
 source_family:'GITHUB_ISSUE',disposition:'NEEDS_CURRENT_VALIDATION',first_discovered_at:instant,
 source_observed_at:instant,source_ref:'https://github.com/example/Reality/issues/188',employee:'Quinn',title:'original fixture'};
const two={...one,source_identity:'github:issue:201',evidence_sha256:h('other original'),
 disposition:'HISTORICAL_REVALIDATION_REQUIRED'};
const settled={...one,source_identity:'github:issue:185',disposition:'SETTLED_NO_REPLAY'};
const stale={...one,source_identity:'github:issue:143',disposition:'SOURCE_NO_LONGER_CURRENT'};
const member=x=>({member_sha256:h(x.source_identity),evidence_sha256:x.evidence_sha256,
 source_family:x.source_family,disposition:x.disposition,first_discovered_at:x.first_discovered_at});
function fixture({plan={},donor={},stage={},expiresAt=now+300000,expiredDuringRead=false}={}){
 let cur=now;
 const calls=[];
 const bound=bindExactApprovedWorkArchive({
  now:()=>cur,
  readCurrentArchivePlan:async l=>{calls.push(['scope',l]);return {
   ...pin,...noEffect,status:'CURRENT_SIGNED_ARCHIVE_PREPARATION',expires_at:new Date(expiresAt).toISOString(),
   members:[one,settled,stale,two].map(member),...plan};},
  readExactOriginalMetadata:async l=>{
   calls.push(['read',l]);if(expiredDuringRead)cur=expiresAt;
   return {...pin,...noEffect,status:'EXACT_APPROVED_ORIGINAL_ARCHIVE_READ',donor_receipt_sha256:h('donor'),
    donor_attestation:'test-only:opaque!signature!',members:[two,stale,one,settled],...donor};
  },
  stageExactOriginalMetadata:async l=>{calls.push(['stage',l]);return {
   ...pin,...noEffect,status:'ARCHIVE_EXACT_METADATA_STAGED',staged_count:4,work_eligible_count:2,donor_receipt_sha256:h('donor'),
   archive_receipt_sha256:h('new archive receipt'),...stage};}
 });
 return {bound,calls};
}
test('one exact owner receipt archives every original; stale and settled are not eligible to publish',async()=>{
 const f=fixture();
 const result=await f.bound(locator);
 assert.equal(result.status,'ARCHIVE_EXACT_METADATA_STAGED');
 assert.equal(result.staged_count,4);
 assert.equal(result.work_eligible_count,2);
 assert.equal(result.execution_authorized,false);
 assert.deepEqual(f.calls.map(x=>x[0]),['scope','read','stage']);
 assert.deepEqual(f.calls[1][1].members,[one,settled,stale,two].map(member));
 assert.equal(f.calls[2][1].approval_receipt_sha256,locator.approval_receipt_sha256);
 assert.equal(f.calls[2][1].donor_attestation,'test-only:opaque!signature!');
});
test('no owner approval, wrong deployment, duplicate manifest, or expiry blocks source/provider read',async()=>{
 for(const cfg of [{plan:{approval_receipt_sha256:h('wrong')}},{plan:{deployment_id:'dpl_WrongFixture'}},
  {plan:{members:[one,one].map(member)}},{expiresAt:now}]) {
  const f=fixture(cfg);
  assert.match((await f.bound(locator)).status,/ARCHIVE_OWNER_SCOPE_NOT_CURRENT|ARCHIVE_PINNED_MEMBERS_INVALID/);
  assert.deepEqual(f.calls.map(x=>x[0]),['scope']);
 }
 const f=fixture();
 await f.bound({...locator,approval_receipt_sha256:null});
 assert.deepEqual(f.calls,[]);
});
test('refresh, settled substitution, duplicate member, lost provenance, or mid-read expiry cannot stage',async()=>{
 for(const cfg of [
  {donor:{members:[{...one,evidence_sha256:h('refresh, same source')},two,stale,settled]}},
  {donor:{members:[one,two]}},
  {donor:{members:[one,two,stale,stale]}},
  {donor:{members:[{...one,first_discovered_at:'2026-11-17T01:23:04.157790Z'},two,stale,settled]}},
  {donor:{donor_receipt_sha256:null}},
  {expiredDuringRead:true}
 ]){
  const f=fixture(cfg);
  assert.match((await f.bound(locator)).status,/ARCHIVE_.*NOT_EXACT|ARCHIVE_SOURCE_PROOF_NOT_ESTABLISHED/);
  assert.deepEqual(f.calls.map(x=>x[0]),['scope','read']);
 }
});
test('only exact durable native archive receipt counts (not a dispatch, activation, or provider read)',async()=>{
 for(const cfg of [{stage:{staged_count:1}},{stage:{work_eligible_count:4}},{stage:{archive_receipt_sha256:null}},
  {stage:{execution_authorized:true}},{stage:{donor_receipt_sha256:h('other')}}]){
  const f=fixture(cfg);
  assert.equal((await f.bound(locator)).status,'ARCHIVE_NATIVE_STAGE_UNCONFIRMED');
 }
 const f=fixture({stage:{status:'ARCHIVE_EXACT_METADATA_ALREADY_STAGED'}});
 assert.equal((await f.bound(locator)).status,'ARCHIVE_EXACT_METADATA_ALREADY_STAGED');
});

test('the full operational batch retains 128 originals, of which only 65 can enter Work evaluation',async()=>{
 const rows=Array.from({length:128},(_,i)=>({...one,source_identity:'test:original:'+i,
  disposition:i<30?one.disposition:i<65?two.disposition:i<125?stale.disposition:settled.disposition}));
 const f=fixture({plan:{members:rows.map(member)},donor:{members:rows},
  stage:{staged_count:128,work_eligible_count:65}});
 const r=await f.bound(locator);
 assert.equal(r.staged_count,128);
 assert.equal(r.work_eligible_count,65);
 assert.equal(f.calls[1][1].members.length,128);
 assert.equal(f.calls[2][1].members.filter(x=>x.disposition==='SETTLED_NO_REPLAY').length,3);
});

test('signed batch wake waits for true owner consent, then recovers an interrupted native dispatch without another source read',async()=>{
 const {bindExactApprovedWorkArchiveWake}=await import('../src/exact-approved-work-archive.mjs');
 const first=fixture();
 const nowISO=new Date(now+300000).toISOString();
 let approved=false,stage=null,dispatch=null,attempts=0;
 let interrupted=true;
 const bind=bindExactApprovedWorkArchiveWake({
  owner:locator.owner_id,preview:locator.deployment_id,now:()=>now,
  readCurrentDispatchState:async l=>approved?{
   ...pin,...noEffect,expires_at:nowISO,archive_receipt_sha256:stage,dispatch_receipt_sha256:dispatch,
   status:dispatch?'ARCHIVE_DISPATCH_PREPARED':stage?'ARCHIVE_METADATA_STAGED':'ARCHIVE_PREPARATION_PENDING'
  }:null,
  prepareArchive:async l=>{const x=await first.bound(l);stage=x.archive_receipt_sha256;return x;},
  prepareSignedDispatch:async l=>{
   assert.deepEqual(l,{...locator,manifest_sha256:pin.manifest_sha256,archive_receipt_sha256:stage});
   assert.ok(stage);
   attempts++;dispatch=h('same native dispatch');
   if(interrupted){interrupted=false;throw Error('lost reply after atomic dispatch');}
   return {...l,...noEffect,status:'ARCHIVE_SIGNED_DISPATCH_PREPARED',dispatch_receipt_sha256:dispatch};
  }
 });
 const wake={...locator,kind:'APPROVED_EXACT_WORK_BATCH_WAKE',after_event:null};
 const metadata={topicName:'reality-universe-external-evidence-v1'};
 assert.equal((await bind(wake,metadata)).status,'ARCHIVE_WAKE_NOT_ADMITTED');
 assert.equal(attempts,0);
 assert.deepEqual(first.calls,[]);
 approved=true;
 assert.equal((await bind({...wake,after_event:'22222222-2222-2222-2222-222222222222'},metadata)).status,
  'ARCHIVE_WAKE_NOT_ADMITTED');
 await assert.rejects(bind(wake,metadata),/lost reply/);
 const recovered=await bind(wake,metadata);
 assert.equal(recovered.status,'ARCHIVE_SIGNED_DISPATCH_RECOVERED');
 assert.equal(recovered.dispatch_receipt_sha256,dispatch);
 assert.equal(attempts,1);
 assert.deepEqual(first.calls.map(x=>x[0]),['scope','read','stage']);
 approved=false;
 assert.equal((await bind(wake,metadata)).status,'ARCHIVE_WAKE_NOT_ADMITTED');
 assert.equal(attempts,1);
});

test('scope revocation after native archive staging prevents dispatch and exact receipt drift fails',async()=>{
 const {bindExactApprovedWorkArchiveWake}=await import('../src/exact-approved-work-archive.mjs');
 for(const drift of [false,true]){
  let r=0,dispatched=0;
  const b=bindExactApprovedWorkArchiveWake({
   owner:locator.owner_id,preview:locator.deployment_id,now:()=>now,
   readCurrentDispatchState:async()=>++r===1?{...pin,...noEffect,expires_at:new Date(now+200000).toISOString(),
    status:'ARCHIVE_PREPARATION_PENDING'}:drift?{...pin,...noEffect,expires_at:new Date(now+200000).toISOString(),
    status:'ARCHIVE_METADATA_STAGED',archive_receipt_sha256:h('wrong')} : null,
   prepareArchive:async()=>({...noEffect,status:'ARCHIVE_EXACT_METADATA_STAGED',archive_receipt_sha256:h('true')}),
   prepareSignedDispatch:async()=>{dispatched++;return null;}
  });
  const call=()=>b({...locator,kind:'APPROVED_EXACT_WORK_BATCH_WAKE',after_event:null},
   {topicName:'reality-universe-external-evidence-v1'});
  if(drift)await assert.rejects(call,/EXACT_ARCHIVE_NATIVE_PREPARATION_NOT_CONFIRMED/);
  else assert.equal((await call()).status,'ARCHIVE_WAKE_NOT_ADMITTED');
  assert.equal(dispatched,0);
 }
});

test('existing private Work queue cannot read pending notices or publish before exact archive dispatch receipt',async()=>{
 const {bindIsolatedApprovedWorkBatchQueue}=await import('../overlay/reality-isolated-approved-work-batch-queue-v1.mjs');
 const order=[];
 const wake={...locator,kind:'APPROVED_EXACT_WORK_BATCH_WAKE',after_event:null};
 const metadata={topicName:'reality-universe-external-evidence-v1'};
 const fixtureInput={owner:locator.owner_id,preview:locator.deployment_id,queue:{send:async()=>({messageId:'fixture'})},
  readNotices:async()=>{order.push('read');return [{kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:locator.owner_id,
   event_id:'33333333-3333-3333-3333-333333333333',source_ref:'provider:reality-employee-work:'+'1'.repeat(64),
   evidence_receipt_sha256:h('signed evidence')}]},
  publishOriginal:async()=>{order.push('publish');return {status:'EXACT_EMPLOYEE_EVENT_PUBLISHED',execution_authorized:false};}};
 assert.equal(bindIsolatedApprovedWorkBatchQueue(fixtureInput),null);
 let permit=false;
 const queue=bindIsolatedApprovedWorkBatchQueue({...fixtureInput,prepareApprovedArchive:async l=>{
  assert.deepEqual(l,wake);
  order.push('proof');
  return permit?{status:'ARCHIVE_SIGNED_DISPATCH_RECOVERED',execution_authorized:false,
   archive_receipt_sha256:h('archive'),dispatch_receipt_sha256:h('dispatch')}:{status:'ARCHIVE_WAKE_NOT_ADMITTED'};
 }});
 assert.equal((await queue.deliverAuthenticated(wake,metadata)).status,'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED');
 assert.deepEqual(order,['proof']);
 permit=true;
 assert.equal((await queue.deliverAuthenticated(wake,metadata)).status,'EXACT_WORK_BATCH_EVIDENCE_PAGE_DISPATCHED');
 assert.deepEqual(order,['proof','proof','read','publish']);
});
