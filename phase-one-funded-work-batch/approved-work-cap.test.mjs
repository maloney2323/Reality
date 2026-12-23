import test from 'node:test';
import assert from 'node:assert/strict';
import {readWorkCapCents,renderWorkCapUSD,acceptFundedWorkReview,ownerFundedApproveBody} from './approved-work-cap.mjs';
const h=x=>'sha256:'+x.repeat(64),now=Date.parse('2026-12-23T04:45Z');
const base={status:'WORK_BATCH_FUNDED_REVIEW_READY',cap_cents:625,finding_count:128,currency:'USD',
 inventory_sha256:h('1'),manifest_sha256:h('2'),approval_fingerprint:h('3'),expires_at:'2026-12-23T04:55Z',
 model_spend_authorized:false,execution_authorized:false};
test('no default or inexact amounts; formatting cannot choose a cap',()=>{
 for(const input of ['',null,0,'0','-1','1e3','0x5','2.001','1.','001',' 1','1\n','100.01','<b>1</b>'])
  assert.equal(readWorkCapCents(input),null);
 assert.equal(readWorkCapCents('6.25'),625);assert.equal(renderWorkCapUSD(625),'US$6.25');
});
test('approval uses only the reviewed current amount and exact token',()=>{
 const v=acceptFundedWorkReview(base,625,now);assert.equal(v.cap_label,'US$6.25');
 assert.deepEqual(ownerFundedApproveBody(v,'6.25',now),{action:'approve',cap_cents:625,scope_fingerprint:h('3')});
 assert.equal(ownerFundedApproveBody(v,'6.26',now),null);
 assert.equal(ownerFundedApproveBody(v,'6.25',Date.parse(base.expires_at)),null);
 for(const patch of [{finding_count:65},{currency:'EUR'},{model_spend_authorized:true},
  {execution_authorized:true},{manifest_sha256:null},{approval_fingerprint:'not-a-fingerprint'},{cap_cents:626}]){
  assert.equal(acceptFundedWorkReview({...base,...patch},625,now),null);
 }
});
