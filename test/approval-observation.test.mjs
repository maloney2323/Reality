import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {bindOscApprovalObservation} from '../qualification/pinned/bind-osc-approval-observation.mjs';
import {bindOscRealityChatApproval} from '../qualification/pinned/bind-osc-reality-chat-approval.mjs';
const H=c=>'sha256:'+c.repeat(64);
const deployment='dpl_observationFixture';
const effect='READ_ONLY_OPERATIONAL_ADVISORY';
const noEffects={execution_authorized:false,installation_authorized:false,new_source_access_authorized:false};
const metadata={topicName:'reality-universe-external-evidence-v1'};
function fixture(){
 const basis={owner:randomUUID(),channelId:randomUUID(),requestId:randomUUID(),fingerprint:H('1'),requestDigest:H('2'),capCents:100};
 const event={eventId:randomUUID(),deliveryNonce:randomUUID()};
 const s={now:Date.now(),committed:false,quoted:false,packet:null,worker:0,paid:0,armed:0,reserved:false,wrong:false};
 const expiresAt=new Date(s.now+60_000).toISOString();
 const observation=bindOscApprovalObservation({owner:basis.owner,deployment,now:()=>s.now,
  queue:{send:async(topic,packet)=>{assert.equal(topic,metadata.topicName);++s.armed;s.packet=packet;return {messageId:'existing-queue-message'}}},
  readExactOutcome:async()=>!s.committed||!s.quoted?{status:'OSC_APPROVAL_OR_QUOTE_PENDING'}:{
   ...noEffects,...basis,...event,deployment,effect,approvalSurface:'REALITY_CHAT',expiresAt,
   permitReceipt:H('3'),quoteReceipt:H('4'),status:'OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT',
   ...(s.wrong?{requestDigest:H('5')}:{})},
  runWorker:async l=>{assert.deepEqual(l,event);++s.worker;if(!s.reserved){s.reserved=true;++s.paid;}
   return {status:'SAME_ADVISORY',execution_authorized:false}}
 });
 const card={...basis,...noEffects,status:'OSC_EXACT_REASONING_REQUEST_CURRENT',
  projectionDigest:H('6'),head:H('7'),authorityDoc:H('8'),deliveryReceipt:H('9'),model:'fixture',provider:'OPENAI',effect,
  maximumCalls:1,ownerPolicyMaxCents:100,expiresAt};
 const chat=(arm=observation.arm)=>bindOscRealityChatApproval({armApprovalObservation:arm,
  now:()=>s.now,readExactPending:async()=>card,approveWithExistingIssuer:async x=>{
   assert.deepEqual(x,basis);assert.equal(s.armed,1);s.committed=true;
   return {...basis,...noEffects,status:'OSC_OWNER_REASONING_APPROVED',
    approval_surface:'REALITY_CHAT',receipt:H('3'),effect,provider:'OPENAI'};}});
 const click={ownerSession:{userId:basis.owner,channelId:basis.channelId,authenticated:true,sameOrigin:true,explicitOwnerAction:true},
  requestId:basis.requestId,action:'approve',fingerprint:basis.fingerprint,capCents:basis.capCents};
 return {s,basis,expiresAt,observation,chat,click};
}
test('owner click first arms the existing Trigger; redelivery sees the same committed approval and quote',async()=>{
 const {s,observation,chat,click}=fixture();
 const read=await chat()({...click,action:'read'});
 assert.equal(read.approved,false);
 assert.equal(s.armed,0);
 assert.equal((await chat()(click)).approved,true);
 await assert.rejects(observation.deliverAuthenticated(s.packet,metadata),/NOT_COMMITTED/);
 assert.equal(s.worker,0);
 s.quoted=true;
 assert.deepEqual(await observation.deliverAuthenticated(s.packet,metadata),await observation.deliverAuthenticated(s.packet,metadata));
 assert.equal(s.paid,1); // native worker recovery is tested separately
});
test('early approval observation retries without touching worker or provider',async()=>{
 const {s,basis,expiresAt,observation}=fixture();
 await observation.arm(basis,expiresAt);
 await assert.rejects(observation.deliverAuthenticated(s.packet,metadata),/NOT_COMMITTED/);
 assert.equal(s.worker,0);
});
test('unavailable Trigger blocks approval; expiry and mismatched requests cannot resume the worker',async()=>{
 const {s,observation,chat,click}=fixture();
 assert.equal(await chat(async()=>null)(click),null);
 assert.equal(s.committed,false);
 await chat()(click);s.quoted=true;s.wrong=true;
 assert.match((await observation.deliverAuthenticated(s.packet,metadata)).status,/NOT_ADMITTED/);
 s.wrong=false;
 assert.match((await observation.deliverAuthenticated(s.packet,{topicName:'wrong'})).status,/NOT_ADMITTED/);
 s.now=s.packet.observeUntil;
 assert.match((await observation.deliverAuthenticated(s.packet,metadata)).status,/NOT_ADMITTED/);
 assert.equal(s.worker,0);
});
