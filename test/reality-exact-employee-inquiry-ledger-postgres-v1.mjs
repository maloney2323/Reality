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
