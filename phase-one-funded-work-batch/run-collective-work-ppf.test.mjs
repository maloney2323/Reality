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
  disposition:n<125?'NEEDS_CURRENT_VALIDATION':'SETTLED_NO_REPLAY',source_family:'GITHUB_ISSUE',first_discovered_at:'2026-11-18T12:00:00Z'}))};
function fixture({reply={reason:'A potentially shared cause needs verification.',mode:'suggest',findings:[],evidence_ids:['evidence_1']},read=snapshot}={}){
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
   assert.equal(ctx.evidence.flatMap(x=>JSON.parse(x.observation).observations).length,128);
   return reply;
  }});
 return {run,calls:()=>calls};
}
test('the existing PPF receives all 128 indices as collective context, not work authorization',async()=>{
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
