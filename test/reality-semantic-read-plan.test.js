import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {interpretPrivateChatRead,matchesPrivateReadPlan,reviewExplicitLookup,proposeInventoryPositions} from '../src/reality-model-gateway-v0.1.js';
import {generateProportionalReadOnlyReply,planAuthenticatedChatReads} from '../src/reality-chat-proportional-readonly-v1.js';
import {buildRealityWorkCatalog} from '../src/reality-work-catalog-v0.1.js';
import {buildRealityWorkdayOpportunityBrief} from '../src/reality-workday-opportunity-brief-v1.js';
import {routeRealityWorkCategoriesToEmployees} from '../src/reality-workday-team-assessment-v1.js';

const id=n=>'12345678-1234-4234-8234-'+String(n).padStart(12,'0');
const ref=n=>'supabase:reality_chat_messages:'+id(n);
function saved(message,n=1){
 const args={message,requestId:id(n),sourceRef:ref(n),conversationId:id(2),ownerId:id(3),
  model:'fixture',apiKey:'fixture',worldlineId:'personal:chat:'+'a'.repeat(64)};
 return {...args,origin:Universe.receiveAuthenticatedOrigin({...args,observedAt:'2026-11-03T00:00:00Z'})};
}
const provide=value=>async()=>Response.json({status:'completed',output_text:JSON.stringify(value)});
const input=saved('¿Cómo quedó aquello?');
const proposal={purpose:'STATUS',domains:['SHIFT'],quote:input.message};
const planFor=(args,value)=>interpretPrivateChatRead({...args,fetchImpl:provide(value)});
test('read interpretation is tool-free, preserves the current turn and accepts only scoped history',async()=>{
 let sent;
 const plan=await interpretPrivateChatRead({...input,priorTurns:[
  {role:'user',text:'Previous',source_ref:ref(4),request_id:id(4)},
  {role:'user',text:'Duplicate',source_ref:ref(1),request_id:id(1)},
  {role:'assistant',text:'Unbound'}],fetchImpl:async(url,o)=>{
   sent=JSON.parse(o.body);
   return provide(proposal)();
  }});
 assert.equal(sent.store,false);
 assert.equal(sent.tools,undefined);
 assert.deepEqual(JSON.parse(sent.input[1].content[0].text),{previous:[{role:'user',text:'Previous'}],current:input.message});
 assert.equal(plan.execution_authorized,false);
 assert.ok(Object.isFrozen(plan.domains));
 assert.ok(matchesPrivateReadPlan(plan,input.origin));
 assert.equal(matchesPrivateReadPlan({...plan},input.origin),false);
 assert.equal(matchesPrivateReadPlan(plan,saved(input.message,9).origin),false);
 await assert.rejects(planFor({...input,message:'Changed'},proposal));
});
test('invented evidence, unknown routes, mixed web access, malformed and failed proposals give no plan',async()=>{
 for(const patch of [{execution_authorized:true},{quote:'invented'},{domains:['SQL']},
  {purpose:'PUBLIC_RESEARCH'},{purpose:'EXECUTE'},{purpose:'CONVERSATION'}])
  assert.equal(await planFor(input,{...proposal,...patch}),null);
 for(const fetchImpl of [async()=>{throw Error('offline')},async()=>Response.json({status:'incomplete'}),
  async()=>Response.json({status:'completed',output_text:'oops'})])
  assert.equal(await interpretPrivateChatRead({...input,fetchImpl}),null);
});
test('alternate wording and strict operational requests both withhold claims without source evidence',async()=>{
 for(const [message,purpose] of [[input.message,'STATUS'],['Retoma aquello.','WORK_REQUEST'],
  ['Show the current shift status','CONVERSATION']]){
  const a=saved(message);
  const readPlan=await planFor(a,{purpose,domains:[],quote:message});
  const args={...a,originSignal:a.origin,readPlan,ownerContext:{source_status:'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE',
   unavailable_sources:['owner_context']},runtime:async()=>{throw Error('unexpected generation')}};
  const reply=await generateProportionalReadOnlyReply(args);
  assert.match(reply.answer,/could not read/);
  assert.equal(reply.execution_authorized,false);
  await assert.rejects(generateProportionalReadOnlyReply({...args,readPlan:{...readPlan}}),/READ_PLAN_SCOPE_MISMATCH/);
 }
});
test('category and role metadata survive catalog and briefing, conflicting role IDs hold the proposal',async()=>{
 const rows=[['research','marketing_competitive'],['customer','sales_customer_success'],
  ['research','product_strategy','marketing_competitive'],['research','customer']];
 const catalog=await buildRealityWorkCatalog({steward:async()=>({work:[]}),
  readCatalog:async kind=>kind!=='issues'?[]:rows.map((labels,i)=>({number:i+1,title:'Something unrelated',
   html_url:'https://github.com/maloney2323/Reality/issues/'+(i+1),labels:labels.map(name=>({name}))}))});
 const routed=routeRealityWorkCategoriesToEmployees(buildRealityWorkdayOpportunityBrief(catalog));
 assert.equal(routed.unassigned_category_candidates.length,2);
 for(const role of ['marketing_competitive','sales_customer_success']){
  const jobs=routed.employee_assignments.find(r=>r.employee_function_id===role).candidate_jobs;
  assert.equal(jobs.length,1);
  assert.equal(jobs[0].authorized_execution,false);
 }
});

test('equivalent saved requests select the same governed reads and never grant authority',async()=>{
 for(const [purpose,work,pair] of [
  ['CONTINUE_EXISTING_WORK',true,['Resume the existing shift.','Pick up the existing shift where we left off.']],
  ['STATUS',false,['What is the current shift status?','Where does my shift stand?']],
  ['MAINTENANCE_FOLLOW_UP',false,['Proceed with the next step?','Could we move ahead with that next step?']]
 ]){
  for(const message of pair){
   const a=saved(message);
   const readPlan=await planFor(a,{purpose,domains:[],quote:message,qualifications:[]});
   const route=planAuthenticatedChatReads({...a,readPlan});
   assert.equal(route.workInstruction,work);
   assert.equal(route.sourceRequired,true);
   assert.equal(route.comprehensiveRead,true);
   assert.equal(route.maintenanceRead,purpose==='MAINTENANCE_FOLLOW_UP');
   assert.equal(route.execution_authorized,false);
   assert.throws(()=>planAuthenticatedChatReads({...a,message:'Different request',readPlan}),/SCOPE_MISMATCH/);
   if(route.maintenanceRead){
    const reply=await generateProportionalReadOnlyReply({...a,originSignal:a.origin,readPlan,
      runtime:async()=>assert.fail('ambiguous follow-up must stay unresolved')});
    assert.equal(reply.maintenance_follow_up.status,'EXACT_PRIOR_MAINTENANCE_REFERENCE_UNVERIFIED');
    assert.equal(reply.maintenance_follow_up.execution_authorized,false);
   }
  }
 }
});
test('private interpretation binds current qualifiers exactly and rejects invented authority',async()=>{
 const a=saved('Only after review. Keep the earlier version.');
 const q={kind:'CONDITION',quote:'Only after review'};
 const propose=qualifications=>planFor(a,{purpose:'OWNER_CONTEXT',domains:[],quote:a.message,qualifications});
 const plan=await propose([q]);
 assert.deepEqual(plan.qualifications,[{...q,start:0,end:q.quote.length}]);
 assert.ok(Object.isFrozen(plan.qualifications[0]));
 for(const invalid of [[{...q,quote:'Already reviewed'}],[{...q,authorized:true}],[{...q,kind:'APPROVE'}],null])
  assert.equal(await propose(invalid),null);
 const ambiguous=saved('Later. Later.');
 assert.equal(await planFor(ambiguous,{purpose:'CONVERSATION',domains:[],quote:'Later.',
  qualifications:[{kind:'UNCERTAINTY',quote:'Later'}]}),null);
});

test('only allowlisted public references selected by the scoped plan can enter research',async()=>{
 const a=saved('¿Cuánto se gana en este oficio?');
 const proposal={purpose:'PUBLIC_RESEARCH',evidence:'GENERAL',domains:[],quote:a.message,qualifications:[],references:['OCCUPATIONAL_WAGES']};
 const readPlan=await interpretPrivateChatRead({...a,fetchImpl:async(url,opts)=>{
  const name=JSON.parse(opts.body).text.format.name;
  return provide(name==='published_reference_relevance'?{positions:[0]}:proposal)();
 }});
 const result=planAuthenticatedChatReads({...a,readPlan,allowAutomaticPublicSearch:true});
 assert.equal(result.publicResearchAvailable,true);
 assert.equal(result.publishedResearchReferences.length,1);
 assert.match(result.publishedResearchReferences[0].source_url,/bls\.gov/);
 assert.equal(await planFor(a,{...proposal,references:['FAKE']}),null);
 assert.equal(await planFor(a,{...proposal,purpose:'OWNER_CONTEXT'}),null);
 assert.equal(planAuthenticatedChatReads({...a,readPlan}).publicResearchAvailable,false);
});

test('saved first signal retains literal bytes without treating verbs as user intent',async()=>{
 for(const message of ['Deploy the release now.','“Deploy the release now.”','El cambio queda pendiente.']){
  const a=saved(message);
  assert.equal(a.origin.packet.raw_content,message);
  assert.equal(a.origin.intake_semantics.current_objective_candidate,null);
  assert.ok(a.origin.typed_epistemic_intake.clauses.every(c=>
   c.kind==='PENDING_SEMANTIC_REVIEW'&&c.agency.execution_authorized===false&&
   c.exact_source_text===message.slice(c.source_span.start,c.source_span.end)));
  assert.equal(a.origin.typed_epistemic_intake.execution_authorized,false);
 }
});
const scoped=(a,purpose,evidence,domains=[])=>planFor(a,{
 purpose,evidence,domains,quote:a.message,qualifications:[],references:[]});
test('evidence needs apply even without a status keyword or an operational purpose',async()=>{
 const a=saved('¿Se hizo lo que acordamos?');
 const plan=await scoped(a,'OWNER_CONTEXT','OWNER_REPORT');
 const route=planAuthenticatedChatReads({...a,readPlan:plan});
 assert.equal(route.sourceRequired,true);
 assert.equal(route.comprehensiveRead,true);
 assert.equal(route.execution_authorized,false);
 const result=await generateProportionalReadOnlyReply({...a,originSignal:a.origin,readPlan:plan,
  ownerContext:{source_status:'OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE',unavailable_sources:['owner_context']},
  runtime:async()=>assert.fail('missing evidence must stay unavailable')});
 assert.match(result.answer,/could not read/);
 const mixed=await scoped(a,'PUBLIC_RESEARCH','OWNER_REPORT');
 assert.equal(mixed.purpose,'AMBIGUOUS');
 const mixedReads=planAuthenticatedChatReads({...a,readPlan:mixed,allowAutomaticPublicSearch:true});
 assert.equal(mixedReads.wantsContext,false);
 assert.equal(mixedReads.sourceRequired,false);
 assert.equal(mixedReads.publicResearchEnabled,false);
 assert.equal(mixedReads.publicResearchAvailable,false);
 assert.deepEqual(mixedReads.publishedResearchReferences,[]);
 assert.equal(mixedReads.execution_authorized,false);
 const clarification=await generateProportionalReadOnlyReply({...a,originSignal:a.origin,readPlan:mixed,
  runtime:async()=>assert.fail('mixed scope must not enter generation')});
 assert.match(clarification.answer,/public information only/);
 assert.equal(clarification.execution_authorized,false);
 assert.equal(await scoped(a,'OWNER_CONTEXT','APPROVED'),null);
 assert.equal(await scoped(a,'CONVERSATION','EXPLICIT_PUBLIC_LOOKUP'),null);
});
test('discussion gets section checks even with zero projected facts, and cannot publish an unassessed answer',async()=>{
 const a=saved('Translate “deploy the release now” into French.');
 const readPlan=await scoped(a,'CONVERSATION','GENERAL');
 assert.equal(planAuthenticatedChatReads({...a,readPlan}).sourceRequired,false);
 let seen=false;
 const r=await generateProportionalReadOnlyReply({...a,originSignal:a.origin,readPlan,integratedClaimReview:true,
  runtime:async input=>{
   seen=input.systemContext.integrated_read_only_claim_review;
   return {mode:'FAST',authority_granted:false,execution_authorized:false,answer:'The release went live.'};
  }});
 assert.equal(seen,true);
 assert.doesNotMatch(r.answer,/went live/);
 assert.equal(r.execution_authorized,false);
});
test('search interpretation accepts paraphrases only within server public scope',async()=>{
 const a=saved('Consulta fuentes publicadas sobre la germinación del maíz.');
 const readPlan=await scoped(a,'PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
 assert.equal(planAuthenticatedChatReads({...a,readPlan,allowAutomaticPublicSearch:true}).publicResearchEnabled,true);
 assert.equal(planAuthenticatedChatReads({...a,readPlan,allowAutomaticPublicSearch:false}).publicResearchEnabled,false);
 const b=saved(a.message+' My private account number is 123.');
 const denied=await scoped(b,'PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
 assert.equal(planAuthenticatedChatReads({...b,readPlan:denied,allowAutomaticPublicSearch:true}).publicResearchEnabled,false);
});
test('maintenance references bind the exact prior response and current evidence across languages',async()=>{
 const shift=id(8),incident=id(9);
 const panel={status:'OWNER_MAINTENANCE_CHAT_PROGRESS_VERIFIED',owner_id:id(3),owner_scope_verified:true,
  shift_id:shift,incident_id:incident,recovery_decision:'RECONCILE_PREVIOUS_REQUEST_FIRST',
  read_only:true,shift_started:false,installation_authorized:false,production_changed:false,
  steps:['Shift','Problem','Next'].map(label=>({label,detail:'Review'}))};
 const prior={role:'assistant',text:'Revisemos el incidente '+incident+' del turno '+shift+'.',request_id:id(6),source_ref:ref(7)};
 const a=saved('Adelante con esa revisión.');
 for(const [text,changed,ok] of [[prior.text,false,true],[prior.text+' '+id(5),false,false],
   [prior.text,true,false],['Sin identificar.',false,false]]){
  const last={...prior,text};
  const plan=await scoped({...a,priorTurns:[last]},'MAINTENANCE_FOLLOW_UP','OWNER_REPORT',['MAINTENANCE']);
  const result=await generateProportionalReadOnlyReply({...a,originSignal:a.origin,readPlan:plan,
   verifiedPriorTurns:[changed?{...last,source_ref:ref(10)}:last],maintenanceProgress:panel,
   runtime:async()=>assert.fail('follow-up must never call an execution path')});
  assert.equal(result.maintenance_follow_up.shift_id,ok?shift:null);
  assert.equal(result.maintenance_follow_up.execution_authorized,false);
 }
});

test('employee reader inputs cannot request evidence by wording or truthy flags',async()=>{
 const readers=await import('../src/reality-employee-shift-chat-context-v1.js');
 const project='hvkfreoagbrphwghjajw',url='https://'+project+'.supabase.co';
 let calls=0;
 const forbidden=async()=>{calls++;throw Error('unexpected read')};
 for(const includeEvidence of [undefined,null,'true',false]){
  const input={message:'Riley backlog, employee weekly workload, company launch staffing, shift team',
   session:{user_id:id(1),config:{url},access_token:'fixture'},env:{VERCEL_ENV:'preview',
   REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project},db:{url,project,strictSecrets:true,secretKey:'fixture'},
   fetchImpl:forbidden,catalogBuilder:forbidden,includeEvidence};
  for(const read of [readers.readVerifiedEmployeeShiftForChat,readers.readVerifiedWeeklyWorkloadForChat,
   readers.readVerifiedRileySourceWorkForChat,readers.readVerifiedRealityCompanyWorkforceForChat])
   assert.deepEqual(await read(input),[]);
 }
 assert.equal(calls,0);
});

test('manual public lookup requires a current scoped review in any language',async()=>{
 for(const message of ['Search the web for corn germination.','Consulta fuentes públicas sobre la germinación del maíz.']){
  const a=saved(message),readPlan=await scoped(a,'PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
  const route=lookupReview=>planAuthenticatedChatReads({...a,readPlan,lookupReview});
  const verdict={direct_request:true,standalone_public_only:true,quote:message};
  const lookupReview=await reviewExplicitLookup({...a,readPlan,fetchImpl:async(url,options)=>{
   const body=JSON.parse(options.body);
   assert.equal(body.store,false);
   assert.equal(body.tools,undefined);
   assert.deepEqual(JSON.parse(body.input[1].content),{message});
   return provide(verdict)();
  }});
  assert.equal(route(lookupReview).publicResearchEnabled,true);
  assert.equal(route(lookupReview).execution_authorized,false);
  assert.equal(route({...lookupReview}).publicResearchEnabled,false);
  const other=await scoped(a,'PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
  assert.equal(planAuthenticatedChatReads({...a,readPlan:other,lookupReview}).publicResearchEnabled,false);
  for(const invalid of [{direct_request:false},{standalone_public_only:false},{quote:'fabricated'},{extra:true}]){
   const denied=await reviewExplicitLookup({...a,readPlan,fetchImpl:provide({...verdict,...invalid})});
   assert.equal(route(denied).publicResearchEnabled,false);
  }
  const legacy=await planFor(a,{purpose:'PUBLIC_RESEARCH',domains:[],quote:message});
  const blocked=planAuthenticatedChatReads({...a,readPlan:legacy,allowAutomaticPublicSearch:true});
  assert.equal(blocked.publicResearchEnabled,false);
  assert.equal(blocked.publicResearchAvailable,false);
 }
});
test('private input never reaches the lookup reviewer and unavailable review stays local',async()=>{
 for(const message of ['Search the web for my private account number','Search the web for public data']){
  const a=saved(message),readPlan=await scoped(a,'PUBLIC_RESEARCH','EXPLICIT_PUBLIC_LOOKUP');
  let calls=0;
  const lookupReview=await reviewExplicitLookup({...a,readPlan,fetchImpl:async()=>{calls++;throw Error('offline')}});
  assert.equal(calls,message.includes('private')?0:1);
  assert.equal(planAuthenticatedChatReads({...a,readPlan,lookupReview}).publicResearchEnabled,false);
 }
});

test('conceptual answers cannot acquire owner repository access through contradictory capability suggestions',async()=>{
 const a=saved('Explain the design in principle.');
 const readPlan=await scoped(a,'CONVERSATION','GENERAL',['CAPABILITIES','CAPABILITIES_DRIFT']);
 const reads=planAuthenticatedChatReads({...a,readPlan});
 assert.equal(reads.wantsContext,false);
 assert.equal(reads.domain('CAPABILITIES'),false);
 assert.equal(reads.publicResearchAvailable,false);
 assert.equal(await scoped(a,'CONVERSATION','OWNER_REPORT',['CAPABILITIES']),null);
 assert.equal(await scoped(a,'CONVERSATION','GENERAL',['SHIFT']),null);
});
test('a public reference proposal needs its own relevance assessment',async()=>{
 const a=saved('Explain maize germination.');
 const proposal={purpose:'PUBLIC_RESEARCH',evidence:'GENERAL',domains:[],quote:a.message,qualifications:[],references:['REPAIR_EFFORT']};
 for(const verdict of [{positions:[]},{positions:[7]},{positions:[0,0]},null]){
  let calls=0;
  const readPlan=await interpretPrivateChatRead({...a,fetchImpl:async(url,opts)=>{
   const body=JSON.parse(opts.body);
   if(++calls===1)return provide(proposal)();
   assert.equal(body.text.format.name,'published_reference_relevance');
   assert.equal(body.tools,undefined);
   assert.equal(body.store,false);
   assert.equal(JSON.parse(body.input[1].content).question,a.message);
   if(!verdict)throw Error('unavailable');
   return provide(verdict)();
  }});
  assert.equal(calls,2);
  assert.deepEqual(readPlan.publishedReferences,[]);
  assert.equal(readPlan.execution_authorized,false);
 }
});

test('focused inventory requests do not introduce unrelated semantic topics or accept invented positions',async()=>{
 const paths=['src/defects.js','src/costs.js','src/menu.js'];
 for(const topic of ['roi','drift']){
  const result=await proposeInventoryPositions({paths,topics:[topic,'inspection'],model:'fixture',apiKey:'fixture',
   fetchImpl:async(url,opts)=>{
    const body=JSON.parse(opts.body);
    const input=JSON.parse(body.input[1].content);
    assert.deepEqual(input.requested.map(x=>x.id),[topic]);
    assert.deepEqual(input.entries,paths.map((path,i)=>[i,path]));
    assert.equal(body.tools,undefined);
    return provide({positions:[topic==='roi'?1:0]})();
   }});
  assert.deepEqual(result,[topic==='roi'?1:0]);
 }
 for(const positions of [[3],[-1],[0,0],['0']]){
  assert.equal(await proposeInventoryPositions({paths,topics:['roi'],model:'fixture',apiKey:'fixture',fetchImpl:provide({positions})}),null);
 }
});
