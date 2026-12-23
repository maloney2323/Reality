import test from 'node:test';
import assert from 'node:assert/strict';
import {exactBacklogBatchConsent} from '../src/reality-isolate-work-backlog-batch-consent-v1.js';
const owner='10000000-0000-4000-8000-000000000001', id='10000000-0000-4000-8000-000000000002',sha=x=>'sha256:'+x.repeat(64);
const project='txqgqqievsttobujcsli',db={strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'fixture'};
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,VERCEL_DEPLOYMENT_ID:'dpl_BatchProofFixture'};
const session={user_id:owner,access_token:'fixture.'+Buffer.from(JSON.stringify({sub:owner,session_id:id})).toString('base64url')+'.fixture'};
const data={status:'BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION',inventory_sha256:sha('a'),scope_fingerprint:sha('b'),
 finding_count:128,source_count:93,settled_no_replay_count:3,max_read_intents:256,binding_expires_at:null,consent_expires_at:null,
 receipt:null,read_only:true,independent_verification_in_scope:true,model_spend_authorized:false,job_started:false,shift_authorized:false,
 installation_authorized:false,external_writes_authorized:false};
const args={session,db,env,action:'read'};
test('shows exactly one bounded cohort while evidence runtime is not ready',async()=>{
 const r=await exactBacklogBatchConsent({...args,call:(_,name,p)=>{
  assert.equal(name,'reality_isolate_work_backlog_batch_consent_v1');assert.equal(p.p_owner,owner);
  assert.equal(p.p_fingerprint,null);assert.match(p.p_session,/^sha256:[a-f0-9]{64}$/);return {...data,opaque_members:['private']};
 }});
 assert.deepEqual(r,data);
});
test('foreign preview and unbound or broadened decisions do not pass',async()=>{
 for(const patch of [{session:{...session,user_id:id}},{db:{...db,strictSecrets:false}},{env:{...env,VERCEL_ENV:'production'}}])
  assert.equal(await exactBacklogBatchConsent({...args,...patch,call:()=>assert.fail('wrong boundary')}),null);
 for(const patch of [{finding_count:129},{model_spend_authorized:true},{shift_authorized:true},{external_writes_authorized:true}])
  assert.equal(await exactBacklogBatchConsent({...args,call:()=>({...data,...patch})}),null);
 assert.equal(await exactBacklogBatchConsent({...args,action:'approve',fingerprint:sha('b'),call:()=>data}),null);
});
test('separate approval receipt has no authority over spend, shifts, or installation',async()=>{
 const recorded={...data,status:'BACKLOG_READ_ONLY_CONSENT_RECORDED',binding_expires_at:'2030-01-01T00:00:00Z',
  consent_expires_at:'2029-12-31T22:00:00Z',receipt:sha('c')};
 const n=await exactBacklogBatchConsent({...args,action:'approve',fingerprint:sha('b'),call:()=>recorded});
 assert.deepEqual(n,recorded);
 assert.equal(await exactBacklogBatchConsent({...args,action:'approve',fingerprint:sha('f'),call:()=>recorded}),null);
});
