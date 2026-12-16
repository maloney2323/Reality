import test from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedCeoReview} from '../src/reality-ceo-isolated-host-v1.js';
import {bindCeoApprovalRoute} from '../api/reality/ceo-deadline-review-approval.js';

const id=str=>str.repeat(8)+'-'+str.repeat(4)+'-4'+str.repeat(3)+'-8'+str.repeat(3)+'-'+str.repeat(12);
const owner=id('a'),packet=id('b'),expectation=id('c'),base=Date.parse('2026-12-16T04:00:00Z');
const ref='txqgqqievsttobujcsli',url='https://'+ref+'.supabase.co',sha='sha256:'+'a'.repeat(64);
const scope='ONE_ADVISORY_DEADLINE_REVIEW';
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:'dpl_fake_recorded_preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:ref,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
 REALITY_CHAT_RECEIPT_HMAC_KEY:'safe-test-configuration-only',
 REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:JSON.stringify({owner,capability:'0'.repeat(64)})};
const session={user_id:owner,config:{url}};
function fixture(){
 let row={status:'ONE_REVIEW_READY',execution_authorized:false,original_work_id:'work:'+'a'.repeat(32),
  packet_id:packet,expectation_id:expectation,continuity_head:sha,due_at:new Date(base+90000).toISOString()};
 const events=[];
 const options={env,now:()=>base,readExecutiveDatabase:()=>({strictSecrets:true,secretKey:'test',project:ref,url}),
  makeQueue:()=>({handleNodeCallback:fn=>fn,send:async (...args)=>{events.push(args);return {messageId:'queued-test'};}}),
  fetchImpl:async(_endpoint,opts)=>{
   const data=JSON.parse(opts.body);
   assert.equal(data.p_op,'card');assert.deepEqual(data.p_args,[owner]);
   return Response.json(row);
  }};
 return {options,events,set:patch=>{row={...row,...patch};}};
}
const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this},status(c){this.code=c;return this},
 json(v){this.body=v;return this},end(){return this}});

test('only the signed-in owner sees expiry-bound CEO offer and read does not queue work',async()=>{
 const f=fixture();
 await assert.rejects(configureIsolatedCeoReview({...f.options,env:{...env,VERCEL_ENV:'production'}}),/NOT_AVAILABLE/);
 const host=await configureIsolatedCeoReview(f.options);
 await assert.rejects(host.card({...session,user_id:id('d')}),/OWNER_REQUIRED/);
 const card=await host.card(session);
 assert.equal(card.approval_scope,scope);assert.equal(card.execution_authorized,false);
 assert.equal(card.packet_id,undefined);assert.equal(card.continuity_head,undefined);
 assert.equal(f.events.length,0);
 f.set({continuity_head:'sha256:'+'b'.repeat(64)});
 await assert.rejects(host.approve(session,{choice:scope,proof:card.proof}),/REFRESH_REQUIRED/);
 assert.equal(f.events.length,0);
 f.set({due_at:new Date(base-1).toISOString()});
 assert.equal(await host.card(session),null);
});

test('the Chat approval POST requires same origin and explicit click before queuing exact work',async()=>{
 const f=fixture(),host=await configureIsolatedCeoReview(f.options);
 const handler=bindCeoApprovalRoute({configure:async()=>host,authenticate:async()=>session,sameOrigin:req=>{
  if(req.headers.origin!=='https://preview.test')throw Object.assign(Error(),{status:403});
 }});
 const get=await handler({method:'GET',headers:{}},response());
 assert.equal(get.code,200);
 const body={choice:scope,proof:get.body.proof};
 const post=async (origin,posted=body)=>handler({method:'POST',headers:{origin,'content-type':'application/json'},body:posted},response());
 assert.equal((await post('https://different.test')).code,403);
 assert.equal((await post('https://preview.test',{...body,owner_id:id('e')})).code,400);
 assert.equal(f.events.length,0);
 const result=await post('https://preview.test');
 assert.equal(result.code,202);
 assert.equal(result.body.status,'CEO_APPROVAL_QUEUED_NOT_YET_RECORDED');
 assert.equal(result.body.execution_authorized,false);
 assert.equal(f.events.length,1);
 assert.equal(f.events[0][1].ownerId,owner);
 assert.equal(f.events[0][1].packetId,packet);
 assert.equal(f.events[0][1].confirmationId,expectation);
});
