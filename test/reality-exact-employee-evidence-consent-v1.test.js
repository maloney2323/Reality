import test from 'node:test';
import assert from 'node:assert/strict';
import {exactEmployeeEvidenceConsent} from '../src/reality-exact-employee-evidence-consent-v1.js';
const owner='10000000-0000-4000-8000-000000000001', sid='10000000-0000-4000-8000-000000000002';
const checkpoint='10000000-0000-4000-8000-000000000003', fingerprint='sha256:'+'a'.repeat(64);
const session={user_id:owner,access_token:'header.'+Buffer.from(JSON.stringify({sub:owner,session_id:sid})).toString('base64url')+'.fixture-signature'};
const env={VERCEL_DEPLOYMENT_ID:'dpl_ExactPreviewFixture',VERCEL_ENV:'preview',REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW:'1',
 VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'txqgqqievsttobujcsli'};
const db={project:'txqgqqievsttobujcsli',url:'https://txqgqqievsttobujcsli.supabase.co',strictSecrets:true,secretKey:'fixture'};
const shape={checkpoint_id:checkpoint,fingerprint,source_ref:'https://github.com/maloney2323/Reality/issues/188',expires_at:'2026-12-23T10:00:00Z',
 evidence_only:true,model_authorized:false,execution_authorized:false,installation_authorized:false};
test('signed-in exact Chat adapter records only the bounded approval and never forwards secret fields',async()=>{
 let calls=0;
 const reply=await exactEmployeeEvidenceConsent({env,session,db,action:'approve',fingerprint,call:async(_db,fn,p)=>{
  calls++;
  assert.equal(fn,'reality_isolate_employee_evidence_consent_v1');
  assert.equal(p.p_owner,owner);assert.equal(p.p_deployment,env.VERCEL_DEPLOYMENT_ID);
  assert.match(p.p_session_sha256,/^sha256:[0-9a-f]{64}$/);
  assert.deepEqual(Object.keys(p).sort(),['p_action','p_deployment','p_fingerprint','p_owner','p_session_sha256']);
  return {...shape,status:'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION',approval_receipt_sha256:'sha256:'+'b'.repeat(64),raw_secret:'never-return'};
 }});
 assert.equal(calls,1);
 assert.equal(reply?.checkpoint_id,checkpoint);
 assert.equal(reply?.model_authorized,false);
 assert.equal(reply?.execution_authorized,false);
 assert.equal(reply?.raw_secret,undefined);
});
test('legacy GitHub-only, other owner, disabled runtime and foreign DB all fail before calling the broker',async()=>{
 const input={env,session,db,action:'read',call:()=>assert.fail('No broker contact permitted')};
 for(const patch of [{env:{...env,REALITY_ISOLATE_GITHUB_DISCOVERY:'1'}},{env:{...env,REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW:undefined}},
  {session:{...session,user_id:checkpoint}},{db:{...db,project:'not-isolate'}},{env:{...env,VERCEL_ENV:'production'}}])
  assert.equal(await exactEmployeeEvidenceConsent({...input,...patch}),null);
});
test('a changed fingerprint or broadened authority does not pass readback',async()=>{
 const input={env,session,db,action:'approve',fingerprint};
 for(const patch of [{fingerprint:'sha256:'+'e'.repeat(64)},{execution_authorized:true},{model_authorized:true}])
  assert.equal(await exactEmployeeEvidenceConsent({...input,call:async()=>({...shape,status:'PENDING',...patch})}),null);
});

test('approval automatically publishes exactly the broker event and retries a lost reply without exposing it',async()=>{
 const event={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id:'10000000-0000-4000-8000-000000000004',
  source_ref:'provider:reality-employee-work:'+'5'.repeat(64),evidence_receipt_sha256:'sha256:'+'6'.repeat(64)};
 const pending={...shape,status:'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION',approval_receipt_sha256:'sha256:'+'b'.repeat(64),
  publication_status:'PENDING',delivery:event};
 let calls=0;
 const input={env,session,db,action:'approve',fingerprint,call:async()=>pending,configureHost:async()=>({
  publishEmployeeEvidence:async n=>{
   assert.deepEqual(n,event);
   if(++calls===1)throw Error('lost reply');
   return {status:'EXACT_EMPLOYEE_EVENT_PUBLISHED',delivery:event,execution_authorized:false};
  }})};
 const reply=await exactEmployeeEvidenceConsent(input);
 assert.equal(calls,2);
 assert.equal(reply.publication_status,'PUBLISHED');
 assert.equal(reply.delivery,undefined);
 for(const patch of [{action:'read',fingerprint:null},{action:'withdraw'},{call:async()=>({...pending,delivery:{...event,owner_id:checkpoint}})}]){
  const blocked=await exactEmployeeEvidenceConsent({...input,...patch});
  assert.equal(blocked?.publication_status,'PENDING');
 }
 assert.equal(calls,2);
});
