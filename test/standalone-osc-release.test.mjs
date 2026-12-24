import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {bindStandaloneOscReleaseController} from '../src/bind-standalone-osc-release-controller.mjs';
const project='txqgqqievsttobujcsli',origin='https://fixture.vercel.app',alias='fixture.vercel.app';
const provider_project='prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8';
const none={model_spend_authorized:false,execution_authorized:false};
const sha='sha256:'+'b'.repeat(64);
const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project};
function fixture(opts={}){
 const p={request_id:randomUUID(),proposal_fingerprint:sha,project,alias};
 let owner=0,writes=0,saved=false,review=0;
 const r=bindStandaloneOscReleaseController({origin,env,ownerRpc:async(s,f,b)=>{
  owner++;assert.equal(f,'reality_owner_standalone_osc_install_v1');
  assert.equal(b.p_request,p.request_id);return {request_id:p.request_id,installation_authorized:true,...none};},
  existingInstaller:async ()=>{writes++;if(opts.ambiguous)throw Error('lost reply');},
  observeAlias:async()=>({project,provider_project,preview_only:true,alias,deployment:'dpl_fixtureOld'}),
  claim:async(x,op,obs)=>{
   if(saved)return {status:'OSC_OBSERVE_ONLY_NO_REPLAY'};
   saved=true;return {status:'OSC_EXACT_SWITCH_CLAIMED_ONCE',claim:randomUUID(),operation:op,project,provider_project,alias,
    expected_deployment:obs.deployment,target_deployment:'dpl_fixtureNew',...none};
  },
  recheck:async()=>!opts.revoked,
  verify:async()=>({request_id:p.request_id,receipt:sha,status:'OSC_VERIFIED_INSTALL_PREPARE_SEPARATE_REASONING_REVIEW',
   activation_authorized:false,...none}),
  prepareReasoningReview:async x=>{assert.equal(x.idempotency_key,sha);review++;
   return {status:'OSC_SEPARATE_REASONING_REVIEW_STAGED',verified_install_receipt:sha,...none};}
 });
 return {p,r,get owner(){return owner},get writes(){return writes},get review(){return review}};
}
test('same-origin owner click never calls installer or spends',async()=>{
 const f=fixture();
 const session={user_id:randomUUID(),access_token:'fixture'};
 const req={method:'POST',headers:{origin,'content-type':'application/json'},body:{
  intent:'OWNER_APPROVE_STANDALONE_OSC_INSTALL',request_id:f.p.request_id,proposal_fingerprint:sha}};
 assert.equal((await f.r.ownerAction({req:{...req,headers:{...req.headers,origin:'https://other.vercel.app'}},session})).status,'OSC_EXACT_OWNER_CHAT_CLICK_REQUIRED');
 const x=await f.r.ownerAction({req,session});
 assert.equal(x.installation_authorized,true);assert.equal(x.model_spend_authorized,false);
 assert.equal(f.owner,1);assert.equal(f.writes,0);
});
test('lost Preview write reply is observed, never retried; revoked claim fails before writer',async()=>{
 const f=fixture({ambiguous:true});
 assert.equal((await f.r.continueInstall(f.p)).status,'OSC_INSTALL_OUTCOME_UNCERTAIN_READ_BACK_NO_REPLAY');
 assert.equal((await f.r.continueInstall(f.p)).status,'OSC_OBSERVE_ONLY_NO_REPLAY');assert.equal(f.writes,1);
 const v=fixture({revoked:true});assert.equal((await v.r.continueInstall(v.p)).status,'OSC_REVOKED_OR_EXPIRED_BEFORE_SWITCH');
 assert.equal(v.writes,0);
});
test('independently verified installation can stage a separate review but not approve it',async()=>{
 const f=fixture();assert.equal(f.review,0);
 const r=await f.r.independentlyObserved(f.p.request_id,randomUUID(),{});
 assert.equal(r.reasoning_review_prepared,true);assert.equal(r.model_spend_authorized,false);
 assert.equal(r.activation_authorized,false);assert.equal(f.review,1);
});
