import {test} from 'node:test';
import assert from 'node:assert/strict';
import {reasonAboutSavedWork} from '../src/reality-chat-universe-cognitive-projection-v1.js';
import {readExactUniverseInquiryEvidence} from '../src/reality-governed-auto-trigger-v1.0.js';

const owner='11111111-1111-4111-8111-111111111111';
const requestId='22222222-2222-4222-8222-222222222222';
const claim='33333333-3333-4333-8333-333333333333';
const sourceRef='supabase:reality_chat_messages:44444444-4444-4444-8444-444444444444';
const sha=c=>'sha256:'+c.repeat(64);
const safe={read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false};

function fixture({choice='read_1',revoked=false,wrongReceipt=false,wrongOwner=false,claimApproved=true}={}){
 let scope,reads=0,decisions=0,picks=0,consulted=false;
 const observation={source_ref:'provider:business:exact-item',owner_id:owner,
  source_read_authorized:true,observation_receipt_sha256:sha('a'),evidence_basis_sha256:sha('b'),
  known_at:'2026-12-17T12:00:00Z',effective_at:'2026-12-16T12:00:00Z',observation:'Independent stock count confirmed.'};
 const option={id:'read_1',owner_id:owner,read_only:true,exact_read_authorized:true,
  source_ref:observation.source_ref,basis_sha256:sha('d'),description:'Read the scoped receiving record.',max_cost_units:1};
 const make=()=>({...scope,...safe,claim_id:claim});
 const input={ownerId:owner,requestId,now:()=>Date.parse('2026-12-17T13:00:00Z'),
  source:{role:'user',request_id:requestId,source_ref:sourceRef,text:'Review the receiving records.'},
  readback:{status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
   evidence_refs:[sourceRef],evidence_window:[{id:'handoff',observation:'Current intake'},{id:'registry',observation:'Receiving context'}]},
  async review({evidence}){
   decisions++;
   consulted=evidence.some(x=>x.id==='fresh_observation'&&x.detail.receipt_sha256===sha('a'));
   return {mode:'defer',reason:'No further read is useful.',next_step:'',
    evidence_ids:[consulted?'fresh_observation':'handoff']};
  }};
 input.freshEvidenceBinding={
  async claimExact(s){scope=s;return !claimApproved?null:{...make(),status:'SAVED_WORK_FRESH_INQUIRY_RESERVED',follow_up_model_reserved:true};},
  async readExact(r){
   if(revoked&&decisions)return null;
   if(r.evidence_option_id&&!reads)return {...make(),status:'UNIVERSE_FRESH_READ_REQUIRED',
    owner_id:wrongOwner?claim:owner};
   return {...make(),status:'SAVED_WORK_FRESH_INQUIRY_CURRENT',snapshot_sha256:sha('e'),
    authorized_read_options:[option],...(r.evidence_option_id?{selected_observation:observation,
     selected_option_id:option.id,selected_option_sha256:option.basis_sha256}:{})};
  },
  async readFreshEvidence(r){
   assert.equal(r.source_ref,sourceRef);
   assert.equal(r.evidence_option_sha256,option.basis_sha256);
   reads++;
   return wrongReceipt?sha('f'):sha('a');
  },
  async selectEvidence({options}){
   picks++;
   assert.deepEqual(options,[{id:'read_1',description:option.description,max_cost_units:1}]);
   return {choice};
  }
 };
 return {input,counts:()=>({reads,decisions,picks,consulted})};
}
test('manual inquiry takes one separately reserved read and validates its durable receipt before returning',async()=>{
 const {input,counts}=fixture();
 const decision=await reasonAboutSavedWork(input);
 assert.deepEqual(decision?.evidence_ids,['fresh_observation']);
 assert.equal(decision.execution_authorized,false);
 assert.deepEqual(counts(),{reads:1,decisions:1,picks:1,consulted:true});
});
test('manual inquiry can abstain and a saved request alone never reserves an external read',async()=>{
 const abstain=fixture({choice:'none'}),ungranted=fixture({claimApproved:false});
 for(const f of [abstain,ungranted]){
  assert.deepEqual((await reasonAboutSavedWork(f.input))?.evidence_ids,['handoff']);
  assert.equal(f.counts().reads,0);
 }
 assert.equal(ungranted.counts().picks,0);
});
test('manual inquiry rejects wrong owner, unlisted option and mismatched proof before reasoning',async()=>{
 for(const config of [{wrongOwner:true},{choice:'read_2'},{wrongReceipt:true}]){
  const f=fixture(config);
  assert.equal(await reasonAboutSavedWork(f.input),null);
  assert.equal(f.counts().decisions,0);
  assert.equal(f.counts().reads,config.wrongReceipt?1:0);
 }
});
test('lost permission during reasoning withholds advice without starting another acquisition',async()=>{
 const f=fixture({revoked:true});
 assert.equal(await reasonAboutSavedWork(f.input),null);
 assert.deepEqual(f.counts(),{reads:1,decisions:1,picks:1,consulted:true});
});
test('shared read helper only acquires once and cannot acquire while checking the publication fence',async()=>{
 let fetches=0;
 const f={
  request:{evidence_option_id:'read_1'},
  async readExact(){return fetches?{selected_observation:{observation_receipt_sha256:sha('a')}}:
   {status:'UNIVERSE_FRESH_READ_REQUIRED'};},
  async readFreshEvidence(){fetches++;return sha('a');},
  current:()=>true
 };
 assert.equal(await readExactUniverseInquiryEvidence(f),null);
 assert.equal(fetches,0);
 assert.equal((await readExactUniverseInquiryEvidence({...f,acquire:true})).selected_observation.observation_receipt_sha256,sha('a'));
 await readExactUniverseInquiryEvidence({...f,acquire:true});
 assert.equal(fetches,1);
});
