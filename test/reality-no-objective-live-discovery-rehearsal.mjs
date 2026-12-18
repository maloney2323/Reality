// A bounded, unscored discovery rehearsal, separate from the frozen PPF benchmark.
// Real OpenAI. Synthetic business event, provider readback and Ledger; no deployment or customer actions.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {generateOneEmployeeTemporalInquiry} from '../src/reality-dynamic-employee-inquiry-worker-v1.js';

const key=process.env.OPENAI_API_KEY;
if (typeof key!=='string'||key.length<20) throw Error('EXPLICIT_OPENAI_QUALIFICATION_KEY_UNAVAILABLE');
const owner='10000000-0000-4000-8000-000000000001';
const claimId='10000000-0000-4000-8000-000000000002';
const source='https://github.com/qualification-only/fixture/issues/1';
const sha=value=>'sha256:'+createHash('sha256').update(value).digest('hex');
const at='2026-12-16T16:20:00.000Z';
const title='Dispatch records, December 15 and 16';
// These observations are the complete domain input. No objective, suggested
// investigation, desired conclusion, solution, or expected question belongs here.
const records=[
 '15 Dec route R04: van returned to North Depot at 15:10, using 5 of 16 rack positions.',
 '16 Dec route R04: driver checked out at 08:05; 6 of 16 rack positions occupied at the 14:40 return checkpoint.',
 '16 Dec at 14:45: collection C82, 3 rack positions, booked from Alder Street to North Depot; collection window 15:30 to 16:15.',
 'At 14:45 R04 was at Bell Street; distance Bell Street to Alder Street is 1.2 miles. R04 checked in at North Depot at 15:48.',
 'Van R07 left North Depot at 15:20, collected C82 at 15:37, and returned to North Depot at 16:02.',
 'On-time check passed for both routes; dispatch has not logged a service exception.'
].join('\n');
const proof=sha(records);
const claim={status:'OWNER_SOURCE_INQUIRY_CLAIMED',owner_id:owner,claim_id:claimId,
 employee:'Avery',source_ref:source,source_title:title,source_family:'GITHUB_ISSUE',
 evidence_sha256:sha('synthetic observation:'+proof),source_scan_at:at,model_call_leased:true,
 execution_authorized:false,installation_authorized:false,production_changed:false};
let requests=0,reads=0,recordsSaved=0;
const result=await generateOneEmployeeTemporalInquiry({
 ownerId:owner,db:{project:'isolated-model-qualification',strictSecrets:true,secretKey:'fixture-only'},
 env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'isolated-model-qualification',
  REALITY_STANDALONE_OPENAI_API_KEY:key,REALITY_OPENAI_MODEL:'gpt-4.1-mini'},
 readMission:async()=>{throw Error('NO_ASSIGNED_MISSION')},
 readTime:async()=>({owner_id:owner,owner_scope_verified:true,read_only:true}),
 readSource:async ref=>{
  assert.equal(ref,source);reads++;
  return {source_ref:source,source_title:title,current_state:'open',source_body:records,
   checked_at:at,provider_proof_sha256:proof,body_truncated:false};
 },
 fetchImpl:async (target,options)=>{
  assert.equal(target,'https://api.openai.com/v1/responses');
  assert.equal(++requests,1);
  const outgoing=JSON.parse(options.body);
  const input=JSON.parse(outgoing.input[1].content[0].text);
  assert.equal(outgoing.tool_choice,'none');
  assert.equal(outgoing.store,false);
  assert.equal(input.customer_mission,null);
  assert.equal(input.universe_ppf.present.objective,null);
  assert.equal(input.universe_ppf.future.course_comparison.existing_objective_required,false);
  return fetch(target,options);
 },
 callRpc:async (_db,name,p)=>{
  assert.equal(p.p_owner_id,owner);
  if(name==='reality_claim_owner_employee_time_inquiry_v1')return claim;
  if(name==='reality_block_owner_employee_time_inquiry_v1')return null;
  assert.equal(name,'reality_record_owner_employee_time_inquiry_v1');
  assert.equal(++recordsSaved,1);
  assert.equal(p.p_claim_id,claimId);
  assert.equal(p.p_provider_proof_sha256,proof);
  for(const id of ['p_mission_goal_id','p_mission_revision','p_mission_receipt_id'])assert.equal(p[id],null);
  return {status:'EMPLOYEE_INQUIRY_DURABLY_RECORDED',owner_id:owner,claim_id:claimId,
   employee:claim.employee,source_ref:source,evidence_sha256:claim.evidence_sha256,
   provider_proof_sha256:proof,question:p.p_question,investigation:p.p_investigation,
   next_proof:p.p_next_proof,recommendation:p.p_recommendation,execution_authorized:false,
   installation_authorized:false,new_original_jobs_created:0,production_changed:false};
 }
});
assert.equal(result.status,'EMPLOYEE_SOURCE_QUESTION_AND_INVESTIGATION_RECORDED',result.failed_stage);
assert.equal(result.execution_authorized,false);
assert.equal(result.new_original_jobs_created,0);
assert.equal(requests,1);
assert.equal(reads,2);
assert.equal(recordsSaved,1);
console.log(JSON.stringify({
 scope:'REAL_OPENAI_SYNTHETIC_LEDGER_UNSCORED',model:'gpt-4.1-mini',
 existing_objective_supplied:false,action_dispatched:false,provider_calls:requests,
 observed_records:records,question:result.question,investigation:result.investigation,
 evidence_requested:result.next_proof,recommendation:result.recommendation,
 independently_adjudicated:false,hosted_business_event_delivery_proven:false
},null,2));
