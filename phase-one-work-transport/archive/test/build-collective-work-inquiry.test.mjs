import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {buildCollectiveWorkInquiryPacket} from '../src/build-collective-work-inquiry.mjs';
const digest=x=>'sha256:'+createHash('sha256').update(String(x)).digest('hex');
const observedAt='2026-12-22T00:00:00.000Z';
const inspect=({message})=>({execution_authorized:false,semantic_accuracy_verified:false,
 raw_content_digest:digest(message),packet_id:'rsp:'+'1'.repeat(32),transformation_receipt_id:'tr:'+'2'.repeat(32)});
function snapshot(){
 return {status:'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',execution_authorized:false,job_readiness_verified:false,
  archive_receipt_sha256:digest('archive'),manifest_sha256:digest('manifest'),approval_receipt_sha256:digest('approval'),
  snapshot_sha256:digest('exact snapshot'),members:Array.from({length:128},(_,i)=>({
  member_sha256:digest('m'+i),evidence_sha256:digest(i),title:'Example archived title '+i,source_family:'GITHUB_PULL_REQUEST',
  disposition:i<30?'NEEDS_CURRENT_VALIDATION':i<65?'HISTORICAL_REVALIDATION_REQUIRED':i<125?'SOURCE_NO_LONGER_CURRENT':'SETTLED_NO_REPLAY',
  first_discovered_at:'2026-09-18T00:00:00Z',historical_receipt_sha256:i===125?digest('prior verified settlement'):null
 }))};
}
test('all 128 hints reach one bounded existing PPF input without suggesting ACT',()=>{
 const s=snapshot();const r=buildCollectiveWorkInquiryPacket({snapshot:s,inspect,observedAt});
 assert.equal(r.evidence.length,8);assert.equal(r.citations.length,128);
 assert.equal(r.evidence.flatMap(x=>JSON.parse(x.observation).observations).length,128);
 assert.ok(JSON.stringify(r.evidence).length<=20000);
 assert.equal(r.model_options.preShiftWorkFormation,false);
 assert.equal(r.citations[125].historical_receipt_sha256,s.members[125].historical_receipt_sha256);
 assert.equal(r.packet_sha256,buildCollectiveWorkInquiryPacket({snapshot:s,inspect,observedAt}).packet_sha256);
});
test('malformed, partial, duplicated or falsely verified evidence never reaches collective reasoning',()=>{
 for(const patch of [
  {status:'REQUESTED_BUT_NOT_AUTHORIZED'},{execution_authorized:true},{job_readiness_verified:true},
  {members:snapshot().members.slice(1)},{members:snapshot().members.fill(snapshot().members[0])}
 ]){
  assert.equal(buildCollectiveWorkInquiryPacket({snapshot:{...snapshot(),...patch},inspect,observedAt}),null);
 }
 assert.equal(buildCollectiveWorkInquiryPacket({snapshot:snapshot(),inspect:()=>null,observedAt}),null);
});
test('long delimiter-heavy titles are bounded, not allowed to hide a record',()=>{
 const data=snapshot();data.members=data.members.map(x=>({...x,title:'"\\'.repeat(200)}));
 const r=buildCollectiveWorkInquiryPacket({snapshot:data,inspect,observedAt});
 assert.equal(r.citations.length,128);
 assert.ok(JSON.stringify(r.evidence).length<=20000);
});
