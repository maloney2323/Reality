import test from 'node:test';
import assert from 'node:assert/strict';
import {handoffIsolatedPpfReleaseEvidence as handoff} from '../src/reality-isolated-ppf-release-handoff-v1.js';
const owner='a0000000-0000-4000-8000-000000000001', target='b0000000-0000-4000-8000-000000000001';
const sha=c=>'sha256:'+c.repeat(64), ref='PPF-RELEASE-01';
const env={REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'fixture',REALITY_ISOLATE_PPF_RELEASE_CHAT_ATTESTATION:'c'.repeat(64)};
const body={action:'approve',scope_fingerprint:sha('d')},url='https://fixture.example.test';
const noAuthority={model_inquiry_authorized:false,execution_authorized:false,
 installation_authorized:false,shift_started:false,production_changed:false};
const exact={...noAuthority,review_id:ref,scope_fingerprint:body.scope_fingerprint,
 status:'EXACT_RELEASE_VERIFIER_HANDOFF_SAVED',idempotency_key:sha('e'),
 expires_at:'2026-12-18T02:00:00Z',notice:{owner_id:owner,target_observation_id:target,target_receipt_sha256:sha('f')}};
const base={session:{user_id:owner,config:{url}},db:{url,project:'fixture',strictSecrets:true,secretKey:'test'},
 env,body,readScope:()=>({review_id:ref}),now:()=>Date.parse('2026-12-18T01:50:00Z')};

test('same saved notice is retried after an uncertain queue response, never reported as verified',async()=>{
 const sent=[];
 const r=await handoff({...base,call:async(db,name,args)=>{
  assert.equal(name,'reality_isolate_ppf_release_handoff_v1');
  assert.deepEqual(args,{p_capability:'c'.repeat(64),p_owner:owner,p_fingerprint:sha('d'),p_action:'approve'});
  return exact;
 },queueFactory:()=>({send:async(...args)=>{sent.push(args);if(sent.length===1)throw Error('lost response');}})});
 assert.equal(r.status,'EXACT_RELEASE_VERIFIER_NOTICE_SENT');
 assert.equal(r.verification_complete,false);
 assert.equal(r.notice,undefined);
 assert.equal(sent.length,2);
 assert.deepEqual(sent[0],sent[1]);
 assert.deepEqual(sent[0],['reality-universe-independent-outcome-v1',exact.notice,{
  idempotencyKey:exact.idempotency_key,retentionSeconds:86400
 }]);
});
test('denied, revoked, expired or tampered handoffs never reach the queue',async()=>{
 const bad=()=>assert.fail('external send was attempted');
 for(const override of [{env:{}},{readScope:()=>null},{body:{...body,notice:exact.notice}}])
  assert.equal(await handoff({...base,...override,call:bad,queueFactory:bad}),null);
 for(const result of [null,{...exact,execution_authorized:true},{...exact,scope_fingerprint:sha('0')},
  {...exact,expires_at:'2026-12-18T01:49:00Z'},{...exact,notice:{...exact.notice,owner_id:target}}])
  assert.equal(await handoff({...base,call:async()=>result,queueFactory:bad}),null);
 const revoked=await handoff({...base,body:{...body,action:'revoke'},
  call:async()=>({...exact,status:'REVOKED'}),queueFactory:bad});
 assert.equal(revoked.status,'REVOKED');
 assert.equal(revoked.notice,undefined);
});
test('failed delivery remains unconfirmed and never claims verification',async()=>{
 const r=await handoff({...base,call:async()=>exact,queueFactory:()=>({send:async()=>{throw Error('offline')}})});
 assert.equal(r.status,'EXACT_RELEASE_VERIFIER_DELIVERY_UNCONFIRMED');
 assert.equal(r.verification_complete,false);
});

test('a lost approval reply recovers the durable notice without repeating approval',async()=>{
 const actions=[],notices=[];
 const r=await handoff({...base,call:async(_db,_name,{p_action})=>{
  actions.push(p_action); if(p_action==='approve')throw Error('lost approval reply');
  return exact;
 },queueFactory:()=>({send:async(...args)=>notices.push(args)})});
 assert.deepEqual(actions,['approve','read']);
 assert.equal(notices.length,1);
 assert.equal(r.status,'EXACT_RELEASE_VERIFIER_NOTICE_SENT');
});

test('readiness inspection carries no authority and never queues evidence',async()=>{
 const result=await handoff({...base,body:{...body,action:'inspect'},
  call:async(_db,_name,{p_action})=>{
   assert.equal(p_action,'inspect');
   return {...noAuthority,review_id:ref,scope_fingerprint:body.scope_fingerprint,
    status:'EXACT_RELEASE_CONSENT_READINESS',owner_approval_ready:true};
  },queueFactory:()=>assert.fail('readiness inspection enqueued work')});
 assert.equal(result.owner_approval_ready,true);
 assert.equal(result.execution_authorized,false);
});
