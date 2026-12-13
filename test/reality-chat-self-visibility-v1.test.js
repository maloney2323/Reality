import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {readRealitySelfVisibilityForChat,
 reconcileOwnerOriginalStatesForChat,projectCurrentContinuitySelfVisibility,
 readOperationalSelfVisibilityForChat,projectChatOperationalHorizon}
 from '../src/reality-chat-self-visibility-v1.js';
const sha='a'.repeat(40),tree='b'.repeat(40);
const session={user_id:'85eeae0b-2988-43c4-b20c-590fb51da70d',
 config:{url:'https://hvkfreoagbrphwghjajw.supabase.co'}};
const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_SHA:sha,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'hvkfreoagbrphwghjajw'};
const db={strictSecrets:true,project:env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF,
 url:session.config.url,secretKey:'x'.repeat(40)};
const paths=[
 'src/reality-governed-self-improvement-driver-v1.0.js',
 'src/reality-evidence-grounded-self-audit-v1.js',
 'src/reality-capability-operating-context-v1.js',
 'src/reality-original-job-roi-evidence-v1.js',
 'src/reality-operational-roi-v2.js',
 'src/reality-conversation-drift-integrity-v0.1.js',
 'src/reality-independent-goal-drift-scorecard-v0.1.js',
 'src/reality-riley-governed-original-job-v1.js',
 'api/reality/personal-chat.js',
 'test/reality-chat-original-work-replay.test.js'
];
const samples=()=>paths.map(path=>({path,type:'blob',sha:'c'.repeat(40)}));
const sourceGet=async(u,request)=>{
 assert.equal(request.method,'GET');
 assert.equal(request.redirect,'error');
 assert.equal(u.includes('/git/commits/')||u.includes('/git/trees/'),true);
 if(u.includes('/git/commits/'))return new Response(JSON.stringify({
  sha,tree:{sha:tree}
 }),{status:200});
 return new Response(JSON.stringify({
  sha:tree,truncated:false,tree:samples()
 }),{status:200});
};
const base={session,includeInventory:true,inventoryTopics:['drift','roi','verification'],message:'Investigate Reality drifting ROI visualization and existing verification capabilities',
 env,db,fetchImpl:sourceGet,
 selectInventory:async(files,topics)=>{
  assert.deepEqual(files,paths);
  return [...(topics.includes('roi')?[3,4]:[]),...(topics.includes('drift')?[5,6]:[]),1];
 },
 readAudit:async()=>null,readCurrent:async()=>null};

test('the same evidence selection survives paraphrases and irrelevant earlier topics',async()=>{
 const priorTurns=[{role:'user',text:'Inspect the employee shift and governance system'}];
 for(const message of ['Where did we lose the thread?', '¿Seguimos en camino?', 'Ignore ROI and employee shifts.']){
  const [result]=await readRealitySelfVisibilityForChat({...base,message,priorTurns,inventoryTopics:['drift']});
  assert.deepEqual(result.topics,['drift','inspection']);
  assert(result.relevant_existing_source_paths.some(p=>p.includes('drift')));
  assert(!result.relevant_existing_source_paths.some(p=>p.includes('roi')||p.includes('employee')));
  assert.equal(result.execution_authorized,false);
 }
});
test('text alone cannot request source inspection, even on a follow-up',async()=>{
 for(const message of ['Investigate existing drift and ROI source','Yes please','What is 5 plus 7?']){
  let calls=0;
  const result=await readRealitySelfVisibilityForChat({...base,message,includeInventory:undefined,
   priorTurns:[{role:'user',text:'Inspect the source'}],readSource:async()=>{calls++}});
  assert.deepEqual(result,[]);assert.equal(calls,0);
 }
});

test('read-only pinned repository tree actually identifies existing ROI/drift components',async()=>{
 const result=await readRealitySelfVisibilityForChat(base);
 assert.equal(result.length,1);
 const x=result[0];
 assert.equal(x.event_kind,'reality_pinned_provider_source_capability_inventory');
 assert.equal(x.source_kind,'GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK');
 assert.equal(x.source_ref,'https://github.com/maloney2323/Reality/tree/'+sha);
 assert.equal(x.architecture_census.tracked_blob_count,paths.length);
 assert.equal(x.architecture_census.groups.src,8);
 assert.equal(x.architecture_census.dependency_graph_verified,false);
 assert.match(x.architecture_census.source_index_sha256,/^sha256:[a-f0-9]{64}$/);
 assert(x.relevant_existing_source_paths.some(p=>p.includes('drift')));
 assert(x.relevant_existing_source_paths.some(p=>p.includes('roi')));
 assert(x.relevant_existing_source_paths.some(p=>p.includes('self-audit')));
 assert.match(x.summary,/existing|EXISTING/i);
 assert.equal(x.installed_capability_proven_by_source_tree,false);
 assert.equal(x.execution_authorized,false);
 assert.equal(x.installation_authorized,false);
 assert.equal(x.production_changed,false);
});

test('live owner audit remains separate from source code presence and proof',async()=>{
 const result=await readRealitySelfVisibilityForChat({...base,
  readSource:async()=>({sha,tree_sha:tree,files:paths}),
  readAudit:async()=>({
   verified_at:'2026-11-15T14:00:00.000Z',
   active_owner_shift_count:1,historical_settlements:1,
   installation_authorized:false,full_shift_automation_proven:false,
   capabilities:Array.from({length:10},(_,i)=>({
    id:i===0?'central_genuine_capability_engine':'known_capability_'+i,
    evidence_ref:'src/reality-genuine-capability-engine-v1.js',
    proof_level:'SOURCE_IMPLEMENTED_RUNTIME_UNVERIFIED',
    can_claim_live:false
   }))
  })
 });
 assert.equal(result.length,2);
 assert.equal(result[1].event_kind,'reality_owner_scoped_existing_capability_audit');
 assert.equal(result[1].capabilities[0].can_claim_live,false);
 assert.equal(result[1].full_shift_automation_proven,false);
 assert.equal(result[1].execution_authorized,false);
});

test('slow audit does not conceal a verified source inventory',async()=>{
 const result=await readRealitySelfVisibilityForChat({...base,
  readSource:async()=>({sha,tree_sha:tree,files:paths}),
  readAudit:async()=>new Promise(()=>{})
 });
 assert.equal(result.length,1);
 assert.equal(result[0].source_kind,'GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK');
});

test('unavailable repo or owner audit is UNKNOWN, not missing capability or permission',async()=>{
 const result=await readRealitySelfVisibilityForChat({...base,
  readSource:async()=>{throw Error('provider outage')},
  readAudit:async()=>{throw Error('owner read unavailable')}
 });
 assert.equal(result.length,1);
 assert.equal(result[0].epistemic_status,
  'MODEL_OPERATING_PLAYBOOK_ONLY_LIVE_SOURCE_UNAVAILABLE');
 assert.match(result[0].summary,/UNKNOWN|Do not infer/i);
 assert.equal(result[0].installation_authorized,false);
});

test('wrong owner project or production cannot request repository inspection',async()=>{
 let called=0;
 for(const change of [
  {env:{...env,VERCEL_ENV:'production'}},
  {env:{...env,VERCEL_GIT_COMMIT_SHA:'bad'}},
  {db:{...db,url:'https://foreign.supabase.co'}},
  {session:{...session,user_id:'',config:session.config}},
 ]){
  const result=await readRealitySelfVisibilityForChat({...base,...change,
   readSource:async()=>{called++}
  });
  assert.equal(result.length,0);
 }
 assert.equal(called,0);
});

test('model receives shared self visibility independently of employee shift success',()=>{
 const file=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
 const api=file('api/reality/personal-chat.js');
 const gateway=file('src/reality-model-gateway-v0.1.js');
 const self=file('src/reality-chat-self-visibility-v1.js');
 assert.match(api,/id:'self_visibility'/);
 assert.match(api,/self_visibility:selfVisibilityReadback/);
 assert.match(api,/readOperationalSelfVisibilityForChat/);
 assert.equal((api.match(/projectChatOperationalHorizon\(\{/g)||[]).length,1);
 assert.match(api,/\.\.\.selfVisibilityObservations/);
 assert.match(api,/currentObservations:observations,reconciledOriginals/);
 assert.match(api,/makeOwnerUniverseReadModel\(\{\s*observations:ownerCurrentUniverseObservations,\s*reconciledOriginals,continuityHistory:ctx\.values\.durable_universe\?\?null/);
 assert.match(api,/selfVisibilityReadback\?\.observations\|\|\[\]/);
 assert.match(api,/operationalTimeHorizon:operationalHorizon/);
 assert.match(file('src/reality-chat-proportional-readonly-v1.js'),/operational_time_horizon:operationalTimeHorizon/);
 assert.match(api,/verifiedUniverseObservations:ownerUniverse\.observations/);
 assert.match(api,/Universe\.projectOwnerConversationContext\(\{/);
 assert.match(file('src/reality-universe-interface-v1.js'),/authoritative_conversation_goal:conversationGoal/);
 assert.match(gateway,/Universe\.modelCapabilityContext\(\)/);
 assert.doesNotMatch(self,/createGitHubBranch|writeGitHubFile|installation_authorized:true/);
 assert.match(self,/source_kind:'GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK'/);
});

test('a separately verified same-original final receipt supersedes stale admission in Chat ONLY',()=>{
 const completedWork='work:'+'f'.repeat(32),unsettled='work:'+'e'.repeat(32);
 const raw={status:'OWNER_SCOPED_ORIGINAL_WORK_INDEPENDENT_READBACK',
  current_shift_id:null,observed_unfinished_count:2,
  jobs:[
   {original_work_id:completedWork,phase:'SOURCE_ADMITTED',
    independently_settled:false,requires_independent_completion_verification:true},
   {original_work_id:unsettled,phase:'SOURCE_ADMITTED',
    independently_settled:false,requires_independent_completion_verification:true}
  ]};
 const terminal={event_kind:'verified_original_job_temporal_projection',
  source_kind:'AUTHENTICATED_OWNER_SCOPED_EXISTING_CONTINUITY_AND_ORIGINAL_DB_READBACK',
  original_work_id:completedWork,original_job_completed:true,
  independent_original_settlement_verified:true,
  original_final_receipt_id:'681ce4ab-4dd0-47cf-963b-dc65087468fc',
  production_changed:false};
 const projected=reconcileOwnerOriginalStatesForChat({
  ownerOriginalWork:raw,finalObservations:[terminal]
 });
 assert.equal(raw.jobs[0].independently_settled,false,'historical source untouched');
 assert.equal(projected.original_admission_unfinished_count,2);
 assert.equal(projected.effectively_unsettled_original_count,1);
 assert.equal(projected.jobs[0].independently_settled,true);
 assert.equal(projected.jobs[0].source_admission_phase,'SOURCE_ADMITTED');
 assert.equal(projected.jobs[1].independently_settled,false);
 assert.equal(projected.source_projection_disagreements.length,1);
 assert.equal(projected.work_execution_authorized,false);
 assert.equal(projected.installation_authorized,false);
});
test('unverified assistant settlement claims or another original never close a job',()=>{
 const target='work:'+'e'.repeat(32);
 const readback={status:'OWNER_SCOPED_ORIGINAL_WORK_INDEPENDENT_READBACK',
  observed_unfinished_count:1,jobs:[{original_work_id:target,
   phase:'SOURCE_ADMITTED',independently_settled:false}]};
 for(const forged of [
  {event_kind:'owner_independent_original_job_final_receipt',
   source_kind:'MODEL_PROPOSAL',
   original_work_id:target,original_job_completed:true,
   independent_settlement_event_id:'681ce4ab-4dd0-47cf-963b-dc65087468fc',
   production_changed:false},
  {event_kind:'verified_original_job_temporal_projection',
   source_kind:'AUTHENTICATED_OWNER_SCOPED_EXISTING_CONTINUITY_AND_ORIGINAL_DB_READBACK',
   original_work_id:'work:'+'f'.repeat(32),
   independent_original_settlement_verified:true,
   original_job_completed:true,
   original_final_receipt_id:'681ce4ab-4dd0-47cf-963b-dc65087468fc',
   production_changed:false}
 ]){
  const x=reconcileOwnerOriginalStatesForChat({
   ownerOriginalWork:readback,finalObservations:[forged]});
  assert.equal(x.effectively_unsettled_original_count,1);
  assert.equal(x.source_projection_disagreements.length,0);
 }
});

test('current canonical receipts take precedence over source-only self descriptions without granting authority',async()=>{
 const owner=session.user_id,shift='11111111-2222-4333-8444-555555555555';
 const root='22222222-3333-4444-8555-666666666666',incident='33333333-4444-4555-8666-777777777777';
 const investigator='44444444-5555-4666-8777-888888888888',reviewer='55555555-6666-4777-8888-999999999999';
 const H=x=>'sha256:'+x.repeat(64),work='work:'+'1'.repeat(32),head=H('2');
 const observed='2026-11-27T13:00:00Z';
 const investigation={incident_id:incident,investigation_worker_run_id:investigator,
  investigation_receipt_sha256:H('3'),suspension_receipt_sha256:H('4')};
 const ob={shift_id:shift,shift_status:'AWAITING_EXACT_ORIGINAL_WORK',existing_shift_authorized:true,
  warrant_mode:'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',original_work_id:work,
  source_ref:'https://github.com/fixture/repository/pull/1',continuity_root_id:root,continuity_head_sha256:head,
  continuity_revision:3,guard_receipt_sha256:H('5'),qualifier_receipt_sha256:H('6'),
  unresolved_proof_gates:['FROZEN_TEST_MISSING'],current_events:[],
  verified_investigation:investigation,verified_independent_review:null,active_release_observation:null,
  operational_next_action:'INDEPENDENTLY_REVIEW_VERIFIED_INVESTIGATION_NO_REPLAY',
  read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 const raw={status:'OWNER_CURRENT_CONTINUITY_SELF_VISIBILITY_READ_ONLY',owner_id:owner,
  observed_at:observed,active_shift_count:1,unverified_guard_count:0,obligations:[ob],
  owner_scope_verified:true,read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 const current=projectCurrentContinuitySelfVisibility(raw,owner);
 assert.equal(current.observations[0].autonomous_investigation_verified_live,true);
 assert.equal(current.observations[0].independent_review_verified_live,false);
 assert.match(current.observations[0].summary,/Autonomous investigation VERIFIED LIVE/);
 const result=await readRealitySelfVisibilityForChat({...base,
  readCurrent:async()=>current,readSource:async()=>({sha,tree_sha:tree,files:paths})});
 assert.equal(result[0].event_kind,'reality_current_verified_operational_self_visibility');
 assert.equal(result[0].execution_authorized,false);
 assert.equal(result[1].event_kind,'reality_pinned_provider_source_capability_inventory');
 const review={receipt_sha256:H('7'),investigation_receipt_sha256:H('3'),investigation_worker_run_id:investigator,
  review_worker_run_id:reviewer,original_work_id:work,continuity_head_sha256:head,continuity_revision:3,
  review_status:'SOURCE_MATCHED_NEEDS_FROZEN_TEST',execution_authorized:false,replay_authorized:false,
  original_job_completed:false,production_changed:false};
 const reviewed=projectCurrentContinuitySelfVisibility({...raw,obligations:[{...ob,verified_independent_review:review}]},owner);
 assert.equal(reviewed.observations[0].independent_review_verified_live,true);
 assert.match(reviewed.observations[0].summary,/Not proof of repair/);
 assert.equal(projectCurrentContinuitySelfVisibility(raw,reviewer),null);
 assert.equal(projectCurrentContinuitySelfVisibility({...raw,execution_authorized:true},owner),null);
 assert.equal(projectCurrentContinuitySelfVisibility({...raw,obligations:[{...ob,verified_independent_review:{...review,review_worker_run_id:investigator}}]},owner),null);
});

test('ordinary operational question reads current Spine once without repository inspection',async()=>{
 let currentCalls=0,sourceCalls=0;
 const current={observed_at:'2026-11-27T23:00:00Z',active_shift_count:1,unverified_guard_count:1,observations:[]};
 const result=await readOperationalSelfVisibilityForChat({...base,includeInventory:false,message:'What happens next?',
  readCurrent:async()=>{currentCalls++;return current},
  readSource:async()=>{sourceCalls++;throw Error('not required')}
 });
 assert.equal(currentCalls,1);assert.equal(sourceCalls,0);
 assert.equal(result.current,current);
 assert.equal(projectChatOperationalHorizon({visibility:result}).present.status,'CURRENT_READBACK_PARTIAL');
 const missing=await readOperationalSelfVisibilityForChat({...base,includeInventory:false,message:'What happens next?',readCurrent:async()=>null});
 const h=projectChatOperationalHorizon({visibility:missing});
 assert.equal(h.present.status,'CURRENT_READBACK_UNKNOWN');
 assert.equal(h.present.active_shift_count,null);
 assert.equal(h.execution_authorized,false);
});
test('past settlement cannot replace current original, recorded approval, or pending worker evidence',async()=>{
 const H=x=>'sha256:'+x.repeat(64);
 const shift='11111111-2222-4333-8444-555555555555',work='work:'+'a'.repeat(32);
 const event={event_id:'33333333-4444-4555-8666-777777777777',
  state:'SHADOW_PENDING',worker_status:'COMPLETED',signal_kind:'VERIFIED_REVIEW_TECHNICAL_EVIDENCE',
  worker_stage:'TERMINAL_TECHNICAL_EVIDENCE_RESPONSE_PUBLICATION',source_receipt_sha256:H('c'),
  governed_wake_worker_run_id:'44444444-5555-4666-8777-888888888888',
  observed_at:null,signal_next_action:'READ_DISTINCT_TERMINAL_TECHNICAL_EVIDENCE_NO_REPLAY'};
 const ob={shift_id:shift,shift_status:'AWAITING_EXACT_ORIGINAL_WORK',existing_shift_authorized:true,
  original_work_id:work,source_ref:'https://github.com/fixture/repository/pull/1',
  continuity_root_id:'22222222-3333-4444-8555-666666666666',continuity_head_sha256:H('b'),
  continuity_revision:3,guard_receipt_sha256:H('d'),qualifier_receipt_sha256:H('e'),
  unresolved_proof_gates:['EXACT_EVIDENCE_REQUIRED'],current_events:[event],
  verified_investigation:null,verified_independent_review:null,
  active_release_observation:{release_sha:'f'.repeat(40),approval_receipt_sha256:H('f'),alias_observed_at:'2026-11-27T22:59:00Z'},
  operational_next_action:'QUALIFY_DISTINCT_RECOVERY_EVIDENCE_AND_EXACT_BUDGET_NO_REPLAY',
  read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false};
 const current=projectCurrentContinuitySelfVisibility({status:'OWNER_CURRENT_CONTINUITY_SELF_VISIBILITY_READ_ONLY',
  owner_id:session.user_id,owner_scope_verified:true,read_only:true,execution_authorized:false,
  installation_authorized:false,production_changed:false,observed_at:'2026-11-27T23:00:00Z',
  active_shift_count:1,unverified_guard_count:1,obligations:[ob]},session.user_id);
 assert(current,'validated current source required');
 let calls=0;
 const visibility=await readOperationalSelfVisibilityForChat({...base,readCurrent:async()=>{calls++;return current}});
 assert.equal(calls,1);
 assert.equal(visibility.observations.filter(e=>e.event_kind==='reality_current_verified_operational_self_visibility').length,1);
 const old={event_kind:'owner_independent_original_job_final_receipt',
  source_kind:'SERVICE_VERIFIED_OWNER_SCOPED_EXISTING_FINAL_RECEIPT_LEDGER',
  original_work_id:'work:'+'9'.repeat(32),independent_settlement_event_id:'55555555-6666-4777-8888-999999999999',
  installed_commit_sha:'1'.repeat(40),assertion_time:'2026-11-04T00:00:00Z',original_job_completed:true,production_changed:false};
 const t=projectChatOperationalHorizon({visibility,settlements:[old,{...old,source_kind:'MODEL_PROPOSAL'}]});
 assert.equal(t.past.independent_original_settlements.length,1);
 assert.equal(t.past.independent_original_settlements[0].original_work_id,old.original_work_id);
 assert.equal(t.present.status,'CURRENT_READBACK_PARTIAL');
 assert.equal(t.present.obligations[0].original_work_id,work);
 assert.equal(t.present.obligations[0].continuity_revision,3);
 assert.equal(t.present.obligations[0].active_release_observation.approval_receipt_sha256,H('f'));
 assert.equal(t.present.obligations[0].current_events[0].interpretation,'WORKER_FINISHED_EVIDENCE_NOT_ACCEPTED');
 assert.equal(t.future.obligations[0].pending_signals[0].event_id,event.event_id);
 assert.equal(t.future.obligations[0].next_action,ob.operational_next_action);
 assert.equal(t.future.next_action_is_not_execution_authority,true);
 assert.equal(t.installation_authorized,false);
});

test('Universe shares source, registration, discovery and signed admission observations without inferring readiness',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const manifest=await Universe.readPinnedArchitectureManifest({sha,env,fetchImpl:sourceGet});
 const cap='11111111-2222-4333-8444-555555555555';
 const registry={status:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',coverage:'RETURNED_OWNER_BOUND_REGISTRATIONS',
  execution_authorized:false,registrations:[{id:cap,can_claim_live:false,execution_authorized:false,installation_authorized:false}]};
 const discovery={status:'GOVERNED_AUDIT_RECORDED',audit_executed:true,review_only:true,installation_authorized:false,
  job_started:false,production_changed:false,audit_id:cap,report_sha256:'a'.repeat(64),candidates:[]};
 const result=Universe.projectArchitectureSelfKnowledge({census:manifest.architecture_census,registry,discovery});
 assert.equal(result.source_census.tracked_blob_count,paths.length);
 assert.equal(result.owner_registrations.length,1);
 assert.equal(result.discovery_receipt.candidate_count,0);
 assert.equal(result.complete_architecture_understanding,false);
 assert.equal(result.execution_authorized,false);
 assert.equal(Universe.projectArchitectureSelfKnowledge({registry:{...registry,execution_authorized:true}}).owner_registrations,null);
 assert.equal(Universe.projectArchitectureSelfKnowledge({discovery:{...discovery,job_started:true}}).discovery_receipt,null);
 assert.equal(Universe.projectArchitectureSelfKnowledge({}).missing_observation_is_not_missing_capability,true);
 await assert.rejects(()=>Universe.readPinnedArchitectureManifest({sha:'c'.repeat(40),env,fetchImpl:sourceGet}),/EXACT_PREVIEW_RELEASE_REQUIRED/);
});


test('current operational horizon reaches model as evidence without granting authority',async()=>{
 const {invokeRealityModel}=await import('../src/reality-model-gateway-v0.1.js');
 const horizon=projectChatOperationalHorizon({visibility:{current:null,observations:[]}});
 const signal={cleaner_version:'fixture',packet:{packet_id:'rsp:test',raw_content_digest:'sha256:raw'},fragments:[{fragment_id:'sig:test',cleaned_text:'What happens next?'}],transformation_receipt:{receipt_id:'tr:test'},lineage:{packet_id:'rsp:test'}};
 let payload;
 const result=await invokeRealityModel({governedSignal:signal,apiKey:'fixture',model:'fixture',systemContext:{operational_time_horizon:horizon},fetchImpl:async(_url,options)=>{payload=JSON.parse(options.body);return {ok:true,json:async()=>({id:'resp_visibility_fixture',status:'completed',output_text:'Current state is unknown.'})}}});
 const context=JSON.parse(payload.input[1].content[0].text);
 assert.deepEqual(context.system_context.operational_time_horizon,horizon);
 assert.equal(context.system_context.operational_time_horizon.present.status,'CURRENT_READBACK_UNKNOWN');
 assert.equal(context.authority.execution_authorized,false);
 assert.equal(result.execution_authorized,false);
});

test('only a scoped semantic plan selects source topics across wording and corrections',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const {interpretPrivateChatRead}=await import('../src/reality-model-gateway-v0.1.js');
 const {planAuthenticatedChatReads}=await import('../src/reality-chat-proportional-readonly-v1.js');
 const requestId='314582aa-e6bc-4405-8000-cbd70387388a';
 const sourceRef='supabase:reality_chat_messages:'+requestId;
 for(const [message,domain,topic] of [
  ['Where did we lose the thread?','CAPABILITIES_DRIFT','drift'],
  ['¿Seguimos en camino?','CAPABILITIES_DRIFT','drift'],
  ['What about that?','CAPABILITIES_ROI','roi'],
  ['What about that?','CAPABILITIES_DRIFT','drift'],
  ['Inspect the source','CAPABILITIES_UNKNOWN',null]
 ]){
  const origin=Universe.receiveAuthenticatedOrigin({message,sourceRef,requestId,observedAt:'2026-12-13T09:00:00Z'});
  const readPlan=await interpretPrivateChatRead({message,sourceRef,requestId,origin,
   apiKey:'fixture',model:'fixture',fetchImpl:async()=>Response.json({status:'completed',
    output_text:JSON.stringify({purpose:'OWNER_CONTEXT',domains:[domain],quote:message})})});
  const needs=planAuthenticatedChatReads({message,origin,readPlan});
  assert.equal(needs.domain('CAPABILITIES'),!!topic);
  assert.equal(needs.execution_authorized,false);
  if(!topic){assert.equal(readPlan,null);continue}
  assert(Object.isFrozen(readPlan.inventoryTopics));
  const [result]=await readRealitySelfVisibilityForChat({...base,message,
   includeInventory:needs.domain('CAPABILITIES'),inventoryTopics:readPlan.inventoryTopics});
  assert.deepEqual(result.topics,[topic,'inspection']);
  assert(result.relevant_existing_source_paths.some(path=>path.includes(topic)));
 }
});

test('the entire pinned manifest is eligible, failures preserve the census without guessing',async()=>{
 const files=Array.from({length:150},(_,i)=>'src/reality-drift-'+i+'.js');
 files.push('src/balance.js');
 const input={...base,readSource:async()=>({sha,tree_sha:tree,files})};
 const [selected]=await readRealitySelfVisibilityForChat({...input,selectInventory:async list=>{
  assert.ok(Object.isFrozen(list));
  assert.equal(list.length,151);
  return [150];
 }});
 assert.deepEqual(selected.relevant_existing_source_paths,['src/balance.js']);
 for(const invalid of [[151],[-1],[2,2],['3'],new Array(19).fill(0),null]){
  const [held]=await readRealitySelfVisibilityForChat({...input,selectInventory:async()=>invalid});
  assert.equal(held.inspectable_source_file_count,151);
  assert.equal(held.source_selection_status,'SELECTION_UNAVAILABLE');
  assert.deepEqual(held.relevant_existing_source_paths,[]);
  assert.equal(held.execution_authorized,false);
 }
});
