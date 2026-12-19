import {execFileSync} from 'node:child_process';
import {readHistoricalPpfLedgerEvidence,fenceHistoricalPpfAcceptance} from '../src/reality-isolated-ppf-historical-source-v1.js';
import {bindGitHubActionsTestOutcome} from '../src/reality-github-actions-test-outcome-v1.js';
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
const native=process.env.PPF_HISTORICAL_NATIVE_FIXTURE==='1';
const literal=x=>x==null?'NULL':"'"+String(x).replaceAll("'","''")+"'";
const dbnames={isolate:'reality_ppf_history_isolate_integration',benchmark:'reality_ppf_history_benchmark_integration'};
function pg(which,sql){
 assert.equal(process.env.PGHOST,'127.0.0.1');
 assert.ok(Object.hasOwn(dbnames,which));
 return execFileSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1','-d',dbnames[which]],{
  env:process.env,input:sql,encoding:'utf8',timeout:7000
 }).trim();
}
function bootstrapNative({manifest,scope,owner,time,sourceRef}){
 const l=manifest.ledger,d=manifest.preview_deployment_id,s=manifest.preview_revision;
 const f=scope.ledger_scope.scope_fingerprint,h=scope.outcome_scope.scope_fingerprint;
 const isolated=readFileSync(new URL('./reality-ppf-historical-isolate-source-v1.pg.sql',import.meta.url),'utf8');
 const canon=readFileSync(new URL('./reality-ppf-historical-benchmark-source-v1.pg.sql',import.meta.url),'utf8');
 pg('isolate',isolated.slice(0,isolated.indexOf('CREATE FUNCTION public.fixture_owner'))+`
  INSERT INTO reality_internal.isolate_ppf_historical_source_scope_v1
  (scope_fingerprint,review_fingerprint,owner_id,qualification_deployment_id,qualification_revision,
   source_kind,verifier_target,verifier_receipt,verifier_allowance,verifier_source_ref,expires_at) VALUES
   (${[f,scope.scope_fingerprint,owner,d,s,'ledger',null,null,null,null,time(300000)].map(literal).join(',')}),
   (${[h,scope.scope_fingerprint,owner,d,s,'acceptance',owner,hash('b'),'c0000000-0000-4000-8000-000000000001',sourceRef,time(300000)].map(literal).join(',')});
 `);
 const precedence='d0000000-0000-4000-8000-000000000005';
 pg('benchmark',canon.slice(0,canon.indexOf('CREATE FUNCTION public.fixture_owner'))+`
  INSERT INTO reality_internal.riley_unattended_repair_originals_v1 VALUES
    (${[precedence,owner,l.original_work_id,114,l.source_ref,l.source_proof_sha256,l.obligation_recorded_at,'NOT_VISIBLE'].map(literal).join(',')});
  INSERT INTO reality_internal.governed_original_install_reviews_v1 VALUES
    (${[l.original_work_id,l.source_review_attempt_id,owner,precedence,l.source_ref,l.source_proof_sha256,l.source_review_recorded_at,'NOT_VISIBLE'].map(literal).join(',')});
  INSERT INTO reality_internal.ppf_historical_ledger_pin_v1 VALUES
    (${[f,owner,precedence,l.original_work_id,l.source_review_attempt_id,l.source_ref,l.source_proof_sha256,
      l.obligation_recorded_at,l.source_review_recorded_at,manifest.outcome.earliest_outcome_at,d,s,time(300000),null].map(literal).join(',')});
 `);
}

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
   source_proof_sha256:hash('a'),source_ref:'https://github.com/maloney2323/Reality/issues/114',
   obligation_recorded_at:time(-360000),source_review_recorded_at:time(-300000),
   settlement_payload:'never return',benchmark_admin_key:'never return'},
  outcome:{source_system:'github-actions',repository:'maloney2323/Reality',run_id:'12345678901',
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
  REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_ACCESS:'',
  REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:'',
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:isolatedProject,
  REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:isolatedProject,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:'https://'+isolatedProject+'.supabase.co',
  REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-isolate-secret-never-use-for-benchmark',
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
   job_id:manifest.outcome.job_id,revision:manifest.outcome.revision,scope_fingerprint:scope.outcome_scope.scope_fingerprint});
  assert.equal(scope.ledger_scope.source_review_attempt_id,manifest.ledger.source_review_attempt_id);
  assert.equal(scope.ledger_scope.may_read_settlement_as_original,false);
  assert.equal(scope.ledger_scope.may_replay_original,false);
  assert.doesNotMatch(JSON.stringify(scope),/never return|never read|temporary-fixture-secret/);
  const fp=scope.ledger_scope.scope_fingerprint;
  const inspection=await request('POST',action,{action:'inspect',source_kind:'ledger',scope_fingerprint:fp});
  assert.equal(inspection.statusCode,200);
  held(inspection.body.handoff);
  for(const verb of ['approve','revoke']){
   const blocked=await request('POST',action,{action:verb,source_kind:'ledger',scope_fingerprint:fp});
   assert.equal(blocked.statusCode,409);
   held(blocked.body.handoff);
  }
  assert.equal((await request('POST',action,{action:'approve',source_kind:'ledger',scope_fingerprint:hash('e')})).statusCode,404);
  assert.equal((await request('POST',action,{action:'approve',source_kind:'ledger',scope_fingerprint:fp,job_id:'54'})).statusCode,404);
  assert.equal((await request('GET',{...query,job_id:'54'})).statusCode,404);
  assert.equal((await request('POST',action,{action:'approve',source_kind:'ledger',scope_fingerprint:fp},{origin:'https://elsewhere.example'})).statusCode,403);
  assert.equal((await request('GET',query,null,{cookie:''})).statusCode,401);
  verifiedOwner=other;
  assert.equal((await request('GET',query)).statusCode,404);
  verifiedOwner=owner;
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW=JSON.stringify({...manifest,review_expires_at:time(-1)});
  assert.equal((await request('GET',query)).statusCode,404);
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW=JSON.stringify({...manifest,ledger:{...manifest.ledger,source_review_recorded_at:time(-200000)}});
  assert.equal((await request('GET',query)).statusCode,404);
  assert.ok(calls.every(([url])=>url===authUrl+'user'||url===authUrl+'token?grant_type=password'));
  // Only the isolated staged read scopes and specific private source broker may be used.
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_REVIEW=JSON.stringify(manifest);
  const ghscope=scope.outcome_scope.scope_fingerprint;
  const brokerUrl='https://hvkfreoagbrphwghjajw.supabase.co/functions/v1/reality-signed-maintenance-repair-source-broker-v1';
  const sourceRef=['provider:github-actions',manifest.outcome.repository,manifest.outcome.run_id,
   '1',manifest.outcome.job_id,manifest.outcome.revision].join(':');
  const install={qualification_deployment_id:manifest.preview_deployment_id,qualification_revision:revision};
  const transport={broker_url:brokerUrl,scope_fingerprint:fp,platform_invocation_key:'sb_publishable_fixturebounded',
   transport_key:'b'.repeat(64),callback_key:'c'.repeat(64)};
  process.env.REALITY_ISOLATE_PPF_HISTORICAL_SOURCE_ACCESS=JSON.stringify({...install,
   ledger:transport,acceptance:{existing_independent_verifier_only:true,scope_fingerprint:ghscope}});
  process.env.REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER=JSON.stringify({owner,source_ref:sourceRef,
   historical_ppf_acceptance:true,source_system:'github-actions',attestation:'f'.repeat(64),
   receipt:hash('b'),access_token:'fixture-gh-scope',github_expected_conclusion:'success',
   allowance:'c0000000-0000-4000-8000-000000000001',target:owner,expires_at:time(3600000)});
  const authFetch=globalThis.fetch, current={ledger:'AVAILABLE',acceptance:'AVAILABLE'};
  const grants={ledger:'c0000000-0000-4000-8000-000000000003',acceptance:'c0000000-0000-4000-8000-000000000004'};
  let brokerReads=0,githubReads=0,revokedDuringRead=false;
  const savedDeno=globalThis.Deno;
  let sourceBroker;

  if(native)bootstrapNative({manifest,scope,owner,time,sourceRef});
  const brokerPin={...install,owner_id:owner,isolate_host:'isolate-fixture.vercel.app',
   scope_fingerprint:fp,review_fingerprint:scope.scope_fingerprint,expires_at:time(300000),
   transport_key:transport.transport_key,callback_key:transport.callback_key};
  const sourceAdmin='fixture-benchmark-only-source-service-key';
  try{
   globalThis.Deno={
    env:{get:key=>({SUPABASE_URL:'https://hvkfreoagbrphwghjajw.supabase.co',
     SUPABASE_SERVICE_ROLE_KEY:sourceAdmin,
     REALITY_BENCHMARK_PPF_HISTORICAL_SOURCE_SCOPE:JSON.stringify(brokerPin)})[key]},
    serve:callback=>{sourceBroker=callback;}
   };
   await import('../supabase/functions/reality-signed-maintenance-repair-source-broker-v1/index.ts');
  }finally{if(savedDeno===undefined)delete globalThis.Deno;else globalThis.Deno=savedDeno;}
  assert.equal(typeof sourceBroker,'function');
  const ack=x=>new Response(JSON.stringify(x),{status:200});
  globalThis.fetch=async(url,opts)=>{
   const route=String(url);
   if(route.startsWith(authUrl))return authFetch(url,opts);
   if(route===brokerUrl){
    assert.equal(opts.headers.apikey,transport.platform_invocation_key);
    assert.equal(opts.method,'POST');
    assert.doesNotMatch(JSON.stringify(opts.headers),/fixture-benchmark-only-source-service-key/);
    // The service credential is available only inside the simulated Edge
    // runtime, never in a request issued by the isolate adapter.
    globalThis.Deno={env:{get:key=>({SUPABASE_URL:'https://hvkfreoagbrphwghjajw.supabase.co',
     SUPABASE_SERVICE_ROLE_KEY:sourceAdmin,REALITY_BENCHMARK_PPF_HISTORICAL_SOURCE_SCOPE:JSON.stringify(brokerPin)})[key]}};
    try{
     return await sourceBroker(new Request(route,{method:'POST',
      headers:{...opts.headers,'content-length':String(opts.body.length)},body:opts.body}));
    }finally{if(savedDeno===undefined)delete globalThis.Deno;else globalThis.Deno=savedDeno;}
   }
   if(route==='https://'+brokerPin.isolate_host+'/api/reality/personal-chat?ppf_historical_grant_check=1'){
    assert.equal(opts.method,'POST');
    const x=await request('POST',{ppf_historical_grant_check:'1'},JSON.parse(opts.body),
     {authorization:opts.headers.authorization,cookie:''});
    return new Response(JSON.stringify(x.body),{status:x.statusCode});
   }
   if(route==='https://hvkfreoagbrphwghjajw.supabase.co/rest/v1/rpc/reality_read_exact_ppf_historical_ledger_v1'){
    assert.equal(opts.headers.apikey,sourceAdmin);
    const q=JSON.parse(opts.body);
    assert.deepEqual(q,{p_owner:owner,p_scope:fp,p_deployment:manifest.preview_deployment_id,p_revision:revision});
    brokerReads++;
    if(revokedDuringRead){
     current.ledger='REVOKED';
     if(native)pg('isolate',"UPDATE reality_internal.isolate_ppf_historical_source_choice_v1 SET revoked_at=clock_timestamp() WHERE scope_fingerprint="+literal(fp)+';');
    }
    if(native)return ack(JSON.parse(pg('benchmark','SET ROLE service_role; SELECT public.reality_read_exact_ppf_historical_ledger_v1('+[q.p_owner,q.p_scope,q.p_deployment,q.p_revision].map(literal).join(',')+');')||'null'));
    const {original_work_id,source_review_attempt_id,source_ref,source_proof_sha256,obligation_recorded_at,source_review_recorded_at}=manifest.ledger;
    return ack({status:'EXACT_HISTORICAL_PPF_LEDGER_READ',...install,scope_fingerprint:fp,
     read_only:true,original_reopened:false,settlement_verified:false,production_changed:false,
     evidence_receipt_sha256:hash('d'),evidence:{owner_id:owner,original_work_id,source_review_attempt_id,
      source_ref,source_proof_sha256,obligation_recorded_at,source_review_recorded_at}});
   }
   assert.equal(route,'https://'+isolatedProject+'.supabase.co/rest/v1/rpc/reality_isolate_ppf_historical_source_grant_v1');
   const q=JSON.parse(opts.body),kind=q.p_kind,fingerprints={ledger:fp,acceptance:ghscope};
   assert.equal(q.p_owner,owner);assert.equal(q.p_scope,fingerprints[kind]);assert.equal(q.p_review,scope.scope_fingerprint);
   assert.equal(q.p_deployment,manifest.preview_deployment_id);assert.equal(q.p_revision,revision);
   if(native)return ack(JSON.parse(pg('isolate','SET ROLE service_role; SELECT public.reality_isolate_ppf_historical_source_grant_v1('+[q.p_owner,q.p_review,q.p_scope,q.p_deployment,q.p_revision,q.p_kind,q.p_action].map(literal).join(',')+');')||'null'));
   if(q.p_action==='approve'&&current[kind]==='AVAILABLE')current[kind]='CURRENT';
   if(q.p_action==='revoke')current[kind]='REVOKED';
   return ack({status:current[kind],owner_id:owner,scope_fingerprint:q.p_scope,
    review_fingerprint:q.p_review,source_kind:kind,...install,
    grant_id:current[kind]==='CURRENT'?grants[kind]:null,expires_at:time(300000),read_only:true,
    performed_source_read:false,execution_authorized:false,installation_authorized:false,
    original_reopened:false,production_changed:false});
  };
  const make=kind=>({action:'approve',source_kind:kind,scope_fingerprint:kind==='ledger'?fp:ghscope});
  assert.equal((await request('POST',action,make('ledger'))).body.handoff.status,'CURRENT');
  assert.equal(brokerReads,0);assert.equal(githubReads,0);
  const initial=await readHistoricalPpfLedgerEvidence({ownerId:owner,scopeFingerprint:fp});
  assert.equal(initial.status,'EXACT_HISTORICAL_PPF_LEDGER_READ');
  assert.match(initial.evidence_receipt_sha256,/^sha256:[a-f0-9]{64}$/);
  if(!native)assert.equal(initial.evidence_receipt_sha256,hash('d'));
  assert.equal(initial.settlement_verified,false);
  assert.equal(initial.causal_judgment,'NOT_ESTABLISHED');
  assert.equal(initial.eligible_learning,false);
  assert.doesNotMatch(JSON.stringify(initial),/github-actions|conclusion|outcome_check|settlement_payload|prewritten|NOT_VISIBLE/);
  assert.equal((await readHistoricalPpfLedgerEvidence({ownerId:other,scopeFingerprint:fp})).status,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
  assert.equal((await readHistoricalPpfLedgerEvidence({ownerId:owner,scopeFingerprint:ghscope})).status,'HISTORICAL_LEDGER_EXACT_SCOPE_REQUIRED');
  assert.equal(brokerReads,1);
  const pin=manifest.outcome,runUrl='https://api.github.com/repos/'+pin.repository+'/actions/runs/'+pin.run_id;
  let providerChanges={};
  const fetchGit=async(url,opts)=>{
   githubReads++;
   assert.equal(url,'https://api.github.com/repos/'+pin.repository+'/actions/jobs/'+pin.job_id);
   assert.equal(opts.method,'GET');
   return ack({id:Number(pin.job_id),run_id:Number(pin.run_id),run_url:runUrl,run_attempt:1,
    head_sha:pin.revision,name:'independent-original-acceptance',status:'completed',conclusion:'success',
    started_at:time(-300000),completed_at:time(-240000),...providerChanges});
  };
  const exact=bindGitHubActionsTestOutcome({sourceRef,expectedConclusion:'success',accessToken:'fixture-gh-scope',
   historicalExact:true,fetchImpl:fetchGit,now:Date.now,json:r=>r.json()});
  const verifier=fenceHistoricalPpfAcceptance({ownerId:owner,sourceRef,providerRead:exact});
  const outcomeRequest={owner_id:owner,source_ref:sourceRef,source_system:'github-actions'};
  assert.equal(await verifier(outcomeRequest),null);
  assert.equal(githubReads,0);
  assert.equal((await request('POST',action,make('acceptance'))).body.handoff.status,'CURRENT');
  assert.equal((await verifier(outcomeRequest)).outcome_check,'MATCH');
  for(const mismatch of [{run_attempt:2},{run_attempt:undefined},{run_id:3},{run_url:runUrl.replace('/Reality/','/Other/')},{head_sha:'f'.repeat(40)},{id:45}]){
   providerChanges=mismatch;assert.equal(await verifier(outcomeRequest),null);
  }
  providerChanges={};revokedDuringRead=true;
  assert.equal((await readHistoricalPpfLedgerEvidence({ownerId:owner,scopeFingerprint:fp})).status,'HISTORICAL_LEDGER_PROJECTION_UNVERIFIED');
  assert.equal((await request('POST',action,{...make('acceptance'),action:'revoke'})).body.handoff.status,'REVOKED');
  assert.equal(await verifier(outcomeRequest),null);
  assert.equal((await request('POST',action,make('acceptance'))).body.handoff.status,'REVOKED');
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
 assert.match(branch,/approve.hidden=handoff\?\.owner_approval_ready!==true/);
 assert.match(branch,/scope_fingerprint:facet\.scope_fingerprint/);
 assert.match(branch,/revoke.hidden=!current/);
});
