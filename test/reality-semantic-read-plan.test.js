import test from 'node:test';
import assert from 'node:assert/strict';
import {Universe} from '../src/reality-universe-interface-v1.js';
import {interpretPrivateChatRead,matchesPrivateReadPlan} from '../src/reality-model-gateway-v0.1.js';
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
 const proposal={purpose:'PUBLIC_RESEARCH',domains:[],quote:a.message,qualifications:[],references:['OCCUPATIONAL_WAGES']};
 const readPlan=await planFor(a,proposal);
 const result=planAuthenticatedChatReads({...a,readPlan,allowAutomaticPublicSearch:true});
 assert.equal(result.publicResearchAvailable,true);
 assert.equal(result.publishedResearchReferences.length,1);
 assert.match(result.publishedResearchReferences[0].source_url,/bls\.gov/);
 assert.equal(await planFor(a,{...proposal,references:['FAKE']}),null);
 assert.equal(await planFor(a,{...proposal,purpose:'OWNER_CONTEXT'}),null);
 assert.equal(planAuthenticatedChatReads({...a,readPlan}).publicResearchAvailable,false);
});
