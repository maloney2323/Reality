// Disposable PostgreSQL only. Real Auto Trigger, signed HTTP handler,
// worker RPCs, investigation and independent review. Only the input shift,
// active release, out-of-scope readers and external transports are fixtures.
import {readFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import assert from 'node:assert/strict';
import {acceptanceDependencies} from '../scripts/reality-isolated-diagnostic-dependencies-v1.mjs';
import {returnConfirmedEvidenceRead} from '../src/reality-governed-auto-trigger-v1.0.js';
import {collectOptionalChatEvidence,incidentReadCheck} from '../src/reality-chat-optional-evidence-v1.js';
import {createTrustedSignedWorkerReleaseControlPlaneAdapters} from '../src/reality-governed-signed-worker-control-plane-adapters-v1.js';
import worker from '../api/reality/governed-employee-shift-worker.js';

const read=name=>readFileSync(new URL(name,import.meta.url),'utf8');
const releaseRead=process.argv.includes('--release-read');
const delegated=releaseRead||process.argv.includes('--delegated');
const activation=read('../sql/reality-governed-benchmark-activation-event-connection-v1.sql');
// The unified release reader accepts only canonical repository identities.
// Use a synthetic PR number, served entirely by the local fetch fixture.
const demand=read('./fixtures/reality-qualifier-demand-v1.sql')
 .replaceAll('example/repo/pull/1','maloney2323/Reality/pull/99999999');
const smoke=read('./reality-final-loop-suspension-investigation-smoke-v1.sql');
const source=read('../sql/reality-final-loop-qualifier-architecture-recovery-connection-v1.sql');
function section(sql,from,to){
 const i=sql.indexOf(from),j=sql.indexOf(to,i+1);
 assert.ok(i>=0&&j>i,from);
 return sql.slice(i,j);
}
function fn(name,file=source,end='END $function$;'){
 return section(file,'CREATE OR REPLACE FUNCTION reality_internal.'+name+'(',end)+end+'\n';
}
function query(input){
 const r=spawnSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1'],{encoding:'utf8',input});
 if(r.stderr)console.error(r.stderr.slice(0,1900));
 assert.doesNotMatch(r.stderr,/WARNING:/,'PostgreSQL reported an incomplete handoff');
 assert.equal(r.status,0,'PostgreSQL rejected the isolated proof');
 return r.stdout.trim();
}
const sql=section(smoke,'CREATE SCHEMA reality_internal;','CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1')+
 section(smoke,'CREATE TABLE reality_internal.owner_shift_continuity_incidents_v1','CREATE TABLE public.suspension_fixture_proof')+
 section(demand,'CREATE TABLE reality_internal.owner_continuity_qualification_routes_v1','CREATE TABLE reality_internal.governed_employee_shifts_v1')+
 section(demand,'CREATE TABLE reality_internal.riley_pr_review_originals_v1','INSERT INTO reality_internal.final_loop_pr_source_plans_v1')+`
ALTER TABLE reality_internal.governed_signed_worker_release_wakes_v1 ADD COLUMN worker_lease_id uuid,ADD COLUMN registered_capabilities text[];
ALTER TABLE reality_internal.governed_employee_shift_worker_pulses_v1 ADD PRIMARY KEY(shift_id),ADD COLUMN first_worker_seen_at timestamptz,ADD COLUMN wake_count int;
ALTER TABLE reality_internal.governed_employee_completion_warrants_v1 ADD COLUMN authorized_at timestamptz;
ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ALTER COLUMN started_at SET DEFAULT clock_timestamp();
ALTER TABLE reality_internal.final_loop_resume_events_v1 ADD COLUMN release_continuation_claim_id uuid;
ALTER TABLE reality_internal.final_loop_child_review_work_v1 ADD COLUMN independent_verifier_run_id uuid;
ALTER TABLE reality_internal.owner_shift_continuity_incidents_v1 ADD COLUMN next_investigation_at timestamptz,ADD COLUMN investigation_failure_history jsonb DEFAULT '[]';
ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN prepared_at timestamptz, ADD COLUMN independent_ci_run_id bigint,
 ADD COLUMN previous_release_sha text, ADD COLUMN previous_release_ref text, ADD COLUMN proposal_fingerprint text,ADD COLUMN expires_at timestamptz;
ALTER TABLE net._http_response ADD COLUMN error_msg text;
CREATE TABLE reality_internal.owner_internal_maintenance_jobs_v1(
 incident_id uuid,owner_id uuid,claimed_shift_id uuid,origin_shift_id uuid,source_ref text,original_customer_work_id text,
 phase text,recovery_state text,frozen_test_build jsonb,build_attempt_receipts jsonb,maintenance_kind text,
 exact_install_approval_receipt_sha256 text,independent_frozen_test_receipt_sha256 text,independent_review_receipt_sha256 text,
 investigation_receipt_sha256 text,repaired_capability_receipt_sha256 text,external_action_authorized_by_discovery boolean,
 installation_authorized_by_discovery boolean,original_job_completed boolean,production_changed boolean);
-- No parent, historical review, provider reservation or activation in this fixture.
CREATE FUNCTION reality_internal.read_completed_pinned_builder_review_input_v1(uuid,uuid,text,text) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_diagnostic_activation_present_eligibility_v1(uuid,text,text) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_observed_successor_wake_predecessor_v1(uuid) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.read_unclaimed_diagnostic_delivery_recovery_v1(uuid) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
CREATE FUNCTION reality_internal.try_staged_parent_integration_recovery_v1(uuid,uuid) RETURNS boolean LANGUAGE sql AS 'SELECT false';
CREATE FUNCTION reality_internal.reconcile_terminal_provider_reservation_v1(uuid) RETURNS jsonb LANGUAGE sql AS 'SELECT NULL::jsonb';
`+fn('notify_final_loop_governed_trigger_v1')+fn('on_final_loop_governed_wake_v1')+
 read('./fixtures/reality-signed-shift-pulses-v1.sql')+
 section(read('../supabase/migrations/20261117_signed_worker_actual_run_receipts_v1.sql'),'create or replace function public.reality_record_signed_worker_actual_run_v1','create or replace function public.reality_read_owner_signed_worker_actual_runs_v1')+
 acceptanceDependencies()+
 read('./fixtures/reality-signed-review-qualification-v1.sql')+
 fn('read_benchmark_diagnostic_review_preparation_v1',activation,'END $review_prepare_read$;')+
 fn('notify_benchmark_diagnostic_review_preparation_v1',activation,'END $review_prepare_notify$;')+
 fn('reconcile_expired_provider_worker_v1',read('../sql/reality-final-loop-provider-reservation-incident-v1.sql'),'END $$;')+
 fn('stage_final_loop_terminal_technical_evidence_v1',read('../sql/reality-final-loop-verified-successor-authority-v1.sql'))+
 fn('read_signed_diagnostic_spine_binding_v1',source,'END $diagnostic_spine_binding$;')+
 fn('observe_verified_internal_maintenance_work_v1',source,'end $function$;')+
 fn('reconcile_current_qualification_proofs_v1',source,'end;\n$function$;')+`
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
`+fn('verify_benchmark_release_transport_v1',activation,'$transport_verify$;')+
 section(activation,'CREATE OR REPLACE FUNCTION public.reality_authenticate_benchmark_release_transport_v1(',
 'REVOKE ALL ON FUNCTION public.reality_authenticate_benchmark_release_transport_v1(')+`
ALTER TABLE net.fake_requests ADD COLUMN payload jsonb;
CREATE OR REPLACE FUNCTION net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer)
 RETURNS bigint LANGUAGE sql AS 'INSERT INTO net.fake_requests(target,headers,payload) VALUES(url,headers,body) RETURNING id';
CREATE VIEW net.http_request_queue AS SELECT id FROM net.fake_requests;
GRANT SELECT,INSERT,UPDATE ON ALL TABLES IN SCHEMA reality_internal TO service_role;
GRANT SELECT ON public.universe_events TO service_role;
CREATE TRIGGER final_loop_governed_resume_v1 AFTER INSERT ON reality_internal.final_loop_resume_events_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER final_loop_completed_investigation_wake_v1 AFTER UPDATE OF status ON reality_internal.signed_worker_actual_runs_v1
 FOR EACH ROW WHEN (OLD.status='STARTED' AND NEW.status IN ('COMPLETED','FAILED'))
 EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
CREATE TRIGGER final_loop_governed_release_v1 AFTER UPDATE OF released_at,claim_id ON reality_internal.governed_preview_shift_worker_leases_v1
 FOR EACH ROW EXECUTE FUNCTION reality_internal.on_final_loop_governed_wake_v1();
`+demand.slice(demand.indexOf('INSERT INTO reality_internal.final_loop_pr_source_plans_v1'))+`
UPDATE reality_internal.governed_employee_shifts_v1 SET planned_end_at='infinity';
`+(delegated?read('./fixtures/reality-signed-test-delegation-v1.sql'):'')+`
INSERT INTO vault.decrypted_secrets VALUES ('reality_riley_preview_worker_token_20261107',repeat('a',64)),('reality_riley_preview_vercel_bypass_20261107','fixture-only');
-- Qualifier's existing incident and independent diagnostic release are
-- prerequisites. There is no event, wake, claimed worker or investigation.
SELECT reality_internal.reconcile_current_qualification_proofs_v1(public.fid(2));
DO $$ BEGIN
 IF (SELECT count(*) FROM reality_internal.owner_shift_continuity_incidents_v1)<>1
 THEN RAISE EXCEPTION 'QUALIFIER_MUST_DISCOVER_EXACTLY_ONE_INCIDENT'; END IF;
END $$;
INSERT INTO reality_internal.governed_worker_release_approvals_v1(
 request_id,owner_id,shift_id,claim_id,prepared_at,proposal_fingerprint,capability_key,state,approval_receipt_sha256,provider_alias_observed_at,claimed_at,
 provider_alias_observed_deployment_id,runtime_scope,release_sha,release_ref,scheduled_alias,independent_isolation_proof_sha256)
SELECT public.fid(6),public.fid(1),public.fid(2),public.fid(7),now()-interval '2 minutes',public.fhash('9'),'REQUALIFY_EXISTING_CONTINUITY_SOURCE','CLAIMED_ONCE',public.fhash('4'),now(),now()-interval '1 minute',
 'dpl_fixture00001',public.reality_read_qualifier_architecture_diagnostic_v1(public.fid(2))||jsonb_build_object(
 'release_sha',repeat('9',40),'release_ref','fixture/diagnostic','scheduled_alias','reality-signed-worker-maloney2323-5310s-projects.vercel.app',
 'capability_key','REQUALIFY_EXISTING_CONTINUITY_SOURCE','target_deployment_id','dpl_fixture00001','target_environment','CANONICAL_BENCHMARK_PREVIEW',
 'runtime_database_project_ref','hvkfreoagbrphwghjajw','runtime_same_shift_verified',true,'independent_qualification_branch_verified',true,
 'independent_gateway_ci_verified',true,'child_execution_enabled',false,'parent_delivery_enabled',false,'diagnostic_review_continuation_v1',true),
 repeat('9',40),'fixture/diagnostic','reality-signed-worker-maloney2323-5310s-projects.vercel.app',public.fhash('5');
`;
if(process.argv.includes('--print-sql')){process.stdout.write(sql);process.exit(0)}
assert.equal(process.env.PGHOST,'localhost');
assert.equal(process.env.PGDATABASE,releaseRead?'reality_release_evidence_cycle':delegated?'reality_delegated_evidence_cycle':'reality_signed_evidence_cycle');
assert.equal(query("SELECT to_regnamespace('reality_internal') IS NULL"),'t');
query(sql);
const ownerId='00000000-0000-4000-8000-000000000001',shiftId='00000000-0000-4000-8000-000000000002';
const project='a'.repeat(20),origin='https://'+project+'.supabase.co';
Object.assign(process.env,{
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:'9'.repeat(40),VERCEL_GIT_COMMIT_REF:'fixture/diagnostic',
 REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',REALITY_CANONICAL_EVENT_ONLY_WORKER_ENABLED:'true',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:ownerId,REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shiftId,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
 REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:origin,
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
 REALITY_EMPLOYEE_SHIFT_WORKER_TOKEN:'a'.repeat(64),REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture',
 REALITY_STANDALONE_OPENAI_API_KEY:'fixture-external-calls-disabled'
});
for(const flag of ['CONTINUOUS_RELIABILITY','FINAL_LOOP_SHARED_BENCHMARK_STAGING','FINAL_LOOP_EVENT_TRIGGER',
 'FINAL_LOOP_ENGINE_SHADOW','FINAL_LOOP_SHARED_CONTINUITY_GUARD','FINAL_LOOP_EVENT_RESUME_SHADOW','SIGNED_WORKER_RELEASE_ATTESTATION'])
 process.env['REALITY_'+flag+'_ENABLED']='true';
const literal=x=>x===null?'NULL':Array.isArray(x)?'ARRAY['+x.map(literal).join(',')+']::text[]':
 "'"+String(x).replaceAll("'","''")+"'";
const db={project,url:origin,strictSecrets:true,secretKey:'fixture-local-transport-only'};
let modelCalls=0,sourceReads=0;
const candidate={
 question:'Did the unavailable read hide an existing source lineage receipt?',
 hypothesis:'The current lineage receipt was temporarily inaccessible.',
 alternative:'No lineage receipt was originally committed.',
 falsifying_observation:'An independent complete admission history has no matching receipt.',
 if_disproved:'Inspect the original admission transaction before proposing any new work.',
 estimated_decision_impact:3,estimated_effort:1
};
const sourceQuestion='Can an exact read now return the canonical source after the outage?';
const nextQuestion='Does the returned source match the frozen original lineage?';
let followedSourceProof=null;
const result=x=>new Response(JSON.stringify(x),{status:200});
const failures=[];
const now=new Date().toISOString();
globalThis.fetch=async(url,init)=>{
 const args=init?.body&&JSON.parse(init.body);
 if(url==='https://api.github.com/repos/maloney2323/Reality/pulls/99999999'){
  sourceReads++;
  if(releaseRead&&sourceReads===1)return new Response(null,{status:503});
  return result({html_url:'https://github.com/maloney2323/Reality/pull/99999999',base:{repo:{full_name:'maloney2323/Reality'}},number:99999999,state:'open',
   title:'Isolated source',body:null,updated_at:now,head:{sha:'d'.repeat(40)}});
 }
 if(url==='https://api.openai.com/v1/responses'){
  modelCalls++;
  const input=JSON.parse(args.input[1].content[0].text);
  assert.deepEqual(input.read_failures,[{source:releaseRead?'RELEASE_DIAGNOSTIC':'CHAT_OPERATIONAL_INCIDENTS',failure:'TIMEOUT',cause_verified:false}]);
  const ids=args.text.format.schema.properties.employee_function_id.enum;
  const ppf=input.universe_ppf;
  assert.equal(input.self_inquiry_questions,undefined);
  assert.equal(ppf.execution_authorized,false);
  assert.equal(ppf.present.original_work_id,input.source_evidence.original_work_id);
  const followup=input.universe_ppf_prior_inquiry_answer;
  if(followup){
   assert.equal(releaseRead,true);
   assert.equal(followup.prior.question,sourceQuestion);
   assert.equal(followup.evidence_sha256,input.independent_current_source_readback.provider_proof_sha256);
   assert.equal(followup.root_cause_verified,false);
   assert.equal(followup.execution_authorized,false);
   assert.equal(ppf.present.source_observed,true);
   followedSourceProof=followup.evidence_sha256;
  }
  const gate=ppf.targets.find(x=>x.subject===(releaseRead&&!followup?
   'CURRENT_SOURCE_EVIDENCE_MISSING':'SOURCE_LINEAGE_UNVERIFIED'));
  assert.equal(gate.anchor,input.evidence_sha256);
  assert.ok(args.text.format.schema.properties.inquiry_candidates.items.properties.target.enum.includes(gate.id));
  return result({status:'completed',id:'resp_isolated',output_text:JSON.stringify({
   employee_function_id:ids[0],reviewer_function_id:ids[1],
   inquiry_candidates:[{...candidate,target:gate.id,question:followup?nextQuestion:releaseRead?sourceQuestion:candidate.question}],
   diagnosis:'The current original lacks verified lineage. An unavailable incident read does not prove the underlying cause.',
   proposed_upgrade:'Compare current source evidence with the frozen shift admission ledger and reconcile any discrepancy.',
   independent_test_requirement:'Reobserve the frozen source head and the exact investigation receipt in a separate signed review.',
   limitations:'No repair or provider outcome has been independently verified.',
   blocker_class:'CONTINUITY_HANDOFF_DEFECT',next_governed_action:followup?
    'REQUALIFY_EXISTING_CONTINUITY_SOURCE':'INVESTIGATE_EXISTING_HANDOFF',
   resume_acceptance_condition:'Independently verify the same original and current source proof before resuming.'})});
 }
 if(!url.startsWith(origin+'/rest/v1/rpc/'))throw Error('External transport disabled');
 const name=url.split('/').at(-1);
 if(name==='reality_read_current_shift_execution_graph_v1')return result({status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',
  owner_id:ownerId,shift_id:shiftId,plan_fingerprint:'sha256:'+'f'.repeat(64),completion_bound:true,execution_scope_from_owner_warrant_only:true,
  new_job_created:false,installation_authorized:false,production_changed:false});
 if(name.startsWith('reality_read_'))return result({status:'OPTIONAL_CONTEXT_UNAVAILABLE'});
 assert.match(name,/^reality_[a-z0-9_]+$/);
 const params=Object.entries(args).map(([k,v])=>{assert.match(k,/^p_[a-z0-9_]+$/);return k+'=>'+literal(v)}).join(',');
 try{
  const value=JSON.parse(query('SET ROLE service_role;SELECT public.'+name+'('+params+');'));
  console.log(name,value.status);
  return result(value);
 }catch(e){failures.push(name);throw e}
};
let chatReads=0,releaseReads=0;
 const controller=createTrustedSignedWorkerReleaseControlPlaneAdapters({db,fetchImpl:async(url,init)=>{
  if(url.endsWith('/reality_read_current_shift_execution_graph_v1'))return result({
   status:'OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED',owner_id:ownerId,shift_id:shiftId,plan_fingerprint:'sha256:'+'f'.repeat(64),
   completion_bound:true,execution_scope_from_owner_warrant_only:true,selected_sources:1,new_job_created:false,
   installation_authorized:false,production_changed:false,original_job_completed_by_graph:false,jobs:[{
    source_step_index:2,source_ref:'https://github.com/maloney2323/Reality/pull/99999999',original_kind:'REAL_PR_REVIEW_ORIGINAL',
    phase:'BLOCKED',original_work_id:'work:'+'e'.repeat(32),source_proof_sha256:'sha256:'+'c'.repeat(64),
    independent_source_proof_verified:true,next_governed_action:'REQUALIFY_EXISTING_CONTINUITY_SOURCE',
    capability_installation_authorized:false,provider_effect_claimed_by_graph:false,original_job_completed_by_graph:false}]});
  if(url.endsWith('/reality_read_current_final_loop_proof_envelope_v1'))return result({
   ...JSON.parse(query('SELECT public.reality_read_current_final_loop_proof_envelope_v1(public.fid(2))')),
   schema:'reality-final-loop-canonical-proof-readback-v1',read_only:true,owner_acceptance_verified:false,
   installation_authorized:false,original_job_completed:false,production_changed:false});
  if(url.endsWith('/reality_read_qualifier_architecture_diagnostic_v1')){
   releaseReads++;throw new DOMException('temporary outage','TimeoutError');
  }
  return globalThis.fetch(url,init);
 },env:{
  ...process.env,REALITY_GOVERNED_RELEASE_SWITCH_TRIGGER_ENABLED:'true',REALITY_SIGNED_CAPABILITY_DELIVERY_ENABLED:'true',
  REALITY_VERIFIED_GITHUB_REPOSITORY:'maloney2323/Reality',REALITY_VERIFIED_VERCEL_PROJECT_ID:'prj_fixture',
  REALITY_VERIFIED_VERCEL_TEAM_ID:'team_fixture',REALITY_VERIFIED_VERCEL_RELEASE_API_TOKEN:'fixture-local-transport-only',
  REALITY_SIGNED_WORKER_CRON_JOB_ID:'7',REALITY_SIGNED_WORKER_STABLE_ALIAS:'reality-signed-worker-maloney2323-5310s-projects.vercel.app',
  REALITY_SIGNED_WORKER_TARGET_DEPLOYMENT_ID:'dpl_fixture00002',REALITY_SIGNED_WORKER_TARGET_RELEASE_SHA:'8'.repeat(40),
  REALITY_SIGNED_WORKER_TARGET_RELEASE_REF:'fixture/diagnostic',
  REALITY_SIGNED_WORKER_RELEASE_OWNER_ID:ownerId,REALITY_SIGNED_WORKER_RELEASE_SHIFT_ID:shiftId
 }});
 assert.equal(controller.ready,true);
let observed;
if(releaseRead){
 let failure;
 try{await controller.readDirection({ownerId,shiftId})}catch(error){failure=error}
 assert.equal(releaseReads,2);
 const confirm=()=>controller.confirmedDiagnosticReadFailure(failure);
 assert.equal(confirm(),'TIMEOUT');
 observed={db,ownerId,shiftId,source:'RELEASE_DIAGNOSTIC',failure:confirm(),confirm};
}else{
 const readers=[{id:'operational_incidents',read:()=>{chatReads++;return new Promise(()=>{})},validate:Boolean,fallback:null}];
 const initial=await collectOptionalChatEvidence(readers,{timeoutMs:10});
 observed={db,ownerId,shiftId,...incidentReadCheck(initial,readers,10)};
}
const count=()=>Number(query('SELECT count(*) FROM net.fake_requests'));
assert.equal(count(),0);
assert.equal((await returnConfirmedEvidenceRead({...observed,confirm:async()=>null})).wake_queued,false);
const first=await returnConfirmedEvidenceRead(observed);
assert.equal(first.wake_queued,true,JSON.stringify(first));
assert.equal(releaseRead?releaseReads:chatReads,2);
assert.equal((await returnConfirmedEvidenceRead(observed)).wake_queued,false);
assert.equal(count(),1);
async function deliver(id,expected){
 const headers=JSON.parse(query('SELECT headers FROM net.fake_requests WHERE id='+id));
 const res={setHeader(){return this},status(n){this.code=n;return this},json(value){this.value=value;return this}};
 await worker({method:'POST',body:{},headers:{...headers,authorization:headers.Authorization}},res);
 console.log('Signed worker',id,res.code,res.value.status);
 assert.equal(res.code,200);assert.equal(res.value.status,expected);
 for(const key of ['original_job_completed','production_changed','installation_authorized','execution_authorized','replay_authorized','new_shift_started'])
  assert.equal(res.value[key],false,key);
}
await deliver(1,'DIAGNOSTIC_INVESTIGATION_RECORDED_INDEPENDENT_REVIEW_REQUIRED');
assert.equal(count(),2,'lease release must automatically request the independent review');
const readsAfterInvestigation=sourceReads;
assert.equal(readsAfterInvestigation,releaseRead?3:2,'investigator must confirm the usable provider source before saving');
// Read the stored proposal independently before delivering the reviewer wake.
const saved=JSON.parse(query(`SELECT json_build_object('diagnosis',diagnosis,'proof',independent_test_requirement,
 'route',proposed_upgrade,'limitations',limitations)
 FROM reality_internal.owner_shift_continuity_incidents_v1 WHERE investigation_receipt_sha256 IS NOT NULL`));
for(const text of [releaseRead?nextQuestion:candidate.question,candidate.hypothesis,candidate.alternative,'SOURCE_LINEAGE_UNVERIFIED'])
 assert.ok(saved.diagnosis.includes(text));
for(const text of [candidate.falsifying_observation,candidate.if_disproved])assert.ok(saved.proof.includes(text));
if(releaseRead){
 assert.match(followedSourceProof,/^sha256:[a-f0-9]{64}$/);
 assert.ok(saved.limitations.includes(followedSourceProof));
 assert.ok(saved.limitations.includes(sourceQuestion));
 assert.match(saved.route,/^\[GOVERNED_ACTION:REQUALIFY_EXISTING_CONTINUITY_SOURCE\]/);
 console.log('PPF readback changed question and governed recommendation on the same incident; no authority granted');
}
console.log('PPF question, rival explanations and falsification evidence read back before independent review');
await deliver(2,'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN');
assert.equal(modelCalls,releaseRead?2:1);
assert.equal(sourceReads-readsAfterInvestigation,2,'reviewer must independently read and confirm the source');
assert.deepEqual(failures,[]);
assert.equal(query(`SELECT count(*) FROM reality_internal.shift_continuity_independent_reviews_v1 r
 JOIN reality_internal.owner_shift_continuity_incidents_v1 i USING(incident_id,owner_id,shift_id,investigation_receipt_sha256)
 JOIN reality_internal.final_loop_resume_events_v1 ev ON ev.event_id=r.review_event_id AND ev.state='SHADOW_OBSERVED'
 JOIN reality_internal.final_loop_resume_events_v1 prev ON prev.source_receipt_sha256=i.evidence_sha256 AND prev.state='SHADOW_OBSERVED'
 WHERE i.investigation_attempts=1 AND r.status='SOURCE_MATCHED_NEEDS_FROZEN_TEST' AND r.receipt_sha256 IS NOT NULL
 AND prev.governed_wake_worker_run_id<>r.worker_run_id AND r.worker_run_id=ev.governed_wake_worker_run_id`),'1');
assert.equal(query("SELECT count(*) FROM reality_internal.signed_worker_actual_runs_v1 WHERE status='COMPLETED'"),'2');
assert.equal(query('SELECT count(*) FROM reality_internal.governed_original_independent_final_receipts_v1'),'0');
assert.equal(query(`SELECT count(*) FROM reality_internal.owner_internal_maintenance_jobs_v1 m
 JOIN reality_internal.shift_continuity_independent_reviews_v1 r ON r.incident_id=m.incident_id
 JOIN reality_internal.owner_continuity_qualification_routes_v1 q ON q.owner_id=m.owner_id AND q.source_ref=m.source_ref
 WHERE m.origin_shift_id=r.shift_id AND m.original_customer_work_id=r.original_work_id
 AND m.independent_review_receipt_sha256=r.receipt_sha256 AND m.investigation_receipt_sha256=r.investigation_receipt_sha256
 AND q.reconciliation_snapshot#>>'{independently_reviewed_diagnostic_input,review_receipt_sha256}'=r.receipt_sha256
 AND m.phase='BLOCKED_NEEDS_OWNER_AUTHORITY' AND NOT m.production_changed AND NOT m.original_job_completed
 AND NOT m.external_action_authorized_by_discovery AND NOT m.installation_authorized_by_discovery
`),'1');
const direction=JSON.parse(query('SET ROLE service_role; SELECT public.reality_read_qualifier_architecture_diagnostic_v1(public.fid(2))'));
if(delegated){
 assert.equal(direction.diagnostic_test_preparation_v1,true,direction.status);
 assert.equal(direction.execution_authorized,false);
 assert.equal(direction.diagnostic_review_receipt_sha256,query('SELECT receipt_sha256 FROM reality_internal.shift_continuity_independent_reviews_v1'));
 assert.equal(count(),3,'one preparation request should follow release of the review lease');
 assert.equal(query(`SELECT count(*) FROM net.fake_requests req
  JOIN reality_internal.governed_worker_release_approvals_v1 p ON p.request_id::text=req.payload->>'request_id'
  JOIN reality_internal.shift_continuity_independent_reviews_v1 r ON r.owner_id=p.owner_id AND r.shift_id=p.shift_id
  WHERE req.id=3 AND req.target LIKE '%/api/reality/governed-worker-release-control-plane'
  AND req.payload->>'intent'='PREPARE_DIAGNOSTIC_REVIEW_SUCCESSOR' AND req.payload->>'signature'~'^[a-f0-9]{64}$'
  AND p.activation_dispatch->'review_preparation' @> jsonb_build_object('state','QUEUED','network_request_id',req.id,
   'diagnostic_review_receipt_sha256',r.receipt_sha256,'investigation_receipt_sha256',r.investigation_receipt_sha256,
   'execution_authorized',false,'production_changed',false)`),'1');
 // Simulate duplicate notification while the response is outstanding.
 query('SELECT reality_internal.notify_benchmark_diagnostic_review_preparation_v1(public.fid(6))');
 // The controller must authenticate the actual queued payload once, not a
 // hand-written substitute. Deliberately no alias assignment or external CI.
 const transport=JSON.parse(query('SELECT payload FROM net.fake_requests WHERE id=3'));
 assert.equal(await controller.authenticateBenchmarkTransport({...transport,signature:'0'.repeat(64)}),null);
 const auth=await controller.authenticateBenchmarkTransport(transport);
 assert.equal(auth?.status,'EXACT_BENCHMARK_RELEASE_TRANSPORT_AUTHENTICATED');
 assert.equal(auth.diagnostic_review_receipt_sha256,direction.diagnostic_review_receipt_sha256);
 assert.equal(auth.investigation_receipt_sha256,query('SELECT investigation_receipt_sha256 FROM reality_internal.shift_continuity_independent_reviews_v1'));
 assert.equal(auth.preparation_only,true);
 assert.equal(auth.execution_authorized,false);
 assert.equal(await controller.authenticateBenchmarkTransport(transport),null);
 assert.deepEqual(failures,[]);
}else{
 assert.equal(query('SELECT reality_internal.read_qualified_diagnostic_test_scope_v1(public.fid(2),NULL,NULL) IS NULL'),'t');
 assert.equal(direction.diagnostic_test_preparation_v1,undefined);
}
assert.equal((await returnConfirmedEvidenceRead(observed)).wake_queued,false);
assert.equal(count(),delegated?3:2);
console.log(observed.source,'One confirmed outage, one investigation, one independent source review, one maintenance obligation.',
 delegated?'One signed preparation authenticated. Duplicate rejected.':'No delegation, no test preparation.','Original remains open.');
