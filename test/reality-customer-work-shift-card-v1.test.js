import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {runInNewContext} from 'node:vm';

const code=readFileSync(new URL('../reality-chat-employee-shift-card-v1.js',import.meta.url),'utf8');
const enter='reality:chat-work-opened';
const shiftId='3dbaf7c8-d6e3-4c1a-8151-a9cf39c512ab';
const fingerprint='sha256:'+'4'.repeat(64);
const read=(fields={})=>({ok:true,status:'OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK',
 production_changed:false,shift_approval_does_not_authorize_installation:true,shifts:[],...fields});
const proposal=(tasks=[{source_ref:'https://github.com/maloney2323/Reality/issues/4',
 title:'Verify intake records',employees:['Riley','Taylor'],
 state:'READY_FOR_ONE_OWNER_SHIFT_AUTHORIZATION',owner_authorization_required:true,
 production_changed:false,installation_authorized:false}])=>({
 version:'reality-eight-hour-employee-shift-draft-v1',status:'DRAFT_ONLY_NOT_SCHEDULED_OR_AUTHORIZED',
 read_only:true,owner_approval_created:false,job_started:false,production_changed:false,
 installation_authorized:false,expected_fingerprint:fingerprint,shift_duration_hours:8,
 shift_duration_minutes:480,slots:Array.from({length:8},(_,i)=>({sequence:i+1})),
 combined_employee_work_orders:{version:'reality-riley-taylor-combined-work-orders-v1',
 plan_fingerprint:fingerprint,operating_model:'ONE_OPENAI_MODEL_SWITCHES_EMPLOYEE_ROLE_CONTEXT',
 execution_started:false,installation_authorized:false,production_changed:false,task_count:tasks.length,tasks}
});
class Element {
 constructor(tag,text=''){Object.assign(this,{tag,children:[],textContent:text,hidden:false,disabled:false});this.events={};}
 append(...nodes){for(const node of nodes){if(node.parentNode)node.parentNode.children=node.parentNode.children.filter(n=>n!==node);node.parentNode=this;this.children.push(node);}}
 replaceChildren(...nodes){for(const node of this.children)node.parentNode=null;this.children=[];this.append(...nodes);}
 addEventListener(name,fn){this.events[name]=fn;}
 setAttribute(){}
 scrollIntoView(){}
 dispatchEvent(){}
 focus(){}
}
const tick=()=>new Promise(resolve=>setImmediate(resolve));
function setup(...results){return mount('/chat',results);}
function mount(pathname,results,hash=''){
 const ids=Object.fromEntries(['realityChatConversation','realityChatShiftHome','realityWorkShiftHome','privateTranscript',
  'privatePrompt','realityChatComposer','privateReady'].map(id=>[id,new Element('div')]));
 ids.realityChatConversation.append(ids.realityChatComposer);
 ids.privateReady.style={display:'block'};
 const handlers={};const calls=[];
 runInNewContext(code,{
  location:{pathname,hash},AbortSignal,Event,
  document:{getElementById:id=>ids[id],createElement:tag=>new Element(tag)},
  window:{dispatchEvent:()=>{},addEventListener:(name,fn)=>{handlers[name]=fn;}},
  MutationObserver:class{observe(){}},
  fetch:async(url,options)=>{
   calls.push({url,method:options.method,body:options.body&&JSON.parse(options.body)});
   const data=results.shift();
   if(!data)throw Error('Unexpected request');
   return {ok:data.ok,json:async()=>data};
  }
 });
 const card=ids[pathname==='/work'?'realityWorkShiftHome':'realityChatShiftHome'].children[0]??ids.privateTranscript.children[0];
 const all=(e)=>[e,...e.children.flatMap(all)];
 const button=(label)=>all(card).find(n=>n.tag==='button'&&n.textContent===label);
 return {card,calls,button,link:(label)=>all(card).find(n=>n.tag==='a'&&n.textContent===label),title:()=>card.children[0].textContent,
  text:()=>all(card).map(n=>n.textContent).join(' '),
  open:async(mode='shift')=>{if(pathname==='/work')handlers['reality:work-plan-shift']({detail:{mode}});else handlers[enter]();await tick();}};
}
test('opening Work loads a verified proposal but does not authorize it',async()=>{
 const u=setup(read(),read({requested_shift_draft:proposal()}));
 assert.equal(u.calls.length,0);
 await u.open();
 assert.equal(u.title(),'Proposed shift');
 assert.match(u.text(),/8-hour work window · Riley and Taylor · 1 assignment/);
 assert.match(u.text(),/Verify intake records/);
 assert.equal(u.button('Authorize & start shift').hidden,false);
 assert.deepEqual(u.calls.map(c=>c.method),['GET','GET']);
});
test('an existing signed shift wins before calculating a new plan',async()=>{
 const u=setup(read({shifts:[{shift_id:shiftId,status:'AWAITING_EXACT_ORIGINAL_WORK'}]}));
 await u.open();
 assert.equal(u.title(),'Your existing shift');
 assert.match(u.text(),/Nothing for you to approve here/);
 assert.equal(u.button('Authorize & start shift').hidden,true);
 assert.deepEqual(u.calls.map(c=>c.method),['GET']);
});
test('a shift that appears during planning still prevents a new approval',async()=>{
 const u=setup(read(),read({shifts:[{shift_id:shiftId,status:'QUEUED'}],
  requested_shift_draft:proposal()}));
 await u.open();
 assert.equal(u.title(),'Your existing shift');
 assert.equal(u.button('Authorize & start shift').hidden,true);
});
test('empty, unverified, and unavailable plans never show the start action',async()=>{
 for(const [responses,title] of [
  [[read(),read({requested_shift_draft:proposal([])})],'No shift ready to authorize'],
  [[read(),read({requested_shift_draft:{...proposal(),expected_fingerprint:'invalid'}})],'Shift status unavailable'],
  [[{ok:false,error:'PROVIDER_UNVERIFIED'}],'Shift status unavailable']
 ]){
  const u=setup(...responses);await u.open();
  assert.equal(u.title(),title);
  assert.equal(u.button('Authorize & start shift').hidden,true);
  assert.ok(u.calls.every(c=>c.method==='GET'));
 }
});
test('only the explicit Start click posts the exact plan and reports queued, not running',async()=>{
 const u=setup(read(),read({requested_shift_draft:proposal()}),
  {ok:true,status:'SHIFT_DURABLY_AUTHORIZED',shift_id:shiftId,initial_authorization_recorded:true,
   installation_authorized:false,worker_dispatch_verified:false,production_changed:false,
   governed_auto_trigger:{status:'GOVERNED_START_WAKE_QUEUED'}});
 await u.open();
 const start=u.button('Authorize & start shift');
 await Promise.all([start.events.click(),start.events.click()]);
 assert.equal(u.calls.length,3);
 assert.deepEqual(u.calls.map(c=>c.method),['GET','GET','POST']);
 assert.equal(u.calls[2].body.expected_fingerprint,fingerprint);
 assert.equal(u.calls[2].body.action,'AUTHORIZE_EXACT_EMPLOYEE_SHIFT');
 assert.equal(u.calls[2].body.start_mode,'START_NOW');
 assert.equal(u.title(),'Shift authorized');
 assert.match(u.text(),/queued the start/);
 assert.equal(start.hidden,true);
});
test('an ambiguous start response asks for status without replaying',async()=>{
 const u=setup(read(),read({requested_shift_draft:proposal()}),{ok:false,error:'UNVERIFIED'});
 await u.open();
 const start=u.button('Authorize & start shift');
 await start.events.click();
 assert.equal(u.title(),'Start not yet confirmed');
 assert.equal(start.hidden,true);
 assert.equal(u.calls.filter(c=>c.method==='POST').length,1);
});
test('discussing changes keeps the original authorization disabled when Work reopens',async()=>{
 const u=setup(read(),read({requested_shift_draft:proposal()}),
  read(),read({requested_shift_draft:proposal()}));
 await u.open();
 u.button('Discuss changes in Chat').events.click();
 await u.open();
 assert.match(u.text(),/hasn’t verified a plan with your edits/);
 assert.equal(u.button('Authorize & start shift').hidden,true);
 assert.equal(u.calls.filter(c=>c.method==='POST').length,0);
});

test('bottom-navigation Work creates a proposal only after the owner asks',async()=>{
 const u=mount('/work',[read(),read({requested_shift_draft:proposal()})]);
 assert.equal(u.card.hidden,true);
 assert.equal(u.calls.length,0);
 await u.open();
 assert.equal(u.title(),'Proposed shift');
 assert.equal(u.card.hidden,false);
 const start=u.button('Authorize & start shift');
 assert.equal(start.hidden,true);
 assert.equal(u.link('Review this plan in Reality Chat').href,'/chat#realityCreateShift');
 await start.events.click();
 assert.deepEqual(u.calls.map(c=>c.method),['GET','GET']);
});
test('bottom-navigation Work does not prepare or authorize a second shift',async()=>{
 const u=mount('/work',[read({shifts:[{shift_id:shiftId,status:'AWAITING_EXACT_ORIGINAL_WORK'}]})]);
 await u.open();
 assert.equal(u.title(),'Your existing shift');
 assert.equal(u.button('Authorize & start shift').hidden,true);
 assert.equal(u.calls.length,1);
});
test('Plan by employee lists existing role candidates without offering multi-shift authorization',async()=>{
 const u=mount('/work',[read(),{ok:true,owner_scope_verified:true,
  worker_execution_authorized:false,production_changed:false,
  proposed_employees:Array.from({length:8},(_,i)=>({display_name:'Employee '+i,role:'Review',
   candidate_jobs:[{source_url:'https://github.com/maloney2323/Reality/issues/'+(i+1),
    title:'Review backlog '+i,authorized_execution:false,independently_verified_done:false}]}))}]);
 await u.open('employees');
 assert.equal(u.title(),'Plan by employee');
 assert.match(u.text(),/Review backlog 0/);
 assert.match(u.text(),/No shifts have been created/);
 assert.equal(u.button('Authorize & start shift').hidden,true);
 assert.deepEqual(u.calls.map(c=>c.url),['/api/reality/personal-governed-employee-shift','/api/reality/personal-employee-roster']);
});
test('standalone Work lists categories before findings and offers shift planning below them',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const shell=readFileSync(new URL('../reality-unified-shell-v1.js',import.meta.url),'utf8');
 assert.match(html,/wcCurrent=wcGroupedPage\?null:'all'/);
 assert.match(html,/wcGroupedPage\?shown\.slice\(0,wcVisibleLimit\)/);
 assert.match(shell,/discovery\.append\(categories,layout\)/);
 assert.match(shell,/\['Review next backlog shift','backlog-review'\],\['Draft full employee shift','full-workforce'\]/);
 assert.match(shell,/reality:work-shift-host-ready/);
});

test('full workforce mode uses the review-only backlog draft and never shows Start',async()=>{
 const u=mount('/work',[{ok:true,full_employee_shift_draft:{
  status:'FULL_EMPLOYEE_SHIFT_REVIEW_DRAFT_ONLY',read_only:true,shift_started:false,
  shift_authorized:false,installation_authorized:false,production_changed:false,qualified_executable_jobs:0,
  catalog_records_reviewed:206,shift_duration_hours:8,
  employees:Array.from({length:8},(_,i)=>({employee:'Employee '+i,planned_count:0,candidate_count:0})),
  assignments:[{employee:'Riley',role:'Engineering',title:'Review intake defect',
   planning_minutes:60,independently_qualified:false,source_url:'https://github.com/maloney2323/Reality/issues/4'}]
 }}]);
 await u.open('full-workforce');
 assert.equal(u.title(),'Full employee shift draft');
 assert.match(u.text(),/206 findings reviewed/);
 assert.match(u.text(),/Review intake defect/);
 assert.equal(u.button('Authorize & start shift').hidden,true);
 assert.deepEqual(u.calls.map(({url,method})=>[url,method]),[
  ['/api/reality/personal-governed-employee-shift?view=full_workforce_draft','GET']
 ]);
});
test('Work carries source review to Chat, where only an explicit Start can post',async()=>{
 const p=read({requested_shift_draft:{...proposal(),backlog_source_review:{
  source_review_only:true,independently_reconciled_sources:1}}});
 const u=mount('/work',[p]);await u.open('backlog-review');
 assert.equal(u.title(),'Proposed backlog review shift');
 assert.equal(u.link('Review this plan in Reality Chat').href,'/chat#realityBacklogSourceReview');
 const start=u.button('Authorize source-review shift');
 assert.equal(start.hidden,true);
 await start.events.click();
 assert.deepEqual(u.calls.map(c=>c.method),['GET']);
 const chat=mount('/chat',[p,{ok:true,status:'SHIFT_DURABLY_AUTHORIZED',shift_id:shiftId,
  initial_authorization_recorded:true,installation_authorized:false,worker_dispatch_verified:false,production_changed:false}],
  '#realityBacklogSourceReview');
 await tick();
 assert.deepEqual(chat.calls.map(c=>c.method),['GET']);
 assert.match(chat.calls[0].url,/view=work_backlog_source_review/);
 const action=chat.button('Authorize source-review shift');
 assert.equal(action.hidden,false);
 await action.events.click();
 assert.equal(chat.calls[1].body.action,'AUTHORIZE_EXACT_BACKLOG_SOURCE_REVIEW_SHIFT');
 assert.equal(chat.calls[1].body.expected_fingerprint,fingerprint);
});
test('an open shift blocks the Work backlog start from replacing it',async()=>{
 const u=mount('/work',[read({shifts:[{shift_id:shiftId,status:'AWAITING_EXACT_ORIGINAL_WORK'}]})]);
 await u.open('backlog-review');
 assert.equal(u.title(),'Your existing shift');
 assert.equal(u.button('Authorize source-review shift').hidden,true);
 assert.equal(u.calls.length,1);
});
