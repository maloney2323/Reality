import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExactWorkVerifierDispatch as bind} from './dispatch.mjs';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=x=>'sha256:'+x.repeat(64);
const at=Date.parse('2026-12-23T19:10:00Z');
const profile={owner_id:id(1),source_ref:'provider:reality-independent-work-review:'+'a'.repeat(64),environment:'preview',region:'iad1',
 work_deployment_id:'dpl_UniverseFixture',verifier_deployment_id:'dpl_IndependentFixture',
 inventory_sha256:h('b'),manifest_sha256:h('c'),readiness_sha256:h('d'),expires_at:new Date(at+60000).toISOString()};
const {owner_id,source_ref,work_deployment_id,verifier_deployment_id,inventory_sha256,manifest_sha256}=profile;
const transport={status:'EXACT_WORK_INDEPENDENT_REVIEW_TRANSPORT_VERIFIED',owner_id,source_ref,work_deployment_id,verifier_deployment_id,inventory_sha256,manifest_sha256,
 probe_receipt_sha256:h('e'),probed_at_unix:Math.floor(at/1000)-10,
 business_record_read:false,verification_authorized:false,execution_authorized:false};
const req={owner_id,original_event_id:id(2),target_observation_id:id(3),target_receipt_sha256:h('f')};
const notice={owner_id,target_observation_id:req.target_observation_id,target_receipt_sha256:req.target_receipt_sha256};
const allowed={status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',...notice,source_ref,readiness_sha256:profile.readiness_sha256,
 probe_receipt_sha256:transport.probe_receipt_sha256,source_grant_id:id(4),read_only:true,independently_qualified:false,execution_authorized:false,
 expires_at:new Date(at+30000).toISOString()};
const api='https://iad1.vercel-queue.com/api/v3/topic/reality-universe-independent-outcome-v1';
const ack=()=>{const r=new Response('{"messageId":"msg_accepted"}',{status:201,headers:{'content-type':'application/json'}});
 Object.defineProperty(r,'url',{value:api});return r;};
const setup=()=>({profile,verifiedTransport:transport,invokeIssuer:async()=>allowed,getVercelOidcToken:async()=>'a.b.c',fetchImpl:async()=>ack(),now:()=>at});
test('pinned independent deployment receives only exact receipt identifiers: acceptance is not delivery or verification',async()=>{
 const f=setup(), seen=[];
 f.fetchImpl=async(url,init)=>{assert.equal(url,api);assert.equal(init.method,'POST');assert.equal(init.redirect,'error');
  assert.equal(init.headers['Vqs-Deployment-Id'],profile.verifier_deployment_id);
  assert.notEqual(init.headers['Vqs-Deployment-Id'],profile.work_deployment_id);
  assert.deepEqual(JSON.parse(init.body),notice);seen.push(init.headers['Vqs-Idempotency-Key']);return ack();};
 const run=bind(f);const out=await run(req);assert.equal(out.status,'EXACT_INDEPENDENT_WORK_REVIEW_ENQUEUED');
 assert.equal(out.verification_received,false);assert.equal(out.independently_verified,false);assert.equal(out.execution_authorized,false);
 assert.equal((await run(req)).status,out.status);assert.equal(seen[0],seen[1]);
});
test('same deployment, changed source-proof binding, stale proof, and input-supplied routes fail closed',async()=>{
 assert.equal(bind({...setup(),profile:{...profile,verifier_deployment_id:profile.work_deployment_id}}),null);
 assert.equal(bind({...setup(),verifiedTransport:{...transport,verifier_deployment_id:'dpl_Replacement'}}),null);
 assert.equal(bind({...setup(),verifiedTransport:{...transport,probed_at_unix:Math.floor(at/1000)-1300}}),null);
 const sent=bind({...setup(),fetchImpl:()=>assert.fail('no queue I/O')});
 assert.equal((await sent({...req,endpoint:'https://untrusted.test'})).status,'WAITING_FOR_SEPARATE_SOURCE');
});
test('a denied or changed native scope cannot dispatch, even with a genuine transport capability',async()=>{
 for(const row of [null,{...allowed,probe_receipt_sha256:h('7')},{...allowed,target_receipt_sha256:h('8')},
  {...allowed,expires_at:new Date(at-1).toISOString()}]){
  const run=bind({...setup(),invokeIssuer:async()=>row,getVercelOidcToken:()=>assert.fail('no queue credential needed'),fetchImpl:()=>assert.fail('no queue I/O')});
  assert.equal((await run(req)).reason,'EXACT_SOURCE_NOT_AUTHORIZED');
 }
});
test('an invalid queue reply cannot be treated as delivery',async()=>{
 const run=bind({...setup(),fetchImpl:async()=>new Response(null,{status:204})});
 await assert.rejects(()=>run(req),/QUEUE_NOT_ACCEPTED/);
});
const {bindIndependentExternalOutcomeReadback}=await import('./real/reality-independent-external-outcome-readback-v1.js');
test('existing independent reader withholds an inconclusive claim without issuing a verified-learning receipt',async()=>{
 let queued;
 const run=bind({...setup(),fetchImpl:async(_,init)=>{queued=JSON.parse(init.body);return ack();}});
 assert.equal((await run(req)).verification_received,false);
 const bound={...queued,source_grant_id:id(4),source_system:'reality-independent-work-review',source_ref,
  target_claim_sha256:h('1'),read_only:true,execution_authorized:false};
 let current={...bound,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',source_read_authorized:true,
  expires_at:new Date(at+30000).toISOString()};
 const target={...queued,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',read_only:true,execution_authorized:false,
  target_claim_sha256:bound.target_claim_sha256,target_source_system:'reality-qualification',
  target_source_ref:'provider:reality-qualification:fixture',target_known_at:new Date(at-3000).toISOString()};
 let reads=0;
 const reader=bindIndependentExternalOutcomeReadback({ledger:{query:async()=>({rows:[{value:target}]})},
  readCurrentAllowance:async()=>current,now:()=>at,
  sourceReaders:new Map([[bound.source_system,async scope=>{
   reads++;assert.equal(scope.target_claim_sha256,bound.target_claim_sha256);
   return {...bound,schema:'reality-independent-source-assessment-v1',reason:'SOURCE_INCONCLUSIVE',
    assessed_at:new Date(at-1000).toISOString()};
  }]]),recordUnderAllowance:()=>assert.fail('independence did not establish the claim')});
 assert.deepEqual(await reader(queued),{status:'EXTERNAL_OUTCOME_NOT_ESTABLISHED',reason:'SOURCE_INCONCLUSIVE',execution_authorized:false});
 current=null;
 assert.equal((await reader(queued)).status,'EXTERNAL_OUTCOME_SOURCE_NOT_AUTHORIZED');assert.equal(reads,1);
});
