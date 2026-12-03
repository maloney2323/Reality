/* Reality Chat · exact Final Loop child-review consent on ONE existing shift.
 * Chat displays the service-bound packet and records a deliberate click.
 * Never creates customer acceptance, a new job, extra scope, or execution.
 */
(()=>{
 'use strict';
 if(!/^\/chat\/?$/.test(location.pathname))return;
 const ready=document.getElementById('privateReady');
 const thread=document.getElementById('privateTranscript');
 const composer=document.getElementById('realityChatComposer');
 if(!ready||!thread||!composer||document.getElementById('realityFinalLoopChildApproval'))return;
 const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
 const HASH=/^sha256:[a-f0-9]{64}$/;
 const WORK=/^work:[a-f0-9]{32}$/;
 const REF=/^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/;
 const URL='/api/reality/owner-final-loop-child-approval';
 const signed=()=>ready.style.display==='block';
 const node=(tag,cls,value)=>{
  const e=document.createElement(tag);
  if(cls)e.className=cls;
  if(value!==undefined)e.textContent=value;
  return e;
 };
 const card=node('section','reality-final-loop-child-approval-card');
 card.id='realityFinalLoopChildApproval';
 card.hidden=true;card.setAttribute('aria-label','Final Loop exact owner review approval');
 const label=node('span','label','REALITY · GOVERNED FINAL LOOP');
 const dismiss=node('button','reality-final-loop-child-refresh','Dismiss');
 dismiss.type='button';dismiss.setAttribute('aria-label','Dismiss review decision');
 const title=node('strong','reality-final-loop-child-title',
  'One unfinished original needs an exact review decision');
 const detail=node('p','reality-final-loop-child-detail','');
 const evidence=node('p','reality-final-loop-child-evidence','');
 const limits=node('p','reality-final-loop-child-limits',
  'Your click accepts the source-bound review goal and authorizes READ-ONLY internal review of the exact scoped source. '+
  'It does not authorize GitHub publication, installation, production changes, '+
  'or parent-job settlement. Other approvals remain separate.');
 const actions=node('div','reality-final-loop-child-actions');
 const approve=node('button','reality-final-loop-child-approve',
  'Approve exact internal review');
 approve.type='button';approve.disabled=true;
 const refresh=node('button','reality-final-loop-child-refresh',
  'Check verified status');
 refresh.type='button';
 actions.append(approve,refresh,dismiss);
 const message=node('p','reality-final-loop-child-message','');
 message.setAttribute('role','status');message.setAttribute('aria-live','polite');
 card.append(label,title,detail,evidence,limits,actions,message);
 // Mount only on an explicit conversation request, within the scrollable thread.
 let opened=false;
 function mount(){if(opened&&signed()&&!thread.contains(card))thread.append(card);}
 function hide(){opened=false;card.hidden=true;card.remove();}
 new MutationObserver(mount).observe(thread,{childList:true});
 dismiss.addEventListener('click',hide);
 window.addEventListener('reality:chat-release-requested',hide);
 window.addEventListener('reality:chat-review-requested',()=>{
  if(!signed())return;
  opened=true;showCheck();mount();card.scrollIntoView({block:'nearest'});
 });

 function showCheck(text='Check the exact current review decision after Chat loads.'){
  card.hidden=!opened;title.textContent='Reality · review decision';detail.textContent=text;
  evidence.textContent='';limits.textContent='Read-only status check. No work starts until you explicitly approve an exact proposal.';
  approve.hidden=true;approve.disabled=true;message.textContent='';
  refresh.textContent='Check review decision';
 }
 let selected=null,busy=false,uncertain=false;
 function valid(packet){
  return packet&&UUID.test(packet.packet_id||'')&&
   REF.test(packet.source_ref||'')&&
   WORK.test(packet.parent_original_work_id||'')&&
   HASH.test(packet.source_manifest_sha256||'')&&
   HASH.test(packet.approval_fingerprint||'')&&
   HASH.test(packet.acceptance_contract_sha256||'')&&
   packet.effect_type==='READ_ONLY_INTERNAL_PR_REVIEW'&&
   Number.isSafeInteger(packet.file_count)&&
   packet.file_count>=9&&packet.file_count<=500&&
   Number.isSafeInteger(packet.proposed_scope_count)&&
   packet.proposed_scope_count>=2&&packet.proposed_scope_count<=63&&
   ['AWAITING_EXACT_OWNER_APPROVAL','APPROVED_ONCE',
    'EFFECT_RESERVED_RECONCILE_ONLY'].includes(packet.state)&&
   typeof packet.approved==='boolean';
 }
 function recovery(p){
  const c=p?.corrective_recovery_qualification,b=c?.budget,n=b?.additional_prepare_authority_required;
  if(!p?.corrective_recovery_approval&&c?.status==='CORRECTIVE_STRATEGY_QUALIFIED_ADDITIONAL_AUTHORITY_REQUIRED'&&
   HASH.test(c.qualification_sha256||'')&&c.packet_id===p.packet_id&&c.original_work_id===p.parent_original_work_id&&
   c.source_manifest_sha256===p.source_manifest_sha256&&c.execution_authorized===false&&c.new_attempt_authorized===false&&
   c.historical_invocation_replay_authorized===false&&b.remaining_prepares===0&&b.additional_verify_authority_required===0&&
   Number.isSafeInteger(n)&&n>0&&n<=p.proposed_scope_count&&b.required_prepares_to_finish===n&&
   Array.isArray(c.rejections)&&c.rejections.length===n&&new Set(c.rejections.map(r=>r.child_work_id)).size===n)
   return {kind:'CORRECTIVE',proposal_sha256:c.qualification_sha256,proposal:c};
  const q=p?.recovery_qualification,v=q?.proposal;
  return !(p?.recovery_approval?.approved===true&&p.recovery_approval.proposal_sha256===q?.proposal_sha256)&&
   q?.status==='SAME_ORIGINAL_MISSING_REVIEW_WORK_QUALIFIED_FOR_EXACT_OWNER_DECISION'&&
   HASH.test(q.proposal_sha256||'')&&q.execution_authorized===false&&q.new_attempt_authorized===false&&q.replay_authorized===false&&
   v?.packet_id===p.packet_id&&v.original_work_id===p.parent_original_work_id&&
   v.source_manifest_sha256===p.source_manifest_sha256&&v.historical_invocation_replay_authorized===false&&
   v.new_budget_authorized===false&&v.prior_budget_preserved===true&&
   Number.isSafeInteger(v.missing_scope_count)&&v.missing_scope_count>0&&v.missing_scope_count<=p.proposed_scope_count&&
   v.proposed_max_new_provider_calls===2*v.missing_scope_count&&
   v.proposed_max_new_prepare_calls===v.missing_scope_count&&v.proposed_max_new_independent_verify_calls===v.missing_scope_count?
   q:null;
 }
 async function readActive(){
  const response=await fetch('/api/reality/personal-governed-employee-shift?hours=8',{
   credentials:'same-origin',cache:'no-store',
   signal:AbortSignal.timeout(16000)
  });
  const data=await response.json().catch(()=>null);
  if(!response.ok||data?.status!=='OWNER_SCOPED_EMPLOYEE_SHIFT_READBACK'||
     data.production_changed!==false||
     !Array.isArray(data.shifts)||data.shifts.length>5)
   throw Error('CURRENT_OWNER_SHIFT_NOT_VERIFIED');
  const active=data.shifts.filter(s=>UUID.test(s.shift_id||'')&&
   ['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(s.status)&&
   !s.closed_at);
  if(active.length>1)throw Error('AMBIGUOUS_ACTIVE_SHIFT');
  return active[0]?.shift_id||null;
 }
 async function readPackets(shiftId){
  const response=await fetch(URL+(shiftId?'?shift_id='+encodeURIComponent(shiftId):''),{
   credentials:'same-origin',cache:'no-store',
   signal:AbortSignal.timeout(16000)
  });
  const data=await response.json().catch(()=>null);
  if(!shiftId&&response.status===400&&data?.error==='EXACT_OWNER_SHIFT_REQUIRED')return null;
  if(!shiftId&&response.status===403)return {unavailable:true,packets:[]};
  if(!response.ok||data?.ok!==true||
     !UUID.test(data.shift_id||'')||(shiftId&&data.shift_id!==shiftId)||
     data.owner_scope_verified!==true||
     data.read_only!==true||data.execution_authorized!==false||
     !Array.isArray(data.packets)||data.packets.length>20||
     !data.packets.every(valid))
   throw Error('EXACT_OWNER_APPROVAL_PACKETS_UNVERIFIED');
  return {shift_id:data.shift_id,packets:data.packets};
 }
 const publishPending=count=>window.dispatchEvent(new CustomEvent('reality:pending-decisions-readback',{detail:{source:'review',count}}));
 async function reload({explicit=false}={}){
  if(!signed()||busy)return;
  busy=true;refresh.disabled=true;approve.disabled=true;
  message.textContent='Reading the exact current decision…';
  try{
   // Canonical benchmark approval is independently scoped by the server.
   // The legacy isolated path still discovers the owner shift explicitly.
   let read=await readPackets(null);
   if(read===null){const active=await readActive();if(!active){selected=null;card.hidden=true;return;}read=await readPackets(active);}
   if(read.unavailable){selected=null;showCheck('The authenticated review boundary did not accept this request. No approval is available from this response.');return;}
   const shiftId=read.shift_id,packets=read.packets;
   const pending=packets.filter(p=>p.state==='AWAITING_EXACT_OWNER_APPROVAL'&&p.approved===false||
    p.state==='EFFECT_RESERVED_RECONCILE_ONLY'&&Boolean(recovery(p)));
   publishPending(pending.length);
   // Reconcile a possibly committed decision before offering any repeat.
   const recorded=selected?.recovery&&packets.find(p=>{
    const a=selected.recovery.kind==='CORRECTIVE'?p.corrective_recovery_approval:p.recovery_approval;
    return p.packet_id===selected.packet_id&&a?.approved===true&&a.proposal_sha256===selected.recovery.proposal_sha256&&HASH.test(a.approval_receipt_sha256||'');
   });
   if(recorded){message.textContent='Bounded continuation approval independently read back. No further approval is required.';approve.hidden=true;selected=null;uncertain=false;return;}
   if(explicit)uncertain=false;
   if(!pending.length){
    selected=null;showCheck('No current exact review decision was returned. Existing work remains governed.');return;
   }
   const p=pending[0];
   const q=recovery(p);
   selected={...p,shift_id:shiftId,recovery:q};
   card.hidden=!opened;approve.hidden=false;refresh.textContent='Check verified status';
   title.textContent='Review request for PR #'+p.source_ref.split('/').pop();
   detail.textContent='Original '+p.parent_original_work_id+
    ' remains open. Reality has identified '+p.file_count+
    ' changed files in '+p.proposed_scope_count+
    ' bounded review scopes. Reality has prepared a goal acceptance contract from the signed shift and verified source; it is not accepted until you approve.';
   evidence.textContent='Pinned source manifest: '+p.source_manifest_sha256+
    ' · exact approval packet: '+p.packet_id+'.';
   message.textContent=uncertain?
    'A prior approval response was uncertain. Use Check verified status before another action.':
    'Your approval has not been recorded. Other work continues within existing authority.';
   if(q?.kind==='CORRECTIVE'){
    const v=q.proposal,b=v.budget;
    title.textContent='Correct rejected reviews for PR #'+p.source_ref.split('/').pop();
    detail.textContent=v.rejections.length+' rejected preparations remain on the same original. '+(p.proposed_scope_count-v.rejections.length)+' verified scopes are preserved. Reality will use the corrected model-response strategy.';
    evidence.textContent='Exact corrective qualification: '+q.proposal_sha256+' · frozen manifest: '+p.source_manifest_sha256;
    limits.textContent='Authorize at most '+b.additional_prepare_authority_required+' additional read-only preparations. '+b.remaining_verifications+' independent verifications are already authorized. Previous invocations remain fenced. No publication, installation, new original or production change.';
    approve.textContent='Approve corrective preparations';
   }else if(q){
    const v=q.proposal;
    title.textContent='Continue unfinished review for PR #'+p.source_ref.split('/').pop();
    detail.textContent=v.missing_scope_count+' unfinished scopes remain in the same original. '+v.preserved_verified_scope_count+
     ' verified scopes are preserved. Historical provider outcomes remain unknown.';
    evidence.textContent='Exact continuation proposal: '+q.proposal_sha256+' · frozen manifest: '+p.source_manifest_sha256;
    limits.textContent='Authorize at most '+v.proposed_max_new_provider_calls+
     ' new read-only model calls ('+v.proposed_max_new_prepare_calls+' preparations and '+v.proposed_max_new_independent_verify_calls+
     ' independent verifications). No historical replay, reset of the prior recovery budget, publication, installation or production changes.';
    approve.textContent='Approve bounded continuation';
   }else{
    limits.textContent='Your click accepts the source-bound review goal and authorizes READ-ONLY internal review of the exact scoped source. It does not authorize publication, installation, production changes or parent settlement.';
    approve.textContent='Approve exact internal review';
   }
   approve.disabled=uncertain;
  }catch{
   card.hidden=!opened;
   if(!selected)showCheck('Reality could not independently read your current exact review decision.');
   message.textContent='The exact read failed or timed out. Check again after Chat finishes loading. No action taken.';
   approve.disabled=true;
  }finally{busy=false;refresh.disabled=false;}
 }
 approve.addEventListener('click',async()=>{
  if(!signed()||busy||uncertain||approve.disabled||!selected)return;
  busy=true;approve.disabled=true;refresh.disabled=true;
  const exact=selected,recovering=Boolean(exact.recovery),correcting=exact.recovery?.kind==='CORRECTIVE';
  message.textContent='Submitting your exact approval once…';
  try{
   // Bounded recovery POST independently re-reads the exact owner packet
   // and the locked SQL approval function requalifies it again. Do not
   // require a redundant browser GET before transmitting the owner's click.
   // Retain the original pre-read for the legacy isolated approval path.
   if(!recovering){
    const {packets}=await readPackets(exact.shift_id);
    const current=packets.find(p=>p.packet_id===exact.packet_id);
    if(!current||current.source_manifest_sha256!==exact.source_manifest_sha256||
       current.parent_original_work_id!==exact.parent_original_work_id||
       current.state!=='AWAITING_EXACT_OWNER_APPROVAL'||current.approved!==false||
       current.approval_fingerprint!==exact.approval_fingerprint)
     throw Error('OWNER_APPROVAL_PACKET_CHANGED');
   }
   const response=await fetch(URL,{
    method:'POST',credentials:'same-origin',cache:'no-store',
    headers:{'content-type':'application/json'},
    body:JSON.stringify({
     intent:correcting?'APPROVE_CORRECTIVE_SAME_OBLIGATION_RECOVERY':recovering?'APPROVE_BOUNDED_SAME_OBLIGATION_RECOVERY':'APPROVE_READ_ONLY_INTERNAL_PR_REVIEW',
     packet_id:exact.packet_id,
     proposal_fingerprint:recovering?exact.recovery.proposal_sha256:exact.approval_fingerprint,
     source_manifest_sha256:exact.source_manifest_sha256
    }),
    signal:AbortSignal.timeout(20000)
   });
   const result=await response.json().catch(()=>null);
   if(!response.ok||result?.ok!==true||
      result.status!==(correcting?'FINAL_LOOP_CORRECTIVE_RECOVERY_APPROVED_ONCE':recovering?'FINAL_LOOP_SAME_OBLIGATION_RECOVERY_APPROVED_ONCE':'FINAL_LOOP_EXACT_CHILD_REVIEW_OWNER_APPROVED_ONCE')||
      (recovering&&(result.proposal_sha256!==exact.recovery.proposal_sha256||result.historical_invocation_replay_authorized!==false))||
      result.packet_id!==exact.packet_id||
      result.parent_original_work_id!==exact.parent_original_work_id||
      !HASH.test(result.approval_receipt_sha256||'')||
      result.execution_authorized!==false||
      result.child_originals_admitted!==0||
      result.original_job_completed!==false||
      result.production_changed!==false)
    throw Error('OWNER_APPROVAL_RECEIPT_UNVERIFIED');
   uncertain=true;
   const {packets:verified}=await readPackets(exact.shift_id);
   if(!verified.some(p=>p.packet_id===exact.packet_id&&
      (correcting?p.corrective_recovery_approval?.approval_receipt_sha256===result.approval_receipt_sha256&&
        p.corrective_recovery_approval?.proposal_sha256===exact.recovery.proposal_sha256&&p.corrective_recovery_approval?.approved===true:
       recovering?p.recovery_approval?.approval_receipt_sha256===result.approval_receipt_sha256&&
        p.recovery_approval?.proposal_sha256===exact.recovery.proposal_sha256&&p.recovery_approval?.approved===true:
       p.state!=='AWAITING_EXACT_OWNER_APPROVAL'&&p.approved===true)))
    throw Error('OWNER_APPROVAL_INDEPENDENT_READBACK_UNVERIFIED');
   publishPending(verified.filter(p=>p.state==='AWAITING_EXACT_OWNER_APPROVAL'&&p.approved===false||p.state==='EFFECT_RESERVED_RECONCILE_ONLY'&&Boolean(recovery(p))).length);
   message.textContent=correcting?'Corrective preparation approval independently read back. Existing verification authority and historical fences are preserved.':recovering?'Bounded continuation approval independently read back. Historical invocations remain fenced; the same original stays open until independent settlement.':'Exact review approval receipted. Child work is still subject to independent admission and verification.';
   selected=null;uncertain=false;
  }catch{
   uncertain=true;
   message.textContent='Approval result uncertain. Check verified status. Reality will not automatically repeat the approval.';
  }finally{busy=false;approve.disabled=true;refresh.disabled=false;}
 });
 refresh.addEventListener('click',()=>void reload({explicit:true}));
 const auth=new MutationObserver(()=>{
  if(!signed()){selected=null;uncertain=false;hide();approve.disabled=true;}
 });
 auth.observe(ready,{attributes:true,attributeFilter:['style']});
 // Sign-in, page restoration and visibility changes never open an approval card.
 // The exact review read and the approval remain separate explicit actions.
})();
