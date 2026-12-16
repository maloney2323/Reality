import test from 'node:test';
import assert from 'node:assert/strict';
import {stimulateStandaloneUniverse} from '../src/reality-governed-auto-trigger-v1.0.js';
import {reviewExactEmployeeInquiry} from '../src/reality-model-gateway-v0.1.js';

const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const event='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const claim='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const source='provider:inventory:a17';
const sha=c=>'sha256:'+c.repeat(64);
const when='2026-12-16T13:00:00.000Z';
const flags={read_only:true,execution_authorized:false,external_actions_authorized:false,
 installation_authorized:false,production_changed:false};
const identity={event_id:event,owner_id:owner,kind:'EXTERNAL_BUSINESS_OBSERVATION',
 source_ref:source,evidence_receipt_sha256:sha('a')};
function fixture(){
 let receipt=null,reads=0,calls=0;
 return {
  args:{
   delivery:identity,now:()=>Date.parse(when)+10_000,
   async claimExact(s){
    assert.deepEqual(s,identity);
    return receipt??{...s,...flags,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     claim_id:claim,scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
   },
   async readExact(s){
    reads++;
    return {...s,...flags,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[
      {owner_id:owner,source_read_authorized:true,source_ref:source,observation_receipt_sha256:sha('a'),evidence_basis_sha256:sha('1'),
       known_at:when,observation:'Count received: 8.'},
      {owner_id:owner,source_read_authorized:true,source_ref:'provider:receiving:day4',
       observation_receipt_sha256:sha('b'),evidence_basis_sha256:sha('2'),known_at:when,observation:'Delivery manifest: 10.'}
     ]};
   },
   async review({evidence,standalone,universePPF}){
    calls++;
    assert.equal(standalone,true);
    assert.equal(universePPF.course_comparison.existing_objective_required,false);
    assert.equal(evidence.length,2);
    assert.equal(JSON.parse(evidence[1].observation).source_ref,'provider:receiving:day4');
    return {mode:'defer',next_step:'',reason:'Only a difference in these records is established.',
     evidence_ids:['evidence_1','evidence_2']};
   },
   async recordExact(s){
    return receipt={...s,...flags,model_inquiry_authorized:false,
     status:'UNIVERSE_WAKE_DECISION_RECORDED',decision_receipt_sha256:sha('f')};
   }
  },
  counts:()=>({reads,calls})
 };
}
test('ordinary observation requests objective-free judgment and recovers the exact receipt without replay',async()=>{
 const f=fixture();
 const a=await stimulateStandaloneUniverse(f.args);
 assert.equal(a.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(a.execution_authorized,false);
 assert.equal(a.recovered,false);
 const b=await stimulateStandaloneUniverse(f.args);
 assert.equal(b.recovered,true);
 assert.equal(a.decision_receipt_sha256,b.decision_receipt_sha256);
 assert.deepEqual(f.counts(),{reads:2,calls:1});
});
test('grant refusal, forged delivery fields and another owner never reach judgment',async()=>{
 const f=fixture();
 const bad=await stimulateStandaloneUniverse({...f.args,delivery:{...identity,significance:true}});
 assert.equal(bad.status,'UNIVERSE_WAKE_SCOPE_UNVERIFIED');
 const denied=await stimulateStandaloneUniverse({...f.args,claimExact:async()=>({...identity,...flags,model_inquiry_authorized:false})});
 assert.equal(denied.status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 const other=await stimulateStandaloneUniverse({...f.args,readExact:async scope=>{
  const r=await f.args.readExact(scope);r.observations[1].owner_id=event;return r;
 }});
 assert.equal(other.status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 assert.equal(f.counts().calls,0);
});
test('a changed second source prevents the previously grounded decision from recording',async()=>{
 const f=fixture();
 let count=0;
 const r=await stimulateStandaloneUniverse({...f.args,readExact:async scope=>{
  const v=await f.args.readExact(scope);
  if(++count===2)v.observations[1].observation_receipt_sha256=sha('d');
  return v;
 },recordExact:async()=>assert.fail('stale decision reached recording')});
 assert.equal(r.status,'UNIVERSE_WAKE_BASIS_CHANGED');
});
test('no supplied objective is required only in standalone gateway mode',async()=>{
 const evidence=[{id:'evidence_1',observation:'Ordinary observation'}];
 const fetchImpl=async()=>{throw Error('no transport expected for malformed model request')};
 assert.equal(await reviewExactEmployeeInquiry({evidence,fetchImpl}),null);
 assert.equal(await reviewExactEmployeeInquiry({evidence:[
  {id:'objective',observation:'not a standalone input'},...evidence
 ],standalone:true,fetchImpl}),null);
});
