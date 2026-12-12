// Preview-only, read-only credential compatibility check. Does not mutate
// records, enable reliability monitoring, run a model or expose any secrets.
import { resolveReliabilityBenchmarkDb } from '../../src/reality-reliability-db-boundary-v0.1.js';
import { createUniversePostgresPersistence } from '../../src/reality-universe-postgres-persistence-v0.1.js';
const ALLOWED_BRANCH='feature/reality-drift-live-continuity-v1-20261024';
const CHECKPOINT_BRANCH='reality/isolated-openai-governance-gateway-20261108';
const ISOLATED_PROJECT='txqgqqievsttobujcsli';
const BENCHMARK_PROJECT='hvkfreoagbrphwghjajw';
const ISOLATED_ORIGIN='https://'+ISOLATED_PROJECT+'.supabase.co';

// Only the isolated checkpoint preview can use this path. Read zero rows
// through its own branch-only key; no auth fallback, wake or execution.
async function isolatedCheckpointPreflight(req,res,env=process.env,request=fetch){
 const result=(status,extra={})=>res.status(200).json({ok:true,status,
  database_project:ISOLATED_PROJECT,credential_compatibility_verified:status==='ISOLATED_SERVICE_READ_VERIFIED',
  execution_authorized:false,worker_started:false,model_calls:0,writes:0,...extra});
 if(env.VERCEL_ENV!=='preview'||env.VERCEL_GIT_COMMIT_REF!==CHECKPOINT_BRANCH||
  Object.keys(req.query||{}).length||
  env.REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY!=='ISOLATED_PREVIEW'||
  env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF!==BENCHMARK_PROJECT||
  [env.REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF,env.REALITY_RELEASE_CONTROL_DB_PROJECT_REF,
   env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,env.REALITY_RELIABILITY_BENCHMARK_PROJECT_REF,
   env.REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF].some(v=>v!==ISOLATED_PROJECT)||
  [env.REALITY_UNIVERSE_PERSISTENCE_URL,env.REALITY_PERSONAL_CHAT_SUPABASE_URL,
   env.REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL,env.SUPABASE_URL].some(v=>v!==ISOLATED_ORIGIN)||
  [env.REALITY_UNIVERSE_PERSISTENCE_ENABLED,env.REALITY_CONTINUOUS_RELIABILITY_ENABLED,
   env.REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED,env.REALITY_FINAL_LOOP_SHARED_BENCHMARK_STAGING_ENABLED,
   env.REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED,env.REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED,
   env.REALITY_FINAL_LOOP_REVIEW_TRANSPORT_ENABLED,env.REALITY_RELEASE_CHAT_OWNER_ENABLED].some(v=>v!=='false'))
  return result('ISOLATED_CHECKPOINT_PREFLIGHT_SCOPE_REJECTED');
 const key=env.REALITY_UNIVERSE_PERSISTENCE_KEY?.trim();
 if(!key)return result('ISOLATED_CREDENTIAL_UNAVAILABLE');
 try{
  const headers={apikey:key,accept:'application/json'};
  if(!key.startsWith('sb_'))headers.authorization='Bearer '+key;
  const response=await request(ISOLATED_ORIGIN+'/rest/v1/universe_events?select=event_id&limit=0',{
   method:'GET',headers,redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5000)});
  if(!response.ok)return result([401,403].includes(response.status)?
   'ISOLATED_CREDENTIAL_NOT_AUTHORIZED':'ISOLATED_SERVICE_READ_FAILED',{http_status:response.status});
  const body=await response.json();
  return result(Array.isArray(body)&&body.length===0?
   'ISOLATED_SERVICE_READ_VERIFIED':'ISOLATED_SERVICE_RESPONSE_UNVERIFIED');
 }catch{return result('ISOLATED_SERVICE_READ_UNAVAILABLE');}
}

export default async function handler(req,res){
  res.setHeader('Cache-Control','no-store');
  if(req.method!=='GET')return res.status(405).json({ok:false,code:'METHOD_NOT_ALLOWED'});
  if(process.env.VERCEL_GIT_COMMIT_REF===CHECKPOINT_BRANCH)return isolatedCheckpointPreflight(req,res);
  if(process.env.VERCEL_ENV!=='preview' || process.env.VERCEL_GIT_COMMIT_REF!==ALLOWED_BRANCH)
    return res.status(404).json({ok:false,code:'NOT_AVAILABLE'});
  let db;
  try{
    db=resolveReliabilityBenchmarkDb({
      ...process.env,REALITY_CONTINUOUS_RELIABILITY_ENABLED:'true',
    });
  }catch{
    return res.status(200).json({
      ok:true,
      benchmark_scope_valid:false,
      existing_preview_credential_available:false,
      benchmark_connection_verified:false,
      model_calls:0,writes:0,
    });
  }
  let status='UNVERIFIED';
  let external_canary_readback_verified=false;
  let runtime_reconstruct_verified=false;
  try{
    const response=await fetch(db.url+'/rest/v1/universe_events?select=event_id&limit=1',{
      method:'GET',
      headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,
        accept:'application/json'},
      signal:AbortSignal.timeout(5000),
    });
    status=response.ok?'READ_AUTHORIZED':response.status===401||response.status===403?
      'NOT_AUTHORIZED':'READ_FAILED';
    if(status==='READ_AUTHORIZED'){
      const id='0544ed90-325a-40eb-8f3c-11eea7eabb29';
      const root='b2b50cc0-2026-4024-9025-000000000001';
      const url=db.url+'/rest/v1/universe_events?select=event_id,continuity_root_id,worldline_id,event_kind,entity_type,payload'+
        '&event_id=eq.'+id+'&continuity_root_id=eq.'+root+'&limit=1';
      const canary=await fetch(url,{
        method:'GET',
        headers:{apikey:db.secretKey,authorization:'Bearer '+db.secretKey,accept:'application/json'},
        signal:AbortSignal.timeout(5000),
      });
      if(canary.ok){
        const rows=await canary.json();
        external_canary_readback_verified=Array.isArray(rows)&&rows.length===1&&
          rows[0].event_id===id&&rows[0].continuity_root_id===root&&
          rows[0].entity_type==='benchmark_storage_canary'&&
          rows[0].payload?.test_id==='reality-pr124-20261024'&&
          rows[0].payload?.synthetic===true;
        if(external_canary_readback_verified){
          const persistence=createUniversePostgresPersistence({
            url:db.url,secretKey:db.secretKey,strictSecrets:true,
          });
          const reconstructed=await persistence.reconstruct({
            continuityRootId:root,
            worldlineId:'b2b50cc0-2026-4024-9025-000000000002',
          });
          runtime_reconstruct_verified=Array.isArray(reconstructed)&&
            reconstructed.some(event=>event.event_id===id &&
              event.payload?.test_id==='reality-pr124-20261024');
        }
      }
    }
  }catch{status='READ_FAILED';}
  return res.status(200).json({
    ok:true,benchmark_scope_valid:true,
    existing_preview_credential_available:true,
    benchmark_connection_verified:status==='READ_AUTHORIZED',
    status,
    external_canary_readback_verified,
    runtime_reconstruct_verified,
    runtime_lineage_integrity_verified:false,
    write_permission_verified:false,
    model_calls:0,writes:0,
    monitoring_enabled:process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED==='true',
  });
}
