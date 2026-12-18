import test from 'node:test';
import assert from 'node:assert/strict';
import {admitExternalFailureToReality,admitVerifiedOperationalReadbackFailure} from '../src/reality-final-loop-external-recovery-handoff-v1.js';
const observation={
 provider:'supabase',project_ref:'txqgqqievsttobujcsli',
 parent_project_ref:'hvkfreoagbrphwghjajw',
 branch_name:'final-loop-444-isolated-acceptance',
 branch_status:'MIGRATIONS_FAILED',preview_project_status:'ACTIVE_HEALTHY',
 observed_at:'2026-11-24T04:28:07.322Z',
 source_receipt_sha256:'sha256:'+'a'.repeat(64)
};
const scope={project_ref:observation.project_ref,
 parent_project_ref:observation.parent_project_ref,isolated:true,production:false};
test('admission verifies provider and durable continuity before signed diagnosis',async()=>{
 const calls=[];
 const r=await admitExternalFailureToReality({observation,scope,
  verifyProvider:async c=>{calls.push('provider');return {
   independent_verified:true,project_ref:c.project_ref,
   branch_status:c.branch_status,source_receipt_sha256:c.source_receipt_sha256}},
  admitToContinuity:async()=>{calls.push('admit');return {event_id:'event-1'}},
  readContinuityReceipt:async()=>{calls.push('read');return {
   independent_verified:true,event_id:'event-1',
   source_receipt_sha256:observation.source_receipt_sha256,
   project_ref:observation.project_ref,state:'OPEN'}},
  requestSignedRecovery:async p=>{calls.push('wake');assert.equal(p.mutation_authorized,false);
   return {status:'QUEUED'}}
 });
 assert.equal(r.status,'EXTERNAL_INFRA_SIGNED_DIAGNOSTIC_REQUESTED');
 assert.deepEqual(calls,['provider','admit','read','wake']);
 assert.equal(r.repair_executed,false);
});
test('unverified provider prevents all downstream effects',async()=>{
 let calls=0;
 const r=await admitExternalFailureToReality({observation,scope,
  verifyProvider:async()=>({independent_verified:false}),
  admitToContinuity:async()=>{calls++},
  readContinuityReceipt:async()=>{calls++},
  requestSignedRecovery:async()=>{calls++}});
 assert.equal(r.status,'EXTERNAL_INFRA_PROVIDER_PROOF_MISMATCH');
 assert.equal(calls,0);
});
test('uncertain admission does not replay',async()=>{
 let wakes=0;
 const r=await admitExternalFailureToReality({observation,scope,
  verifyProvider:async()=>({independent_verified:true,
   project_ref:observation.project_ref,branch_status:observation.branch_status,
   source_receipt_sha256:observation.source_receipt_sha256}),
  admitToContinuity:async()=>{throw Error('timeout')},
  readContinuityReceipt:async()=>null,
  requestSignedRecovery:async()=>{wakes++}});
 assert.equal(r.status,'EXTERNAL_INFRA_ADMISSION_OUTCOME_UNCERTAIN_READBACK_REQUIRED');
 assert.equal(wakes,0);
});

test('signed worker uses existing provider observer, canonical ledger and incident claim path',async()=>{
 const {observeSignedInfrastructureOnExistingWorker:observe}=await import('../src/reality-final-loop-external-recovery-handoff-v1.js');
 const owner='11111111-1111-4111-8111-111111111111',shift='22222222-2222-4222-8222-222222222222',
 run='33333333-3333-4333-8333-333333333333',lease='44444444-4444-4444-8444-444444444444',event='55555555-5555-4555-8555-555555555555';
 const parent=observation.parent_project_ref,project=observation.project_ref;
 const env={VERCEL_ENV:'preview',REALITY_FINAL_LOOP_INFRASTRUCTURE_OBSERVATION_ENABLED:'true',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:parent,
 REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:parent,REALITY_RELEASE_CONTROL_SUPABASE_MANAGEMENT_TOKEN:'x'.repeat(30)};
 const continuity={owner_id:owner,shift_id:shift,shared_continuity_guard:{
  owner_id:owner,shift_id:shift,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
  execution_authorized:false,handoffs:[{source_ref:'https://github.com/maloney2323/Reality/pull/307',
   original_work_id:'work:'+'a'.repeat(32),continuity_identity_verified:true,qualifier_digest_verified:true,
   qualifier_receipt_sha256:'sha256:'+'a'.repeat(64),independent_original_outcome_verified:false,original_job_completed:false}]}};
 const calls=[];let digest;
 const input={db:{project:parent,strictSecrets:true},env,continuity,
  wake:{status:'SHIFT_WORKER_PULSE_DURABLY_RECORDED',shift_id:shift},workerRunId:run,wakeClaimId:lease,
  fetchImpl:async(url,options)=>{assert.equal(options.method,'GET');assert.equal(url,'https://api.supabase.com/v1/projects/'+parent+'/branches');calls.push('provider');
   return {ok:true,json:async()=>[{project_ref:project,parent_project_ref:parent,is_default:false,
    name:observation.branch_name,status:observation.branch_status,preview_project_status:observation.preview_project_status,updated_at:observation.observed_at}]}},
  call:async(_,rpc,payload)=>{calls.push(rpc);
   if(rpc==='reality_observe_signed_infrastructure_blocker_v1'){
    assert.equal(payload.p_original_work_id,continuity.shared_continuity_guard.handoffs[0].original_work_id);
    assert.equal(payload.p_wake_claim_id,lease);digest=payload.p_observation.source_receipt_sha256;
    return {status:'SIGNED_INFRASTRUCTURE_INCIDENT_RECORDED',event_id:event,source_receipt_sha256:digest,execution_authorized:false};
   }
   assert.equal(rpc,'reality_read_signed_infrastructure_blocker_v1');assert.equal(payload.p_incident_id,event);
   return {status:'SIGNED_INFRASTRUCTURE_INCIDENT_READBACK',independent_verified:true,event_id:event,
    source_receipt_sha256:digest,project_ref:project,state:'OPEN',phase:'DETECTED',execution_authorized:false};
  }};
 const r=await observe(input);
 assert.equal(r.status,'EXTERNAL_INFRA_SIGNED_DIAGNOSTIC_REQUESTED');
 assert.equal(r.recovery_status,'DURABLE_INCIDENT_AVAILABLE_TO_EXISTING_SIGNED_INVESTIGATOR');
 assert.deepEqual(calls,['provider','provider','reality_observe_signed_infrastructure_blocker_v1','reality_read_signed_infrastructure_blocker_v1']);
 assert.equal(r.repair_executed,false);
 calls.length=0;
 assert.equal((await observe({...input,db:{project,strictSecrets:true}})).status,'SIGNED_INFRASTRUCTURE_CANONICAL_SCOPE_OR_PROVIDER_NOT_CONFIGURED');
 assert.equal(calls.length,0);
});

test('readback lanes share a verified Ledger handoff; duplicate and uncertain outcomes do not wake',async()=>{
 const sha=c=>'sha256:'+c.repeat(64);
 const incident='99999999-9999-4999-8999-999999999999';
 const scoped={owner_id:'11111111-1111-4111-8111-111111111111',shift_id:'22222222-2222-4222-8222-222222222222',
  original_work_id:'work:'+'a'.repeat(32),source_ref:'https://github.com/maloney2323/Reality/pull/1',
  project_ref:'txqgqqievsttobujcsli',continuity_head_sha256:sha('e'),continuity_revision:3,
  production:false,scope_independently_verified:true};
 for(const lane of ['operational_incidents','release_provider_readback']){
  let count=0,key=null,duplicate=false,canConfirm=true,broken=false;
  const observation={source_id:lane,classification:'READ_TIMEOUT',independent_readback_verified:false,
   execution_authorized:false,source_receipt_sha256:sha('a')};
  const params={scope:scoped,observation,
   async recheck(){return {...scoped,status:'INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED',
    source_id:lane,classification:'READ_TIMEOUT',independent_readback_verified:canConfirm,
    execution_authorized:false,production_changed:false,observation_receipt_sha256:sha('a'),verifier_receipt_sha256:sha('b')};},
   async admitToContinuity(v){assert.equal(v.execution_authorized,false);
    if(broken)throw Error('uncertain durable write');if(key)assert.equal(v.idempotency_key,key);key=v.idempotency_key;
    return {event_id:incident};},
   async readContinuityReceipt(){return {...scoped,source_id:lane,classification:'READ_TIMEOUT',event_id:incident,
    idempotency_key:key,independent_verified:true,phase:'DETECTED',recovery_already_requested:duplicate,execution_authorized:false};},
   async requestSignedRecovery(v){count++;assert.equal(v.mutation_authorized,false);
    assert.equal(v.diagnostic_only,true);return {status:'EXACT_SIGNED_INVESTIGATION_QUALIFICATION_REQUESTED',
     event_id:incident,idempotency_key:key,execution_authorized:false};}};
  const confirmed=await admitVerifiedOperationalReadbackFailure(params);
  assert.equal(confirmed.status,'READBACK_INCIDENT_VERIFIED_INVESTIGATION_QUALIFICATION_REQUESTED');
  assert.equal(confirmed.execution_authorized,false);
  duplicate=true;
  assert.equal((await admitVerifiedOperationalReadbackFailure(params)).status,'READBACK_INCIDENT_ALREADY_TRACKED_NO_REPLAY');
  canConfirm=false;
  assert.equal((await admitVerifiedOperationalReadbackFailure(params)).status,'READBACK_FAILURE_NOT_INDEPENDENTLY_CONFIRMED');
  canConfirm=true;broken=true;
  assert.equal((await admitVerifiedOperationalReadbackFailure(params)).status,'READBACK_INCIDENT_ADMISSION_UNCERTAIN_RECONCILE_NO_REPLAY');
  assert.equal(count,1);
 }
});

test('signed readback Ledger adapter submits only the exact open scope to the real Auto Trigger',async()=>{
 const {admitReadbackFailureOnExistingSignedWorker}=await import('../src/reality-final-loop-external-recovery-handoff-v1.js');
 const sha=c=>'sha256:'+c.repeat(64);
 const id=c=>c.repeat(8)+'-'+c.repeat(4)+'-4'+c.repeat(3)+'-8'+c.repeat(3)+'-'+c.repeat(12);
 const scope={owner_id:id('1'),shift_id:id('2'),original_work_id:'work:'+'a'.repeat(32),
  source_ref:'https://github.com/maloney2323/Reality/pull/1',project_ref:observation.project_ref,
  plan_fingerprint:sha('f'),continuity_head_sha256:sha('e'),continuity_revision:3,
  production:false,scope_independently_verified:true};
 const db={project:scope.project_ref,strictSecrets:true,url:'https://'+scope.project_ref+'.supabase.co',secretKey:'sb_secret_fixture'};
 const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'ISOLATED_PREVIEW',
  REALITY_ISOLATED_OPERATIONAL_READBACK_RECOVERY_ENABLED:'true',REALITY_FINAL_LOOP_PR_SOURCE_PLANS_DB_ISOLATED:'true',
  REALITY_FINAL_LOOP_EVENT_TRIGGER_ENABLED:'true',REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',REALITY_FINAL_LOOP_EVENT_RESUME_SHADOW_ENABLED:'true',
  REALITY_FINAL_LOOP_PR_SOURCE_PLANS_ISOLATED_PROJECT_REF:db.project,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project,
  REALITY_UNIVERSE_PERSISTENCE_KEY:db.secretKey,REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:observation.parent_project_ref};
 const gap={source_id:'operational_incidents',classification:'READ_UNAVAILABLE',
  independent_readback_verified:false,execution_authorized:false,source_receipt_sha256:sha('a')};
 let phase='BLOCKED',source=scope.source_ref,qualifications=0,readCalls=[],incidentKey=null;
 const run=()=>admitReadbackFailureOnExistingSignedWorker({db,env,scope,observation:gap,workerRunId:id('3'),workerLeaseId:id('4'),
  recheck:async()=>({...scope,status:'INDEPENDENT_OPERATIONAL_READBACK_FAILURE_CONFIRMED',
   source_id:gap.source_id,classification:gap.classification,independent_readback_verified:true,
   execution_authorized:false,production_changed:false,observation_receipt_sha256:sha('a'),
   verifier_event_id:id('5'),verifier_receipt_sha256:sha('b')}),
  fetchImpl:async(url,options)=>{
   const rpc=url.split('/').at(-1);readCalls.push(rpc);
   assert.equal(url,db.url+'/rest/v1/rpc/'+rpc);
   assert.equal(options.redirect,'error');
   assert.equal(options.headers.apikey,db.secretKey);
   assert.equal(options.headers.authorization,undefined);
   const body=JSON.parse(options.body);
   let receipt;
   if(rpc==='reality_observe_signed_shift_no_progress_v1'){
    assert.equal(body.p_worker_run_id,id('3'));assert.equal(body.p_worker_lease_id,id('4'));
    incidentKey=body.p_verified_readback.idempotency_key;
    receipt={status:'SIGNED_OPERATIONAL_READBACK_INCIDENT_RECORDED',event_id:id('6'),
     source_evidence_sha256:sha('c'),idempotency_key:incidentKey,execution_authorized:false};
   }else if(rpc==='reality_read_signed_infrastructure_blocker_v1'){
    assert.equal(body.p_exact_readback_key,incidentKey);
    receipt={...scope,status:'SIGNED_OPERATIONAL_READBACK_INCIDENT_READBACK',event_id:id('6'),
     source_id:gap.source_id,classification:gap.classification,phase:'DETECTED',source_evidence_sha256:sha('c'),
     idempotency_key:incidentKey,execution_authorized:false,production_changed:false,independent_verified:true};
   }else{
    assert.equal(rpc,'reality_read_current_shift_execution_graph_v1');
    receipt={...scope,status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',completion_bound:true,
     execution_scope_from_owner_warrant_only:true,new_job_created:false,installation_authorized:false,
     production_changed:false,jobs:[{original_work_id:scope.original_work_id,source_ref:source,phase,
      independent_source_proof_verified:true,source_proof_sha256:sha('d'),original_job_completed_by_graph:false,
      provider_final_receipt_ref:null}]};
   }
   return new Response(JSON.stringify(receipt),{status:200});
  },
  qualifyExistingInvestigation:async({direction,event_id,idempotency_key})=>{
   qualifications++;
   assert.equal(direction.event_id,event_id);assert.equal(direction.idempotency_key,idempotency_key);
   assert.equal(direction.diagnostic_only,true);assert.equal(direction.execution_authorized,false);
   return {status:'EXACT_SIGNED_INVESTIGATION_QUALIFICATION_REQUESTED',event_id,idempotency_key,execution_authorized:false};
  }
 });
 assert.equal((await run()).status,'READBACK_INCIDENT_VERIFIED_INVESTIGATION_QUALIFICATION_REQUESTED');
 assert.deepEqual(readCalls,['reality_observe_signed_shift_no_progress_v1',
  'reality_read_signed_infrastructure_blocker_v1','reality_read_current_shift_execution_graph_v1']);
 phase='SETTLED';
 assert.equal((await run()).status,'READBACK_INVESTIGATION_REQUEST_NOT_VERIFIED');
 phase='BLOCKED';source='https://github.com/maloney2323/Reality/pull/2';
 assert.equal((await run()).status,'READBACK_INVESTIGATION_REQUEST_NOT_VERIFIED');
 assert.equal(qualifications,1);
});
