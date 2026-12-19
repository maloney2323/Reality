import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import handler from '../api/reality/personal-chat.js';
import {loginChat} from '../src/reality-private-chat-auth-v0.1.js';

const routeHost='reality-preview.example';
const owner='a0000000-0000-4000-8000-000000000001';
const other='a0000000-0000-4000-8000-000000000002';
const isolatedProject='txqgqqievsttobujcsli';
const authUrl='https://'+isolatedProject+'.supabase.co/auth/v1/';
const hash=c=>'sha256:'+c.repeat(64);
const revision='c'.repeat(40);
function response(){
 return {headers:{},statusCode:200,body:null,setHeader(k,v){this.headers[k]=v;return this;},
  status(code){this.statusCode=code;return this;},json(data){this.body=data;return this;},end(){return this;}};
}
const noAuthority=['owner_approval_ready','provider_read_authorized','source_read_authorized',
 'model_inquiry_authorized','execution_authorized','installation_authorized','shift_started','production_changed','approval_recorded'];
function held(value){for(const key of noAuthority)assert.equal(value[key],false,key);}

test('authenticated Reality Chat displays only its exact server-pinned historical pair and refuses an unavailable grant',async()=>{
 const now=Date.now(),time=x=>new Date(now+x).toISOString();
 const manifest={
  schema:'reality-ppf-historical-source-review-v1',owner_id:owner,
  preview_revision:revision,preview_deployment_id:'dpl_HistoricalSourceFixture',
  staged_at:time(-60000),review_expires_at:time(3600000),
  ledger:{source_system:'reality-continuity-ledger',project:'continuity-benchmark',
   original_work_id:'work:'+'d'.repeat(32),source_review_attempt_id:'b0000000-0000-4000-8000-000000000001',
   source_proof_sha256:hash('a'),source_ref:'https://github.com/fixture/Reality/issues/114',
   obligation_recorded_at:time(-360000),source_review_recorded_at:time(-300000),
   settlement_payload:'never return',benchmark_admin_key:'never return'},
  outcome:{source_system:'github-actions',repository:'fixture/Reality',run_id:'12345678901',
   run_attempt:1,job_id:'98765432109',revision:'b'.repeat(40),earliest_outcome_at:time(-240000),conclusion:'never read'}
 };
 const values={VERCEL_ENV:'preview',
  VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_GIT_COMMIT_SHA:revision,VERCEL_DEPLOYMENT_ID:manifest.preview_deployment_id,
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:isolatedProject,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:'https://'+isolatedProject+'.supabase.co',
  REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'temporary-fixture-secret-long-enough',
  REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:'',
  REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW:JSON.stringify(manifest)};
 const prev=Object.fromEntries(Object.keys(values).map(k=>[k,process.env[k]]));
 const realFetch=globalThis.fetch;
 let verifiedOwner=owner;
 const calls=[];
 try{
  Object.assign(process.env,values);
  globalThis.fetch=async(url,options)=>{
   const str=String(url);calls.push([str,options.method]);
   if(str===authUrl+'token?grant_type=password'){
    assert.equal(options.method,'POST');
    return new Response(JSON.stringify({access_token:'fixture-access-token',
     refresh_token:'fixture-refresh-token',expires_in:1800,user:{id:owner}}),{status:200});
   }
   assert.equal(str,authUrl+'user','no business provider, database read, or grant writer may be called');
   assert.equal(options.method,'GET');
   return new Response(JSON.stringify({id:verifiedOwner}),{status:200});
  };
  const issued=response(),origin='https://'+routeHost;
  const browser={headers:{host:routeHost,origin},body:{email:'fixture@example.test',password:'fixture'}};
  await loginChat(browser,issued);
  const headers={host:routeHost,cookie:issued.headers['Set-Cookie'].split(';')[0]};
  async function request(method,query,body,overrides={}){
   const r=response();
   await handler({method,query,body,headers:{...headers,
    ...(method==='POST'?{origin,'content-type':'application/json'}:{}),...overrides}},r);
   return r;
  }
  const query={scope_review:'PPF-SOURCES'},action={scope_consent:'PPF-SOURCES'};
  const first=await request('GET',query);
  assert.equal(first.statusCode,200,JSON.stringify(first.body));
  assert.equal(first.headers['Cache-Control'],'no-store');
  const scope=first.body.scope;
  held(scope);
  assert.equal(scope.review_id,'PPF-SOURCES');
  assert.deepEqual(scope.outcome_scope,{source_system:'github-actions',operation:'READ_EXACT_JOB_ACCEPTANCE',settlement_verified:false,
   repository:manifest.outcome.repository,run_id:manifest.outcome.run_id,run_attempt:1,
   job_id:manifest.outcome.job_id,revision:manifest.outcome.revision});
  assert.equal(scope.ledger_scope.source_review_attempt_id,manifest.ledger.source_review_attempt_id);
  assert.equal(scope.ledger_scope.may_read_settlement_as_original,false);
  assert.equal(scope.ledger_scope.may_replay_original,false);
  assert.doesNotMatch(JSON.stringify(scope),/never return|never read|temporary-fixture-secret/);
  const fp=scope.scope_fingerprint;
  const inspection=await request('POST',action,{action:'inspect',scope_fingerprint:fp});
  assert.equal(inspection.statusCode,200);
  held(inspection.body.handoff);
  for(const verb of ['approve','revoke']){
   const blocked=await request('POST',action,{action:verb,scope_fingerprint:fp});
   assert.equal(blocked.statusCode,409);
   held(blocked.body.handoff);
  }
  assert.equal((await request('POST',action,{action:'approve',scope_fingerprint:hash('e')})).statusCode,404);
  assert.equal((await request('POST',action,{action:'approve',scope_fingerprint:fp,job_id:'54'})).statusCode,404);
  assert.equal((await request('GET',{...query,job_id:'54'})).statusCode,404);
  assert.equal((await request('POST',action,{action:'approve',scope_fingerprint:fp},{origin:'https://elsewhere.example'})).statusCode,403);
  assert.equal((await request('GET',query,null,{cookie:''})).statusCode,401);
  verifiedOwner=other;
  assert.equal((await request('GET',query)).statusCode,404);
  verifiedOwner=owner;
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW=JSON.stringify({...manifest,review_expires_at:time(-1)});
  assert.equal((await request('GET',query)).statusCode,404);
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW=JSON.stringify({...manifest,ledger:{...manifest.ledger,source_review_recorded_at:time(-200000)}});
  assert.equal((await request('GET',query)).statusCode,404);
  assert.ok(calls.every(([url])=>url===authUrl+'user'||url===authUrl+'token?grant_type=password'));
 }finally{
  globalThis.fetch=realFetch;
  for(const [k,v] of Object.entries(prev)){
   if(v===undefined)delete process.env[k];else process.env[k]=v;
  }
 }
});

test('Reality Chat reuses the review card and never shows approval controls for a held historical pair',()=>{
 const html=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const begin=html.indexOf("if(requestedReview==='PPF-SOURCES')");
 const end=html.indexOf("if(requestedReview!=='PPF-RELEASE-01')",begin);
 assert.ok(begin>0&&end>begin);
 const branch=html.slice(begin,end);
 assert.match(branch,/scope_review=PPF-SOURCES/);
 assert.match(branch,/owner_approval_ready!==false/);
 assert.match(branch,/No approval is available/);
 assert.doesNotMatch(branch,/scope_consent|textNode\('button'/);
});
