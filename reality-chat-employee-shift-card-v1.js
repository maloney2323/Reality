/* Reality Chat: prepare, discuss, and explicitly authorize the existing
   fingerprinted employee shift. GET is read-only; no model message or
   generated plan starts work. Edited suggestions cannot silently change
   the immutable warrant; only an exact server-verified plan is approvable. */
function mountRealityShiftCard(){
 'use strict';
 const standalone=/^\/work\/?$/.test(location.pathname);
 if(!standalone&&!/^\/chat\/?$/.test(location.pathname))return;
 const panel=document.getElementById('realityChatConversation');
 const workPanel=document.getElementById(standalone?'realityWorkShiftHome':'realityChatShiftHome');
 const transcript=document.getElementById('privateTranscript');
 const prompt=document.getElementById('privatePrompt');
 if(!workPanel||document.getElementById('realityCreateShift')||(!standalone&&(!panel||!transcript||!prompt)))return;
 const block=document.createElement('section');
 block.className='reality-chat-employee-shift-card';
 block.id='realityCreateShift';
 block.setAttribute('aria-label','Plan an automated employee shift');
 const x=(tag,text)=>{const e=document.createElement(tag);if(text!==undefined)e.textContent=text;return e};
 const title=x('h3','Your shift');
 const detail=x('p','Reality checks whether you have an existing shift or a new plan to review. Nothing starts until you authorize it.');
 const actions=x('div');actions.className='reality-shift-plan-actions';
 const prepare=x('button','Check shift status');prepare.type='button';
 const close=x('button','Close');close.type='button';close.addEventListener('click',()=>{block.hidden=true;});
 const approve=x('button','Authorize & start shift');approve.type='button';approve.hidden=true;approve.disabled=true;
 const scheduling=x('details');scheduling.hidden=true;
 const scheduleSummary=x('summary','Schedule for later (optional)');
 const scheduleLabel=x('label','Start at your local time');
 const startAt=x('input');startAt.type='datetime-local';
 scheduleLabel.append(startAt);scheduling.append(scheduleSummary,scheduleLabel);
 startAt.addEventListener('input',()=>{approve.textContent=startAt.value?'Authorize & schedule shift':backlogReview?'Authorize source-review shift':'Authorize & start shift';});
 const edit=x('button','Discuss changes in Chat');edit.hidden=true;
 const reset=x('button','Discard edit request · restore verified plan');reset.hidden=true;
 const info=x('p','Open Work to check your shift.');
 info.setAttribute('role','status');info.setAttribute('aria-live','polite');
 const work=x('div');work.className='reality-shift-plan-assignments';
 actions.append(approve,prepare,edit,reset,close);
 block.append(title,info,detail,work,scheduling,actions);
 // One card and one authorization handler, shared by Work and the Chat deep link.
 const composer=document.getElementById('realityChatComposer');
 if(!standalone&&(!composer||composer.parentNode!==panel))return;
 close.hidden=true;
 block.hidden=standalone;
 workPanel.append(block);
 let inWork=true;
 let chatPlan=null,pendingChatPlan=null;
 function showPlan(){
  inWork=false;close.hidden=false;block.hidden=false;
  if(block.parentNode!==transcript)transcript.append(block);
  block.scrollIntoView({block:'nearest'});
 }
 function openWork(){
  if(processing)return;
  if(chatPlan){
   chatPlan=null;pendingChatPlan=null;
   requestedHours=8;allEmployees=false;fullWorkforce=false;backlogReview=false;
   revisionRequested=false;editing=false;startAt.value='';
  }
  if(!inWork){
   inWork=true;close.hidden=true;block.hidden=false;workPanel.append(block);
  }
  void load();
 }
 if(standalone){
  window.addEventListener('reality:work-plan-shift',event=>{
   if(processing)return;
   fullWorkforce=event.detail?.mode==='full-workforce';
   backlogReview=event.detail?.mode==='backlog-review';
   allEmployees=event.detail?.mode==='employees';
   block.hidden=false;
   block.scrollIntoView({block:'nearest'});
   void load();
  });
 }else window.addEventListener('reality:chat-work-opened',openWork);
 window.addEventListener('reality:chat-request-started',event=>{
  const {conversation_id,request_id}=event.detail||{};
  if(!chatPlan||!UUID.test(conversation_id||'')||!UUID.test(request_id||''))return;
  draft=null;approve.hidden=true;approve.disabled=true;scheduling.hidden=true;
  edit.hidden=true;reset.hidden=true;work.replaceChildren();
  title.textContent='Review a current shift proposal';
  info.textContent='The earlier Chat proposal is no longer available to approve.';
  detail.textContent='';
 });
 function showRequestedPlan(p){
  chatPlan=p;
  fullWorkforce=false;backlogReview=false;
  requestedHours=p?.duration_hours??8;
  allEmployees=p?.all_employees===true;
  revisionRequested=false;editing=false;startAt.value='';
  title.textContent=requestedHours+'-hour proposed employee shift';
  approve.textContent='Authorize & start shift';
  showPlan();void load();
 }
 function openChatPlan(p){
  if(standalone||typeof p?.isCurrent!=='function'||!p.isCurrent()||
     !Number.isSafeInteger(p.duration_hours)||p.duration_hours<1||p.duration_hours>12)return;
  if(processing){pendingChatPlan=p;return;}
  showRequestedPlan(p);
 }
 window.addEventListener('reality:open-shift-plan',event=>{
  // The existing explicit workspace button dispatches this event without
  // a payload. It still opens its separate read-only planning form.
  if(event.detail==null){if(!standalone&&!processing)showRequestedPlan(null);return;}
  openChatPlan(event.detail);
 });
 function finishProcessing(){
  processing=false;prepare.disabled=false;
  const pending=pendingChatPlan;pendingChatPlan=null;
  if(pending)openChatPlan(pending);
 }
 if(!standalone)new MutationObserver(()=>{if(!inWork&&!block.hidden&&block.parentNode!==transcript)transcript.append(block);}).observe(transcript,{childList:true});
 const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
 const SHA=/^sha256:[a-f0-9]{64}$/;
 const URL=/^https:\/\/github\.com\/maloney2323\/Reality\/(?:issues|pull|actions\/runs)\/[1-9]\d*$/;
 const active=new Set(['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK']);
 let draft=null,editing=false,revisionRequested=false,processing=false;
 let requestedHours=8,allEmployees=false,fullWorkforce=false,backlogReview=false;
 async function request(url,options={}){
  const res=await fetch(url,{method:'GET',credentials:'same-origin',cache:'no-store',
   signal:AbortSignal.timeout(40000),...options});
  const data=await res.json().catch(()=>null);
  if(!res.ok||!data||data.ok!==true)throw Error(data?.error||'Owner shift readback unavailable');
  return data;
 }
 function validDraft(p){
  const tasks=p?.combined_employee_work_orders;
  return p?.version==='reality-eight-hour-employee-shift-draft-v1'&&
    p.status==='DRAFT_ONLY_NOT_SCHEDULED_OR_AUTHORIZED'&&
    p.read_only===true&&p.owner_approval_created===false&&
    p.job_started===false&&p.production_changed===false&&
    p.installation_authorized===false&&SHA.test(p.expected_fingerprint||'')&&
    p.shift_duration_hours===requestedHours&&p.shift_duration_minutes===requestedHours*60&&
    Array.isArray(p.slots)&&p.slots.length===8&&
    p.slots.every((s,i)=>s.sequence===i+1)&&
    tasks?.version==='reality-riley-taylor-combined-work-orders-v1'&&
    tasks.plan_fingerprint===p.expected_fingerprint&&
    tasks.operating_model==='ONE_OPENAI_MODEL_SWITCHES_EMPLOYEE_ROLE_CONTEXT'&&
    tasks.execution_started===false&&tasks.installation_authorized===false&&
    tasks.production_changed===false&&
    Number.isSafeInteger(tasks.task_count)&&tasks.task_count<=4&&
    tasks.task_count>=0&&Array.isArray(tasks.tasks)&&
    tasks.tasks.length===tasks.task_count&&
    tasks.tasks.every(t=>URL.test(t.source_ref||'')&&
     Array.isArray(t.employees)&&t.employees.join(',')==='Riley,Taylor'&&
     t.state==='READY_FOR_ONE_OWNER_SHIFT_AUTHORIZATION'&&
     t.owner_authorization_required===true&&
     t.production_changed===false&&t.installation_authorized===false&&
     typeof t.title==='string'&&t.title.length<=210);
 }
 function triggerMessage(r){
  if(r?.status==='GOVERNED_START_WORKER_OBSERVED')return 'Reality’s worker has picked up this shift. The work is not yet complete.';
  if(r?.status==='GOVERNED_START_WAKE_QUEUED')return 'Reality queued the start and is waiting for its worker to pick up the shift.';
  if(r?.status==='GOVERNED_START_SCHEDULED')return 'Scheduled for later. No work has started.';
  return 'Authorization is saved. Reality hasn’t confirmed that work has started yet.';
 }
 function showExisting(s,trigger){
  draft=null;approve.hidden=true;scheduling.hidden=true;edit.hidden=true;reset.hidden=true;
  title.textContent='Your existing shift';
  detail.textContent='You’ve already authorized this shift. There’s no need to start another.';
  info.textContent=s.status==='AWAITING_EXACT_ORIGINAL_WORK'?
   'Waiting for Reality to verify the next job. Nothing for you to approve here.':
   triggerMessage(trigger);
  work.replaceChildren();
  if(Array.isArray(s.steps)){
   const evidence=x('details');evidence.append(x('summary','See existing assignments'));
   const list=x('ul');for(const st of s.steps.filter(z=>URL.test(z.source_ref||''))){
    const line=x('li',String(st.source_title||st.source_ref).slice(0,250)+
     ' · '+String(st.state||'UNKNOWN').slice(0,65));list.append(line);
   }if(list.children.length){evidence.append(list);work.append(evidence);}
  }
 }
 async function appendAllRoleProposals(stillCurrent=()=>true){
  const data=await request('/api/reality/personal-employee-roster');
  if(!stillCurrent())return;
  const roles=data.proposed_employees;
  if(data.owner_scope_verified!==true||data.worker_execution_authorized!==false||
     data.production_changed!==false||!Array.isArray(roles)||roles.length!==8||
     new Set(roles.map(r=>r.display_name)).size!==8)
   throw Error('All-employee roster readback unverified');
  work.append(x('h4',standalone?'Work to review by employee':'All eight employees — source-backed planning preview'));
  const list=x('ul');
  const seen=new Set();
  for(const role of roles){
   if(typeof role.display_name!=='string'||typeof role.role!=='string'||
      !Array.isArray(role.candidate_jobs))throw Error('Employee role evidence unverified');
   const li=x('li');li.append(x('strong',role.display_name+' · '+role.role));
   const jobs=role.candidate_jobs.filter(j=>URL.test(j.source_url||'')&&
    typeof j.title==='string'&&j.authorized_execution===false&&
    j.independently_verified_done===false&&!seen.has(j.source_url)).slice(0,2);
   if(!jobs.length)li.append(x('p','No distinct source-backed assignment available in this preview.'));
   for(const j of jobs){
    seen.add(j.source_url);
    const link=x('a',j.title.slice(0,210));link.href=j.source_url;link.target='_blank';link.rel='noopener noreferrer';
    const desc=x('p','Proposed source review — not yet execution-authorized.');li.append(link,desc);
   }
   list.append(li);
  }
  work.append(list);
  work.append(x('p',standalone?'These are candidate assignments, not shifts ready to start. Reality can only authorize one verified shift at a time from Work.':'The existing executable shift contract does not yet bind all eight roles to one approval. No full-team start is offered until those assignments are in the exact signed scope.'));
 }
 async function renderFullWorkforce(){
  info.textContent='Reviewing the Work backlog and checking which sources are already settled…';
  const data=await request('/api/reality/personal-governed-employee-shift?view=full_workforce_draft');
  const p=data.full_employee_shift_draft;
  if(p?.status!=='FULL_EMPLOYEE_SHIFT_REVIEW_DRAFT_ONLY'||p.read_only!==true||
     p.shift_started!==false||p.shift_authorized!==false||p.installation_authorized!==false||
     p.production_changed!==false||p.qualified_executable_jobs!==0||
     !Array.isArray(p.assignments)||p.assignments.length>12||
     !Array.isArray(p.employees)||p.employees.length!==8)
   throw Error('Full workforce draft unverified');
  title.textContent='Full employee shift draft';
  info.textContent=p.catalog_records_reviewed+' findings reviewed · '+p.shift_duration_hours+
   '-hour window · '+p.assignments.length+(p.assignments.length===1?' proposed assignment':' proposed assignments');
  detail.textContent='A plan for checking the work. It isn’t ready to authorize or run.';
  const list=x('ol');
  for(const a of p.assignments){
   if(!URL.test(a.source_url||'')||a.independently_qualified!==false)
    throw Error('Unverified full workforce source');
   const item=x('li');
   item.append(x('strong',a.employee+' · '+a.title),x('p',a.role+' · '+a.planning_minutes+' minutes set aside for review'));
   const link=x('a','View finding');link.href=a.source_url;link.target='_blank';link.rel='noopener noreferrer';
   item.append(link);list.append(item);
  }
  if(p.assignments.length)work.append(list);
  else work.append(x('p','Reality didn’t find any source work it could put in this draft.'));
  work.append(x('p',p.preflight_minutes+' minutes for source checks · '+p.close_minutes+
   ' minutes to review results'+(p.unassigned_minutes?' · '+p.unassigned_minutes+' minutes unassigned':'')));
  const coverage=x('details');coverage.append(x('summary','What’s left out or still waiting'));
  coverage.append(x('p',p.candidates_left_in_backlog+' findings left in the backlog · '+
   p.known_settled_excluded+' known settled sources excluded · '+p.duplicate_sources_excluded+' duplicate sources excluded · '+
   p.historical_changes_excluded+' past changes excluded · '+p.historical_failures_needing_fresh_proof+' older failures need fresh evidence.'));
  if(p.awaiting_classification||p.rejected_untrusted_candidates)
   coverage.append(x('p',(p.awaiting_classification+p.rejected_untrusted_candidates)+' findings need source review or classification.'));
  if(p.source_coverage!=='SOURCE_BACKED_DISCOVERY_OBSERVED'||p.source_catalog_truncated)
   coverage.append(x('p','Source coverage is incomplete. The draft only uses findings Reality could check.'));
  const team=x('ul');
  for(const employee of p.employees)
   team.append(x('li',employee.employee+' · '+employee.planned_count+' in this draft · '+employee.candidate_count+' backlog candidates'));
  coverage.append(team);work.append(coverage);
 }
 async function load(){
  const opening=chatPlan;
  const stillCurrent=()=>!opening||opening===chatPlan&&opening.isCurrent();
  if(processing||!stillCurrent())return;
  processing=true;draft=null;prepare.disabled=true;approve.hidden=true;approve.disabled=true;
  edit.hidden=true;reset.hidden=true;scheduling.hidden=true;
  work.replaceChildren();title.textContent='Your shift';detail.textContent='';
  prepare.textContent=fullWorkforce?'Refresh draft':'Check shift status';
  approve.textContent=startAt.value?'Authorize & schedule shift':backlogReview?'Authorize source-review shift':'Authorize & start shift';
  info.textContent='Checking your current shift…';
  try{
   if(fullWorkforce){await renderFullWorkforce();return;}
   async function readShift(query=''){
    const data=await request('/api/reality/personal-governed-employee-shift'+query);
    if(data.status!=='OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK'||
       data.production_changed!==false||
       data.shift_approval_does_not_authorize_installation!==true||
       !Array.isArray(data.shifts)||data.shifts.length>5)
      throw Error('Shift owner or execution boundary not verified');
    const existing=data.shifts.find(s=>active.has(s.status)&&!s.closed_at);
    if(existing&&!UUID.test(existing.shift_id||''))throw Error('Existing shift identity not verified');
    return {data,existing};
   }
   const current=backlogReview?
    await readShift('?view=work_backlog_source_review&hours='+requestedHours):await readShift();
   if(!stillCurrent())return;
   if(current.existing){showExisting(current.existing,current.data.governed_auto_trigger);if(allEmployees)await appendAllRoleProposals(stillCurrent);return;}
   if(standalone&&allEmployees){
    title.textContent='Plan by employee';
    info.textContent='Checking candidate assignments…';
    await appendAllRoleProposals();
    info.textContent='Review which employees could take the work. No shifts have been created.';
    return;
   }
   info.textContent='Checking for work Reality can propose…';
   const {data,existing}=backlogReview?current:await readShift('?hours='+requestedHours);
   if(!stillCurrent())return;
   if(existing){showExisting(existing,data.governed_auto_trigger);if(allEmployees)await appendAllRoleProposals(stillCurrent);return;}
   const p=data.requested_shift_draft;
   if(!validDraft(p))throw Error('Exact owner shift draft was not independently verified');
   if(backlogReview&&(p.backlog_source_review?.source_review_only!==true||
      p.backlog_source_review.independently_reconciled_sources!==p.combined_employee_work_orders.task_count))
    throw Error('Backlog source-review scope not verified');
   draft=p;editing=revisionRequested;edit.hidden=standalone;
   reset.hidden=!revisionRequested;
   const count=p.combined_employee_work_orders.task_count;
   title.textContent=count?(backlogReview?'Proposed backlog review shift':'Proposed shift'):'No shift ready to authorize';
   info.textContent=count?requestedHours+'-hour work window · Riley and Taylor · '+count+
    (count===1?' assignment':' assignments'):'Reality hasn’t found work it can include in a shift yet.';
   detail.textContent=count?(backlogReview?
    'Riley and Taylor will check these specific open issues and record evidence for the next decision. This is not approval to repair or install anything.':
    'Review the assignments below. Starting authorizes Reality to check the work, not to install changes.'):
    'No action needed from you.';
   if(revisionRequested)info.textContent='Reality hasn’t verified a plan with your edits. Discard the edits to review the original plan again.';
   const list=x('ul');
   for(const t of p.combined_employee_work_orders.tasks){
    const li=x('li');const name=x('strong',t.title);
    const evidence=x('details');evidence.append(x('summary','See assignment source'));
    const source=x('a','Open source');source.href=t.source_ref;
    source.target='_blank';source.rel='noopener noreferrer';
    evidence.append(source);li.append(name,evidence);list.append(li);
   }
   if(list.children.length)work.append(list);

   if(allEmployees){
    await appendAllRoleProposals(stillCurrent);
    if(!stillCurrent())return;
    title.textContent='Full team planning preview';
    detail.textContent='This preview cannot be authorized from here.';
    info.textContent='All-employee planning preview for '+requestedHours+' hours. The exact signed scope currently covers Riley + Taylor only. No full-team work has been authorized.';
    return;
   }
   if(opening&&!opening.approvalBinding){
    draft=null;
    info.textContent='This Chat proposal is missing its saved-request proof. Nothing can be authorized from this card.';
    return;
   }
   if(p.combined_employee_work_orders.task_count>0&&!revisionRequested){
    approve.hidden=false;approve.disabled=false;scheduling.hidden=false;
   }
  }catch(err){
   if(!stillCurrent())return;
   draft=null;
   const reason=String(err?.message||'Unverified source').slice(0,160);
   title.textContent=fullWorkforce?'Full employee shift draft unavailable':'Shift status unavailable';
   info.textContent=reason==='SHIFT_SIGN_IN_REQUIRED'?
    'Sign in to Reality to check your shift.':
    fullWorkforce?'Reality couldn’t verify the backlog or settled work for this draft. Nothing was started.':
    'Reality couldn’t verify your shift. Nothing for you to authorize right now.';
   detail.textContent='Check shift status again later. This does not cancel or restart an existing shift.';
   if(standalone&&reason==='SHIFT_SIGN_IN_REQUIRED'){
    const signIn=x('a','Sign in to Reality');signIn.href='/chat';work.append(signIn);
   }
  }finally{finishProcessing();}
 }
 prepare.addEventListener('click',()=>void load());
 edit.addEventListener('click',()=>{
  const plan=draft;
  editing=true;revisionRequested=true;reset.hidden=false;
  approve.hidden=true;approve.disabled=true;scheduling.hidden=true;
  const summaries=plan?.combined_employee_work_orders.tasks.map(t=>
    '- '+t.title+' ('+t.source_ref+')').join('\n')||'(existing shift)';
  prompt.value='Reality, help me revise my automated employee shift proposal. '+
   'Use the existing AI employee roles and source-backed jobs, exclude previously settled work, and organize the assignments by employee. '+
   'Show an editable review draft with priorities, acceptance criteria, and risks. '+
   'Do NOT start a new shift, alter an existing signed warrant, or approve an installation.\n'+
   'Current source suggestions:\n'+summaries+'\nProposed changes: ';
  prompt.dispatchEvent(new Event('input',{bubbles:true}));
  if(inWork){window.dispatchEvent(new Event('reality:shift-plan-discussion'));showPlan();}
  prompt.focus({preventScroll:true});
  info.textContent='You can discuss and save revisions in Chat. The currently generated exact plan is no longer approvable; changed assignments must be rebound to a new verified plan fingerprint before execution.';
 });
 reset.addEventListener('click',()=>{
  revisionRequested=false;editing=false;reset.hidden=true;void load();
 });
 approve.addEventListener('click',async()=>{
  if(processing||block.hidden||approve.hidden||approve.disabled||(chatPlan&&(!chatPlan.isCurrent()||!chatPlan.approvalBinding))||
     allEmployees||editing||revisionRequested||!draft||!validDraft(draft)||
     draft.combined_employee_work_orders.task_count===0)return;
  processing=true;approve.disabled=true;prepare.disabled=true;
  info.textContent='Verifying the current source fingerprint and recording your one explicit start approval…';
  try{
   const p=draft;
   const requestedStart=startAt.value?new Date(startAt.value):new Date();
   if(!Number.isFinite(requestedStart.valueOf())||requestedStart.valueOf()<Date.now()-120000){
    info.textContent='Choose a valid future start time, or clear scheduling to start now.';
    return;
   }
   const after=await request('/api/reality/personal-governed-employee-shift',{
    method:'POST',headers:{'content-type':'application/json'},
    body:JSON.stringify({action:chatPlan?'AUTHORIZE_CURRENT_CHAT_EMPLOYEE_SHIFT':
     backlogReview?'AUTHORIZE_EXACT_BACKLOG_SOURCE_REVIEW_SHIFT':'AUTHORIZE_EXACT_EMPLOYEE_SHIFT',
     ...(chatPlan?{chat_proposal_binding:chatPlan.approvalBinding}:{}),
     expected_fingerprint:p.expected_fingerprint,
     planned_start_at:requestedStart.toISOString(),
     start_mode:startAt.value?'SCHEDULE':'START_NOW',
     completion_bound:true,requested_hours:p.shift_duration_hours})
   });
   if(!['SHIFT_DURABLY_AUTHORIZED','SHIFT_ALREADY_AUTHORIZED'].includes(after.status)||
      !UUID.test(after.shift_id||'')||
      after.initial_authorization_recorded!==true||
      after.installation_authorized!==false||
      after.worker_dispatch_verified!==false||
      after.production_changed!==false)
    throw Error('No independent owner shift authorization receipt');
   title.textContent='Shift authorized';
   detail.textContent='No further start approval is needed.';
   info.textContent=triggerMessage(after.governed_auto_trigger);
   work.replaceChildren();
   draft=null;approve.hidden=true;scheduling.hidden=true;edit.hidden=true;
  }catch(err){
   draft=null;approve.hidden=true;
   if(err?.message==='CHAT_SHIFT_PROPOSAL_SUPERSEDED'||err?.message==='CHAT_SHIFT_PROPOSAL_BINDING_REQUIRED'){
    title.textContent='Shift proposal no longer current';
    info.textContent='No approval was recorded. Review the plan tied to your latest saved request.';
    detail.textContent='';edit.hidden=true;scheduling.hidden=true;work.replaceChildren();
    return;
   }
   title.textContent='Start not yet confirmed';
   info.textContent='Reality couldn’t confirm whether your approval was saved. Check shift status before trying again.';
   detail.textContent='Don’t start a second shift.';
   edit.hidden=true;work.replaceChildren();
  }finally{finishProcessing();}
 });
 function revealLinkedShift(){
  if(standalone||location.hash!=='#realityCreateShift')return;
  // A direct link opens the SAME Chat card; it never authorizes work.
  showPlan();block.scrollIntoView({block:'nearest'});
  // A deep link must not ask the shift API before Chat has restored its
  // authenticated session. This is a read-only wait, not an approval.
  const ready=document.getElementById('privateReady');
  if(ready?.style.display==='block'){void load();return;}
  info.textContent='Checking the Reality Chat session before reading your existing shift. No new shift has been requested.';
  if(!ready||revealLinkedShift.authObserver)return;
  const observer=new MutationObserver(()=>{
   if(ready.style.display!=='block')return;
   observer.disconnect();revealLinkedShift.authObserver=null;
   if(location.hash==='#realityCreateShift')void load();
  });
  revealLinkedShift.authObserver=observer;
  observer.observe(ready,{attributes:true,attributeFilter:['style']});
 }
 window.addEventListener('hashchange',revealLinkedShift);
 revealLinkedShift();
 if(!standalone&&location.hash!=='#realityCreateShift'&&document.body?.dataset.realityChatPanel==='work'&&
    !document.getElementById('realityChatPanelWork')?.hidden)openWork();
}
if(/^\/work\/?$/.test(location.pathname)&&!document.getElementById('realityWorkShiftHome')){
 window.addEventListener('reality:work-shift-host-ready',mountRealityShiftCard,{once:true});
}else mountRealityShiftCard();
