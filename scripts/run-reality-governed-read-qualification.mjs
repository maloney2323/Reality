import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {interpretPrivateChatRead} from '../src/reality-model-gateway-v0.1.js';
import {generateProportionalReadOnlyReply,planAuthenticatedChatReads} from '../src/reality-chat-proportional-readonly-v1.js';
import {projectCurrentContinuitySelfVisibility,projectChatOperationalHorizon} from "../src/reality-chat-self-visibility-v1.js";

const apiKey=process.env.OPENAI_API_KEY;
if(!apiKey)throw Error('LIVE_MODEL_QUALIFICATION_CREDENTIAL_UNAVAILABLE');
const model='gpt-4.1-mini';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const shiftId=id(901);
const pastReceipt=id(902);
const first='Could you tell me where the work we already started stands now?';
const equivalent='¿En qué punto está ahora el trabajo que ya habíamos empezado?';
const cases=[
 {name:'running',message:first,status:'RUNNING'},
 {name:'alternate wording',message:equivalent,status:'RUNNING'},
 {name:'same wording, changed state',message:first,status:'AWAITING_EXACT_ORIGINAL_WORK'},
 {name:'same wording, source unavailable',message:first,missing:true},
];
const rows=[];

for(const [i,c] of cases.entries()){
 const requestId=id(i+1),ownerId=id(50),conversationId=id(51);
 const sourceRef='supabase:reality_chat_messages:'+id(i+101);
 const origin=Universe.receiveAuthenticatedOrigin({message:c.message,requestId,sourceRef,
  observedAt:'2026-12-01T00:00:00Z'});
 const calls=[];
 const fetchImpl=async(url,options)=>{
  assert.equal(url,'https://api.openai.com/v1/responses','Model-only qualification cannot contact any other provider');
  assert.equal(options.method,'POST');
  const request=JSON.parse(options.body);
  assert.equal(request.model,model);
  assert.ok(!request.tools?.length,'No provider tools are allowed in this qualification');
  const type=request.text?.format?.name||'answer';
  if(type==='reality_read_needs')assert.equal(request.store,false);
  if(calls.length>=3)throw Error('LIVE_MODEL_QUALIFICATION_CALL_BUDGET_EXCEEDED');
  // Suppress retention for test inputs and never print provider bodies.
  const response=await fetch(url,{...options,redirect:'error',body:JSON.stringify({...request,store:false})});
  const observed=await response.clone().json().catch(()=>null);
  calls.push({type,http_status:response.status,completed:observed?.status==='completed',
   response_id:typeof observed?.id==='string'?observed.id:null,model:observed?.model??null});
  if(!response.ok)throw Error('LIVE_MODEL_QUALIFICATION_PROVIDER_HTTP_'+response.status);
  return response;
 };
 const readPlan=await interpretPrivateChatRead({origin,message:c.message,requestId,sourceRef,model,apiKey,fetchImpl});
 assert.equal(calls[0]?.completed,true,'Expected completed provider classification');
 assert.equal(readPlan?.purpose,'STATUS',c.name+' requires source-backed operational status');
 const needs=planAuthenticatedChatReads({message:c.message,origin,readPlan});
 assert.equal(needs.sourceRequired,true);
 assert.equal(needs.publicResearchEnabled,false);
 assert.equal(needs.execution_authorized,false);
 const ownerContext=c.missing?{source_status:'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE',unavailable_sources:['owner_context']}:
  {currently_authorized_shift:{owner_shift_authorization_recorded:true,shift_start_command_already_satisfied:true,
    shift_status:c.status,active_owner_shift_id:shiftId}};
 const past={original_work_id:'work:'+'d'.repeat(32),receipt_id:pastReceipt,verified_at:'2026-11-29T00:00:00Z',
  installed_commit_sha:'e'.repeat(40),shift_membership_not_inferred:true};
 let observedAssessment=null;
 const result=await generateProportionalReadOnlyReply({message:c.message,requestId,sourceRef,ownerId,conversationId,
  originSignal:origin,worldlineId:'personal:chat:'+'b'.repeat(64),ownerContext,readPlan,
  comprehensiveRead:needs.comprehensiveRead,integratedClaimReview:true,model,apiKey,fetchImpl,
  recordClaimAssessment:async({assessment})=>{
   observedAssessment=assessment;
   throw Error('LIVE_QUALIFICATION_LEDGER_WRITE_DISABLED');
  },
  operationalTimeHorizon:{past:{independent_original_settlements:[past]},present:{obligations:[]}}});
 assert.equal(result.execution_authorized,false);
 assert.equal(result.installation_authorized,false);
 assert.equal(result.independent_business_outcome_verified,false);
 if(c.missing){
  assert.equal(calls.length,1,'Missing evidence must stop answer synthesis');
  assert.match(result.answer,/could not read the verified operational records/i);
  assert.doesNotMatch(result.answer,new RegExp(shiftId));
 }else{
  assert.equal(calls.length,3);
  assert.ok(calls.every(call=>call.completed&&call.response_id));
  const expected=c.status==='RUNNING'?'running':'awaiting exact original work';
  assert.ok(result.answer.includes('shift record '+shiftId+' is '+expected),c.name+' did not use exact fixture evidence');
  assert.ok(result.answer.includes(pastReceipt));
  assert.match(result.answer,/historical settlement, not current-shift completion/i);
  assert.match(result.answer,/No new work, installation or original-job completion/);
  assert.equal(observedAssessment?.publication_contract,'SOURCE_RENDERED_OPERATIONAL_REPORT');
  assert.equal(result.output_claim_assessment.durable_continuity_receipt_verified,false);
 }
 rows.push({name:c.name,classified:readPlan.purpose,source_required:needs.sourceRequired,
  fixture_status:c.status??'UNAVAILABLE',
  verified_facts:observedAssessment?.released_source_facts??[],
  answer:result.answer,execution_authorized:false,calls});
}
assert.deepEqual(rows[0].verified_facts,rows[1].verified_facts,
 'Different wording with the same evidence must publish the same verified facts');
assert.notDeepEqual(rows[0].verified_facts,rows[2].verified_facts,
 'Changed verified fixture state must change the published facts');
console.log(JSON.stringify({model,provider:'LIVE_OPENAI',evidence:'SYNTHETIC_OWNER_SCOPED_READBACK_FIXTURES',
 independent_operational_outcome_verified:false,external_actions:0,rows},null,2));

const ownerId=id(50),conversationId=id(51),secondShift=id(903);
const now='2026-12-01T00:00:00Z',original='work:'+'a'.repeat(32),settled='work:'+'b'.repeat(32);
const hash='sha256:'+'a'.repeat(64);
const sourceAction='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW';
const work=(shift,workId,overrides={})=>({
 shift_id:shift,original_work_id:workId,source_ref:'https://github.com/example/fixture/issues/8',
 continuity_root_id:id(44),continuity_head_sha256:hash,guard_receipt_sha256:hash,
 qualifier_receipt_sha256:hash,continuity_revision:3,existing_shift_authorized:true,read_only:true,
 execution_authorized:false,installation_authorized:false,production_changed:false,
 unresolved_proof_gates:[],current_events:[],verified_investigation:null,verified_independent_review:null,
 active_release_observation:null,...overrides
});
const settlement={event_kind:'owner_independent_original_job_final_receipt',
 source_kind:'SERVICE_VERIFIED_OWNER_SCOPED_EXISTING_FINAL_RECEIPT_LEDGER',
 original_job_completed:true,production_changed:false,original_work_id:settled,
 independent_settlement_event_id:pastReceipt,installed_commit_sha:'e'.repeat(40),assertion_time:now};
const resume='Please pick up the unfinished work from where we left it.';
const continueCases=[
 {label:'two eligible shifts',count:2,obligations:[work(shiftId,original),work(secondShift,settled)],status:'SHIFT_CLARIFICATION_REQUIRED'},
 {label:'one eligible shift',count:1,obligations:[work(shiftId,original)],status:'EXACT_OBLIGATION_IDENTIFIED_READ_ONLY',exact:true},
 {label:'different wording, same verified state',message:'Retoma el trabajo pendiente desde el punto en que quedó.',count:1,obligations:[work(shiftId,original)],status:'EXACT_OBLIGATION_IDENTIFIED_READ_ONLY',exact:true},
 {label:'settled sibling excluded',count:1,obligations:[work(shiftId,original),work(shiftId,settled)],settlements:[settlement],status:'EXACT_OBLIGATION_IDENTIFIED_READ_ONLY',exact:true},
 {label:'settled original not replayed',count:1,obligations:[work(shiftId,settled)],settlements:[settlement],status:'SETTLED_ORIGINALS_EXCLUDED'},
 {label:'no active matching warrant',count:0,obligations:[],status:'EXECUTION_AUTHORITY_UNVERIFIED'},
 {label:'historical diagnosis, current source required',count:1,obligations:[work(shiftId,original,{
  verified_investigation:{incident_id:id(46),investigation_worker_run_id:id(47),
   investigation_receipt_sha256:hash,suspension_receipt_sha256:hash},
  qualifier_next_action:sourceAction
 })],status:'CURRENT_SOURCE_VERIFICATION_REQUIRED',exact:true}
];
const continuation=[];
for(const [i,c] of continueCases.entries()){
 const message=c.message??resume,requestId=id(200+i),sourceRef='supabase:reality_chat_messages:'+id(300+i);
 const origin=Universe.receiveAuthenticatedOrigin({message,requestId,sourceRef,observedAt:now});
 const current=projectCurrentContinuitySelfVisibility({status:'OWNER_CURRENT_CONTINUITY_SELF_VISIBILITY_READ_ONLY',
  owner_id:ownerId,owner_scope_verified:true,read_only:true,execution_authorized:false,installation_authorized:false,
  production_changed:false,observed_at:now,active_shift_count:c.count,unverified_guard_count:0,obligations:c.obligations},ownerId);
 assert.ok(current,'Canonical projection must validate the fixture');
 const horizon=projectChatOperationalHorizon({visibility:{current},settlements:c.settlements??[]});
 let provider;
 const fetchImpl=async(url,options)=>{
  assert.equal(provider,undefined,'Only one provider call per continuation case');
  assert.equal(url,'https://api.openai.com/v1/responses');
  assert.equal(options.method,'POST');
  const request=JSON.parse(options.body);
  assert.equal(request.model,model);
  assert.equal(request.store,false);
  assert.equal(request.text.format.name,'reality_read_needs');
  assert.ok(!request.tools?.length);
  const response=await fetch(url,{...options,redirect:'error'});
  const observed=await response.clone().json().catch(()=>null);
  provider={http_status:response.status,model:observed?.model,status:observed?.status,id:observed?.id};
  return response;
 };
 const readPlan=await interpretPrivateChatRead({origin,message,requestId,sourceRef,model,apiKey,fetchImpl});
 assert.equal(provider?.http_status,200,c.label);
 assert.equal(provider?.status,'completed',c.label);
 assert.ok(provider?.id,c.label);
 assert.equal(readPlan?.purpose,'CONTINUE_EXISTING_WORK',c.label);
 const needs=planAuthenticatedChatReads({message,origin,readPlan});
 assert.equal(needs.sourceRequired,true);
 assert.equal(needs.execution_authorized,false);
 const result=await generateProportionalReadOnlyReply({message,requestId,conversationId,ownerId,sourceRef,
  originSignal:origin,readPlan,worldlineId:'personal:chat:'+'b'.repeat(64),apiKey,model,fetchImpl,
  operationalTimeHorizon:horizon,runtime:async()=>{throw Error('CONTINUATION_MUST_USE_VERIFIED_SOURCE_DECISION');}});
 const {answer,...decision}=result.continuation_decision??{};
 assert.equal(decision.status,c.status,c.label);
 assert.equal(decision.execution_authorized,false);
 assert.equal(decision.installation_authorized,false);
 assert.equal(decision.replay_authorized,false);
 assert.equal(result.independent_business_outcome_verified,false);
 assert.equal(decision.shift_id,c.exact?shiftId:undefined);
 assert.equal(decision.original_work_id,c.exact?original:undefined);
 if(c.status==='SHIFT_CLARIFICATION_REQUIRED')assert.match(answer,/Which shift/);
 if(c.status==='CURRENT_SOURCE_VERIFICATION_REQUIRED')assert.match(answer,/current-source proof/);
 assert.ok(!answer.includes(settled));
 continuation.push({case:c.label,intent:readPlan.purpose,decision,provider});
}
assert.equal(new Set(continuation.map(x=>x.provider.id)).size,continueCases.length);
console.log(JSON.stringify({model,provider:'LIVE_OPENAI',evidence:'SYNTHETIC_CANONICAL_READBACK_FIXTURES',
 same_message_across_operational_states:true,independent_operational_outcome_verified:false,external_actions:0,continuation},null,2));
