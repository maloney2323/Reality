import assert from 'node:assert/strict';
import test from 'node:test';
import {bindFundedDiscoveryPorts} from '../src/bind-funded-discovery-ports.mjs';

const h=n=>'sha256:'+String(n).repeat(64);
const event='00000000-0000-4000-8000-000000000001',claim='00000000-0000-4000-8000-000000000002';
const own='00000000-0000-4000-8000-000000000003',readId='00000000-0000-4000-8000-000000000004';
const url='https://github.com/maloney2323/Reality/issues/1',iso='2026-12-23T06:20:00.000Z';
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:event,owner_id:own,source_ref:'provider:reality-employee-work:'+'a'.repeat(64),
 evidence_receipt_sha256:h(1)};
const req={...delivery,claim_id:claim,evidence_option_id:'read_1',evidence_option_sha256:h(2)};
const base={...delivery,claim_id:claim,read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false};
const grant={claim_id:claim,snapshot_sha256:h(3),expires_at:'2026-12-23T06:21:00.000Z'};
function fixture(option='ok'){
 const phases=[], sources=[];
 const adapter=bindFundedDiscoveryPorts({now:()=>Date.parse(iso),invokeNative:async(rpc,fn)=>{
  assert.equal(rpc,'reality_funded_discovery_step_v1');
  assert.equal(fn.p_event,event);assert.equal(fn.p_evidence,h(1));assert.equal(fn.p.snapshot_sha256,h(3));
  phases.push(fn.p_phase);
  if(fn.p_phase==='access')return option==='withdrawn'?null:option==='saved'?
   {...base,status:'FUNDED_DISCOVERY_SOURCE_ALREADY_RECORDED',observation_receipt_sha256:h(6)}:
   {...base,owner_id:option==='other-owner'?event:own,status:'FUNDED_DISCOVERY_EXACT_SOURCE_CURRENT',source_url:option==='foreign-url'?
    'https://github.com/elsewhere/project/issues/1':url,read_id:readId};
  assert.equal(fn.p_phase,'commit');
  assert.equal(fn.p.remote.source_url,url);assert.equal(fn.p.read_id,readId);
  assert.match(fn.p.remote.observation,/CURRENT_EXACT_REPOSITORY_RECORD/);
  return option==='withdrawn-after-read'?null:{...base,status:'FUNDED_DISCOVERY_SOURCE_RECORDED',observation_receipt_sha256:h(6)};
 },readProvider:async ref=>{
  sources.push(ref);
  return {source_ref:ref,checked_at:iso,provider_updated_at:iso,provider_proof_sha256:h(7),
   source_title:'A fixture for no-spend discovery',source_body:'Current scoped source evidence.',current_state:'open'};
 }});
 return {...adapter.ports({locator:{},grant,delivery}),phases,sources};
}
test('only a native selected locator is read; durable reply is used without a second read',async()=>{
 const f=fixture();assert.equal(await f.readFreshEvidence({...req,source_url:'https://attacker.invalid'}),h(6));
 assert.deepEqual(f.sources,[url]);assert.deepEqual(f.phases,['access','commit']);
 const saved=fixture('saved');assert.equal(await saved.readFreshEvidence(req),h(6));assert.deepEqual(saved.sources,[]);
});
test('the existing read cannot cross owner, repository, or revocation boundaries',async()=>{
 for(const scenario of ['withdrawn','foreign-url','other-owner','withdrawn-after-read']){
  const f=fixture(scenario);assert.equal(await f.readFreshEvidence(req),null);
  assert.equal(f.sources.length,scenario==='withdrawn-after-read'?1:0);
 }
 const f=fixture();assert.equal(await f.readFreshEvidence({...req,claim_id:readId}),null);assert.deepEqual(f.phases,[]);
});
