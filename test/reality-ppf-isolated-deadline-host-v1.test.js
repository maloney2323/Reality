import test from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedUniverseDeadline} from '../src/reality-ppf-isolated-deadline-host-v1.js';
import {bindDeadlineQualification} from '../src/reality-ppf-deadline-qualification-binding-v1.js';
import {DEADLINE_TOPIC} from '../src/reality-ppf-deadline-delivery-adapter-v1.js';
import {DEADLINE_CONFIRMATION_TOPIC} from '../src/reality-ppf-deadline-recoverable-ingress-v1.js';

const project='txqgqqievsttobujcsli';
const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const source='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const id='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const sha='sha256:'+'a'.repeat(64);
const base=Date.parse('2026-12-16T01:00:00Z');
const url='https://'+project+'.supabase.co';
const env={
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:url,
 REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-only-not-a-real-key',
 REALITY_ISOLATE_UNIVERSE_DEADLINE_DELIVERY:JSON.stringify({owner,attestation:'b'.repeat(64)}),
 VERCEL_DEPLOYMENT_ID:'isolated_fixture'
};
const entry={status:'CURRENT',expectation:{expectationId:id,ownerId:owner,sourceId:source,
 dueAt:new Date(base).toISOString(),continuityHead:sha,expectationReceipt:sha,revision:1,
 kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE'}};

test('delivery mode cannot run on a different branch, production or a CEO rehearsal',async()=>{
 for(const override of [{VERCEL_ENV:'production'},{VERCEL_GIT_COMMIT_REF:'main'},
  {REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:'configured'},{REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'wrongproject'}]){
  await assert.rejects(configureIsolatedUniverseDeadline({env:{...env,...override},
   makeQueue:async()=>assert.fail('unsafe environment acquired queue')}),/NOT_CONFIGURED/);
 }
});
test('existing authenticated queue passes the exact saved request to the private Ledger and does not manufacture a grant',async()=>{
 let payload;
 const sdk=(fn)=>fn;
 await bindDeadlineQualification({
  environment:'preview',enabled:true,scope:'saved-request',now:()=>base-1000,
  ledger:{async query(sql){
   return {rows:[{value:sql.includes('publication')?{
    status:'PUBLICATION_PENDING',expectation_id:id,expectation_receipt_sha256:sha,message_id:'fixture',
    execution_authorized:false
   }:entry}]};
  }},queue:{handleNodeCallback:sdk,async send(_t,body){payload=body;return {messageId:'fixture'};}}
 }).publishSaved({ownerId:owner,sourceId:source,expectationId:id});
 assert.ok(payload);
 const operations=[];
 const host=await configureIsolatedUniverseDeadline({
  env,now:()=>base+1000,readDatabase:()=>({project,url,strictSecrets:true,secretKey:'fixture'}),
  makeQueue:async()=>({handleNodeCallback:sdk,send:async()=>assert.fail('this is a consumer, not a publisher')}),
  async fetchImpl(target,options){
   assert.equal(target,url+'/rest/v1/rpc/reality_isolate_universe_deadline_delivery_v1');
   const {p_capability,p_owner,p_op,p_args}=JSON.parse(options.body);
   assert.equal(p_capability,'b'.repeat(64));
   assert.equal(p_owner,owner);
   operations.push(p_op);
   let result;
   if(p_op==='read'){assert.deepEqual(p_args,[id]);result=entry;}
   if(p_op==='observe'){
    assert.deepEqual(p_args,[id,sha]);
    result={status:'OBSERVATION_RECORDED',receipt:sha,executionAuthorized:false,
     observedAt:new Date(base+1000).toISOString(),sourceCurrent:true};
   }
   if(p_op==='universe'){
    assert.equal(p_args[0],'claim');assert.equal(p_args[1],owner);assert.equal(p_args[2],id);
    result=null;
   }
   return {ok:true,json:async()=>result};
  }
 });
 assert.equal((await host.callback(payload,{topicName:DEADLINE_CONFIRMATION_TOPIC})).status,'UNIVERSE_DEADLINE_TOPIC_REJECTED');
 assert.deepEqual(operations,[]);
 const r=await host.callback(payload,{topicName:DEADLINE_TOPIC});
 assert.equal(r.universe_wake.status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(r.universe_wake.execution_authorized,false);
 assert.deepEqual(operations,['read','observe','read','universe']);
});
