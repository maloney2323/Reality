import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindCollectiveWorkPpf} from './run-collective-work-ppf.mjs';
const h=x=>'sha256:'+createHash('sha256').update(String(x)).digest('hex');
const scope={owner_id:'11111111-1111-1111-1111-111111111111',trial_id:'22222222-2222-2222-2222-222222222222',
 deployment_id:'dpl_CollectiveFixture',capability:'a'.repeat(64),approval_receipt_sha256:h('owner approval')};
const snapshot={status:'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',observed_at:'2026-12-22T21:00:00Z',
 approval_receipt_sha256:scope.approval_receipt_sha256,execution_authorized:false,job_readiness_verified:false,
 archive_receipt_sha256:h('signed archive'),manifest_sha256:h('128 manifest'),snapshot_sha256:h('snapshot'),
 members:Array.from({length:128},(_,n)=>({member_sha256:h('id'+n),evidence_sha256:h(n),title:'fixture case '+n,
  disposition:n<30?'NEEDS_CURRENT_VALIDATION':n<65?'HISTORICAL_REVALIDATION_REQUIRED':n<125?'SOURCE_NO_LONGER_CURRENT':'SETTLED_NO_REPLAY',source_family:'GITHUB_ISSUE',first_discovered_at:'2026-11-18T12:00:00Z'}))};
function fixture({reply={reason:'A potentially shared cause needs verification.',mode:'suggest',findings:[],evidence_ids:['evidence_1']},read=snapshot,assertPacket=()=>{}}={}){
 let calls=0;
 const run=bindCollectiveWorkPpf({apiKey:'test-only',fetchImpl:()=>{throw Error('no provider calls permitted in this test');},
  readNativeSnapshot:async()=>read,invokePermit:async()=>{throw Error('test never sends a request');},
  inspect:({message})=>({execution_authorized:false,semantic_accuracy_verified:false,raw_content_digest:h(message),
   packet_id:'rsp:'+'1'.repeat(32),transformation_receipt_id:'tr:'+'2'.repeat(32)}),
  validateDecision:(x,valid)=>x.evidence_ids?.every(valid)?x:null,
  existingPpfReview:async ctx=>{
   calls++;
   assert.equal(ctx.preShiftWorkFormation,false);
   assert.equal(ctx.preserveCourses,true);
   assertPacket(ctx.evidence.map(x=>JSON.parse(x.observation)));
   const sent=ctx.evidence.flatMap(x=>JSON.parse(x.observation).observations);
   assert.equal(sent.length,65);
   assert.ok(sent.every(x=>Number(x[0].slice(1))<=65));
   assert.deepEqual(JSON.parse(ctx.evidence[0].observation).routing_counts,{unresolved:65,settled:3,not_current:60});
   return reply;
  }});
 return {run,calls:()=>calls};
}
test('the existing PPF reviews 65 unresolved findings and no stale or settled material',async()=>{
 const t=fixture(),r=await t.run(scope);
 assert.equal(r.status,'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED');
 assert.equal(r.job_readiness_verified,false);
 assert.equal(r.resolved_originals,0);
 assert.equal(t.calls(),1);
});
test('a substituted snapshot or premature ACT never produces an available finding',async()=>{
 const t=fixture({read:{...snapshot,approval_receipt_sha256:h('wrong approval')}});
 assert.equal((await t.run(scope)).status,'COLLECTIVE_SCOPE_NOT_ADMITTED');
 assert.equal(t.calls(),0);
 const a=fixture({reply:{pre_shift_proposal:{decision:'ACT'}}});
 assert.equal((await a.run(scope)).status,'COLLECTIVE_ADVISORY_NOT_AVAILABLE');
});

test('the existing proof boundary must validate all citations before the final signal receipt',async()=>{
 const a=fixture({reply:{mode:'suggest',findings:[],evidence_ids:['not-in-this-packet']}});
 assert.equal((await a.run(scope)).status,'COLLECTIVE_ADVISORY_NOT_AVAILABLE');
});

test('a malformed record cannot evade validation by being marked settled',async()=>{
 const members=snapshot.members.map(x=>({...x}));
 members[127].evidence_sha256='malformed';
 const a=fixture({read:{...snapshot,members}});
 assert.equal((await a.run(scope)).status,'COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
 assert.equal(a.calls(),0);
});
test('no unresolved items means no provider call',async()=>{
 const members=snapshot.members.map(x=>({...x,disposition:'SETTLED_NO_REPLAY'}));
 const a=fixture({read:{...snapshot,members}});
 assert.equal((await a.run(scope)).status,'COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
 assert.equal(a.calls(),0);
});
test('only native exact lineage supplies past versus present, and mismatch is not a materiality verdict',async()=>{
 const members=snapshot.members.map((x,n)=>({...x,revision_relation:n===3?'DIFFERENT_REVISION_MATERIALITY_UNKNOWN':'SAME_PINNED_REVISION'}));
 const recovery={status:'EXACT_RECOVERY_PARENT',parent_manifest_sha256:h('old manifest'),parent_approval_sha256:h('old approval'),
 changed_revision_count:1,materiality_assessed:false,execution_authorized:false};
 const {run}=fixture({read:{...snapshot,members,recovery},assertPacket:observations=>{
  assert.equal(observations.flatMap(x=>x.observations).filter(row=>row.includes('DIFFERENT_REVISION_MATERIALITY_UNKNOWN')).length,1);
  assert.ok(observations.every(x=>x.recovery_context.present.includes('do not by themselves')));
  assert.ok(observations.every(x=>!JSON.stringify(x).includes(h('old approval'))));
 }});
 assert.equal((await run(scope)).status,'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED');
 for(const bad of [{...recovery,changed_revision_count:2},{...recovery,materiality_assessed:true},null]){
  const a=fixture({read:{...snapshot,members,recovery:bad}});
  assert.equal((await a.run(scope)).status,'COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
  assert.equal(a.calls(),0);
 }
});
