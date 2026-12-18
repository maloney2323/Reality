import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {probeOneSignedInternalBusinessProviderSource,observeQualifiedInternalBusinessSource} from
 '../src/reality-signed-internal-business-source-readback-v1.js';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const sql=read('../supabase/migrations/20261121234000_signed_internal_repo_business_source_probe_v1.sql');
const worker=read('../api/reality/governed-employee-shift-worker.js');
const universe=read('../src/reality-universe-interface-v1.js');
const ui=read('../reality-chat-continuous-qualification-v1.js');
const api=read('../api/reality/personal-internal-business-provider-proof.js');
const boundary=read('../src/reality-governed-shift-boundary-v1.js');
const broker=read('../supabase/functions/reality-signed-internal-repo-business-source-v1/index.ts');
const ownerId='85eeae0b-2988-43c4-b20c-590fb51da70d';
const workerRun='aae83122-d88e-4e8b-adfe-e1b527cf8fd0';
const hash='sha256:'+'b'.repeat(64);
const ref='https://github.com/example-company/existing-repo/issues/73';
const continuity='reality:qualification:'+'c'.repeat(64);
const env={
 VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'isolated-example',
 VERCEL_GIT_REPO_OWNER:'example-company',VERCEL_GIT_REPO_SLUG:'existing-repo',
 REALITY_GITHUB_TOKEN:'a'.repeat(40)
};
const db={strictSecrets:true,secretKey:'opaque-key',project:'isolated-example'};
const input=()=>({status:'SIGNED_OWNER_INTERNAL_PROVIDER_SOURCE_SELECTED',
 owner_id:ownerId,intake_family:'EMPLOYEE_SCHEDULE',
 intake_key:'source-key-73',source_ref:ref,continuity_ref:continuity,
 worker_run_id:workerRun,provider_recheck_required:true,
 customer_connection_verified:false,original_job_admitted:false,
 model_execution_authorized:false,owner_approval_granted:false,
 new_shift_started:false,installation_authorized:false,production_changed:false});
const evidence=()=>({
 source_ref:ref,source_title:'Verified current source',
 provider_proof_sha256:hash,provider_updated_at:'2026-11-21T17:00:00.000Z',
 checked_at:'2026-11-21T19:00:00.000Z',current_state:'open'
});
const recorded=()=>({
 status:'SIGNED_INTERNAL_BUSINESS_SOURCE_DOUBLE_PROVIDER_READBACK_RECORDED',
 owner_id:ownerId,source_ref:ref,continuity_ref:continuity,
 provider_proof_sha256:hash,internal_source_provider_readback_verified:true,
 customer_connection_verified:false,original_job_admitted:false,
 model_execution_authorized:false,owner_approval_granted:false,
 new_shift_started:false,installation_authorized:false,production_changed:false
});

test('signed worker reuses existing provider and records a real double observation, never a business job',async()=>{
 const calls=[],providerReads=[];
 const response=await probeOneSignedInternalBusinessProviderSource({
  db,env,workerRunId:workerRun,
  call:async(_db,name,args)=>{
   calls.push({name,args});
   if(name==='reality_read_next_signed_internal_repo_business_source_v1')
    return input();
   if(name==='reality_record_signed_internal_repo_provider_proof_v1')
    return recorded();
   assert.fail('unexpected rpc');
  },
  readSource:async(url,options)=>{
   providerReads.push({url,options});
   return evidence();
  }
 });
 assert.equal(response.status,'SIGNED_INTERNAL_BUSINESS_SOURCE_DOUBLE_PROVIDER_READBACK_RECORDED');
 assert.equal(response.internal_company_provider_source_verified,true);
 assert.equal(response.customer_source_connection_verified,false);
 assert.equal(response.original_job_admitted,false);
 assert.equal(response.model_execution_authorized,false);
 assert.equal(response.new_shift_started,false);
 assert.equal(providerReads.length,2);
 assert.equal(providerReads[0].url,ref);
 assert.equal(providerReads[1].url,ref);
 assert.equal(providerReads[0].options.token,env.REALITY_GITHUB_TOKEN);
 assert.equal(calls.length,2);
 assert.equal(calls[0].args.p_worker_run_id,workerRun);
 assert.equal(calls[0].args.p_repo_full_name,'example-company/existing-repo');
 assert.equal(calls[1].args.p_first_sha256,hash);
 assert.equal(calls[1].args.p_second_sha256,hash);
 assert.equal(calls[1].args.p_source_ref,ref);
});
test('an unstable second read or a provider failure never persists a source proof',async()=>{
 for(const fault of ['changed','unavailable']){
  const calls=[];
  let count=0;
  const response=await probeOneSignedInternalBusinessProviderSource({
   db,env,workerRunId:workerRun,
   call:async(_db,name)=>{
    calls.push(name);
    if(name==='reality_read_next_signed_internal_repo_business_source_v1')
     return input();
    assert.fail('must not persist provider mismatch');
   },
   readSource:async()=>{
    count++;
    if(fault==='unavailable')throw Error('provider unavailable');
    return count===2?{...evidence(),provider_proof_sha256:'sha256:'+'a'.repeat(64)}:evidence();
   }
  });
  assert.equal(response.internal_company_provider_source_verified,false);
  assert.equal(response.model_execution_authorized,false);
  assert.equal(calls.length,1);
 }
});
test('without a Vercel GitHub token reuse only the existing service-authenticated isolated Supabase broker',async()=>{
 const urls=[];
 const receipt={status:'SIGNED_INTERNAL_BUSINESS_SOURCE_DOUBLE_PROVIDER_READBACK_RECORDED',
  source_ref:ref,continuity_ref:continuity,provider_proof_sha256:hash,
  internal_source_provider_readback_verified:true,
  customer_source_connection_verified:false,business_original_admitted:false,
  original_customer_job_completed:false,owner_approval_granted:false,
  model_execution_authorized:false,new_shift_started:false,
  installation_authorized:false,production_changed:false};
 const r=await probeOneSignedInternalBusinessProviderSource({
  db:{...db,url:'https://isolated-example.supabase.co'},workerRunId:workerRun,
  env:{...env,REALITY_GITHUB_TOKEN:''},
  fetchImpl:async (url,options)=>{
   urls.push({url,options});
   return {ok:true,json:async()=>receipt};
  },
  call:async()=>assert.fail('the broker alone selects the owner source'),
  readSource:async()=>assert.fail('no anonymous public GitHub GET from Vercel')
 });
 assert.equal(r.internal_company_provider_source_verified,true);
 assert.equal(r.customer_source_connection_verified,false);
 assert.equal(urls.length,1);
 assert.equal(urls[0].url,'https://isolated-example.supabase.co/functions/v1/reality-signed-internal-repo-business-source-v1');
 assert.equal(urls[0].options.headers.apikey,db.secretKey);
 assert.equal(urls[0].options.headers.authorization,'Bearer '+db.secretKey);
 assert.equal(JSON.parse(urls[0].options.body).worker_run_id,workerRun);
});
test('broker failure never downgrades to anonymous public GitHub access',async()=>{
 const r=await probeOneSignedInternalBusinessProviderSource({
  db:{...db,url:'https://isolated-example.supabase.co'},
  workerRunId:workerRun,env:{...env,REALITY_GITHUB_TOKEN:''},
  fetchImpl:async()=>({ok:false,json:async()=>({status:'SERVICE_AUTH_REJECTED'})}),
  call:async()=>assert.fail('broker response is not independently signed source evidence'),
  readSource:async()=>assert.fail('no fallback anonymous GitHub GET allowed')
 });
 assert.equal(r.status,'SIGNED_INTERNAL_SOURCE_EXISTING_BROKER_PROOF_UNAVAILABLE');
 assert.equal(r.internal_company_provider_source_verified,false);
 assert.equal(r.model_execution_authorized,false);
});
test('live source and permission must originate from same signed worker and owner Continuity',()=>{
 for(const v of [
  "w.status='STARTED'","i.intake_family='EMPLOYEE_SCHEDULE'",
  "g.scope='EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1'",
  'owner_continuity_qualification_routes_v1',
  'owner_continuous_qualification_inbox_v1',
  'owner_internal_repo_provider_evidence_v1',
  'p_first_sha256 is distinct from p_second_sha256',
  'SIGNED_INTERNAL_PROVIDER_RECEIPT_READBACK_FAILED',
  "'customer_connection_verified',false",
  "'original_job_admitted',false",
  "'new_shift_started',false",
  "'model_execution_authorized',false"
 ])assert.ok(sql.includes(v),v);
 assert.match(sql,/revoke all on function public\.reality_record_signed_internal_repo_provider_proof_v1/);
 assert.match(sql,/revoke all on function public\.reality_read_next_signed_internal_repo_business_source_v1/);
 assert.match(sql,/revoke all on function public\.reality_read_owner_internal_repo_provider_proofs_v1/);
 assert.doesNotMatch(sql,/INSERT INTO reality_internal\.governed_employee_original_claims_v1/i);
 assert.doesNotMatch(sql,/INSERT INTO public\.universe_events/i);
});
test('single signed worker calls installed source reader, Reality Chat displays verified internal provider not a customer connection',()=>{
 assert.match(worker,/Universe\.stageClaimedOriginalLineage\(\{/);
 const lineage=universe.slice(universe.indexOf('async function stageClaimedOriginalLineage('),universe.indexOf('async function stageClaimedOriginalLineage(')+5000);
 assert.match(lineage,/observeQualifiedInternalBusinessSource\(\{db,gate,lineage,workerRunId:runId/);
 assert.doesNotMatch(worker,/runClaimedInternalBusinessSourceObservation|observeQualifiedInternalBusinessSource/);
 assert.match(broker,/b\.expected_owner_id&&scope\.owner_id!==b\.expected_owner_id/);
 assert.match(sql,/r\.last_checked_at>v_now-interval '15 minutes'/);
 for(const name of ['read_next_signed_internal_repo_business_source_v1',
  'record_signed_internal_repo_provider_proof_v1',
  'read_owner_internal_repo_provider_proofs_v1'])assert.ok(boundary.includes(name),name);
 assert.match(api,/authenticatedChatSession\(req,res\)/);
 assert.match(api,/r\.customer_source_connection_verified!==false/);
 assert.match(ui,/Internal company source · live provider proof/);
 assert.match(ui,/loadInternalCompanySourceProviderProof\(\)/);
 assert.match(ui,/No customer connection or executable original granted/);
});

test('existing isolated provider broker never returns secret or expands business/execution authority',()=>{
 for(const part of [
  "REALITY_GITHUB_BROKER_TOKEN","SUPABASE_SERVICE_ROLE_KEY",
  "SIGNED_OWNER_INTERNAL_PROVIDER_SOURCE_SELECTED",
  "reality_read_next_signed_internal_repo_business_source_v1",
  "reality_record_signed_internal_repo_provider_proof_v1",
  "SIGNED_INTERNAL_BUSINESS_SOURCE_DOUBLE_PROVIDER_READBACK_RECORDED",
  "INTERNAL_BUSINESS_SOURCE_PROVIDER_EPOCH_CHANGED_NO_RECEIPT",
  "customer_source_connection_verified:false",
  "model_execution_authorized:false",
  "business_original_admitted:false",
  "owner_approval_granted:false","new_shift_started:false",
  "production_changed:false"
 ])assert.ok(broker.includes(part),part);
 assert.match(broker,/const incomingKey=req\.headers\.get\('apikey'\)\|\|''/);
 assert.match(broker,/p_repo_full_name:b\.repository_full_name},incomingKey/);
 assert.match(broker,/current_user='service_role'/);
 assert.match(broker,/!same\(req\.headers\.get\('authorization'\)\|\|'','Bearer '\+incomingKey\)/);
 assert.match(broker,/method:'GET'/);
 assert.match(broker,/first\.provider_proof_sha256!==second\.provider_proof_sha256/);
 assert.doesNotMatch(broker,/github\.com\/maloney2323\/Reality\/(?:issues|pull)\/[0-9]+/);
 assert.doesNotMatch(broker,/method:'PATCH'|method:'PUT'|method:'DELETE'/);
});

test('the exact source-lineage lane alone can observe its owner and source',async()=>{
 const gate={status:'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE',read_only:true,owner_id:ownerId,
  source_ref:ref,original_work_id:'work:'+'a'.repeat(32),continuity_root_id:workerRun,
  execution_authorized:false,installation_authorized:false,original_job_completed:false};
 const lineage={source_reconciled:true,source_ref:ref,original_work_id:gate.original_work_id,continuity_root_id:workerRun,
  original_claim_admitted:false,installation_authorized:false,original_job_completed:false,production_changed:false};
 const configuration={...env,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI'};
 let calls=0;
 const args={db,gate,lineage,workerRunId:workerRun,env:configuration,probe:async input=>{
  calls++;assert.equal(input.expectedOwnerId,ownerId);assert.equal(input.expectedSourceRef,ref);
  assert.equal(input.workerRunId,workerRun);
  return {status:'NO_DUE_SIGNED_INTERNAL_PROVIDER_BUSINESS_SOURCE'};
 }};
 for(const delta of [{gate:{...gate,read_only:false}},{lineage:{...lineage,source_ref:ref+'2'}},
  {lineage:{...lineage,source_reconciled:false}},{env:{...configuration,REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'VERIFY_EXISTING_APPROVED_CHILD_REVIEW_CLAIM'}}]){
  assert.equal((await observeQualifiedInternalBusinessSource({...args,...delta})).status,'SIGNED_INTERNAL_SOURCE_OBSERVATION_SCOPE_UNVERIFIED');
 }
 assert.equal(calls,0);
 assert.equal((await observeQualifiedInternalBusinessSource(args)).status,'NO_DUE_SIGNED_INTERNAL_PROVIDER_BUSINESS_SOURCE');
 assert.equal(calls,1);
});
test('another source for the same owner does not reach the provider',async()=>{
 let reads=0;
 await assert.rejects(probeOneSignedInternalBusinessProviderSource({db,env,workerRunId:workerRun,
  expectedOwnerId:ownerId,expectedSourceRef:ref,call:async()=>({...input(),source_ref:ref+'2'}),
  readSource:async()=>{reads++;return evidence();}}),/SIGNED_INTERNAL_SOURCE_SCOPE_UNVERIFIED/);
 assert.equal(reads,0);
});
test('a different owner from the database never reaches the provider in the scoped worker path',async()=>{
 let reads=0,calls=0;
 await assert.rejects(probeOneSignedInternalBusinessProviderSource({db,env,workerRunId:workerRun,expectedOwnerId:ownerId,
  call:async()=>{calls++;return {...input(),owner_id:'96233310-2fbf-4bcd-bc44-ae9450142809'}},
  readSource:async()=>{reads++;return evidence();}}),/SIGNED_INTERNAL_SOURCE_SCOPE_UNVERIFIED/);
 assert.equal(calls,1);assert.equal(reads,0);
});

test('scoped broker receives the signed owner and is not allowed to substitute another receipt',async()=>{
 const signedDb={...db,url:'https://isolated-example.supabase.co',secretKey:'inert-fixture-only-service-key'};
 let requests=0;
 const result=await probeOneSignedInternalBusinessProviderSource({db:signedDb,env:{...env,REALITY_GITHUB_TOKEN:''},
  workerRunId:workerRun,expectedOwnerId:ownerId,fetchImpl:async(_url,opt)=>{
   requests++;
   assert.deepEqual(JSON.parse(opt.body),{mode:'source_reobserve',repository_full_name:'example-company/existing-repo',
    worker_run_id:workerRun,expected_owner_id:ownerId});
   return new Response(JSON.stringify({...recorded(),owner_id:'96233310-2fbf-4bcd-bc44-ae9450142809',
    customer_source_connection_verified:false,business_original_admitted:false,original_customer_job_completed:false}));
  }});
 assert.equal(requests,1);
 assert.equal(result.status,'SIGNED_INTERNAL_SOURCE_EXISTING_BROKER_RECEIPT_UNVERIFIED');
 assert.equal(result.customer_source_connection_verified,false);
 assert.equal(result.original_job_admitted,false);
});
