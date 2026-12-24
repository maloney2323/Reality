import {strict as assert} from 'node:assert';
import test from 'node:test';
import {bindVerifierWakeSender} from '../src/reality-exact-work-verifier-wake-v1.mjs';
import {bindExactWorkVerifierNativeWakePorts,bindExactWorkVerifierLocalWake} from '../src/bind-exact-work-verifier-wake-ports.mjs';

const id=n=>`${n}1111111-1111-4111-8111-111111111111`;
const h=c=>'sha256:'+c.repeat(64);
const routed={owner:id(1),sender:'dpl_SenderPreview',recipient:'dpl_VerifierPreview',noticeKey:'a'.repeat(64),policy:h('b')};
const notice={owner_id:routed.owner,target_observation_id:id(2),target_receipt_sha256:h('c')};
const source_ref='provider:reality-independent-work-review:'+'d'.repeat(64);
const verifierProfile={owner:id(1),verifier_deployment_id:routed.recipient,readiness_sha256:routed.policy,source_ref};
const env={VERCEL_ENV:'preview',VERCEL_TARGET_ENV:'reality-verifier',VERCEL_DEPLOYMENT_ID:routed.recipient};

test('native sender ports use exact locator and require a non-authoritative ACK',async()=>{
 const seen=[];
 const invokeNative=async (rpc,p)=>{seen.push([rpc,p]);return {...notice, status:p.p_phase==='ack'?'VERIFIER_WAKE_ACKNOWLEDGED':'VERIFIER_WAKE_PENDING',
  intent_id:id(3),wake_fingerprint:h('e'),verification_received:false,execution_authorized:false};};
 const ports=bindExactWorkVerifierNativeWakePorts({routing:routed,invokeNative,env:{VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:routed.sender}});
 assert.equal((await ports.stageIntent(notice)).status,'VERIFIER_WAKE_PENDING');
 assert.equal((await ports.recordWakeAck({notice,intent_id:id(3),wake_fingerprint:h('e')})).status,'VERIFIER_WAKE_ACKNOWLEDGED');
 assert.equal(await ports.recordWakeAck({notice,intent_id:id(3),wake_fingerprint:h('f')}),null);
 assert.deepEqual(seen[0],['reality_exact_work_verifier_wake_delivery_v1',{
  p_phase:'stage',p_owner:notice.owner_id,p_target:notice.target_observation_id,p_receipt:notice.target_receipt_sha256,
  p_sender:routed.sender,p_recipient:routed.recipient,p_policy:routed.policy,p_intent:null,p_fingerprint:null
 }]);
 assert.equal(bindExactWorkVerifierNativeWakePorts({routing:routed,invokeNative,env}),null);
 assert.equal(await ports.stageIntent({...notice,source_ref}),null);
});

test('only independently scoped receiver can enqueue the opaque exact notice',async()=>{
 const seen=[];const now=()=>1000;
 let allowed=true,resolveCount=0;
 const candidate={routing:routed,now,env,verifierProfile,
  resolveExactVerifierScope:async n=>{resolveCount++;assert.deepEqual(n,notice);return allowed?{owner:n.owner_id,
   target:n.target_observation_id,receipt:n.target_receipt_sha256,source_system:'reality-independent-work-review',
   source_ref,allowance:id(3),expires_at:new Date(2000).toISOString(),attestation:'must not propagate',access_token:'must not propagate'}:null;},
  queue:{send:async (topic,payload,options)=>{seen.push({topic,payload,options});return {messageId:'qualified-local-queue-fixture'};}}};
 const receive=bindExactWorkVerifierLocalWake(candidate);
 assert.equal(bindExactWorkVerifierLocalWake({...candidate,verifierProfile:{...verifierProfile,readiness_sha256:h('f')}}),null);
 assert.equal(bindExactWorkVerifierLocalWake({...candidate,env:{...env,VERCEL_TARGET_ENV:'preview'}}),null);
 assert.equal(await receive({notice,issued:1000,mac:'f'.repeat(64)}),null);
 assert.equal(resolveCount,0);
 const send=bindVerifierWakeSender({routing:routed,now,
  readIssuer:()=>({...notice,status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',readiness_sha256:routed.policy,execution_authorized:false}),
  sendSigned:receive});
 const ack=await send(notice);assert.equal(ack.status,'VERIFIER_WAKE_ENQUEUED');
 assert.equal(ack.verification_received,false);
 assert.deepEqual(seen,[{topic:'reality-universe-independent-outcome-v1',payload:notice,options:{idempotencyKey:ack.wake_fingerprint}}]);
 allowed=false;assert.equal(await send(notice),null);assert.equal(seen.length,1);
});
