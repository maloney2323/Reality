import test from 'node:test';
import assert from 'node:assert/strict';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';
import {directIsolatedPpfReleaseEvidenceScope,projectIsolatedPpfReleaseEvidenceScope,attachPpfReleaseSourceRecord} from '../src/reality-isolated-rehearsal-review-v1.js';
test('PPF release proposal distinguishes a pinned preview and independent job without granting anything',()=>{
 const s=projectIsolatedPpfReleaseEvidenceScope();
 assert.equal(s.review_id,'PPF-RELEASE-01');
 assert.equal(s.preview.revision,s.verifier.revision);
 assert.equal(s.verifier.attempt,1);
 assert.equal(s.verifier.job_id,'154751544021');
 for(const k of ['owner_approval_ready','provider_read_authorized','execution_authorized','installation_authorized',
  'shift_started','model_inquiry_authorized','production_changed'])assert.equal(s[k],false);
 assert.equal(Object.isFrozen(s.preview)&&Object.isFrozen(s.verifier),true);
});
test('PPF release proposal is unavailable off the isolate or to an unbound account',()=>{
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'test',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'txqgqqievsttobujcsli'};
 const session={user_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',config:{url:'https://txqgqqievsttobujcsli.supabase.co'}};
 assert.equal(directIsolatedPpfReleaseEvidenceScope({env}),null);
 assert.equal(directIsolatedPpfReleaseEvidenceScope({env,session}),null);
 assert.equal(directIsolatedPpfReleaseEvidenceScope({env:{...env,VERCEL_ENV:'production'},session}),null);
 assert.equal(directIsolatedPpfReleaseEvidenceScope({env:{...env,VERCEL_GIT_COMMIT_REF:'main'},session}),null);
});

test('the rendered PPF review requires an exact durable source without any authority',()=>{
 const scope=projectIsolatedPpfReleaseEvidenceScope(),{preview,verifier}=scope;
 const record={status:'PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING',review_id:scope.review_id,
  source_system:'vercel-deployment',provider_state:'READY',deployment_id:preview.id,revision:preview.revision,
  verifier_source_system:'github-actions',repository:verifier.repository,run_id:verifier.run_id,
  run_attempt:verifier.attempt,job_id:verifier.job_id,scope_fingerprint:'sha256:'+'1'.repeat(64),
  ready_at:'2026-12-17T23:11:46.818Z',read_at:'2026-12-18T01:02:00.000Z',read_only:true,
  owner_approval_ready:false,source_read_authorized:false,model_inquiry_authorized:false,execution_authorized:false,
  installation_authorized:false,shift_started:false,production_changed:false};
 const now=Date.parse('2026-12-18T01:03:00.000Z');
 const rendered=attachPpfReleaseSourceRecord(scope,record,{now});
 assert.equal(rendered.release_record.scope_fingerprint,record.scope_fingerprint);
 assert.equal(rendered.owner_approval_ready,false);
 assert.equal(attachPpfReleaseSourceRecord(scope,null,{now}),null);
 for(const mismatch of [{deployment_id:'other'},{job_id:'10'},{run_attempt:2},{source_read_authorized:true},
  {owner_approval_ready:true},{read_at:'2026-12-18T01:03:01.000Z'},{scope_fingerprint:'forged'}])
  assert.equal(attachPpfReleaseSourceRecord(scope,{...record,...mismatch},{now}),null);
});

test('the existing RPC transport permits only the exact PPF source read, not a write',async()=>{
 const host='https://fixture.example.test',db={url:host,secretKey:'test-fixture'};
 const payload={p_owner:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',p_review:'PPF-RELEASE-01'};
 let calls=0;
 const options={fetchImpl:async(url,request)=>{
  calls++;
  assert.equal(url,host+'/rest/v1/rpc/reality_read_isolate_ppf_release_source_review_v1');
  assert.deepEqual(JSON.parse(request.body),payload);
  return Response.json({status:'PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING'});
 }};
 const r=await shiftRpc(db,'reality_read_isolate_ppf_release_source_review_v1',payload,options);
 assert.equal(r.status,'PPF_RELEASE_SOURCE_RECORD_PENDING_APPROVAL_WIRING');
 await assert.rejects(shiftRpc(db,'reality_write_isolate_ppf_release_source_review_v1',payload,options),/SHIFT_RPC_NOT_ALLOWLISTED/);
 assert.equal(calls,1);
});
