import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,sign,verify,randomUUID} from 'node:crypto';
import {bindOscTriggerIngress,bindOscChatIssuerPorts} from '../qualification/pinned/bind-osc-trigger-and-chat.mjs';
import {oscDigest} from '../qualification/pinned/bind-osc-signed-worker.mjs';
const effect='READ_ONLY_OPERATIONAL_ADVISORY',kind='REALITY_OSC_OBSERVATION_V1',deployment='dpl_realFixture456';
const H=c=>'sha256:'+c.repeat(64);
function fixture(){
 const eventId=randomUUID(),deliveryNonce=randomUUID(),root=randomUUID();
 const p={owner:randomUUID(),root,worldline:randomUUID(),obligation:'system:'+root,head:H('a'),
  revision:4,ledgerScope:H('b'),canonical:true};
 const q={...p,authorityDoc:H('c'),wake:eventId,grantId:randomUUID(),channelId:randomUUID(),
  observedAt:new Date(Date.now()-3000).toISOString(),expiresAt:new Date(Date.now()+60000).toISOString(),
  subjectKind:'SYSTEM_SCOPE',obligationOpen:false,status:'VERIFIED_EXACT_TRIGGER_DELIVERY',kind,effect,deployment,
  eventId,deliveryNonce,projectionDigest:oscDigest(p),deliveryReceipt:H('d'),execution_authorized:false,installation_authorized:false};
 const {privateKey,publicKey}=generateKeyPairSync('ed25519');
 const seal=()=>{const raw=JSON.stringify(q);return {kind,eventId,deliveryNonce,signedEnvelope:{raw,
    signature:sign(null,Buffer.from(raw),privateKey).toString('base64')}}};
 let reads=0,writes=0,runs=0;
 const bind=overrides=>bindOscTriggerIngress({deployment,
  verifyTriggerDelivery:async a=>verify(null,Buffer.from(a.raw),publicKey,Buffer.from(a.signature,'base64'))?JSON.parse(a.raw):null,
  readScopedProjection:async()=>{reads++;return p},
  writeVerifiedWake:async ({signedScope})=>{writes++;assert.equal(signedScope.subjectKind,'SYSTEM_SCOPE');return true},
  runWorker:async l=>{runs++;assert.deepEqual(l,{eventId,deliveryNonce});return {status:'INVOKED'}},...overrides});
 return {seal,bind,q,p,counts:()=>[reads,writes,runs]};
}
test('signed standing-system wake can reach Ledger and its worker without a job or shift',async()=>{
 const f=fixture();assert.equal((await f.bind()(f.seal())).status,'INVOKED');assert.deepEqual(f.counts(),[1,1,1]);
});
test('changed envelope, invalid system identity or unsigned payload never touches the Ledger reader',async()=>{
 const f=fixture(),notice=f.seal();
 notice.signedEnvelope.raw=notice.signedEnvelope.raw.replace('SYSTEM_SCOPE','OPEN_OBLIGATION');
 assert.equal((await f.bind()(notice)).status,'OSC_SIGNED_OBSERVATION_SCOPE_REJECTED');
 assert.equal((await f.bind()({...f.seal(),projection:{}})).status,'OSC_EXACT_SIGNED_NOTICE_REQUIRED');
 f.q.obligation='arbitrary';
 assert.equal((await f.bind()(f.seal())).status,'OSC_SIGNED_OBSERVATION_SCOPE_REJECTED');
 assert.deepEqual(f.counts(),[0,0,0]);
});
test('projection drift and revoked native admission cannot run the worker',async()=>{
 const f=fixture(),notice=f.seal();f.p.version=1;
 assert.equal((await f.bind()(notice)).status,'OSC_AUTHORIZED_PROJECTION_NOT_CURRENT');
 delete f.p.version;
 assert.equal((await f.bind({writeVerifiedWake:async()=>false})(notice)).status,'OSC_WAKE_NOT_ADMITTED');
 assert.equal(f.counts()[2],0);
});
test('Chat bridge refuses to mint a permit from a button alone or a receipt bound to another request',async()=>{
 const x={owner:randomUUID(),channelId:randomUUID(),requestId:randomUUID(),fingerprint:H('a'),requestDigest:H('b'),capCents:50};
 let receipt=null,writes=0;
 const i=bindOscChatIssuerPorts({callChatIssuer:async(rpc,body)=>{writes++;assert.equal(rpc,'reality_osc_chat_confirm_exact_cap_v1');return body.p},
  readConfirmedOwnerDecision:async()=>receipt});
 assert.equal(await i.approveWithExistingIssuer(x),null);
 receipt={...x,status:'AUTHENTICATED_OWNER_APPROVAL_RECORDED',approvalSurface:'REALITY_CHAT',
   explicitOwnerAction:true,issuerDecisionReceipt:H('c'),effect,requestDigest:H('d')};
 assert.equal(await i.approveWithExistingIssuer(x),null);assert.equal(writes,0);
 receipt.requestDigest=x.requestDigest;
 assert.equal((await i.approveWithExistingIssuer(x)).issuerDecisionReceipt,H('c'));assert.equal(writes,1);
});
test('host composition remains default off and rejects shared worker and issuer ports',async()=>{
 const {bindExistingRealityOscHost}=await import('../qualification/pinned/bind-existing-reality-osc-host.mjs');
 assert.equal(bindExistingRealityOscHost({env:{VERCEL_ENV:'production',REALITY_UNIVERSE_OSC_ADVISORY_READY:'true'}}),null);
 const same=()=>{};
 assert.throws(()=>bindExistingRealityOscHost({env:{VERCEL_ENV:'preview',REALITY_UNIVERSE_OSC_ADVISORY_READY:'true'},
   callWakeIntake:same,callPrivateLedger:same,callChatIssuer:same}),/OSC_DISTINCT_EXISTING_AUTHORITY_PORTS_REQUIRED/);
});
