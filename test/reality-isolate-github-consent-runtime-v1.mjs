import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import chat from '../api/reality/personal-chat.js';
import {establishVerifiedPasskeySession} from '../src/reality-private-chat-auth-v0.1.js';

const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const id=n=>'b1000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const lit=x=>x==null?'NULL':"'"+String(x).replaceAll("'","''")+"'";
const table='reality_internal.isolate_github_trial_owner_reviews_v1';
const meter='reality_internal.isolate_ppf_openai_trial_v1';
const intents='reality_internal.isolate_github_evidence_capture_intents_v1';
const psql=(...args)=>{
 assert.equal(process.env.PGHOST,'127.0.0.1');
 assert.equal(process.env.PGDATABASE,'reality_github_owner_consent_fixture');
 return spawnSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1',...args],{encoding:'utf8'});
};
const sql=x=>{
 const r=psql('-c',x);
 assert.equal(r.status,0,r.stderr||r.error?.message);
 return r.stdout.trim();
};
const file=p=>{
 const r=psql('-f',p);
 assert.equal(r.status,0,r.stderr||r.error?.message);
};
const responder=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(code){this.code=code;return this;},json(body){this.body=body;return this;}});
const requestKind='PPF-GITHUB-OWNER-TRIAL-01',owner=id(5),depl='dpl_ConsentFixtureOnly',trial=id(21),att='7'.repeat(64);
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:depl,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
 REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-only',
 REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
 REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url};
const configured={REALITY_ISOLATE_GITHUB_DISCOVERY:'1',REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({
 trial,owner,attestation:att,count_is_free:true
}),REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:'sk-fixture_not_a_provider_key'};
const origin='https://consent-fixture.example';

test('Actual signed-in Chat records exact separate consent and withdraws even after cap binding',async()=>{
 // Fresh localhost PostgreSQL; starter relations stand in for already installed
 // foundation. Execute the real trial and intake migrations and consent SQL.
 sql("DO $$ BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END $$;"
 +"DO $$ BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END $$;"
 +"DO $$ BEGIN CREATE ROLE service_role; EXCEPTION WHEN duplicate_object THEN NULL; END $$;"
 +"CREATE SCHEMA reality_internal;"
 +"CREATE TABLE reality_internal.owner_routine_delegations_v1(owner_id uuid,scope text,enabled boolean,activated_at timestamptz,expires_at timestamptz);"
 +"CREATE TABLE reality_internal.external_business_observation_outbox_v1(event_id uuid PRIMARY KEY,owner_id uuid,source_ref text,evidence_receipt_sha256 text);"
 +"CREATE TABLE reality_internal.external_observation_source_scope_v1(event_id uuid PRIMARY KEY,owner_id uuid,source_ref text,scope_id uuid,scope_revision text,grant_activated_at timestamptz,revoked_at timestamptz);");
 file('sql/reality-isolate-ppf-openai-trial-v1.sql');
 file('sql/reality-isolate-github-discovery-intake-v1.sql');
 file('sql/reality-isolate-github-trial-owner-consent-v1.sql');
 const originalFetch=globalThis.fetch,old=new Map([...Object.keys(env),...Object.keys(configured)].map(k=>[k,process.env[k]]));
 Object.assign(process.env,env);
 let routerCalls=0;
 globalThis.fetch=async(u,o)=>{
  routerCalls++;
  if(u===url+'/auth/v1/user'){
   const token=o.headers.authorization.split(' ')[1],raw=JSON.parse(Buffer.from(token.split('.')[1],'base64url').toString());
   return Response.json({id:raw.sub});
  }
  assert.equal(u,url+'/rest/v1/rpc/reality_isolate_github_trial_owner_consent_v1');
  const args=JSON.parse(o.body);
  return Response.json(JSON.parse(sql('SET ROLE service_role; SELECT public.reality_isolate_github_trial_owner_consent_v1('+
   [args.p_owner,args.p_deployment,args.p_session_sha256,args.p_action,args.p_fingerprint].map(lit).join(',')+')')||'null'));
 };
 const cookie=async (subject,sessionId)=>{
  const r=responder(),token='header.'+Buffer.from(JSON.stringify({sub:subject,session_id:sessionId})).toString('base64url')+'.fixture';
  await establishVerifiedPasskeySession(r,{access_token:token,refresh_token:'fixture-only-refresh',expires_in:3600});
  return r.headers['Set-Cookie'].split(';')[0];
 };
 const req=async (cookieValue,{action,scope,host=origin,method=action?'POST':'GET',extra={}}={})=>{
  const res=responder();
  await chat({method,headers:{...(cookieValue?{cookie:cookieValue}:{}),'content-type':'application/json',
   host:'consent-fixture.example',origin:host,'x-forwarded-proto':'https','x-forwarded-host':'consent-fixture.example'},
   query:{[action?'github_trial_consent':'github_trial_review']:requestKind,...extra},
   ...(action?{body:{action,scope_fingerprint:scope}}:{})},res);
  return res;
 };
 try{
  const own=await cookie(owner,id(8)),another=await cookie(owner,id(9)),foreign=await cookie(id(7),id(8));
  assert.equal((await req(null)).code,401);
  assert.equal((await req(own)).code,404);
  assert.equal(sql('SELECT count(*) FROM '+table),'0');
  assert.equal(sql('SELECT count(*) FROM '+meter),'0');
  assert.equal(sql("SELECT has_function_privilege('authenticated','public.reality_isolate_github_trial_owner_consent_v1(uuid,text,text,text,text)','EXECUTE')"),'f');
  assert.equal(sql("SELECT has_table_privilege('service_role',"+lit(table)+",'INSERT,UPDATE')"),'f');
  const preapproved='INSERT INTO '+table+'(trial_id,owner_id,deployment_id,review_from,expires_at,approved_at,approved_session_sha256,approval_receipt_sha256) VALUES ('+
   [trial,owner,depl].map(lit).join(',')+",clock_timestamp()-interval '1 second',clock_timestamp()+interval '20 minutes',clock_timestamp(),"+
   [h('untrusted-session'),h('untrusted-receipt')].map(lit).join(',')+')';
  assert.match(psql('-c',preapproved).stderr,/new review must be dormant/);
  sql('INSERT INTO '+table+'(trial_id,owner_id,deployment_id,review_from,expires_at) VALUES ('+
    [trial,owner,depl].map(lit).join(',')+",clock_timestamp()-interval '1 second',clock_timestamp()+interval '20 minutes')");
  const bind='INSERT INTO '+meter+'(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at) SELECT '+
    'trial_id,owner_id,deployment_id,'+lit(h(att))+',coalesce(approved_at,clock_timestamp()),expires_at FROM '+table;
  assert.match(psql('-c',bind).stderr,/Exact active GitHub trial owner consent required/);
  const reviewed=(await req(own)).body.github_trial_review;
  assert.equal(reviewed.state,'PENDING');
  assert.equal(reviewed.provider_called,false);
  assert.equal((await req(foreign)).code,404);
  assert.equal((await req(another,{action:'approve',scope:reviewed.scope_fingerprint})).code,404);
  assert.equal((await req(own,{action:'approve',scope:reviewed.scope_fingerprint,host:'https://foreign.example'})).code,403);
  assert.equal((await req(own,{action:'approve',scope:reviewed.scope_fingerprint,extra:{send:'1'}})).code,404);
  const first=await req(own,{action:'approve',scope:reviewed.scope_fingerprint});
  assert.equal(first.code,200);
  assert.equal(first.body.github_trial_review.state,'APPROVED');
  assert.equal(first.body.github_trial_review.trial_started,false);
  const receipt=first.body.github_trial_review.approval_receipt;
  assert.match(receipt,/^sha256:[a-f0-9]{64}$/);
  assert.equal((await req(own,{action:'approve',scope:reviewed.scope_fingerprint})).body.github_trial_review.approval_receipt,receipt);
  assert.equal(sql('SELECT count(*) FROM '+intents),'0');
  assert.equal(sql('SELECT count(*) FROM '+meter),'0');
  assert.match(psql('-c','UPDATE '+table+" SET expires_at=expires_at+interval '2 minutes'").stderr,/Exact staged review/);
  sql(bind);
  Object.assign(process.env,configured);
  sql('INSERT INTO '+intents+'(capture_id,trial_id,owner_id,scope_id,scope_revision,repository_id,delegation_activated_at,allowed_from,expires_at) VALUES('+
   [id(33),trial,owner,id(34),h('scope'),'1388852445'].map(lit).join(',')+
   ",clock_timestamp(),clock_timestamp(),clock_timestamp()+interval '5 minutes')");
  const res=await req(another);assert.equal(res.code,200);
  const revoked=await req(another,{action:'revoke',scope:res.body.github_trial_review.scope_fingerprint});
  assert.equal(revoked.code,200);assert.equal(revoked.body.github_trial_review.state,'REVOKED');
  assert.equal(sql('SELECT (revoked_at IS NOT NULL) FROM '+meter),'t');
  assert.equal(sql('SELECT (revoked_at IS NOT NULL) FROM '+intents),'t');
  assert.equal(sql('SELECT approval_receipt_sha256 FROM '+table),receipt);
  assert.equal((await req(own,{action:'approve',scope:reviewed.scope_fingerprint})).code,404);
  assert.match(psql('-c','UPDATE '+meter+' SET revoked_at=NULL').stderr,/Existing trial authority is immutable/);
  const cap='public.reality_isolate_reserve_ppf_openai_trial_v1('+
    [att,trial,owner,depl,'chat',null,h('request')].map(lit).join(',')+',NULL,400)';
  assert.equal(sql('SET ROLE service_role; SELECT '+cap),'');
  assert.ok(routerCalls>0);
 }finally{
  globalThis.fetch=originalFetch;
  for(const [k,value]of old){if(value===undefined)delete process.env[k];else process.env[k]=value;}
 }
});
