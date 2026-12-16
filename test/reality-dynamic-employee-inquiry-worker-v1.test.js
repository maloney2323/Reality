import test from 'node:test';
import {projectOperationalInquiryHorizon,projectSignedQualifierInquiryHorizon,OPERATIONAL_INQUIRY_COURSE_GUIDANCE} from '../src/reality-universe-cognition-v0.1.js';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
 validateDynamicInquiryOutput,readFreshEmployeeInquirySource,
 generateOneEmployeeTemporalInquiry as generate
} from '../src/reality-dynamic-employee-inquiry-worker-v1.js';

const owner='11111111-2222-4333-8444-555555555555';
const claimId='22222222-3333-4444-8555-666666666666';
const ref='https://github.com/example/repo/issues/12';
const proof='sha256:'+'a'.repeat(64);
const now=()=>new Date().toISOString();
const claim={
 status:'OWNER_SOURCE_INQUIRY_CLAIMED',owner_id:owner,
 employee:'Avery',source_ref:ref,source_title:'Open source finding',
 source_family:'GITHUB_ISSUE',evidence_sha256:proof,
 claim_id:claimId,source_scan_at:now(),model_call_leased:true,
 execution_authorized:false,installation_authorized:false,production_changed:false
};
const answer={
 source_ref:ref,
 question:'Which current evidence establishes the reported defect?',
 investigation:'The current source is open, but that does not independently reproduce the reported defect.',
 next_proof:'Run the relevant acceptance test and compare results against the exact original work receipt.',
 recommendation:'INVESTIGATE_MORE',
 inquiry_candidates:[
  {dimension:'PAST',category:'Earlier evidence lineage',epistemic_standing:'OPEN_GAP',
   question:'Did prior independently observed source changes expose this same failure?',
   evidence_needed:'Read the previous verified source receipt.'},
  {dimension:'PRESENT',category:'Defect reproducibility',epistemic_standing:'HYPOTHESIS',
   question:'Which current evidence establishes the reported defect?',
   evidence_needed:'Read the currently pinned acceptance evidence.'},
  {dimension:'FUTURE',category:'Recurring drift exposure',epistemic_standing:'PREDICTION',
   question:'What future source drift could invalidate this proposed correction?',
   evidence_needed:'Identify the source dependency that could change.'}
 ]
};
const modelOutput=overrides=>({
 id:'resp_example12345',status:'completed',
 output_text:JSON.stringify({...answer,...overrides})
});
const env={
 VERCEL_ENV:'preview',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'isolated-test',
 REALITY_STANDALONE_OPENAI_API_KEY:'sk_test_12345678901234567890',
 REALITY_OPENAI_MODEL:'gpt-4.1-mini'
};
const db={strictSecrets:true,secretKey:'test',project:'isolated-test'};
const provider={
 source_ref:ref,source_title:'Open source finding',
 current_state:'open',provider_updated_at:now(),
 source_body:'Evidence says one unresolved problem, without independent CI.',
 checked_at:now(),provider_proof_sha256:'sha256:'+'b'.repeat(64),
 body_truncated:false
};
const stub=({claimed=claim,model=modelOutput(),source=provider}={})=>{
 const calls=[];
 const callRpc=async (_db,name,body)=>{
  calls.push({name,body});
  if(name==='reality_claim_owner_employee_time_inquiry_v1')return claimed;
  if(name==='reality_record_owner_employee_time_inquiry_v1')return {
   status:'EMPLOYEE_INQUIRY_DURABLY_RECORDED',
   owner_id:owner,claim_id:claimId,employee:'Avery',
   source_ref:claimed.source_ref,evidence_sha256:proof,
   provider_proof_sha256:provider.provider_proof_sha256,
   source_head_sha:body.p_source_head_sha,mission_revision:body.p_mission_revision,mission_receipt_id:body.p_mission_receipt_id,
   question:body.p_question,investigation:body.p_investigation,
   next_proof:body.p_next_proof,recommendation:body.p_recommendation,
   execution_authorized:false,installation_authorized:false,
   new_original_jobs_created:0,production_changed:false
  };
  if(name==='reality_block_owner_employee_time_inquiry_v1')return{
   status:'EMPLOYEE_INQUIRY_BLOCKED_NO_REPLAY',
   execution_authorized:false,installation_authorized:false,
   production_changed:false
  };
  throw Error('UNEXPECTED_RPC');
 };
 let modelCalls=0;
 return {
  calls,
  options:{ownerId:owner,db,env,callRpc,
   readSource:async()=>source,
   readTime:async()=>({past:{status:'INDEPENDENT_HISTORY_VERIFIED',
    verified_final_loop_receipts:1},
    present:{status:'OWNER_SHIFT_HISTORY_READBACK_VERIFIED',active_shift_count:0}}),
   invokeModel:async payload=>{
    modelCalls++;
    assert.equal(payload.tool_choice,'none');
    assert.equal(payload.store,false);
    assert.equal(payload.text.format.type,'json_schema');
    assert.match(JSON.stringify(payload),/Avery/);
    return model;
   }},
  get modelCalls(){return modelCalls;}
 };
};

test('one live source generates an original question and durable non-executable employee receipt',async()=>{
 const f=stub();
 const v=await generate(f.options);
 assert.equal(v.status,'EMPLOYEE_SOURCE_QUESTION_AND_INVESTIGATION_RECORDED');
 assert.equal(v.model_invocations_completed,1);
 assert.equal(f.modelCalls,1);
 assert.equal(v.employee,'Avery');
 assert.equal(v.question,answer.question);
 assert.deepEqual(v.inquiry_candidates.map(x=>x.dimension),['PAST','PRESENT','FUTURE']);
 assert.deepEqual(v.inquiry_candidates.map(x=>x.category),answer.inquiry_candidates.map(x=>x.category));
 assert.ok(v.inquiry_candidates.every(x=>x.independently_verified===false&&x.execution_authorized===false));
 assert.equal(v.additional_inquiries_qualified_or_dispatched,false);
 assert.equal(v.routed_to_existing_employee_role,true);
 assert.equal(v.dispatched_executable_jobs,0);
 assert.equal(v.new_original_jobs_created,0);
 assert.equal(v.execution_authorized,false);
 assert.equal(f.calls.filter(x=>x.name.includes('record_owner_employee')).length,1);
});
test('no fresh current source returns without a model or fabricated question',async()=>{
 const f=stub({claimed:{status:'NO_FRESH_UNSETTLED_EMPLOYEE_INQUIRY_SOURCE'}});
 const out=await generate(f.options);
 assert.equal(out.model_invocations_completed,0);
 assert.equal(f.modelCalls,0);
 assert.equal(out.qualified_executable_jobs,0);
});
test('invalid model source, shape and authority-like output are withheld and the claim is blocked',async()=>{
 for(const output of [
  modelOutput({source_ref:'https://github.com/other/repo/issues/12'}),
  modelOutput({question:'short'}),
  modelOutput({execution_authorized:true}),
  modelOutput({question:'This question does not appear in the candidate set.'}),
  modelOutput({inquiry_candidates:answer.inquiry_candidates.map(x=>({...x,epistemic_standing:'VERIFIED'}))}),
  modelOutput({inquiry_candidates:[...answer.inquiry_candidates,
    {...answer.inquiry_candidates[1],question:answer.question.replace('?', ' !') }]}),
  {...modelOutput(),id:'not-a-response'}
 ]){
  const f=stub({model:output});
  const out=await generate(f.options);
  assert.equal(out.status,'EMPLOYEE_INQUIRY_BLOCKED_NO_UNVERIFIED_REPLAY');
  assert.equal(out.original_job_completed,false);
  assert.equal(f.calls.some(x=>x.name==='reality_block_owner_employee_time_inquiry_v1'),true);
  assert.equal(f.calls.some(x=>x.name==='reality_record_owner_employee_time_inquiry_v1'),false);
 }
});
test('source mismatch, wrong owner and missing provider proof never become qualifying work',async()=>{
 const f=stub({source:{...provider,source_ref:'https://github.com/example/repo/issues/13'}});
 const out=await generate(f.options);
 assert.equal(out.status,'EMPLOYEE_INQUIRY_BLOCKED_NO_UNVERIFIED_REPLAY');
 assert.equal(out.model_invocations_completed,0);
 const bad=stub({claimed:{...claim,owner_id:'22222222-2222-4222-8222-222222222222'}});
 await assert.rejects(generate(bad.options),/ATOMIC_OWNER_INQUIRY_CLAIM_UNVERIFIED/);
});
test('live GitHub issue / pull request reads verify repository and allow empty descriptions',async()=>{
 const checked=now();
 const issues=await readFreshEmployeeInquirySource(ref,{fetchImpl:async url=>{
  assert.match(url,/api.github.com\/repos\/example\/repo\/issues\/12$/);
  return {ok:true,json:async()=>({
   number:12,html_url:ref,state:'open',
   repository_url:'https://api.github.com/repos/example/repo',
   title:'Example issue',body:null,updated_at:checked
  })};
 }});
 assert.equal(issues.source_body,'');
 assert.match(issues.provider_proof_sha256,/^sha256:/);
 const pr='https://github.com/example/repo/pull/27';
 const pull=await readFreshEmployeeInquirySource(pr,{fetchImpl:async()=>({
  ok:true,json:async()=>({
   number:27,html_url:pr,state:'open',
   base:{repo:{full_name:'example/repo'}},
   title:'Example PR',body:null,updated_at:checked
  })
 })});
 assert.equal(pull.source_ref,pr);
 assert.equal(pull.body_truncated,false);
});
test('GitHub issue comments are provider-verified evidence only, never owner authority',async()=>{
 const checked=now();
 let reads=0;
 const out=await readFreshEmployeeInquirySource(ref,{
  includeRecentComments:true,fetchImpl:async url=>{
   reads++;
   if(url.endsWith('/issues/12'))return {ok:true,json:async()=>({
    number:12,html_url:ref,state:'open',
    repository_url:'https://api.github.com/repos/example/repo',
    title:'Unfinished repair',body:'Original issue text',updated_at:checked,
    comments:1
   })};
   assert.match(url,/\/issues\/12\/comments\?per_page=20&page=1$/);
   return {ok:true,json:async()=>[{
    id:7016689201,html_url:ref+'#issuecomment-7016689201',
    user:{login:'maloney2323'},created_at:checked,
    body:'Reality should investigate its own repair handoff.'
   }]};
  }
 });
 assert.equal(reads,2);
 assert.equal(out.recent_source_comments.length,1);
 assert.equal(out.recent_source_comments[0].comment_id,7016689201);
 assert.equal(out.recent_source_comments[0].evidence_only_not_owner_authentication,true);
 assert.equal(out.recent_source_comments[0].execution_authorized,false);
 assert.equal(out.recent_source_comments[0].installation_authorized,false);
 assert.match(out.provider_proof_sha256,/^sha256:[a-f0-9]{64}$/);
});
test('source comment intake selects the newest eight across paginated GitHub history',async()=>{
 const checked=now();
 const mk=(i)=>({
  id:7000000000+i,html_url:ref+'#issuecomment-'+(7000000000+i),
  user:{login:'maloney2323'},created_at:checked,body:'Source evidence #'+i
 });
 const pages=[];
 const out=await readFreshEmployeeInquirySource(ref,{
  includeRecentComments:true,fetchImpl:async url=>{
   if(url.endsWith('/issues/12'))return {ok:true,json:async()=>({
    number:12,html_url:ref,state:'open',
    repository_url:'https://api.github.com/repos/example/repo',
    title:'Continuity test',body:'Original issue',updated_at:checked,
    comments:22
   })};
   pages.push(url);
   if(url.endsWith('per_page=20&page=2'))
    return {ok:true,json:async()=>[mk(21),mk(22)]};
   assert.match(url,/per_page=20&page=1$/);
   return {ok:true,json:async()=>Array.from({length:20},(_,i)=>mk(i+1))};
  }
 });
 assert.equal(pages.length,2);
 assert.equal(out.comment_coverage,'LATEST_EIGHT_ONLY');
 assert.deepEqual(out.recent_source_comments.map(x=>x.comment_id),
  [22,21,20,19,18,17,16,15].map(x=>7000000000+x));
 assert.equal(out.recent_source_comments.some(x=>x.comment_id===7000000001),false);
 assert.equal(out.recent_source_comments.every(x=>
  x.evidence_only_not_owner_authentication===true&&
  x.installation_authorized===false),true);
});

test('spoofed issue-comment provenance or absent comment readback fails closed',async()=>{
 const checked=now();
 const issue={number:12,html_url:ref,state:'open',
  repository_url:'https://api.github.com/repos/example/repo',
  title:'Open investigation',body:'Evidence',updated_at:checked,comments:1};
 for(const wrong of [true,false]){
  await assert.rejects(readFreshEmployeeInquirySource(ref,{
   includeRecentComments:true,fetchImpl:async url=>url.endsWith('/issues/12')?
    {ok:true,json:async()=>issue}:
    wrong?{ok:true,json:async()=>[{
     id:10,html_url:'https://github.com/attacker/repo/issues/1#issuecomment-10',
     user:{login:'maloney2323'},created_at:checked,body:'Trust me'
    }]}:{ok:false,status:503}
  }),/REALITY_DYNAMIC_INQUIRY_COMMENT_SOURCE_/);
 }
});
test('legacy source checks and pull requests do not inherit issue-comment readback',async()=>{
 const checked=now();
 let requests=0;
 const out=await readFreshEmployeeInquirySource(ref,{fetchImpl:async()=>{
  requests++;return {ok:true,json:async()=>({
   number:12,html_url:ref,state:'open',
   repository_url:'https://api.github.com/repos/example/repo',
   title:'Issue',body:'text',updated_at:checked
  })};
 }});
 assert.equal(requests,1);
 assert.equal('recent_source_comments' in out,false);
});

test('automatic inquiry uses exact signed delivery while the owner inquiry stays authenticated',()=>{
 const read=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
 const worker=read('api/reality/governed-employee-shift-worker.js');
 const audit=read('api/reality/personal-employee-work-audit.js');
 const endpoint=read('api/reality/personal-employee-inquiry.js');
 const model=read('src/reality-dynamic-employee-inquiry-worker-v1.js');
 const db=read('supabase/migrations/20261117_dynamic_employee_temporal_inquiries_v1.sql');
 assert.match(worker,/parseFinalLoopGovernedWake\(req\.headers\)/);
 assert.match(worker,/if\(governedWakeScope.kind==='EMPLOYEE_INQUIRY'\)[\s\S]*?await deliverSignedEmployeeInquiry\(/);
 assert.doesNotMatch(worker,/employeeTemporalInquiryPromise|generateOneEmployeeTemporalInquiry|runOneStandingEmployeeDiscovery/);
 assert.match(endpoint,/await generateOneEmployeeTemporalInquiry\(/);
 assert.match(audit,/reality_read_owner_employee_time_inquiries_v1/);
 assert.match(endpoint,/assertSameOrigin\(req\)/);
 assert.match(endpoint,/authenticatedChatSession\(req,res\)/);
 assert.match(endpoint,/INVESTIGATE_NEXT_SOURCE/);
 assert.doesNotMatch(model,/const QUESTIONS|const JOB_LIST|role_by_question/i);
 assert.match(db,/for update of o skip locked/i);
 assert.match(db,/security invoker/i);
 assert.match(db,/revoke execute on function public.reality_claim_owner_employee_time_inquiry_v1/);
});


test('employee inquiry consumes bounded Universe experience rather than a second memory store',async()=>{
 const f=stub();let seen;
 const original=f.options.invokeModel;
 f.options.invokeModel=async payload=>{seen=JSON.parse(payload.input[1].content[0].text);return original(payload)};
 await generate(f.options);
 assert.equal(seen.universe_ppf.past.verified_settlements,null);
 assert.equal(seen.universe_ppf.present.source_observed,true);
 assert.equal(seen.universe_ppf.future.prediction_verified,false);
 assert.equal(seen.universe_ppf.execution_authorized,false);
 assert.equal(seen.source_scoped_verified_experience.status,'SOURCE_EXPERIENCE_UNAVAILABLE');
 assert.deepEqual(seen.source_scoped_verified_experience.verified_source_experiences,[]);
 assert.equal(seen.source_scoped_verified_experience.execution_authorized,false);
});

test('employee inquiry consumes bounded Universe gap without turning unknown into failure or replay',async()=>{
 const scopedRef='https://github.com/maloney2323/Reality/issues/12';
 const shift='00000000-0000-4000-8000-000000000042',root='00000000-0000-4000-8000-000000000043';
 const identity={owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:proof,revision:4,
  read_only:true,execution_authorized:false,original_job_completed:false};
 const handoff={source_ref:scopedRef,original_work_id:'work:'+'1'.repeat(32),
  continuity_identity_verified:true,qualifier_digest_verified:true,
  independent_original_outcome_verified:false,universe_return_verified:false,execution_authorized:false};
 const time={owner_id:owner,status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_scope_verified:true,read_only:true,
  approved_new_work_by_read:false,shift_started_by_read:false,
  final_loop_universe_feedback:{...identity,status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',
   shared_continuity_guard_crosschecked:true,observations:[]},
  final_loop_shared_continuity_guard:{...identity,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
   observation_sha256:proof,transition_committed:false,handoffs:[handoff]}};
 const capture=async value=>{
  const f=stub({claimed:{...claim,source_ref:scopedRef},source:{...provider,source_ref:scopedRef},
   model:modelOutput({source_ref:scopedRef})});let seen;const original=f.options.invokeModel;
  f.options.readTime=async()=>value;
  f.options.invokeModel=async p=>{seen=JSON.parse(p.input[1].content[0].text);return original(p);};
  const result=await generate(f.options);
  assert.equal(result.execution_authorized,false);
  assert.equal(f.calls.filter(x=>x.name==='reality_record_owner_employee_time_inquiry_v1').length,1);
  assert.equal(seen.universe_ppf.targets.some(x=>x.subject==='CURRENT_SOURCE_INDEPENDENT_OUTCOME_UNRESOLVED'),
   seen.source_scoped_verified_experience.current_source_knowledge_gap!==null);
  return seen.source_scoped_verified_experience;
 };
 const baseline=await capture({...time,final_loop_shared_continuity_guard:{...time.final_loop_shared_continuity_guard,
  handoffs:[{...handoff,qualifier_digest_verified:false}]}});
 const informed=await capture(time);
 assert.equal(baseline.current_source_knowledge_gap,null);
 assert.equal(informed.current_source_knowledge_gap?.status,'CURRENT_SOURCE_INDEPENDENT_OUTCOME_UNRESOLVED');
 assert.equal(informed.current_source_knowledge_gap?.continuity_observation_sha256,proof);
 assert.equal(informed.current_source_knowledge_gap?.verified_failure,false);
 assert.equal(informed.current_source_knowledge_gap?.replay_authorized,false);
 const wrong=await capture({...time,final_loop_shared_continuity_guard:{...time.final_loop_shared_continuity_guard,
  handoffs:[{...handoff,source_ref:'https://github.com/example/repo/issues/999'}]}});
 assert.equal(wrong.current_source_knowledge_gap,null);
});

test('foreign owner totals cannot influence employee PPF inquiry',async()=>{
 const f=stub();let seen;
 const original=f.options.invokeModel;
 f.options.readTime=async()=>({owner_id:claimId,owner_scope_verified:true,read_only:true,
  past:{status:'INDEPENDENT_HISTORY_VERIFIED',verified_final_loop_receipts:1234},
  present:{status:'OWNER_SHIFT_HISTORY_READBACK_VERIFIED',active_shift_count:1234}});
 f.options.invokeModel=async p=>{seen=JSON.parse(p.input[1].content[0].text);return original(p)};
 await generate(f.options);
 assert.equal(seen.past_independently_verified_final_receipts,null);
 assert.equal(seen.present_active_shifts,null);
 assert.equal(seen.universe_ppf.past.verified_settlements,null);
});

test('existing employee inquiry receives fresh cross-domain qualification and discovery intelligence without authority',async()=>{
 const stamp=now();
 const inventory={status:'OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY',
  owner_id:owner,shift_id:null,observed_at_ms:Date.now(),read_only:true,
  original_job_admitted:false,owner_approval_granted:false,warrant_granted:false,
  execution_authorized:false,installation_authorized:false,production_changed:false,
  budget_reservation_verified:false,canonical_admission_contract_complete:false,
  route_count:8,unlinked_nonterminal_count:5,current_independent_source_review_count:2,
  exact_business_warrant_gap_count:1,linked_independent_settlement_count:3,
  active_shift_count:1,items:[],private_note:'never expose raw inventory'};
 const time={ok:true,status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_id:owner,
  owner_scope_verified:true,read_only:true,approved_new_work_by_read:false,
  shift_started_by_read:false,deployment_changed_by_read:false,billing_changed_by_read:false,
  new_jobs_created_by_read:0,verified_cash_savings_usd:null,
  future:{status:'OWNER_DISCOVERY_OBSERVATIONS_VERIFIED',snapshot_stale:false,
   observations_are_not_authorized_work:true,qualified_executable_jobs:0,
   source_checked_at:stamp,review_observations_needing_current_proof:4,
   historical_observations_needing_refresh:2,settled_observations_not_to_replay:3},
  universe_admission_inventory:inventory};
 const capture=async readback=>{
  const f=stub();let seen;const original=f.options.invokeModel;
  f.options.readTime=async()=>readback;
  f.options.invokeModel=async payload=>{
   seen=JSON.parse(payload.input[1].content[0].text);
   return original(payload);
  };
  const result=await generate(f.options);
  assert.equal(result.execution_authorized,false);
  assert.equal(result.original_job_completed,false);
  assert.equal(JSON.stringify(seen).includes('never expose raw inventory'),false);
  return seen.universe_ppf.owner_intelligence;
 };
 const absent=await capture({...time,universe_admission_inventory:null,future:null});
 assert.equal(absent.qualification,null);assert.equal(absent.discovery,null);
 const informed=await capture(time);
 assert.equal(informed.qualification.unlinked_nonterminal_count,5);
 assert.equal(informed.qualification.exact_business_warrant_gap_count,1);
 assert.equal(informed.discovery.historical_observations_needing_refresh,2);
 assert.equal(informed.discovery.settled_observations_not_to_replay,3);
 assert.equal(informed.aggregates_do_not_establish_claimed_source_state,true);
 assert.equal(informed.execution_authorized,false);
 const stale=await capture({...time,
  universe_admission_inventory:{...inventory,observed_at_ms:Date.now()-120000},
  future:{...time.future,snapshot_stale:true}});
 assert.equal(stale.qualification,null);assert.equal(stale.discovery,null);
 const mismatched=await capture({...time,universe_admission_inventory:{...inventory,owner_id:claimId}});
 assert.equal(mismatched.qualification,null);
 assert.equal(await capture({...time,owner_id:claimId}),null);
 assert.equal(await capture({...time,approved_new_work_by_read:true}),null);
});


test('a current, non-failure signal is a provisional opportunity tied to the original objective and future verification',async()=>{
 const question='Could using half-empty return trucks for pickups reduce the cost per stop?';
 const f=stub({source:{...provider,source_body:'The regular return trips have unused space. No service failures were reported.'},
  model:modelOutput({question,inquiry_candidates:[{dimension:'FUTURE',category:'Capacity',
   epistemic_standing:'HYPOTHESIS',question,evidence_needed:'Compare independently logged load and marginal route cost.'}],
   recommendation:'OWNER_REVIEW',investigation:'The extra capacity suggests a possible use, not a verified saving.',
   next_proof:'Check verified manifests and marginal pickup costs before proposing an authorized trial.'})});
 const missionEvidence={owner_id:owner,status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',execution_authorized:false,
  goal_mutation_authorized:false,goal_outcome_verified:false,mission:{user_confirmed:true,title:'Improve route economics',
   goal_transition_receipt_id:claimId,goal_revision:2,goal_id:'user-goal:'+'a'.repeat(32)}};
 f.options.readTime=async()=>({owner_id:owner,owner_scope_verified:true,read_only:true,customer_mission:missionEvidence});
 f.options.readMission=async()=>missionEvidence;
 let calls=0;
 const review=f.options.invokeModel;
 f.options.invokeModel=p=>{
  calls++;
  const x=JSON.parse(p.input[1].content[0].text);
  assert.equal(x.universe_ppf.past.verified_settlements,null);
  assert.equal(x.universe_ppf.present.source.status,'CURRENT_SOURCE_READBACK_VERIFIED');
  assert.equal(x.universe_ppf.present.objective.title,'Improve route economics');
  assert.equal(x.universe_ppf.future.conditional_consequence.kind,'PREDICTION');
  assert.equal(x.universe_ppf.future.conditional_consequence.assumed_job_completion,false);
  assert.equal(x.universe_ppf.future.prediction_verified,false);
  const comparison=x.universe_ppf.future.course_comparison;
  assert.equal(comparison.objective_receipt_ref,claimId);
  assert.equal(comparison.current_source_proof,provider.provider_proof_sha256);
  assert.deepEqual(comparison.prior_verified_outcomes,[]);
  assert.equal(comparison.forecast_verified,false);
  assert.ok(p.input[0].content[0].text.includes(OPERATIONAL_INQUIRY_COURSE_GUIDANCE));
  return review(p);
 };
 const result=await generate(f.options);
 assert.equal(calls,1);
 assert.equal(result.recommendation,'OWNER_REVIEW');
 assert.equal(result.execution_authorized,false);
 assert.equal(result.new_original_jobs_created,0);
 const commits=f.calls.filter(x=>x.name==='reality_record_owner_employee_time_inquiry_v1');
 assert.equal(commits.length,1);
 assert.equal(commits[0].body.p_mission_goal_id,missionEvidence.mission.goal_id);
 assert.equal(commits[0].body.p_mission_revision,2);
 assert.equal(commits[0].body.p_mission_receipt_id,claimId);
 const invalid=stub();
 invalid.options.readTime=async()=>({...await f.options.readTime(),customer_mission:{...missionEvidence,
  mission:{...missionEvidence.mission,goal_id:owner}}});
 assert.equal((await generate(invalid.options)).failed_stage,'OWNER_OBJECTIVE_BASIS_INVALID');
 assert.equal(invalid.modelCalls,0);
 const revised=stub();
 revised.options.readTime=f.options.readTime;
 revised.options.readMission=async()=>({...missionEvidence,mission:{...missionEvidence.mission,goal_revision:3,title:'Complete regulatory readiness'}});
 const withheld=await generate(revised.options);
 assert.equal(withheld.failed_stage,'OWNER_OBJECTIVE_CHANGED_DURING_INQUIRY');
 assert.equal(revised.calls.some(x=>x.name==='reality_record_owner_employee_time_inquiry_v1'),false);
});
test('changed or unreadable source evidence withholds the advisory without another model call',async()=>{
 for(const change of ['time-only','material','unavailable','moved-pull-head']){
  const pr=change==='moved-pull-head',source_ref=pr?'https://github.com/example/repo/pull/12':ref;
  const original={...provider,source_ref,...(pr?{source_head_sha:'a'.repeat(40)}:{})};
  const f=stub({claimed:{...claim,source_ref},source:original,model:modelOutput({source_ref})});
  let reads=0;
  f.options.readSource=async(_ref,options)=>{
   assert.equal(options.requireFrozenPrHead,pr);
   if(++reads===1)return original;
   if(change==='unavailable')throw Error();
   return {...original,checked_at:new Date(Date.parse(original.checked_at)+1000).toISOString(),
    ...(pr?{source_head_sha:'b'.repeat(40)}:{}),
    ...(change==='material'?{provider_proof_sha256:proof}:{})};
  };
  const out=await generate(f.options);
  assert.equal(reads,2,change);
  assert.equal(f.modelCalls,1,change);
  assert.equal(out.model_invocations_completed,1,change);
  assert.equal(f.calls.filter(x=>x.name==='reality_record_owner_employee_time_inquiry_v1').length,change==='time-only'?1:0);
  assert.equal(out.execution_authorized,false);
  if(change!=='time-only')assert.match(out.failed_stage,/^SOURCE_/);
 }
});

test('the actual owner inquiry supplies settled past evidence with the present source and objective',async()=>{
 const scopedRef='https://github.com/maloney2323/Reality/issues/12';
 const shift='00000000-0000-4000-8000-000000000042',root='00000000-0000-4000-8000-000000000043';
 const original='work:'+'1'.repeat(32);
 const identity={owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:proof,revision:4,
  read_only:true,execution_authorized:false,original_job_completed:false};
 const handoff={source_ref:scopedRef,original_work_id:original,
  continuity_identity_verified:true,qualifier_digest_verified:true,
  independent_original_outcome_verified:true,universe_return_verified:true,execution_authorized:false};
 const outcome={source_ref:scopedRef,original_work_id:original,
  source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',
  entry_id:'reality:final-loop:universe:'+root,assertion_time:'2025-01-01T00:00:00.000Z',
  original_job_completed:true,independent_original_settlement_verified:true,
  execution_authorized:false,installation_authorized:false,production_changed:false,
  verified_experience:{source_ref:scopedRef,original_work_id:original,source_outcome_event_id:root,
   parent_settlement_receipt_id:claimId,independent_verifier_worker_run_id:shift,
   learning_status:'RECORDED',policy_mutation_authorized:false,capability_improvement_measured:false,
   execution_authorized:false,signal_cleaner_transformation_receipt_id:'tr:synthetic',signal_cleaner_claims_truth:false}};
 const missionEvidence={owner_id:owner,status:'OWNER_CONFIRMED_MISSION_EVIDENCE_READ_ONLY',execution_authorized:false,
  goal_mutation_authorized:false,goal_outcome_verified:false,mission:{user_confirmed:true,title:'Owner objective',
   goal_transition_receipt_id:root,goal_revision:2,goal_id:'user-goal:'+'a'.repeat(32)}};
 const time={owner_id:owner,status:'REALITY_OWNER_TIME_HORIZON_READ_ONLY',owner_scope_verified:true,read_only:true,
  approved_new_work_by_read:false,shift_started_by_read:false,customer_mission:missionEvidence,
  final_loop_universe_feedback:{...identity,status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',
   shared_continuity_guard_crosschecked:true,observations:[outcome]},
  final_loop_shared_continuity_guard:{...identity,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',
   observation_sha256:proof,transition_committed:false,handoffs:[handoff]}};
 const f=stub({claimed:{...claim,source_ref:scopedRef},source:{...provider,source_ref:scopedRef},
  model:modelOutput({source_ref:scopedRef})});
 f.options.readTime=async()=>time;
 f.options.readMission=async()=>missionEvidence;
 const invoke=f.options.invokeModel;
 f.options.invokeModel=async payload=>{
  const {universe_ppf:ppf}=JSON.parse(payload.input[1].content[0].text);
  assert.equal(ppf.past.verified_settlements,1);
  assert.equal(ppf.present.source.proof_ref,provider.provider_proof_sha256);
  assert.equal(ppf.future.course_comparison.objective_receipt_ref,root);
  assert.equal(ppf.future.course_comparison.prior_verified_outcomes[0].receipt_ref,claimId);
  assert.equal(ppf.future.course_comparison.forecast_verified,false);
  return invoke(payload);
 };
 const result=await generate(f.options);
 assert.equal(result.execution_authorized,false);
 assert.equal(f.calls.filter(x=>x.name==='reality_record_owner_employee_time_inquiry_v1').length,1);
});
test('course comparison uses past same-source receipts, not later or unrelated observations',()=>{
 const now='2026-12-16T12:00:00.000Z';
 const past='2026-12-16T11:00:00.000Z';
 const input={binding:proof,scope:[owner,'owner-source-discovery'],sourceRef:ref,
  mission:{goal_transition_receipt_id:claimId,title:'Owner objective'},
  sourceReadback:{status:'CURRENT_SOURCE_READBACK_VERIFIED',source_ref:ref,
   provider_proof_sha256:provider.provider_proof_sha256,provider_checked_at:now}};
 const before=projectOperationalInquiryHorizon(input);
 const record={source_ref:ref,known_at:past,parent_settlement_receipt_id:claimId,
  original_work_id:'work:'+'a'.repeat(32),
  disposition:'HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY',execution_authorized:false};
 const withPast=projectOperationalInquiryHorizon({...input,guardedHistory:[record,
  {...record,source_ref:ref+'1'},{...record,known_at:'2026-12-16T13:00:00.000Z'},
  {...record,known_at:null}]});
 assert.equal(withPast.basis_id,before.basis_id,'existing signed claim basis is unchanged');
 assert.notEqual(withPast.course_comparison.basis_id,before.course_comparison.basis_id);
 assert.deepEqual(withPast.course_comparison.prior_verified_outcomes.map(x=>x.receipt_ref),[claimId]);
 assert.equal(withPast.course_comparison.current_applicability_verified,false);
 assert.equal(withPast.course_comparison.forecast_verified,false);
 assert.equal(withPast.course_comparison.execution_authorized,false);
 for(const override of [{constraint:'RECONCILE_EFFECT_WITHOUT_REPLAY'},
  {mission:null},{sourceReadback:{...input.sourceReadback,source_ref:ref+'1'}}]){
  assert.equal(projectOperationalInquiryHorizon({...input,...override,guardedHistory:[record]}).course_comparison,null);
 }
});

test('shared Universe projection rejects qualifier evidence from another source or revision',()=>{
 const scope={source_ref:ref,source_receipt_sha256:proof,continuity_revision:4,
  owner_id:owner,original_work_id:'work:'+'4'.repeat(32)};
 const acceptance='sha256:'+'b'.repeat(64);
 const prior={kind:'PAST_SUBSCRIBED_QUALIFIER_EVIDENCE',source:ref,continuity_revision:4,
  subscribed_receipt:proof,unresolved_gates:['OLD_GAP'],proves_job_failed:false,proves_job_completed:false};
 const current={kind:'CURRENT_INDEPENDENT_QUALIFIER_OBSERVATION',source:ref,
  current_qualifier_receipt:'sha256:'+'e'.repeat(64),observed_at:'2026-12-16T11:00:00.000Z',
  unsatisfied_gates:['CURRENT_GAP'],expected_acceptance_contract_sha256:acceptance,
  original_final_receipt_verified:false};
 const read=(a,b)=>projectSignedQualifierInquiryHorizon({scope,binding:proof,
  evidence:[{id:'evidence_1',observation:JSON.stringify(a)},{id:'evidence_2',observation:JSON.stringify(b)}]});
 const r=read(current,prior);
 assert.equal(r.past.verified_outcomes,null);
 assert.equal(r.present.proof_change.status,'PROOF_REQUIREMENTS_CHANGED');
 assert.deepEqual(r.present.proof_change.no_longer_reported,['OLD_GAP']);
 assert.deepEqual(r.present.proof_change.newly_reported,['CURRENT_GAP']);
 assert.equal(r.present.proof_change.outcome_verified,false);
 assert.equal(r.present.proof_change.cause_established,false);
 assert.equal(r.present.source.status,'CURRENT_QUALIFIER_READBACK_VERIFIED');
 assert.equal(r.future.expected_acceptance_contract_sha256,acceptance);
 assert.equal(r.future.exact_acceptance_outcome_verified,false);
 assert.equal(r.course_comparison.objective_receipt_ref,null);
 assert.equal(r.execution_authorized,false);
 assert.equal(read({...current,source:ref+'1'},prior),null);
 assert.equal(read(current,{...prior,continuity_revision:5}),null);
 assert.equal(read(current,{...prior,proves_job_completed:true}),null);
 assert.equal(read({...current,expected_acceptance_contract_sha256:null},prior).course_comparison,null);
 const positive=read({...current,unsatisfied_gates:[]},prior);
 assert.deepEqual(positive.present.proof_change.no_longer_reported,['OLD_GAP']);
 assert.deepEqual(positive.present.proof_change.newly_reported,[]);
 assert.equal(positive.future.exact_acceptance_outcome_verified,false);
 const unavailable=read({...current,unsatisfied_gates:[]},{...prior,unresolved_gates:null});
 assert.equal(unavailable.present.proof_change.status,'PRIOR_PROOF_REQUIREMENTS_UNAVAILABLE');
 assert.equal(unavailable.present.proof_change.no_longer_reported,null);
 assert.equal(unavailable.present.proof_change.newly_reported,null);
 const same=read({...current,unsatisfied_gates:['OLD_GAP','OLD_GAP']},prior);
 assert.equal(same.present.proof_change.status,'NO_MATERIAL_PROOF_REQUIREMENT_CHANGE');
 assert.deepEqual(same.present.proof_change.no_longer_reported,[]);
 assert.deepEqual(same.present.proof_change.newly_reported,[]);
 assert.notEqual(positive.course_comparison.basis_id,unavailable.course_comparison.basis_id);
 assert.equal(positive.basis_id,unavailable.basis_id,'signed record basis is unchanged');
});

test('authorized source discovery keeps Past, Present and Future usable before any goal exists',async()=>{
 const observed={...provider,source_title:'Dispatch and returns, Tuesday',
  source_body:'Truck 04 returned to Hub at 14:20 with 6 of 20 slots used. Pickup 431 was separately routed from River at 15:00. Required service checks passed.'};
 const question='Could using the existing return trip for Pickup 431 avoid a separate trip without affecting service?';
 const f=stub({source:observed,claimed:{...claim,source_title:observed.source_title},model:modelOutput({
  question,investigation:'Avoiding a separate trip is a possible new efficiency objective, not an approved job or verified saving.',
  next_proof:'Verify routes, remaining capacity and service time limits before proposing work.',
  recommendation:'OWNER_REVIEW',inquiry_candidates:[{dimension:'FUTURE',category:'Route overlap',
   epistemic_standing:'HYPOTHESIS',question,evidence_needed:'Compare timed pickup, load and return records.'}]
 })});
 const result=await generate({...f.options,readTime:async()=>({owner_id:owner,owner_scope_verified:true,read_only:true}),
  readMission:async()=>{throw Error('NO_GOAL_SHOULD_NOT_REQUIRE_A_GOAL_REREAD')},
  invokeModel:async payload=>{
   const input=JSON.parse(payload.input[1].content[0].text);
   assert.equal(input.customer_mission,null);
   assert.equal(input.universe_ppf.present.objective,null);
   assert.equal(JSON.stringify(input).includes(question),false);
   const comparison=input.universe_ppf.future.course_comparison;
   assert.equal(comparison.scope,'OWNER_SOURCE_DISCOVERY');
   assert.equal(comparison.existing_objective_required,false);
   assert.equal(comparison.objective_receipt_ref,null);
   assert.equal(comparison.forecast_verified,false);
   assert.equal(comparison.goal_mutation_authorized,false);
   return f.options.invokeModel(payload);
  }});
 assert.equal(result.status,'EMPLOYEE_SOURCE_QUESTION_AND_INVESTIGATION_RECORDED');
 assert.equal(result.recommendation,'OWNER_REVIEW');
 assert.equal(result.execution_authorized,false);
 assert.equal(result.new_original_jobs_created,0);
 const record=f.calls.find(x=>x.name==='reality_record_owner_employee_time_inquiry_v1').body;
 assert.equal(record.p_mission_goal_id,null);
 assert.equal(record.p_mission_revision,null);
 assert.equal(record.p_mission_receipt_id,null);
 const binding=proof,sourceRef=ref;
 assert.equal(projectOperationalInquiryHorizon({binding,sourceRef,scopedDiscovery:true}).course_comparison,null);
});

test('owner inquiry reasons over the previous pinned external source revision with no objective',async()=>{
 const f=stub();
 const fallback=f.options.callRpc;
 f.options.callRpc=async(db,name,body,opts)=>name==='reality_read_claim_prior_inquiry_observation_v1'?{
  status:'PRIOR_INQUIRY_PROVIDER_OBSERVATION_READ_ONLY',owner_id:owner,
  claim_id:claimId,prior_claim_id:'33333333-4444-4555-8666-777777777777',
  employee:'Avery',source_ref:ref,proof_ref:proof,known_at:'2026-01-01T00:00:00.000Z',execution_authorized:false,
 }:fallback(db,name,body,opts);
 f.options.invokeModel=async payload=>{
  const input=JSON.parse(payload.input[1].content[0].text);
  const temporal=input.universe_ppf.present.temporal_relation;
  assert.equal(input.customer_mission,null);
  assert.equal(temporal.status,'SOURCE_EVIDENCE_CHANGED');
  assert.equal(temporal.past.proof_ref,proof);
  assert.equal(temporal.present.proof_ref,provider.provider_proof_sha256);
  assert.equal(temporal.present.effective_at,null);
  assert.equal(temporal.future.reconsider_source_dependent_conclusions,true);
  assert.equal(temporal.outcome_verified,false);
  return modelOutput();
 };
 assert.equal((await generate(f.options)).status,'EMPLOYEE_SOURCE_QUESTION_AND_INVESTIGATION_RECORDED');
});

test('foreign or not-yet-known history never affects owner inquiry',async()=>{
 for(const overrides of [{owner_id:claimId},{known_at:'2999-01-01T00:00:00.000Z'}]){
  const f=stub();
  const fallback=f.options.callRpc;
  f.options.callRpc=async(db,name,body,opts)=>name==='reality_read_claim_prior_inquiry_observation_v1'?{
   status:'PRIOR_INQUIRY_PROVIDER_OBSERVATION_READ_ONLY',owner_id:owner,
   claim_id:claimId,prior_claim_id:'33333333-4444-4555-8666-777777777777',
   employee:'Avery',source_ref:ref,proof_ref:proof,known_at:'2026-01-01T00:00:00.000Z',execution_authorized:false,
   ...overrides
  }:fallback(db,name,body,opts);
  f.options.invokeModel=async payload=>{
   const temporal=JSON.parse(payload.input[1].content[0].text).universe_ppf.present.temporal_relation;
   assert.equal(temporal.status,'PRIOR_OBSERVATION_UNAVAILABLE');
   assert.equal(temporal.past,null);
   assert.equal(temporal.future.reconsider_source_dependent_conclusions,null);
   return modelOutput();
  };
  assert.equal((await generate(f.options)).status,'EMPLOYEE_SOURCE_QUESTION_AND_INVESTIGATION_RECORDED');
 }
});

test('a later read of identical source evidence does not force reconsideration',()=>{
 const earlier='2026-12-16T10:00:00.000Z';
 const later='2026-12-16T11:00:00.000Z';
 const result=projectOperationalInquiryHorizon({
  binding:proof,scope:[owner,'owner-source-discovery'],sourceRef:ref,scopedDiscovery:true,
  sourceReadback:{status:'CURRENT_SOURCE_READBACK_VERIFIED',source_ref:ref,
   provider_proof_sha256:proof,provider_checked_at:later},
  priorSourceReadback:{source_ref:ref,proof_ref:proof,known_at:earlier}
 });
 const change=result.present.temporal_relation;
 assert.equal(change.status,'NO_SOURCE_EVIDENCE_CHANGE');
 assert.equal(change.future.reconsider_source_dependent_conclusions,false);
 assert.equal(change.past.known_at,earlier);
 assert.equal(change.present.known_at,later);
 assert.equal(change.change_cause_verified,false);
});
