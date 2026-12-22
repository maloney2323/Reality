import test from 'node:test';
import assert from 'node:assert/strict';
import handler from '../api/reality/governed-worker-release-control-plane.js';
const project='txqgqqievsttobujcsli',owner='11111111-1111-4111-8111-111111111111',shift='22222222-2222-4222-8222-222222222222',
 sha='a'.repeat(40),ref='fixture/preparation',alias='fixture-prep.vercel.app',id='dpl_fixture123',token='f'.repeat(64);
const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
 REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,
 REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://'+project+'.supabase.co',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,REALITY_UNIVERSE_PERSISTENCE_KEY:'sb_secret_'+ 'x'.repeat(32),
 REALITY_VERIFIED_GITHUB_REPOSITORY:'fixture/repo',REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_fixture123',REALITY_VERIFIED_VERCEL_TEAM_ID:'team_fixture123',
 REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN:'fixture-not-a-real-token',REALITY_SIGNED_WORKER_CRON_JOB_ID:'1',
 REALITY_SIGNED_WORKER_STABLE_ALIAS:alias,REALITY_GOVERNED_RELEASE_SWITCH_TRIGGER_ENABLED:'true',REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED:'true',
 REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:id,REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:sha,REALITY_SIGNED_WORKER_TARGET_RELEASE_REF:ref,
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
 REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:owner,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shift,REALITY_RELEASE_CONTROL_OPERATOR_TOKEN:token};
const body={intent:'RECONCILE_EXACT_ISOLATED_DIAGNOSTIC_TEST_DELIVERY'};
const proof={status:'ISOLATED_DIAGNOSTIC_TEST_DELIVERY_RECORDED',claim_id:owner,event_id:shift,owner_id:owner,shift_id:shift,
 original_work_id:'work:'+'b'.repeat(32),release_sha:sha,release_ref:ref,scheduled_alias:alias,deployment_id:id,
 execution_authorized:false,installation_authorized:false,original_job_completed:false,production_changed:false,replay_authorized:false};
async function run({envPatch={},reqPatch={},badDeployment=false,dbProof=proof,dbError=false}={}){
 const old=process.env,fetchOld=globalThis.fetch,calls=[];
 process.env={...env,...envPatch};
 globalThis.fetch=async(url,opts)=>{
  calls.push([url,opts.method]);
  const response=p=>({ok:true,status:200,json:async()=>p});
  if(url.startsWith('https://api.vercel.com/v4/aliases/')&&opts.method==='GET')
   return response({alias,projectId:env.REALITY_VERIFIED_VERCEL_PROJECT_ID,deploymentId:id});
  if(url.startsWith('https://api.vercel.com/v13/deployments/')&&opts.method==='GET')
   return response({id,projectId:env.REALITY_VERIFIED_VERCEL_PROJECT_ID,readyState:'READY',target:'preview',
    meta:{githubOrg:'fixture',githubRepo:'repo',githubCommitSha:badDeployment?'d'.repeat(40):sha,githubCommitRef:ref}});
  if(url==='https://'+project+'.supabase.co/rest/v1/rpc/reality_record_review_release_alias_observation_v1'&&opts.method==='POST'){
   assert.deepEqual(JSON.parse(opts.body),{p_owner_id:owner,p_shift_id:shift,p_release_sha:sha,p_release_ref:ref,p_scheduled_alias:alias,p_deployment_id:id});
   assert.equal(opts.headers.Authorization,undefined);
   if(dbError)throw Error('simulated lost response');
   return response(dbProof);
  }
  throw Error('unexpected network call');
 };
 const res={code:200,body:null,setHeader(){return this},status(n){this.code=n;return this},json(v){this.body=v;return this}};
 try{await handler({method:'POST',headers:{authorization:'Bearer '+token},query:{},body,...reqPatch},res);return {res,calls}}
 finally{process.env=old;globalThis.fetch=fetchOld}
}
test('exact isolate delivery reads alias and deployment then calls native staging once; no provider writes',async()=>{
 const {res,calls}=await run();assert.equal(res.code,200);assert.equal(res.body.delivery.event_id,shift);assert.equal(res.body.provider_write_attempted,false);
 assert.deepEqual(calls.map(x=>x[1]),['GET','GET','POST']);
});
for(const [name,config] of [
 ['unauthenticated',{reqPatch:{headers:{}}}],['foreign input',{reqPatch:{body:{...body,release_sha:sha}}}],
 ['production',{envPatch:{VERCEL_ENV:'production'}}],['benchmark',{envPatch:{REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW'}}],
 ['disabled',{envPatch:{REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED:'false'}}],
 ['wrong physical project',{envPatch:Object.fromEntries(['REALITY_RELIABILITY_BENCHMARK_PROJECT_REF','REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF','REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF','REALITY_RELEASE_CONTROL_DB_PROJECT_REF'].map(k=>[k,'hvkfreoagbrphwghjajw']).concat([['REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL','https://hvkfreoagbrphwghjajw.supabase.co']]))}]
])test(name+' makes no provider or claim calls',async()=>{const {res,calls}=await run(config);assert.ok(res.code>=400);assert.equal(calls.length,0)});
test('wrong deployment cannot stage',async()=>{const {res,calls}=await run({badDeployment:true});assert.ok(res.code>=400);assert.deepEqual(calls.map(x=>x[1]),['GET','GET'])});
for(const [name,config] of [['unapproved or revoked',{dbProof:null}],['wrong proof',{dbProof:{...proof,event_id:'wrong'}}],['lost reply',{dbError:true}]])
 test(name+' fails closed without a retry or provider write',async()=>{const {res,calls}=await run(config);assert.ok(res.code>=400);assert.deepEqual(calls.map(x=>x[1]),['GET','GET','POST'])});
