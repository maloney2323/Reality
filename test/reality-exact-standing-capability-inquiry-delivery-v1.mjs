// Run only on the disposable PostgreSQL fixture seeded by the continuity job.
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';

assert.equal(process.env.PGDATABASE,'reality_exact_standing_inquiry_delivery');
const q=x=>"'"+String(x).replaceAll("'","''")+"'";
function db(sql){
 const stdout=execFileSync('psql',['-XqAt','-v','ON_ERROR_STOP=1','-c','SET ROLE service_role; '+sql],
  {encoding:'utf8',stdio:['ignore','pipe','pipe']}).trim();
 return stdout?JSON.parse(stdout):null;
}
const owner='7a100000-0011-4000-8000-000000000001';
const choose=(key)=>db(`select jsonb_build_object('owner_id',owner_id,'claim_id',claim_id,'evidence_fingerprint',evidence_fingerprint,
 'phase',phase,'inquiry_receipt_sha256',inquiry_receipt_sha256,'event_id',exact_event_id,
 'model_admitted',(exact_model_admitted_at is not null)) from reality_internal.owner_capability_employee_schedule_v1
 where owner_id=${q(owner)}::uuid and capability_key=${q(key)}`);
const original=choose('fixture-1'), higherPriority=choose('fixture-4');
assert.equal(original.phase,'CLAIMED_FOR_ROLE_TRIAGE');
assert.equal(higherPriority.phase,'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF');
const sha=n=>'sha256:'+n.repeat(64);
const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 VERCEL_DEPLOYMENT_ID:'fixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
 REALITY_CHAT_RECEIPT_HMAC_KEY:'synthetic-fixture-seal',REALITY_STANDALONE_OPENAI_API_KEY:'not-a-real-openai-key-for-fixture',
 REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION:JSON.stringify({owner,event:higherPriority.event_id,
  attestation:'a'.repeat(64),source_system:'fixture-business',source_ref:'provider:fixture-business:observation',
  receipt:sha('b'),scope_revision:sha('c'),expires_at:'2026-12-19T00:00:00Z',standing_capability_inquiry:true})};
const topic='reality-universe-external-evidence-v1';
const events=[],parents=[],observed=[];
let writes=0,reads=0,models=0,childAttempts=0;const childKeys=[];
const host=await configureIsolatedExternalUniverse({env,now:()=>Date.parse('2026-12-18T23:00:00Z'),
 readDatabase:()=>({url,project,strictSecrets:true,secretKey:'fake-fixture-db-key'}),
 makeQueue:()=>({handleNodeCallback:fn=>fn,async send(channel,notice,options){
  assert.equal(channel,topic);
  if(notice.kind==='COMMIT_EXACT_STANDING_CAPABILITY_SCHEDULE'){
   assert.equal(options.idempotencyKey,'standing-schedule:'+notice.intent_id);
   assert.deepEqual(Object.keys(notice).sort(),['claim_id','evidence_fingerprint','intent_id','kind','owner_id']);
   parents.push(notice);
   return {messageId:'fixture-parent'};
  }
  assert.equal(options.idempotencyKey,'standing-inquiry:'+choose('fixture-1').event_id);
  childKeys.push(options.idempotencyKey);
  if(++childAttempts===1)throw Error('fixture stops before child publication is accepted');
  events.push(notice);
  return {messageId:'fixture-delivery'};
 }}),
 async fetchImpl(target,options){
  if(target===url+'/rest/v1/rpc/reality_exact_standing_schedule_intent_v1'){
   const {p_operation:op,p_request:packet}=JSON.parse(options.body);
   const value=db(`select public.reality_exact_standing_schedule_intent_v1(
    ${q(op)}::text,${q(JSON.stringify(packet))}::jsonb)`);
   return {ok:true,status:200,json:async()=>value};
  }
  if(target===url+'/rest/v1/rpc/reality_prepare_exact_standing_capability_inquiry_v1'){
   const {p_owner_id:o,p_claim_id:c,p_evidence_fingerprint:f}=JSON.parse(options.body);
   return {ok:true,status:200,json:async()=>db(`select public.reality_prepare_exact_standing_capability_inquiry_v1(
    ${q(o)}::uuid,${q(c)}::uuid,${q(f)}::text)`)};
  }
  if(target===url+'/rest/v1/rpc/reality_exact_standing_capability_inquiry_v1'){
   const {p_operation:op,p_payload:packet}=JSON.parse(options.body);
   const result=db(`select public.reality_exact_standing_capability_inquiry_v1(
    ${q(op)}::text,${q(JSON.stringify(packet))}::jsonb)`);
   observed.push({op,status:result.status,receipt:result.inquiry_receipt_sha256});
   if(op==='record'){
    writes++;
    assert.equal(result.status,'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED');
    throw Error('fixture drops acknowledgment after the real write commits');
   }
   return {ok:true,status:200,json:async()=>result};
  }
  if(target==='https://api.github.com/repos/maloney2323/Reality/issues/1'){
   reads++;
   return {ok:true,json:async()=>({number:1,html_url:'https://github.com/maloney2323/Reality/issues/1',
    state:'open',title:'Standing inquiry fixture',updated_at:'2026-12-18'})};
  }
  if(target==='https://api.openai.com/v1/responses'){
   models++;
   const request=JSON.parse(options.body);
   assert.equal(request.tool_choice,'none');
   return {ok:true,json:async()=>({id:'resp_native_fixture',status:'completed',output_text:JSON.stringify({
    question:'Which independent source can establish whether this issue remains current?',
    findings:'This simulated source alone does not establish a real missing capability.',
    next_evidence_action:'Ask the independent reviewer to find a separate authoritative observation.',
    disposition:'CURRENT_PROVIDER_SOURCE_ONLY'})})};
  }
  // Optional customer mission is intentionally unavailable.
  throw Error('fixture grants no other connection');
 }});
const loc={owner_id:owner,claim_id:original.claim_id,evidence_fingerprint:original.evidence_fingerprint};
const proposal={p_owner_id:loc.owner_id,p_claim_id:loc.claim_id,p_evidence_fingerprint:loc.evidence_fingerprint,
 p_function_id:'fixture_investigator',p_employee:'Investigator',p_reviewer_function_id:'fixture_verified_reader',
 p_reviewer:'Reviewer',p_rationale:'Fixture rationale with sufficient detail for the exact inquiry.',
 p_scope:'Fixture scope with no original customer job execution.',
 p_test_requirement:'Fixture independent test requirement for source observations.',
 p_limitations:'Fixture limits preserve uncertainty.',p_estimate_low:30,p_estimate_high:60,
 p_model_response_id:'resp_fixture_source_triage'};
assert.equal((await host.queueStandingSchedule(proposal)).status,'STANDING_SCHEDULE_COMMIT_ACCEPTED');
assert.equal(parents.length,1);
assert.equal(choose('fixture-1').phase,'CLAIMED_FOR_ROLE_TRIAGE');
assert.equal(events.length,0);
assert.equal((await host.callback({...parents[0],intent_id:higherPriority.event_id},{topicName:topic})).status,
 'EXACT_STANDING_SCHEDULE_INTENT_HELD');
assert.equal(choose('fixture-1').phase,'CLAIMED_FOR_ROLE_TRIAGE');
await assert.rejects(host.callback(parents[0],{topicName:topic}),/before child publication/);
const stillPending=choose('fixture-1');
assert.equal(stillPending.phase,'INQUIRY_SCHEDULED_REQUIRES_INDEPENDENT_GAP_PROOF');
assert.equal(stillPending.inquiry_receipt_sha256,null);
assert.equal(events.length,0);
assert.deepEqual([reads,models,writes],[0,0,0]);
assert.equal((await host.callback(parents[0],{topicName:topic})).status,'STANDING_INQUIRY_DELIVERY_ACCEPTED');
assert.equal(events.length,1);
assert.equal(events[0].event_id,stillPending.event_id);
assert.equal(new Set(childKeys).size,1);
assert.equal(Object.hasOwn(events[0],'worker_lease_id'),false);
assert.equal((await host.callback({...events[0],claim_id:higherPriority.claim_id},{topicName:topic})).status,
 'EXACT_STANDING_INQUIRY_HELD');
assert.equal(models,0);
for(let i=0;i<2;i++){
 assert.deepEqual(await host.callback(events[0],{topicName:topic}),
  {status:'OWNER_SCHEDULED_CAPABILITY_INQUIRY_RECORDED',execution_authorized:false});
}
assert.equal((await host.callback(parents[0],{topicName:topic})).status,'EXACT_STANDING_SCHEDULE_ALREADY_DELIVERED');
assert.equal(events.length,1);
const settled=choose('fixture-1');
assert.equal(settled.phase,'INQUIRY_RECORDED_NEEDS_INDEPENDENT_GAP_PROOF');
assert.equal(settled.model_admitted,true);
assert.equal(observed.filter(x=>x.op==='claim'&&x.status==='OWNER_SCHEDULED_CAPABILITY_INQUIRY_LEASED').length,1);
assert.deepEqual(observed.filter(x=>x.op==='readback'&&x.receipt).map(x=>x.receipt),
 [settled.inquiry_receipt_sha256,settled.inquiry_receipt_sha256]);
assert.deepEqual(choose('fixture-4'),higherPriority);
assert.deepEqual([reads,models,writes],[1,1,1]);
assert.equal(db(`select to_jsonb(daily_reserved) from reality_internal.owner_routine_delegations_v1 where owner_id=${q(owner)}::uuid`),1);
const revokeBeforeCommit=choose('fixture-2');
assert.equal((await host.queueStandingSchedule({...proposal,p_claim_id:revokeBeforeCommit.claim_id,
 p_evidence_fingerprint:revokeBeforeCommit.evidence_fingerprint})).status,'STANDING_SCHEDULE_COMMIT_ACCEPTED');
assert.equal(parents.length,2);
db(`select public.reality_set_owner_routine_delegation_v1(${q(owner)}::uuid,false)`);
assert.equal((await host.callback(parents[1],{topicName:topic})).status,'EXACT_STANDING_SCHEDULE_INTENT_HELD');
assert.equal(choose('fixture-2').phase,'CLAIMED_FOR_ROLE_TRIAGE');
assert.equal(events.length,1);
console.log('Verified automatic schedule publication recovery before child delivery and original receipt recovery after commit, against disposable PostgreSQL with simulated queue and providers.');
