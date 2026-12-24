import {strict as assert} from 'node:assert';
import test from 'node:test';
import {bindVerifierWakeSender} from '../src/reality-exact-work-verifier-wake-v1.mjs';
import {bindConfiguredExactWorkVerifierLocalWake,routeExactWorkVerifierWakeRequest} from '../src/bind-exact-work-verifier-wake-ports.mjs';

const id=n=>`${n}1111111-1111-4111-8111-111111111111`;
const h=c=>'sha256:'+c.repeat(64);
const route={owner:id(1),sender:'dpl_SenderPreview',recipient:'dpl_VerifierPreview',policy:h('a')};
const notice={owner_id:route.owner,target_observation_id:id(2),target_receipt_sha256:h('b')};
const noticeKey='c'.repeat(64);
const source_ref='provider:reality-independent-work-review:'+'d'.repeat(64);
const verifierProfile={owner:route.owner,verifier_deployment_id:route.recipient,readiness_sha256:route.policy,
 seed:'e'.repeat(64),source_ref};
const env={VERCEL_ENV:'preview',VERCEL_TARGET_ENV:'reality-verifier',VERCEL_DEPLOYMENT_ID:route.recipient,
 REALITY_ISOLATE_WORK_VERIFIER_WAKE_ROUTE:JSON.stringify(route),REALITY_ISOLATE_WORK_VERIFIER_WAKE_NOTICE_KEY:noticeKey};
const request=(body, extra={})=>({method:'POST',query:{mode:'work-wake'},headers:{'content-type':'application/json'},body,...extra});

function response(){
 return {code:null,body:null,headers:{},setHeader(k,v){this.headers[k]=v;},
  status(code){this.code=code;return this;},end(){return this;},json(body){this.body=body;return this;}};
}
test('existing queue route stays unchanged; wrong mode and bad input never fall through',async()=>{
 let configured=0,callback=0;
 const configure=async()=>{configured++;return {callback:()=>{callback++;}};};
 const bad={notice,issued:10000,mac:['c'.repeat(64)]};
 let r=response();await routeExactWorkVerifierWakeRequest(request(bad),r,configure);assert.equal(r.code,400);
 r=response();await routeExactWorkVerifierWakeRequest(request({}, {query:{mode:['work-wake']}}),r,configure);assert.equal(r.code,404);
 r=response();await routeExactWorkVerifierWakeRequest(request({}, {headers:{'content-type':'application/json','content-length':'4097'}}),r,configure);
 assert.equal(r.code,413);assert.equal(configured,0);assert.equal(callback,0);
 await routeExactWorkVerifierWakeRequest(request({}, {query:{}}),response(),configure);
 assert.equal(configured,1);assert.equal(callback,1);
});
test('signed endpoint uses the isolated verifier and projects only transport ACK',async()=>{
 const now=()=>10000;
 const seen=[];
 const ports={env,now,verifierProfile,resolveExactVerifierScope:async n=>{
  assert.deepEqual(n,notice);return {owner:n.owner_id,target:n.target_observation_id,
   receipt:n.target_receipt_sha256,source_system:'reality-independent-work-review',source_ref,
   allowance:id(3),expires_at:new Date(20000).toISOString(),attestation:'must not appear',access_token:'must not appear'};
 },queue:{send:async (...args)=>{seen.push(args);return{messageId:'isolated-verifier-fixture'};}}};
 assert.equal(bindConfiguredExactWorkVerifierLocalWake({...ports,env:{...env,VERCEL_TARGET_ENV:'preview'}}),null);
 assert.equal(bindConfiguredExactWorkVerifierLocalWake({...ports,env:{...env,REALITY_ISOLATE_WORK_VERIFIER_WAKE_NOTICE_KEY:verifierProfile.seed}}),null);
 assert.equal(bindConfiguredExactWorkVerifierLocalWake({...ports,env:{...env,REALITY_ISOLATE_WORK_VERIFIER_WAKE_ROUTE:'{}'}}),null);
 const workWake=bindConfiguredExactWorkVerifierLocalWake(ports);
 const send=bindVerifierWakeSender({routing:{...route,noticeKey},now,
  readIssuer:()=>({...notice,readiness_sha256:route.policy,status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',execution_authorized:false}),
  sendSigned:async body=>{
   const r=response();await routeExactWorkVerifierWakeRequest(request(JSON.stringify(body)),r,async()=>({workWake}));
   assert.equal(r.code,200);assert.equal(r.headers['Cache-Control'],'no-store');
   assert.deepEqual(Object.keys(r.body).sort(),['ack_mac','execution_authorized','message_id','status','verification_received','wake_fingerprint'].sort());
   return r.body;
  }});
 const sent=await send(notice);
 assert.equal(sent.status,'VERIFIER_WAKE_ENQUEUED');assert.equal(sent.execution_authorized,false);
 assert.deepEqual(seen,[['reality-universe-independent-outcome-v1',notice,{idempotencyKey:sent.wake_fingerprint}]]);
});
test('unconfigured hosted receiver is passive and unavailable',async()=>{
 const r=response();await routeExactWorkVerifierWakeRequest(request({notice,issued:10000,mac:'c'.repeat(64)}),r,async()=>({}));
 assert.equal(r.code,404);
});

test('configured Universe sender and verifier route deliver only the exact claim and persist transport ack',async()=>{
 const {bindExactWorkVerifierSender}=await import('../src/bind-exact-work-verifier-sender.mjs');
 const now=()=>10000, events=[], queued=[];
 const workWake=bindConfiguredExactWorkVerifierLocalWake({env,now,verifierProfile,
  resolveExactVerifierScope:async n=>({owner:n.owner_id,target:n.target_observation_id,receipt:n.target_receipt_sha256,
   source_system:'reality-independent-work-review',source_ref,allowance:id(3),expires_at:new Date(20000).toISOString()}),
  queue:{send:async (...a)=>{queued.push(a);return {messageId:'exact-fixture'};}}});
 const senderEnv={...env,VERCEL_TARGET_ENV:'preview',VERCEL_DEPLOYMENT_ID:route.sender,
  REALITY_ISOLATE_WORK_VERIFIER_WAKE_ROUTE:JSON.stringify({...route,receiver_host:'fixture-verifier.vercel.app',source_ref})};
 const call=async (rpc,p)=>{
  events.push([rpc,p.p_phase]);
  if(rpc==='reality_request_exact_work_verifier_scope_v1'){
   assert.equal(p.p_original,id(4));return {...notice,status:'EXACT_WORK_VERIFIER_SCOPE_RECORDED',
    readiness_sha256:route.policy,source_ref,source_grant_id:id(3),expires_at:new Date(20000).toISOString(),
    independently_qualified:false,read_only:true,execution_authorized:false};
  }
  if(p.p_phase==='stage')return {...notice,status:'VERIFIER_WAKE_PENDING',intent_id:id(3),
   wake_fingerprint:h('0'),execution_authorized:false,verification_received:false};
  assert.equal(p.p_phase,'ack');return {...notice,status:'VERIFIER_WAKE_ACKNOWLEDGED',intent_id:id(3),
   wake_fingerprint:p.p_fingerprint,execution_authorized:false,verification_received:false};
 };
 const send=bindExactWorkVerifierSender({owner:route.owner,env:senderEnv,invokeNative:call,now,
  fetchImpl:async (url,opt)=>{
   assert.equal(url,'https://fixture-verifier.vercel.app/api/reality/universe-independent-outcome-queue?mode=work-wake');
   assert.deepEqual(opt.headers,{'content-type':'application/json'});
   assert.deepEqual(JSON.parse(opt.body).notice,notice);
   const r=response();await routeExactWorkVerifierWakeRequest(request(opt.body),r,async()=>({workWake}));
   return new Response(JSON.stringify(r.body),{status:r.code});
  }});
 const value=await send({...notice,original_event_id:id(4)});
 assert.equal(value.status,'EXACT_INDEPENDENT_WORK_REVIEW_DELIVERY_CONFIRMED');
 assert.equal(value.independently_verified,false);assert.equal(value.execution_authorized,false);
 assert.equal(queued.length,1);
 assert.deepEqual(events.map(x=>x[1]),[undefined,'stage','ack']);
});
