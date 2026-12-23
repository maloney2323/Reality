// Run only in the disposable rehearsal. No real transport, credentials or model.
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {createHash} from 'node:crypto';
import {createInterface} from 'node:readline';
import {readFileSync} from 'node:fs';
import handler from '../api/reality/governed-employee-shift-worker.js';
const child=spawn('docker',['exec','-i','-w','/rehearsal/test','ppf-worker-test','gosu','postgres','psql','-qXAt','-v','ON_ERROR_STOP=1','-h','/tmp/ppf-socket','-U','postgres','-d','postgres'],{stdio:['pipe','pipe','inherit']});
const lines=createInterface({input:child.stdout})[Symbol.asyncIterator]();
async function sql(query){
 child.stdin.write(query+'\n\\echo ENDRESULT\n');
 const result=[];
 for(;;){const line=await lines.next();if(line.done)throw Error('psql terminated');if(line.value==='ENDRESULT')break;result.push(line.value)}
 return result.length?JSON.parse(result.at(-1)):null;
}
const literal=v=>v===null?'NULL':"'"+String(typeof v==='object'?JSON.stringify(v):v).replaceAll("'","''")+"'";
async function rpc(name,args){
 assert.match(name,/^reality_[a-z0-9_]+$/);
 const entries=Object.entries(args).map(([k,v])=>{assert.match(k,/^p_[a-z0-9_]+$/);return k+'=>'+literal(v)});
 return sql('SET LOCAL ROLE service_role; SELECT coalesce(public.'+name+'('+entries.join(',')+"),'null'::jsonb); RESET ROLE;");
}
try{
 const fixture=readFileSync('../test/isolate-diagnostic-passive-install.pg.sql','utf8');
 // Omit standalone negative/duplicate RPC tests. Only the signed run
 // closeout may cause production in this application rehearsal.
 const before=fixture.indexOf(" BEGIN\n UPDATE reality_internal.signed_worker_actual_runs_v1 SET status='COMPLETED'");
 const after=fixture.indexOf(" IF EXISTS(SELECT FROM reality_internal.owner_internal_maintenance_jobs_v1) THEN RAISE EXCEPTION 'JOB_ALREADY_PRESENT'");
 const event=fixture.indexOf(" RAISE NOTICE 'PASS automatic review closeout");
 const lease=fixture.indexOf(" PERFORM set_config('fixture.drop_enqueue','no'");
 const end=fixture.indexOf(" SET LOCAL ROLE service_role;",lease);
 assert.ok(before>0&&after>before&&event>after&&lease>event&&end>lease);
 const prefix=fixture.slice(0,before)+fixture.slice(after,event)+fixture.slice(lease,end)+`
 IF (SELECT count(*) FROM net.fixture_transport)<>1 THEN RAISE EXCEPTION 'AUTOMATIC_DELIVERY_NOT_UNIQUE'; END IF;
 RAISE NOTICE 'PASS automatic signed review through lease redelivery without manual producer calls';`;
 assert.doesNotMatch(prefix, /(?:\b(?:PERFORM|SELECT)\s+|:=\s*)public\.reality_produce_isolate_diagnostic_test_release_v1\s*\(/i);
 assert.doesNotMatch(prefix, /(?:\b(?:PERFORM|SELECT)\s+|:=\s*)public\.reality_receive_isolate_diagnostic_test_v1\s*\(/i);
 const raw=await sql(prefix+'\nEND $test$;\nSELECT headers FROM net.fixture_transport;');
 const headers=Object.fromEntries(Object.entries(raw).map(([k,v])=>[k.toLowerCase(),v]));
 const owner=headers['x-reality-governed-owner-id'],shift=headers['x-reality-governed-shift-id'],plan=headers['x-reality-governed-plan-fingerprint'];
 const sha=headers['x-reality-governed-release-sha'],project='txqgqqievsttobujcsli',alias='prep-isolate.vercel.app';
 const url='https://'+project+'.supabase.co';
 process.env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_GIT_COMMIT_SHA:sha,VERCEL_DEPLOYMENT_ID:'dpl_fixtureprep',REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:sha,
  REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:'dpl_fixtureprep',REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:owner,
  REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shift,REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
  REALITY_SIGNED_WORKER_STABLE_ALIAS:alias,REALITY_ISOLATED_CHECKPOINT_WORKER_ALIAS:alias,
  REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:'f'.repeat(64),REALITY_UNIVERSE_PERSISTENCE_KEY:'sb_secret_'+'x'.repeat(30),
  REALITY_STANDALONE_OPENAI_API_KEY:'fixture-only-never-sent-to-network',REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,
  REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:'hvkfreoagbrphwghjajw',
  ...Object.fromEntries(['FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF','RELEASE_CONTROL_DB_PROJECT_REF','PERSONAL_CHAT_EXPECTED_PROJECT_REF','RELIABILITY_BENCHMARK_PROJECT_REF','RELIABILITY_ALLOWED_BENCHMARK_REF'].map(k=>['REALITY_'+k,project])),
  ...Object.fromEntries(['CONTINUOUS_RELIABILITY_ENABLED','ISOLATED_HISTORY_APPROVAL_PREFLIGHT_ENABLED','ISOLATED_CHECKPOINT_SIGNED_WORKER_ENABLED','ISOLATED_DIAGNOSTIC_TEST_DELIVERY_ENABLED','SIGNED_WORKER_RELEASE_ATTESTATION_ENABLED','SIGNED_CAPABILITY_DELIVERY_ENABLED','FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED','FINAL_LOOP_EVENT_TRIGGER_ENABLED','FINAL_LOOP_ENGINE_SHADOW_ENABLED','FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED','FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED'].map(k=>['REALITY_'+k,'true']))};
 const calls=[];let badGraph=false;
 const bytes=Buffer.from('export const observed = true;\n'+'// sample evidence\n'.repeat(20));
 const blob=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
 const meta={path:'src/fixture.js',size:bytes.length,sha:blob};
 const response=data=>({status:200,ok:true,json:async()=>data});
 globalThis.fetch=async(target,options)=>{
  const args=JSON.parse(options.body);
  if(target.startsWith(url+'/rest/v1/rpc/')){
   const name=target.split('/').at(-1);calls.push(name);
   if(name==='reality_read_current_shift_execution_graph_v1')return response({
    status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:owner,shift_id:shift,plan_fingerprint:badGraph?'wrong':plan,
    completion_bound:true,execution_scope_from_owner_warrant_only:true,new_job_created:false,installation_authorized:false,production_changed:false});
   return response(await rpc(name,args));
  }
  if(target===url+'/functions/v1/reality-signed-maintenance-repair-source-broker-v1'){
   calls.push(args.mode);
   const proof=await rpc('reality_read_signed_maintenance_frozen_test_draft_scope_v1',{p_maintenance_id:args.maintenance_id,p_request_id:args.request_id,p_release_sha:args.release_sha});
   assert.equal(proof.status,'SIGNED_MAINTENANCE_CANDIDATE_SOURCE_BROKER_SCOPE_VERIFIED');
   const manifest=args.mode==='test_manifest';
   return response({ok:true,status:manifest?'SIGNED_MAINTENANCE_SOURCE_MANIFEST_VERIFIED':'SIGNED_MAINTENANCE_SOURCE_FILE_VERIFIED',
    maintenance_id:args.maintenance_id,request_id:args.request_id,release_sha:sha,source_read_only:true,
    independent_frozen_red_verified:false,independent_ci_verified:false,installation_authorized:false,original_job_completed:false,
    production_changed:false,new_shift_started:false,...(manifest?{files:[meta],source_tree_sha:sha}:{...meta,encoding:'base64',content:bytes.toString('base64')})});
  }
  if(target==='https://api.openai.com/v1/responses'){
   calls.push('simulated-model');
   const value=args.text.format.name.includes('target')?{path:meta.path,reason:'fixture target'}:
    {state:'DRAFT',test_source:'import test from "node:test"; import assert from "node:assert/strict"; test("sample",()=>assert.equal(1,1));',expected_failure:'Offline worker transport and persistence fixture.'};
   return response({status:'completed',id:'resp_local_fixture',output_text:JSON.stringify(value)});
  }
  throw Error('Unexpected transport');
 };
 async function run(h=headers){
  const res={setHeader(){return this},status(x){this.code=x;return this},json(x){this.value=x;return this}};
  await handler({method:'POST',headers:h,body:{},query:{}},res);return res;
 }
 assert.equal((await run({...headers,authorization:''})).code,403);
 for(const k of ['REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED','REALITY_ISOLATED_CHECKPOINT_SIGNED_WORKER_ENABLED','REALITY_ISOLATED_DIAGNOSTIC_TEST_DELIVERY_ENABLED']){
  process.env[k]='false';assert.equal((await run()).code,409);process.env[k]='true';
 }
 assert.equal(calls.length,0);
 badGraph=true;assert.equal((await run()).code,409);badGraph=false;assert.equal(calls.length,1);
 const first=await run();console.log(first.code,first.value.status,calls);assert.equal(first.code,200);
 assert.equal(first.value.draft_state,'DRAFT');assert.equal(first.value.original_job_completed,false);
 const second=await run();assert.equal(second.code,409);
 assert.equal(calls.filter(x=>x==='simulated-model').length,2);
 assert.equal(calls.filter(x=>x==='reality_record_signed_maintenance_frozen_test_draft_v1').length,1);
 assert.equal(await sql("SELECT count(*) FROM reality_internal.final_loop_resume_events_v1 WHERE signal_kind='VERIFIED_DIAGNOSTIC_TEST_PREPARATION' AND state='SHADOW_OBSERVED';"),1);
 assert.equal(await sql("SELECT count(*) FROM reality_internal.signed_worker_actual_runs_v1 WHERE worker_stage='DIAGNOSTIC_TEST_RESPONSE_PUBLICATION' AND status='COMPLETED';"),1);
 assert.equal(await sql("ROLLBACK; SELECT count(*) FROM pg_namespace WHERE nspname='reality_internal';"),0);
 console.log('PASS Governed Auto Trigger, signed HTTP handler, native claim, broker scope, model simulation, saved draft, duplicate denial, closeout and rollback');
}finally{child.stdin.end()}
