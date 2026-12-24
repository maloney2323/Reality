import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash,generateKeyPairSync,sign,verify,randomUUID} from 'node:crypto';
import {bindOscVerifiedContinuation} from '../src/bind-osc-verified-continuation.mjs';
import {bindOscTriggerIngress} from '../src/bind-osc-trigger-and-chat.mjs';
import {oscDigest} from '../src/bind-osc-signed-worker.mjs';
const H=c=>'sha256:'+c.repeat(64);
const t='2026-12-24T15:00:00.000Z', t2='2026-12-24T15:01:00.000Z', now=()=>Date.parse('2026-12-24T15:02:00.000Z');
function fixture(){
 const id={owner:randomUUID(),parentWake:randomUUID(),deployment:'dpl_Isolated1234',advisoryReceipt:H('1'),verificationReceipt:H('2')};
 const worldline=randomUUID(),observationId=randomUUID(),verificationId=randomUUID();
 const boundary={schema:'reality-signal-integrity-receipt-v1',semantic_accuracy_verified:false,execution_authorized:false};
 const parent={...id,current:true,durable:true,execution_authorized:false,observationId,worldline,
  workerIdentity:randomUUID(),input:H('3'),output:H('4'),
  first:{...boundary,source:'OPERATIONAL_CONTINUITY_READBACK',packet_id:'first',parent_packet_id:null,raw_content_digest:H('3')},
  final:{...boundary,source:'MODEL_INVESTIGATION',packet_id:'final',parent_packet_id:'first',raw_content_digest:H('4')}};
 const claim='A reconciled warehouse receipt supports the previously reported stock change.';
 const observation={owner_id:id.owner,source_ref:'provider:warehouse:change-a',source_read_authorized:true,
  observation_id:observationId,claim,receipt_sha256:id.advisoryReceipt,known_at:t};
 const verification={schema:'reality-independent-external-outcome-readback-v1',owner_id:id.owner,
  source_ref:'provider:audit:count-a',source_read_authorized:true,verification_id:verificationId,
  target_observation_id:observationId,target_receipt_sha256:id.advisoryReceipt,receipt_sha256:id.verificationReceipt,
  target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex'),
  source_receipt_sha256:H('5'),read_only:true,execution_authorized:false,standing:'CURRENT_VERIFIED',
  disposition:'CONFIRMED',known_at:t2,verified_at:t2};
 const pair={qualification:'AUTHORIZED_INDEPENDENT_FINDING_READBACK',current:true,verifierIdentity:randomUUID(),observation,verification};
 const learning={...id,worldline,verificationId,durable:true,status:'CURRENT_VERIFIED_EXPERIENCE_RETURN',
  disposition:'CONFIRMED',execution_authorized:false,learningReceipt:H('6')};
 const root=randomUUID(),eventId=randomUUID(),deliveryNonce=randomUUID(),kind='REALITY_OSC_OBSERVATION_V1';
 const projection={owner:id.owner,root,worldline,obligation:'system:'+root,head:H('7'),revision:2,ledgerScope:H('8'),canonical:true};
 const payload={...projection,kind,eventId,deliveryNonce,authorityDoc:H('9'),wake:eventId,grantId:randomUUID(),channelId:randomUUID(),
  observedAt:t2,expiresAt:'2026-12-24T15:25:00.000Z',subjectKind:'SYSTEM_SCOPE',obligationOpen:false,
  status:'VERIFIED_EXACT_TRIGGER_DELIVERY',effect:'READ_ONLY_OPERATIONAL_ADVISORY',deployment:id.deployment,
  projectionDigest:oscDigest(projection),deliveryReceipt:H('a'),execution_authorized:false,installation_authorized:false};
 const key=generateKeyPairSync('ed25519'),raw=JSON.stringify(payload);
 const next={...id,worldline,verificationId,learningReceipt:learning.learningReceipt,status:'OSC_GOVERNED_SUCCESSOR_READY',
  execution_authorized:false,installation_authorized:false,reasoning_authorized:false,triggerReceipt:H('b'),
  notice:{kind,eventId,deliveryNonce,signedEnvelope:{raw,signature:sign(null,Buffer.from(raw),key.privateKey).toString('base64')}}};
 let enqueues=0,admissions=0,starts=0;const queue=new Map();
 const ingress=bindOscTriggerIngress({deployment:id.deployment,now,
  verifyTriggerDelivery:async v=>verify(null,Buffer.from(v.raw),key.publicKey,Buffer.from(v.signature,'base64'))?JSON.parse(v.raw):null,
  readScopedProjection:async()=>projection,writeVerifiedWake:async()=>{admissions++;return true;},
  runWorker:async x=>{starts++;assert.equal(x.eventId,eventId);return {status:'FIXTURE_WORKER_ENTRY_REACHED'};}});
 const ports={now,readCurrentAdvisory:async()=>parent,readIndependentPair:async()=>pair,readLearningReturn:async()=>learning,
  readGovernedSuccessor:async()=>next,publishSignedWake:async(n,x)=>{
   enqueues++;if(!queue.has(x.idempotencyKey))queue.set(x.idempotencyKey,n);
   return {messageId:'one-queue-receipt'};
  }};
 return {id,parent,pair,learning,next,ports,queue,ingress,counts:()=>[enqueues,admissions,starts]};
}
test('verified experience can lead to a distinct signed system wake via existing Trigger, with one logical enqueue',async()=>{
 const f=fixture(),go=bindOscVerifiedContinuation(f.ports);
 assert.equal((await go(f.id)).status,'OSC_GOVERNED_SUCCESSOR_ENQUEUED_NOT_EXECUTED');
 assert.equal((await go(f.id)).status,'OSC_GOVERNED_SUCCESSOR_ENQUEUED_NOT_EXECUTED');
 assert.equal(f.queue.size,1);
 const [notice]=f.queue.values();
 assert.equal((await f.ingress(notice)).status,'FIXTURE_WORKER_ENTRY_REACHED');
 assert.deepEqual(f.counts(),[2,1,1]);
});
test('reject self-certification, unrelated outcome, missing Cleaner, or missing durable learning before enqueue',async()=>{
 for(const change of [f=>f.pair.verifierIdentity=f.parent.workerIdentity,f=>f.pair.verification.target_receipt_sha256=H('e'),
  f=>f.parent.final.parent_packet_id='wrong',f=>f.learning.durable=false,f=>f.next.reasoning_authorized=true]){
  const f=fixture();change(f);
  assert.notEqual((await bindOscVerifiedContinuation(f.ports)(f.id)).status,'OSC_GOVERNED_SUCCESSOR_ENQUEUED_NOT_EXECUTED');
  assert.deepEqual(f.counts(),[0,0,0]);
 }
});
test('revocation during handoff leaves the next investigation unqueued',async()=>{
 const f=fixture();let reads=0;f.ports.readIndependentPair=async()=>{reads++;if(reads===2)f.pair.current=false;return f.pair;};
 assert.equal((await bindOscVerifiedContinuation(f.ports)(f.id)).status,'OSC_CONTINUATION_REVOKED_OR_CHANGED');
 assert.deepEqual(f.counts(),[0,0,0]);
});
