import {test} from 'node:test';
import assert from 'node:assert/strict';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';

const project='txqgqqievsttobujcsli';
const url='https://'+project+'.supabase.co';
const owner='10000000-0000-4000-8000-000000000001';
const channel='10000000-0000-4000-8000-000000000002';
const event_id='10000000-0000-4000-8000-000000000003';
const attestation='a'.repeat(64);
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:'exact-preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
 REALITY_CHAT_RECEIPT_HMAC_KEY:'synthetic-test-seal',OPENAI_API_KEY:'synthetic-test-key',
 REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY:JSON.stringify({owner,channel,attestation})};

test('isolate-only host rejects unrelated environments before creating a queue',async()=>{
 for(const patch of [{VERCEL_ENV:'production'},{VERCEL_GIT_COMMIT_REF:'main'},
  {REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'wrong'},{OPENAI_API_KEY:''},{REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:'1'}]){
  await assert.rejects(configureIsolatedExternalUniverse({env:{...env,...patch},
   makeQueue:()=>assert.fail('created queue outside isolate')}),/ISOLATED_EXTERNAL_UNIVERSE_NOT_CONFIGURED/);
 }
});

test('queue consumer sends only an exact owner observation to the restricted Ledger RPC',async()=>{
 const calls=[];
 const bind=await configureIsolatedExternalUniverse({env,
  makeQueue:()=>({handleNodeCallback:fn=>fn}),
  readDatabase:session=>{
   assert.equal(session.user_id,owner);
   return {strictSecrets:true,project,url,secretKey:'synthetic-test-db-key'};
  },
  fetchImpl:async(u,options)=>{
   calls.push({u,body:JSON.parse(options.body)});
   return {ok:true,json:async()=>null};
  }
 });
 const record={event_id,owner_id:owner,kind:'EXTERNAL_BUSINESS_OBSERVATION',
   source_ref:'provider:google-calendar:'+'f'.repeat(64),evidence_receipt_sha256:'sha256:'+'e'.repeat(64)};
 const topic={topicName:'reality-universe-external-evidence-v1'};
 await bind.callback(record,{topicName:'unrelated'});
 await bind.callback({...record,owner_id:channel},topic);
 assert.equal(calls.length,0);
 await bind.callback(record,topic);
 assert.equal(calls.length,1);
 assert.equal(calls[0].u,url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1');
 assert.equal(calls[0].body.p_path,'universe');
 assert.equal(calls[0].body.p_phase,'claim');
 assert.equal(calls[0].body.p_owner,owner);
 assert.equal(calls[0].body.p_channel,channel);
 assert.equal(calls[0].body.p_payload.event_id,event_id);
});
