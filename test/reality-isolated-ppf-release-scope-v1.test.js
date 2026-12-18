import test from 'node:test';
import assert from 'node:assert/strict';
import {directIsolatedPpfReleaseEvidenceScope,projectIsolatedPpfReleaseEvidenceScope} from '../src/reality-isolated-rehearsal-review-v1.js';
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
