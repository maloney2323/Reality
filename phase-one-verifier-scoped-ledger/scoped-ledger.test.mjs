import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExactWorkLedger} from './scoped-ledger.mjs';
const url='https://txqgqqievsttobujcsli.supabase.co';
const init={url,publishableKey:'sb_publishable_fake_for_fixture',getVerifierAccessToken:async()=> 'eyJabc.e30.stub',readJson:r=>r.json()};
test('only approved Work verb and receipt sent to exact isolate using a scoped session', async()=>{
 let hit=0;
 const c=bindExactWorkLedger({...init,fetchImpl:async(endpoint,request)=>{
  hit++;assert.equal(endpoint,url+'/rest/v1/rpc/reality_exact_work_verifier_ledger_v1');
  assert.equal(request.headers.apikey,init.publishableKey);
  assert.equal(request.headers.authorization,'Bearer eyJabc.e30.stub');
  assert.equal(JSON.parse(request.body).p_receipt,'exact');
  return {ok:true,url:endpoint,json:async()=>({status:'fixture'})};
 }});
 assert.equal(await c({},'a'.repeat(64),'dispatch'),null);
 assert.equal((await c({target_receipt_sha256:'exact'},'a'.repeat(64),'record',{})).status,'fixture');
 assert.equal(hit,1);
});
test('non-isolate and broad key fail closed before any request', async()=>{
 assert.equal(bindExactWorkLedger({...init,url:'https://elsewhere.invalid'}),null);
 assert.equal(bindExactWorkLedger({...init,publishableKey:'sb_secret_unacceptable'}),null);
});
