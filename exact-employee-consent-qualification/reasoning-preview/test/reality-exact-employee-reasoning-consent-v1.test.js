import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {exactEmployeeReasoningConsent as consent} from '../src/reality-exact-employee-reasoning-consent-v1.js';
const owner='10000000-0000-4000-8000-000000000001', sessionId='10000000-0000-4000-8000-000000000002';
const session={user_id:owner,access_token:'header.'+Buffer.from(JSON.stringify({sub:owner,session_id:sessionId})).toString('base64url')+'.fixture'};
const cap='c'.repeat(64), sha=c=>'sha256:'+c.repeat(64);
const db={project:'txqgqqievsttobujcsli',url:'https://txqgqqievsttobujcsli.supabase.co',strictSecrets:true,secretKey:'fixture'};
const env={VERCEL_DEPLOYMENT_ID:'dpl_ExactPreviewFixture',VERCEL_ENV:'preview',REALITY_ISOLATE_EXACT_EMPLOYEE_REVIEW:'1',
 VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,
 REALITY_ISOLATE_EXACT_EMPLOYEE_REASONING_CAPABILITY:cap};
const shared={checkpoint_id:'10000000-0000-4000-8000-000000000003',source_ref:'https://github.com/maloney2323/Reality/issues/188',
 expires_at:'2026-12-22T21:00:00Z',execution_authorized:false,installation_authorized:false};
const source={...shared,status:'APPROVED_EXACT_SOURCE_PENDING_PUBLICATION',publication_status:'PUBLISHED',fingerprint:sha('a'),evidence_only:true,
 model_authorized:false,approval_receipt_sha256:sha('b')};
const ready={...shared,status:'PENDING_EXACT_REASONING',fingerprint:sha('d'),model_authorized:false,model_approval_receipt_sha256:null};
const approved={...ready,status:'APPROVED_EXACT_REASONING',model_authorized:true,model_approval_receipt_sha256:sha('e')};
const inScope={session,db,env,action:'read'};
test('signed-in Preview can read the separate exact reasoning review without authority to execute',async()=>{
 const calls=[];
 const result=await consent({...inScope,call:async(_,name,args)=>{
  calls.push(name);
  assert.equal(args.p_action,'read');
  assert.equal(args.p_owner,owner);
  if(calls.length===1)return source;
  assert.equal(args.p_capability_sha256,'sha256:'+createHash('sha256').update(cap).digest('hex'));
  return {...ready,private_data:'not exposed'};
 }});
 assert.deepEqual(calls,['reality_isolate_employee_evidence_consent_v1','reality_isolate_exact_employee_reasoning_consent_v1']);
 assert.equal(result.model_authorized,false);
 assert.equal(result.execution_authorized,false);
 assert.equal(result.maximum_usd,'1.00');
 assert.equal(result.private_data,undefined);
});
test('the signed-in owner can approve only the exact current reasoning fingerprint, not installation',async()=>{
 const result=await consent({...inScope,action:'approve',fingerprint:ready.fingerprint,
  call:async(_,name,args)=>name.includes('_reasoning_')&&args.p_fingerprint===ready.fingerprint?approved:source});
 assert.equal(result.model_authorized,true);
 assert.equal(result.installation_authorized,false);
});
test('evidence-only, stale or withdrawn source cannot call reasoning broker',async()=>{
 for(const status of ['PENDING','STALE_EVIDENCE','EXPIRED','WITHDRAWN','TRANSPORT_NOT_READY']){
  assert.equal(await consent({...inScope,call:async(_,name)=>{assert.ok(!name.includes('_reasoning_'));return {...source,status};}}),null);
 }
});
test('reject wrong owner or deployment boundary and probe neither database',async()=>{
 for(const patch of [{session:{...session,user_id:sessionId}},{db:{...db,strictSecrets:false}},
  {env:{...env,REALITY_ISOLATE_GITHUB_DISCOVERY:'1'}},{env:{...env,VERCEL_ENV:'production'}}])
  assert.equal(await consent({...inScope,...patch,call:()=>assert.fail('wrong boundary')}),null);
});
test('reject expired projection replacement or broadened authority and changed receipt',async()=>{
 for(const patch of [{checkpoint_id:sessionId},{expires_at:'2026-12-22T22:00:00Z'},{execution_authorized:true},
  {installation_authorized:true},{model_authorized:false},{model_approval_receipt_sha256:null},{fingerprint:sha('f')}])
  assert.equal(await consent({...inScope,action:'approve',fingerprint:ready.fingerprint,
   call:async(_,name)=>name.includes('_reasoning_')?{...approved,...patch}:source}),null);
});

test('a saved approval without confirmed publication offers no model review',async()=>{
 assert.equal(await consent({...inScope,call:async(_,name)=>{
  assert.ok(!name.includes('_reasoning_'));return {...source,publication_status:'PENDING'};
 }}),null);
});
