import {deliverSignedEmployeeInquiry} from '../src/reality-exact-employee-inquiry-delivery-v1.js';
import {verifyCanonicalGovernedWakeDelivery,parseFinalLoopGovernedWake} from '../src/reality-governed-auto-trigger-v1.0.js';
// Uses the workflow's disposable PostgreSQL. Delivery authorization,
// source evidence, and model output are fixtures; storage is not.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {generateExactSignedEmployeeTemporalInquiry as inquire}
 from '../src/reality-dynamic-employee-inquiry-worker-v1.js';

const pg=sql=>execFileSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1'],{
 input:sql,encoding:'utf8'
}).trim();
const asText=value=>"convert_from(decode('"+Buffer.from(value).toString('hex')+"','hex'),'UTF8')";
const json=value=>asText(JSON.stringify(value))+'::jsonb';
const inquiryScope={
 event_id:'10000000-0000-4000-8000-000000000001',owner_id:'20000000-0000-4000-8000-000000000002',
 shift_id:'30000000-0000-4000-8000-000000000003',worker_run_id:'40000000-0000-4000-8000-000000000004',
 original_work_id:'work:'+'a'.repeat(32),employee:'Avery',source_ref:'https://github.com/fixture/operations/issues/1',
 continuity_revision:3,continuity_head_sha256:'sha256:'+'b'.repeat(64),source_receipt_sha256:'sha256:'+'c'.repeat(64)
};
const retryScope={...inquiryScope,worker_run_id:'50000000-0000-4000-8000-000000000005'};
const claim_id='60000000-0000-4000-8000-000000000006';
const noEffects={execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const read=scope=>{
 const out=pg('select reality_internal.read_exact_employee_inquiry_decision_v1('+json(scope)+');');
 return out?JSON.parse(out):null;
};
const append=(scope,basis,decision)=>JSON.parse(pg(
 'select reality_internal.append_exact_employee_inquiry_decision_v1('+json(scope)+','+
 asText(claim_id)+'::uuid,'+asText(basis)+','+asText(JSON.stringify(decision))+');'
));
const claim=(scope,kind='EMPLOYEE_INQUIRY_EVIDENCE_ONLY')=>JSON.parse(pg(
 'select reality_internal.claim_exact_employee_inquiry_delegation_v1('+json(scope)+','+asText(kind)+');'
));
const record=({claim_id,basis_sha256,decision},current=basis_sha256,scope=inquiryScope)=>JSON.parse(pg(
 'select reality_internal.record_exact_employee_inquiry_under_delegation_v1('+json(scope)+','+
 asText(claim_id)+'::uuid,'+asText(basis_sha256)+','+asText(current)+','+asText(JSON.stringify(decision))+');'
));
const seedCondition=scope=>pg(
 'insert into reality_internal.final_loop_resume_conditions_v1 ('+
 'shift_id,owner_id,original_work_id,source_ref,subscribed_receipt_sha256,continuity_head_sha256,'+
 'continuity_revision,next_qualified_action,unresolved_proof_gates,proposed_transition) select '+
 [asText(scope.shift_id)+'::uuid',asText(scope.owner_id)+'::uuid',asText(scope.original_work_id),
 asText(scope.source_ref),asText(scope.source_receipt_sha256),asText(scope.continuity_head_sha256),
 scope.continuity_revision,"'REQUALIFY_SOURCE_ONLY'","'[]'::jsonb","'SUSPEND'"].join(',')+';'
);
const daily=()=>pg('select daily_reserved from reality_internal.owner_routine_delegations_v1;');
assert.equal(claim(inquiryScope).model_inquiry_authorized,false);
pg("insert into reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at,max_daily_inquiries) values ("+
 asText(inquiryScope.owner_id)+"::uuid,true,clock_timestamp(),clock_timestamp()+interval '1 hour',1);");
assert.equal(claim(inquiryScope,'DIAGNOSTIC').model_inquiry_authorized,false);
assert.equal(claim({...inquiryScope,owner_id:claim_id}).model_inquiry_authorized,false);
assert.equal(claim(inquiryScope).model_inquiry_authorized,false);
assert.equal(daily(),'0');
seedCondition(inquiryScope);
let modelCalls=0,writes=0,original;
const initial=await inquire({
 scope:inquiryScope,
 claimExact:async scope=>claim(scope),
 readExact:async scope=>({...scope,...noEffects,model_inquiry_authorized:true,status:'EXACT_EMPLOYEE_INQUIRY_EVIDENCE_CURRENT',
  objective:'Complete the approved synthetic delivery.',
  observations:[{...inquiryScope,observation:'Both batches arrived; the supporting receipts are available.'}]}),
 review:async()=>{modelCalls++;return {mode:'defer',reason:'The receipts support stopping this inquiry.',next_step:'',evidence_ids:['evidence_1']};},
 recordExact:async input=>{
  writes++;
  assert.equal(daily(),'1');
  assert.equal(claim(retryScope).model_inquiry_authorized,false);
  assert.equal(claim({...retryScope,event_id:claim_id}).model_inquiry_authorized,false);
  assert.equal(record(input,'sha256:'+'f'.repeat(64)).status,'EXACT_INQUIRY_WRITE_WITHHELD');
  pg('update reality_internal.owner_routine_delegations_v1 set enabled=false;');
  assert.equal(record(input).status,'EXACT_INQUIRY_WRITE_WITHHELD');
  pg('update reality_internal.owner_routine_delegations_v1 set enabled=true;');
  original=record(input);
  assert.equal(original.status,'EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED');
  throw new Error('fixture: worker loses the response after the PostgreSQL commit');
 }
});
assert.equal(initial.reason,'EXACT_INQUIRY_RESULT_UNCONFIRMED_NO_REPLAY');
const retry=await inquire({
 scope:retryScope,
 claimExact:async scope=>claim(scope),
 readExact:async()=>assert.fail('recovery read live evidence'),
 review:async()=>{modelCalls++;assert.fail('recovery called the model');},
 recordExact:async()=>{writes++;assert.fail('recovery attempted to write');}
});
assert.equal(retry.status,'EXACT_EMPLOYEE_INQUIRY_DEFERRED');
assert.equal(retry.recovered_from_ledger,true);
assert.equal(retry.receipt_sha256,original.receipt_sha256);
assert.equal(read(retryScope).recorded_receipt.worker_run_id,inquiryScope.worker_run_id);
assert.deepEqual(retry.decision,original.decision);
assert.equal(modelCalls,1);
assert.equal(writes,1);
assert.equal(daily(),'1');
assert.equal(read({...retryScope,continuity_revision:4}),null);
assert.equal(read({...retryScope,owner_id:claim_id}),null);
assert.equal(read({...retryScope,source_receipt_sha256:retryScope.continuity_head_sha256}),null);
assert.equal(append(retryScope,original.basis_sha256,{...original.decision,reason:'Different decision.'}).status,
 'EXACT_INQUIRY_ALREADY_RECORDED');
assert.equal(read(retryScope).recorded_receipt.decision.reason,original.decision.reason);
assert.equal(pg('select count(*) from reality_internal.exact_employee_inquiry_decisions_v1;'),'1');
assert.equal(pg("select has_function_privilege('service_role','reality_internal.append_exact_employee_inquiry_decision_v1(jsonb,uuid,text,text)','EXECUTE');"),'f');
assert.equal(pg("select has_function_privilege('authenticated','reality_internal.read_exact_employee_inquiry_decision_v1(jsonb)','EXECUTE');"),'f');
console.log('A new worker recovered one committed advisory decision without retrying the model or changing the receipt.');

const stale={...inquiryScope,event_id:'70000000-0000-4000-8000-000000000007',
 original_work_id:'work:'+'d'.repeat(32)};
seedCondition(stale);
pg('update reality_internal.owner_routine_delegations_v1 set max_daily_inquiries=2;');
const staleClaim=claim(stale);
assert.equal(staleClaim.status,'EXACT_EMPLOYEE_INQUIRY_LEASED');
const oldBasis=original.basis_sha256;
pg('update reality_internal.final_loop_resume_conditions_v1 set continuity_revision=continuity_revision+1 '+
 'where original_work_id='+asText(stale.original_work_id)+';');
assert.equal(record({claim_id:staleClaim.claim_id,basis_sha256:oldBasis,decision:original.decision},oldBasis,stale).status,
 'EXACT_INQUIRY_WRITE_WITHHELD');
assert.equal(read(stale),null);
assert.equal(pg('select count(*) from reality_internal.exact_employee_inquiry_decisions_v1;'),'1');
console.log('Native Continuity revision advanced; matching stale worker hashes could not commit a decision.');

const transport={...stale,original_work_id:'work:'+'e'.repeat(32),
 release_sha:'f'.repeat(40),plan_fingerprint:oldBasis};
const lease='73000000-0000-4000-8000-000000000007';
const {release_sha,plan_fingerprint,worker_run_id,...pinned}=transport;
seedCondition(pinned);
pg("update reality_internal.final_loop_resume_conditions_v1 set unresolved_proof_gates="+
 json(['FIXTURE_PRIOR_PROOF_GAP'])+" where original_work_id="+asText(pinned.original_work_id)+";");
pg('update reality_internal.owner_routine_delegations_v1 set max_daily_inquiries=3;');
const quoted=value=>asText(value)+'::uuid';
pg('insert into reality_internal.governed_employee_shifts_v1 '+
 '(shift_id,owner_id,plan_fingerprint,source_observed_at,planned_start_at,planned_end_at,status) values ('+
 [quoted(pinned.shift_id),quoted(pinned.owner_id),asText(plan_fingerprint),'clock_timestamp()',
 "transaction_timestamp()-interval '1 hour'","transaction_timestamp()+interval '7 hours'","'RUNNING'"].join(',')+');');
pg("insert into reality_internal.governed_employee_completion_warrants_v1 values ("+
 [quoted(pinned.shift_id),quoted(pinned.owner_id),asText(plan_fingerprint),"'ACTIVE'"].join(',')+");");
pg("insert into reality_internal.governed_preview_shift_worker_leases_v1 "+
 "(worker_key,claim_id,claimed_at,lease_expires_at,next_wake_at) values ('preview-governed-employee-shift-worker',"+
 quoted(lease)+",clock_timestamp()-interval '1 second',clock_timestamp()+interval '2 minutes',clock_timestamp());");
const releaseScope={target_environment:'CANONICAL_BENCHMARK_PREVIEW',original_work_id:pinned.original_work_id,
 source_ref:pinned.source_ref,plan_fingerprint,employee:pinned.employee,target_deployment_id:'dpl_fixturePreview',
 independent_qualification_branch_verified:true,independent_gateway_ci_verified:true,
 exact_runtime_database_contract_verified:true,child_execution_enabled:false,parent_delivery_enabled:false,production_changed:false};
pg("insert into reality_internal.governed_worker_release_approvals_v1 values ("+
 [quoted(claim_id),quoted(pinned.owner_id),quoted(pinned.shift_id),asText(release_sha),"'CLAIMED_ONCE'",
 "'EMPLOYEE_INQUIRY_EVIDENCE_ONLY'","'reality-signed-worker-maloney2323-5310s-projects.vercel.app'",json(releaseScope),asText(oldBasis),
 "clock_timestamp()-interval '1 minute'","clock_timestamp()","'dpl_fixturePreview'"].join(',')+");");
const route=" where original_work_id="+asText(pinned.original_work_id);
pg("insert into reality_internal.owner_continuity_qualification_routes_v1(owner_id,source_ref,original_work_id,intake_family) values ("+
 [quoted(pinned.owner_id),asText(pinned.source_ref),asText(pinned.original_work_id),"'SIGNED_SHIFT_SOURCE'"].join(',')+");");
const observe=(gates,role='postgres')=>{
 const b=json({schema:'reality-governed-qualifier-cross-layer-proof-v1',owner_id:pinned.owner_id,shift_id:pinned.shift_id,
  source_ref:pinned.source_ref,original_candidate_work_id:pinned.original_work_id,source_proof_bound:true,
  lineage_packet_found:true,original_final_receipt_verified:false,execution_authorized:false,
  production_changed:false,unsatisfied_gates:gates,
  expected_acceptance_contract_sha256:'sha256:'+'b'.repeat(64),next_action:'REQUALIFY_SOURCE_ONLY'});
 pg('set role '+role+'; update reality_internal.owner_continuity_qualification_routes_v1 set reconciliation_snapshot='+b+
  ",reconciliation_receipt_sha256='sha256:'||encode(sha256(convert_to(("+b+")::text,'UTF8')),'hex'),"+
  "reconciliation_next_action='REQUALIFY_SOURCE_ONLY',reconciliation_checked_at=clock_timestamp()"+route+';');
};
const sent=()=>pg('select count(*) from net.fixture_inquiry_posts;');
const staged=()=>pg('select count(*) from reality_internal.exact_employee_inquiry_deliveries_v1;');
observe(['FIXTURE_SERVICE_ROLE_CANNOT_ORIGINATE'],'service_role');
assert.equal(staged(),'0');
pg("update reality_internal.governed_worker_release_approvals_v1 set capability_key='MAINTENANCE_ONLY';");
observe(['FIXTURE_MAINTENANCE_CANNOT_ORIGINATE']);
assert.equal(staged(),'0');
pg("update reality_internal.governed_worker_release_approvals_v1 set capability_key='EMPLOYEE_INQUIRY_EVIDENCE_ONLY';");
pg("update reality_internal.governed_worker_release_approvals_v1 set scheduled_alias='unrelated-preview-host.vercel.app';");
observe(['FIXTURE_WRONG_RELEASE_HOST_CANNOT_ORIGINATE']);
assert.equal(staged(),'0');
pg("update reality_internal.governed_worker_release_approvals_v1 set scheduled_alias='reality-signed-worker-maloney2323-5310s-projects.vercel.app';");
observe(['FIXTURE_AUTHORIZED_NEW_QUALIFIER_EVIDENCE']);
observe(['FIXTURE_AUTHORIZED_NEW_QUALIFIER_EVIDENCE']);
assert.equal(staged(),'1');
assert.equal(sent(),'0','must not preempt the active worker');
pg("update reality_internal.governed_preview_shift_worker_leases_v1 set released_at=clock_timestamp(),lease_expires_at=clock_timestamp();");
assert.equal(sent(),'1');
assert.equal(staged(),'1');
assert.equal(pg("select queued_request_id>0 from reality_internal.exact_employee_inquiry_deliveries_v1;"),'t');
const headers=JSON.parse(pg('select headers::text from net.fixture_inquiry_posts;'));
assert.match(headers['x-reality-governed-event-id'],/^[a-f0-9-]{36}$/);
pg("update reality_internal.governed_preview_shift_worker_leases_v1 set released_at=null,claimed_at=clock_timestamp()-interval '1 second',lease_expires_at=clock_timestamp()+interval '2 minutes';");
for(const run of [worker_run_id,retryScope.worker_run_id])pg(
 "insert into reality_internal.signed_worker_actual_runs_v1 (run_id,status,worker_stage) values ("+
 quoted(run)+",'STARTED','INQUIRY_TEST');");
const originalEnv={REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:pinned.owner_id,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:pinned.shift_id,VERCEL_GIT_COMMIT_SHA:release_sha,
 REALITY_EXACT_EMPLOYEE_INQUIRY_ENABLED:'true',
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'EMPLOYEE_INQUIRY_EVIDENCE_ONLY'};
const signed=parseFinalLoopGovernedWake(headers);
assert.equal(verifyCanonicalGovernedWakeDelivery(signed,originalEnv),true);
assert.equal(verifyCanonicalGovernedWakeDelivery(signed,{...originalEnv,
 REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'REQUALIFY_EXISTING_CONTINUITY_SOURCE'}),false);
assert.equal(verifyCanonicalGovernedWakeDelivery({...signed,kind:'RESUME'},originalEnv),false);
assert.equal(verifyCanonicalGovernedWakeDelivery(signed,{...originalEnv,
 REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'true'}),false);
let calls=0,dropReply=true;
const sqlAdapter=async (_db,name,p)=>{
 assert.equal(name,'reality_deliver_exact_employee_inquiry_v1');
 const args=Object.entries(p).map(([k,v])=>k+'=> '+asText(v)+(
  ['p_owner_id','p_shift_id','p_event_id','p_nonce','p_worker_run_id','p_lease_id','p_claim_id'].includes(k)?'::uuid':''));
 const persisted=JSON.parse(pg('set role service_role;select public.'+name+'('+args.join(',')+');'));
 if(p.p_phase==='record'&&dropReply){
  assert.equal(persisted.status,'EXACT_EMPLOYEE_INQUIRY_DURABLY_RECORDED');
  dropReply=false;
  throw Error('fixture: transport drops committed reply');
 }
 return persisted;
};
const workerInput={delivery:signed,workerRunId:worker_run_id,workerLeaseId:lease,call:sqlAdapter,
 review:async({evidence,universePPF})=>{
  calls++;
  const present=JSON.parse(evidence.find(r=>r.id==='evidence_1').observation);
  const past=JSON.parse(evidence.find(r=>r.id==='evidence_2').observation);
  assert.equal(past.subscribed_receipt,pinned.source_receipt_sha256);
  assert.deepEqual(past.unresolved_gates,['FIXTURE_PRIOR_PROOF_GAP']);
  assert.equal(past.proves_job_failed,false);
  assert.deepEqual(present.unsatisfied_gates,['FIXTURE_AUTHORIZED_NEW_QUALIFIER_EVIDENCE']);
  assert.notEqual(present.current_qualifier_receipt,past.subscribed_receipt);
  assert.equal(universePPF.past.receipt_ref,past.subscribed_receipt);
  assert.equal(universePPF.past.verified_outcomes,null);
  assert.equal(universePPF.present.source.status,'CURRENT_QUALIFIER_READBACK_VERIFIED');
  assert.equal(universePPF.present.source.proof_ref,present.current_qualifier_receipt);
  assert.equal(universePPF.future.kind,'PREDICTION');
  assert.equal(universePPF.future.expected_acceptance_contract_sha256,'sha256:'+'b'.repeat(64));
  assert.equal(universePPF.course_comparison.forecast_verified,false);
  assert.equal(universePPF.execution_authorized,false);
  return {...original.decision,evidence_ids:['evidence_1','evidence_2']};
 }};
assert.equal((await deliverSignedEmployeeInquiry({...workerInput,delivery:{...signed,nonce:claim_id}})).status,
 'EXACT_EMPLOYEE_INQUIRY_DELIVERY_WITHHELD');
assert.equal(calls,0);
const interrupted=await deliverSignedEmployeeInquiry(workerInput);
assert.equal(dropReply,false);
assert.equal(interrupted.reason,'EXACT_INQUIRY_RESULT_UNCONFIRMED_NO_REPLAY');
const retryLease='74000000-0000-4000-8000-000000000007';
pg("update reality_internal.signed_worker_actual_runs_v1 set status='FAILED',finished_at=clock_timestamp() where run_id="+quoted(worker_run_id)+";");
pg("update reality_internal.governed_preview_shift_worker_leases_v1 set claim_id="+quoted(retryLease)+
 ",claimed_at=clock_timestamp()-interval '1 second',lease_expires_at=clock_timestamp()+interval '2 minutes';");
pg("update reality_internal.signed_worker_actual_runs_v1 set started_at=clock_timestamp() where run_id="+quoted(retryScope.worker_run_id)+";");
const saved=await deliverSignedEmployeeInquiry({...workerInput,workerRunId:retryScope.worker_run_id,workerLeaseId:retryLease});
assert.equal(saved.status,'EXACT_EMPLOYEE_INQUIRY_DEFERRED');
assert.equal(saved.recovered_from_ledger,true);
assert.equal(calls,1);
assert.equal(sent(),'1');
pg("update reality_internal.owner_continuity_qualification_routes_v1 set reconciliation_receipt_sha256=null"+route+";");
assert.equal((await deliverSignedEmployeeInquiry({...workerInput,workerRunId:retryScope.worker_run_id,
 workerLeaseId:retryLease})).status,'EXACT_EMPLOYEE_INQUIRY_DELIVERY_WITHHELD');
assert.equal(calls,1);
console.log('Qualifier change automatically staged one exact inquiry; lease release queued one delivery, with blocked scope and no model replay.');
