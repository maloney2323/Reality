import assert from 'node:assert/strict';
import test from 'node:test';
import {isIsolatedWorkVerifierRuntime as canStart} from './runtime-isolation.mjs';
const id='dpl_ScopedVerifierFixture';
const clean={VERCEL_ENV:'preview',VERCEL_TARGET_ENV:'reality-verifier',VERCEL_DEPLOYMENT_ID:id,
 REALITY_WORK_VERIFIER_SUPABASE_URL:'https://txqgqqievsttobujcsli.supabase.co',
 REALITY_WORK_VERIFIER_MACHINE_PASSWORD:'only this machine password'};
test('permit only the separately named environment and exact deployment',()=>{
 assert.equal(canStart(clean,id),true);
 assert.equal(canStart({...clean,VERCEL_TARGET_ENV:'preview'},id),false);
 assert.equal(canStart({...clean,VERCEL_ENV:'production'},id),false);
 assert.equal(canStart(clean,'dpl_WrongDeployment'),false);
});
test('refuse shared administrative or model secrets before reading evidence',()=>{
 for(const key of ['SUPABASE_SECRET_KEY','SUPABASE_SERVICE_ROLE_KEY','POSTGRES_URL_NON_POOLING','REALITY_UNIVERSE_PERSISTENCE_KEY','REALITY_CHAT_RECEIPT_HMAC_KEY','OPENAI_API_KEY']){
  assert.equal(canStart({...clean,[key]:'test'},id),false,key);
 }
});
