// Work uses the existing signed Chat continuation, never the new-shift endpoint.
const SHIFTS='/api/reality/personal-governed-employee-shift';
const WORK='/api/reality/personal-chat-work';
const WAKE='/api/reality/personal-chat-existing-shift-status';
const UUID=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const SRC=/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i;
const OPEN=new Set(['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK']);
const SAVED=new Set(['CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED',
 'CHAT_EXISTING_SHIFT_WAKE_ENQUEUED','CHAT_EXISTING_SHIFT_WAKE_ALREADY_QUEUED',
 'CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED']);
const unmodified=x=>x?.installation_authorized===false&&x.production_changed===false&&
 x.original_job_completed===false&&x.new_shift_started===false;

export function getCurrentShift(read){
 if(read?.status!=='OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK'||read.production_changed!==false||
    read.job_started_by_read!==false||!Array.isArray(read.shifts))
  throw Error('SHIFT_READ_UNVERIFIED');
 const shifts=read.shifts.filter(s=>OPEN.has(s?.status)&&!s.closed_at);
 if(shifts.length>1)throw Error('SHIFT_SCOPE_AMBIGUOUS');
 if(shifts.length&&!UUID.test(shifts[0].shift_id||''))throw Error('SHIFT_ID_UNVERIFIED');
 return shifts[0]||null;
}

export function savedResumeSource(history,conversation,shift){
 const inbox=history?.work_handoff;
 if(!UUID.test(conversation||'')||history?.conversation_id!==conversation||
    history.continuity?.history_source!=='AUTHENTICATED_SUPABASE_RLS'||
    inbox?.status!=='OWNER_CHAT_WORK_INTAKE_READBACK'||inbox.conversation_id!==conversation||
    inbox.source!=='AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK'||
    inbox.installation_authorized!==false||inbox.production_changed!==false||
    !UUID.test(inbox.owner_id||'')||!Array.isArray(inbox.items)||!Array.isArray(history.messages))
  return null;
 const authorized=Date.parse(shift.authorized_at);
 if(!Number.isFinite(authorized))return null;
 // Keep the Work button narrower than the free-text Chat classifier. It
 // offers only one unambiguous, explicit, already saved shift instruction.
 const eligible=history.messages.filter(m=>m?.role==='user'&&UUID.test(m.request_id||'')&&
  SRC.test(m.source_ref||'')&&typeof m.text==='string'&&m.text.length<=6000&&
  /^(?:reality\s*[,.:]?\s*)?(?:please\s+)?(?:resume|continue|finish)\s+(?:(?:my|the|our|this|already|existing|authorized|active|current|employee|maintenance)\s+){1,7}shift\b/i.test(m.text.trim())&&
  !/\b(?:install|approve|deploy|production|restart|new\s+shift)\b/i.test(m.text)&&
  Date.parse(m.created_at)>=authorized);
 // A previously recorded or ambiguous instruction is not a reason to
 // pick a different request. Prefer no control to a duplicate effect.
 if(eligible.length!==1)return null;
 const m=eligible[0];
 const items=inbox.items.filter(i=>i.request_id===m.request_id&&i.source_ref===m.source_ref);
 if(items.length!==1||items[0].status!=='PENDING'||items[0].development||
    items[0].execution_authorized_by_chat!==false||items[0].installation_authorized!==false||
    items[0].production_changed!==false)return null;
 return {conversation_id:conversation,request_id:m.request_id,source_ref:m.source_ref,
  shift_id:shift.shift_id,authorized_at:shift.authorized_at,text:m.text};
}

function boundSaved(result,source){
 return SAVED.has(result?.status)&&unmodified(result)&&
  result.shift_id===source.shift_id&&result.request_id===source.request_id&&
  result.source_ref===source.source_ref&&result.worker_execution_verified===false;
}
function noReceipt(result,source){
 return result?.status==='CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT'&&unmodified(result)&&
  result.request_id===source.request_id&&result.source_ref===source.source_ref&&
  result.wake_enqueued===false&&result.worker_execution_verified===false;
}
async function get(url,options={}){
 const r=await fetch(url,{method:'GET',credentials:'same-origin',cache:'no-store',
  signal:AbortSignal.timeout(30000),...options});
 const body=await r.json().catch(()=>null);
 if(!r.ok||body?.ok!==true)throw Object.assign(Error('SHIFT_READ_UNAVAILABLE'),{http:r.status});
 return body;
}
function workRequest(read,action,source){
 return read(WORK,{method:'POST',headers:{'content-type':'application/json'},
  body:JSON.stringify({action,conversation_id:source.conversation_id,request_id:source.request_id})});
}
export async function inspectWorkContinuation(read,conversation){
 const shift=getCurrentShift(await read(SHIFTS));
 if(!shift)return {state:'none'};
 if(shift.status!=='AWAITING_EXACT_ORIGINAL_WORK')
  return {state:shift.status==='RUNNING'?'running':'queued',shift};
 if(shift.planned_end_at!=='infinity'||!(Date.parse(shift.planned_start_at)<=Date.now()))
  return {state:'waiting',shift};
 // This account-wide read prevents treating a previously queued wake as
 // a new task. It doesn't expose or depend on the active conversation.
 try{
 const wake=await read(WAKE);
 if(wake.status==='OWNER_LATEST_SIGNED_SHIFT_CHAT_WAKE_VERIFIED'&&
    wake.shift_id===shift.shift_id&&wake.wake_enqueued===true&&unmodified(wake))
  return {state:'saved',shift,result:wake};
 if(wake.status!=='NO_OWNER_ACTIVE_SIGNED_SHIFT_CHAT_WAKE'||wake.wake_enqueued!==false||
    wake.installation_authorized!==false||wake.original_job_completed!==false||
    wake.production_changed!==false)
  return {state:'waiting',shift};
 if(!UUID.test(conversation||''))return {state:'waiting',shift};
 const source=savedResumeSource(await read('/api/reality/personal-chat?conversation_id='+encodeURIComponent(conversation)),conversation,shift);
 if(!source)return {state:'waiting',shift};
 const result=await workRequest(read,'READ_SIGNED_EXISTING_SHIFT_WAKE_STATUS',source);
 if(boundSaved(result,source))return {state:'saved',shift,result};
 if(!noReceipt(result,source))return {state:'waiting',shift};
 return {state:'ready',shift,source};
 }catch{return {state:'waiting',shift};}
}
export async function submitWorkContinuation(read,source){
 // No fresh command and no authorize-start operation. Re-read the exact
 // shift AND saved request before presenting the existing recovery action.
 const current=await inspectWorkContinuation(read,source.conversation_id);
 if(current.shift?.shift_id!==source.shift_id||
    current.shift?.authorized_at!==source.authorized_at)
  throw Error('EXACT_SHIFT_CHANGED');
 if(current.state==='saved')return current.result;
 if(current.state!=='ready'||current.source.request_id!==source.request_id||
    current.source.source_ref!==source.source_ref||current.source.text!==source.text)
  throw Error('EXACT_CONTINUATION_CHANGED');
 const result=await workRequest(read,'RECOVER_SIGNED_EXISTING_SHIFT_INTENT',source);
 if(!boundSaved(result,source))throw Error('EXACT_CONTINUATION_NOT_CONFIRMED');
 return result;
}

export function mountWorkContinuation(host){
 const el=(tag,text)=>{const node=document.createElement(tag);node.textContent=text;return node;};
 const heading=el('h2','Continue your shift');
 const status=el('p','Checking your existing shift…');
 status.className='rx-route-lead';
 status.setAttribute('role','status');status.setAttribute('aria-live','polite');
 const note=el('p','');const actions=document.createElement('div');
 actions.className='rx-quick-actions';
 const check=el('button','Check shift status');check.type='button';check.className='rx-action';
 actions.append(check);
 const controls=document.createElement('div');
 host.replaceChildren(heading,status,note,actions,controls);
 let busy=false;
 // When a write has an uncertain outcome, this open page can only recheck
 // receipts. Reload remains protected by the existing server-side source key.
 const attempted=new Set();
 function showSaved(result){
  controls.replaceChildren();
  status.textContent=result.wake_enqueued===true?
   'Continuation queued for your existing shift.':
   'Continuation request saved for your existing shift.';
  note.textContent='Reality hasn’t confirmed that its worker has picked it up yet. Don’t submit it again.';
 }
 async function refresh(){
  if(busy)return;
  busy=true;check.disabled=true;controls.replaceChildren();
  status.textContent='Checking your existing shift…';note.textContent='';
  try{
   let conversation='';
   try{conversation=localStorage.getItem('reality.private.chat.conversation.v1')||'';}catch{}
   const state=await inspectWorkContinuation(get,conversation);
   if(state.state==='none')status.textContent='No open shift was found. You can plan a new one below.';
   else if(state.state==='running')status.textContent='Your existing shift is marked running. No restart needed.';
   else if(state.state==='queued')status.textContent='Your existing shift is queued to start. No new approval is needed.';
   else if(state.state==='saved')showSaved(state.result);
   else if(state.state==='ready'&&!attempted.has(state.source.request_id)){
    status.textContent='Your existing shift has unfinished work and a saved instruction to continue it.';
    note.textContent='This asks Reality to continue the same shift. It does not approve an installation or start another shift.';
    const source=el('blockquote',state.source.text);
    const button=el('button','Resume existing shift');
    button.type='button';button.className='rx-action';
    button.addEventListener('click',async()=>{
     if(busy||attempted.has(state.source.request_id))return;
     busy=true;check.disabled=true;attempted.add(state.source.request_id);
     controls.replaceChildren();status.textContent='Checking and submitting your saved continuation…';
     try{showSaved(await submitWorkContinuation(get,state.source));}
     catch{status.textContent='Reality couldn’t confirm the resume request.';
      note.textContent='Check shift status before taking any other action. Don’t resend the instruction or start another shift.';}
     finally{busy=false;check.disabled=false;}
    });
    controls.append(source,button);
   }else{
    status.textContent='Your shift is already authorized, but Reality can’t verify a safe resume yet.';
    note.textContent='No new approval or shift is needed here. Check status to see if that changes.';
   }
  }catch(error){
   if(error.http===401){
    status.textContent='Sign in to see your unfinished shift.';
    const link=el('a','Sign in to Reality');link.href='/chat';link.className='rx-action';controls.append(link);
   }else{
    status.textContent='Shift status unavailable.';
    note.textContent='Reality can’t tell whether your shift is waiting or running. Nothing was restarted.';
   }
  }finally{busy=false;check.disabled=false;}
 }
 check.addEventListener('click',()=>void refresh());
 void refresh();
}
