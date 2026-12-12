import test from 'node:test';
import assert from 'node:assert/strict';
import {readStoragePreflight} from '../api/reality/reliability-storage-preflight.js';
const project='txqgqqievsttobujcsli';
const parent='hvkfreoagbrphwghjajw';
const endpoint='https://'+project+'.supabase.co';
const env={
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_CONTINUOUS_RELIABILITY_ENABLED:'false', REALITY_UNIVERSE_PERSISTENCE_ENABLED:'false',
 REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED:'false', REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'false',
 REALITY_RELEASE_CHAT_OWNER_ENABLED:'false', REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'false',
 REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false', REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',
 REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project, REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:project,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:parent,
 REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:endpoint,REALITY_UNIVERSE_PERSISTENCE_URL:endpoint,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:endpoint,SUPABASE_URL:endpoint,
 REALITY_UNIVERSE_PERSISTENCE_KEY:'sb_secret_fixture',SUPABASE_SECRET_KEY:'sb_secret_fallback'
};
async function probe(overrides={}, {status=200,body=[],req={method:'GET',query:{}}}={}){
 const calls=[];
 const res={setHeader(){},status(n){this.code=n;return this;},json(v){this.body=v;return this;}};
 await readStoragePreflight(req,res,{...env,...overrides},async(...args)=>{
  calls.push(args);
  return new Response(JSON.stringify(body),{status});
 });
 return {...res,calls};
}
test('checkpoint preview reads only its pinned isolated project with its dedicated secret',async()=>{
 const r=await probe();
 assert.equal(r.body.status,'ISOLATED_SERVICE_READ_VERIFIED');
 assert.equal(r.body.execution_authorized,false);
 assert.equal(r.body.writes,0);
 assert.equal(r.body.worker_started,false);
 assert.equal(r.calls.length,1);
 const [[url,options]]=r.calls;
 assert.equal(url,endpoint+'/rest/v1/universe_events?select=event_id&limit=0');
 assert.equal(options.method,'GET');
 assert.equal(options.redirect,'error');
 assert.equal(options.headers.apikey,'sb_secret_fixture');
 assert.ok(!JSON.stringify(r.body).includes('sb_secret'));
});
test('missing or rejected dedicated credential never falls back',async()=>{
 assert.equal((await probe({REALITY_UNIVERSE_PERSISTENCE_KEY:''})).calls.length,0);
 const r=await probe({}, {status:401,body:{message:'Invalid API key'}});
 assert.equal(r.body.status,'ISOLATED_CREDENTIAL_NOT_AUTHORIZED');
 assert.equal(r.calls.length,1);
});
test('checkpoint probe rejects wrong environment, active runtime, and every conflicting database binding',async()=>{
 for(const [key,value] of Object.entries({
  VERCEL_ENV:'production', REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:parent,
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:parent,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:parent,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://'+parent+'.supabase.co',
  SUPABASE_URL:'https://'+parent+'.supabase.co',REALITY_PERSONAL_CHAT_SUPABASE_URL:'https://'+parent+'.supabase.co',
  REALITY_UNIVERSE_PERSISTENCE_URL:'https://'+parent+'.supabase.co',
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'true',REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
  REALITY_UNIVERSE_PERSISTENCE_ENABLED:'true',REALITY_RELEASE_CHAT_OWNER_ENABLED:'true',
  REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED:'true',
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'true',
  REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'true'
 })){
  const r=await probe({[key]:value});
  assert.equal(r.calls.length,0,key);
  assert.notEqual(r.body.credential_compatibility_verified,true,key);
 }
 assert.equal((await probe({}, {req:{method:'GET',query:{project:parent}}})).calls.length,0);
});
