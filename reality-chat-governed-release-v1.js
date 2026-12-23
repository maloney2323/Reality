/* Existing Reality release controller, surfaced in authenticated Chat.
 * The browser supplies no credentials, owner identity, release target or authority.
 * Preparation cannot activate. One explicit exact approval can authorize delivery.
 */
(()=>{
 'use strict';
 if(!/^\/chat\/?$/.test(location.pathname))return;
 const ready=document.getElementById('privateReady');
 const thread=document.getElementById('privateTranscript');
 if(!ready||!thread||document.getElementById('realityChatGovernedRelease'))return;
 const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
 const SHA=/^[a-f0-9]{40}$/;
 const HASH=/^sha256:[a-f0-9]{64}$/;
 const KEY=/^[A-Z][A-Z0-9_]{3,110}$/;
 const URL='/api/reality/governed-worker-release-control-plane';
 const signed=()=>ready.style.display==='block';
 const node=(tag,cls,text)=>{
  const el=document.createElement(tag);if(cls)el.className=cls;
  if(text!==undefined)el.textContent=text;return el;
 };
 const card=node('section','reality-final-loop-child-approval-card');
 card.id='realityChatGovernedRelease';card.hidden=true;
 card.setAttribute('aria-label','Governed worker release');
 const header=node('div','reality-final-loop-child-actions');
 const title=node('strong','reality-final-loop-child-title','Reality · release qualification');
 const dismiss=node('button','reality-final-loop-child-refresh','×');
 dismiss.type='button';dismiss.setAttribute('aria-label','Dismiss release details');
 header.append(title,dismiss);
 const detail=node('p','reality-final-loop-child-detail','Check the independently tested release for your existing authorized shift.');
 const evidenceDetails=node('details','reality-final-loop-child-evidence');
 const evidenceLabel=node('summary','','Technical evidence');
 const evidence=node('p','','');
 const receipt=node('p','','');
 evidenceDetails.hidden=true;
 evidenceDetails.append(evidenceLabel,evidence,receipt);
 const limits=node('p','reality-final-loop-child-limits','Preview only. No new shift, production change, original-job settlement or extra work authority.');
 const actions=node('div','reality-final-loop-child-actions');
 const check=node('button','reality-final-loop-child-refresh','Check release qualification');
 const approve=node('button','reality-final-loop-child-approve','Approve exact Preview release');
 check.type=approve.type='button';approve.hidden=true;approve.disabled=true;
 const delegate=node('button','reality-final-loop-child-approve','Authorize qualified diagnostic activation until warrant completion');
 delegate.type='button';delegate.hidden=true;delegate.disabled=true;
 const revokeTests=node('button','reality-final-loop-child-refresh','Revoke isolated-test delegation');
 revokeTests.type='button';revokeTests.hidden=true;
 const recovery=node('button','reality-final-loop-child-approve','Authorize one recovery preparation');
 recovery.type='button';recovery.hidden=true;recovery.disabled=true;
 const message=node('p','reality-final-loop-child-message','');
 message.setAttribute('role','status');message.setAttribute('aria-live','polite');
 const discuss=node('button','reality-final-loop-child-refresh','Ask Reality what happens next');
 discuss.type='button';discuss.hidden=true;
 actions.append(check,approve,delegate,revokeTests,recovery,discuss);card.append(header,detail,limits,actions,message,evidenceDetails);
 let recoveryPacket=null,packet=null,busy=false,uncertain=false,dismissed=true,epoch=0;
 let sessionPreparationStarted=false,blockedMaintenanceShift=null;
 function presentDecision(){dismissed=false;card.hidden=false;if(!thread.contains(card))thread.append(card);}
 const publishPending=count=>window.dispatchEvent(new CustomEvent('reality:pending-decisions-readback',{detail:{source:'release',count}}));
 function hide(){dismissed=true;card.hidden=true;card.remove();}
 window.addEventListener('reality:chat-review-requested',hide);
 window.addEventListener('reality:chat-release-requested',event=>{
  if(!signed())return;
  presentDecision();
  card.scrollIntoView({block:'nearest'});
  // This explicit Chat button checks the existing packet, never approves it.
  if(event.detail?.check===true&&!busy&&!packet&&!uncertain)void prepareRelease();
 });
 window.addEventListener('reality:maintenance-release-check-blocked',event=>{
  const id=event.detail?.shift_id;
  if(!signed()||!UUID.test(id||''))return;
  blockedMaintenanceShift=id;
  if(!packet||packet.shift_id===id){clear();hide();publishPending(null);}
 });
 window.addEventListener('reality:chat-maintenance-release-requested',event=>{
  const id=event.detail?.shift_id;
  if(!signed()||!UUID.test(id||''))return;
  const report=typeof event.detail?.report==='function'?event.detail.report:()=>{};
  if(busy){report('already-running');return;}
  if(uncertain){report('previous-uncertain');return;}
  if(blockedMaintenanceShift===id)blockedMaintenanceShift=null;
  presentDecision();card.scrollIntoView({block:'nearest'});
  void prepareRelease({expectedShift:id}).finally(()=>report('finished'));
 });
 // Keep the visible Chat decision through saved-history rerenders.
 // Transcript rerenders do not trigger reads or reopen dismissed decisions.
 new MutationObserver(()=>{if(signed()&&!card.hidden&&!thread.contains(card))thread.append(card);})
  .observe(thread,{childList:true});
 const clear=()=>{recoveryPacket=null;recovery.hidden=true;recovery.disabled=true;packet=null;approve.hidden=true;approve.disabled=true;delegate.hidden=true;delegate.disabled=true;};
 let discussionSubject=null;
 discuss.addEventListener('click',()=>{
  if(!signed()||!discussionSubject)return;
  const prompt=document.getElementById('privatePrompt');
  if(!prompt||String(prompt.value||'').trim())return;
  // An unsent conversational question. The model must check its own sources;
  // this client display cannot supply verified state or action authority.
  prompt.value='What happened after my release approval, and what happens next for my existing authorized shift? Check current independent worker and original-work evidence. Explain whether I need to do anything. Shift: '+discussionSubject+'.';
  prompt.dispatchEvent(new Event('input',{bubbles:true}));
  prompt.focus({preventScroll:true});
 });
 const isolated=p=>p?.target_environment==='ISOLATED_PREVIEW'&&
  p.runtime_scope?.authority_lane==='ISOLATED_HISTORICAL_CHECKPOINT'&&
  p.capability_key==='REQUALIFY_EXISTING_CONTINUITY_SOURCE'&&
  /^[a-z]{20}$/.test(p.runtime_scope.runtime_database_project_ref||'')&&
  UUID.test(p.runtime_scope.archived_evidence_event_id||'')&&
  UUID.test(p.runtime_scope.event_id||'')&&
  HASH.test(p.runtime_scope.verified_export_sha256||'')&&
  p.execution_authorized===false&&p.runtime_scope.execution_wake_claimed===false&&
  p.runtime_scope.replay_authorized===false&&p.runtime_scope.installation_authorized===false&&
  !p.runtime_scope.additional_source_authority;
 const valid=p=>p?.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'&&
  UUID.test(p.request_id||'')&&UUID.test(p.shift_id||'')&&SHA.test(p.release_sha||'')&&
  HASH.test(p.proposal_fingerprint||'')&&KEY.test(p.capability_key||'')&&
  /^[a-z0-9-]{6,145}\.vercel\.app$/.test(p.scheduled_alias||'')&&
  /^[A-Za-z0-9][A-Za-z0-9/_-]{3,145}$/.test(p.release_ref||'')&&
  p.owner_approval_granted===false&&
  p.release_changed===false&&p.original_job_completed===false&&
  p.runtime_scope?.shift_id===p.shift_id&&p.runtime_scope.release_sha===p.release_sha&&
  p.runtime_scope.production_changed===false&&
  (isolated(p)||(p.target_environment==='CANONICAL_BENCHMARK_PREVIEW'&&
   p.runtime_scope.authority_lane!=='ISOLATED_HISTORICAL_CHECKPOINT'&&
   p.runtime_scope.child_execution_enabled===false&&p.runtime_scope.parent_delivery_enabled===false));
 async function request(body){
  const r=await fetch(URL,{method:'POST',credentials:'same-origin',cache:'no-store',
   headers:{'content-type':'application/json'},body:JSON.stringify(body),
   signal:AbortSignal.timeout(65000)});
  return {status:r.status,data:await r.json().catch(()=>null)};
 }
 function presentPreparationBlocker(data){
  if(blockedMaintenanceShift&&!packet)return;
  presentDecision();
  title.textContent='Reality · no recovery approval yet';
  detail.textContent=data?.status==='GOVERNED_RELEASE_CHAT_SIGN_IN_REQUIRED'?
   'I need you to sign in again so I can check the existing shift. No approval is available yet.':
   'I can’t verify a recovery action for you to approve yet. Your existing shift authorization hasn’t changed.';
  check.textContent='Recheck release qualification';
  limits.textContent='Preview only. No activation or additional authority is confirmed. Rechecking does not approve or activate a release.';
  evidenceDetails.hidden=true;
  discuss.hidden=true;
  message.textContent='Nothing was approved or restarted. See the maintenance update for the next step.';
  if(data){evidenceDetails.hidden=false;evidenceDetails.open=false;evidence.textContent=report(data);receipt.textContent='';}
 }
 function report(data){
  const status=typeof data?.status==='string'?data.status:'UNVERIFIED_RESPONSE';
  const reason=typeof data?.qualification_status==='string'?data.qualification_status:'';
  const next=typeof data?.next_governed_action==='string'?data.next_governed_action:'';
  return [status,reason,next].filter(Boolean).join(' · ').replaceAll('_',' ');
 }
 async function prepareRelease({automatic=false,expectedShift=null}={}){
  if(!signed()||busy||uncertain)return;
  sessionPreparationStarted=true;
  busy=true;const started=epoch;check.disabled=true;clear();
  message.textContent='Reading independent release and continuity evidence…';
  try{
   const {data}=await request({intent:'OWNER_PREPARE_EXACT_RELEASE'});
   if(started!==epoch||!signed())return;
   if(data?.production_changed!==false||data.original_job_completed!==false)throw Error('Unverified');
   if(['EXACT_RECOVERY_PREPARATION_AUTHORIZATION_REQUIRED','EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED'].includes(data.status)&&
      UUID.test(data.request_id||'')&&UUID.test(data.shift_id||'')&&HASH.test(data.recovery_receipt_sha256||'')&&
      (!expectedShift||expectedShift===data.shift_id)&&data.environment==='BENCHMARK_ONLY'&&data.additional_preparations===1&&
      data.previous_worker_switch_reached===false&&data.release_switch_attempted===false&&
      data.execution_authorized===false&&data.installation_authorized===false&&data.replay_authorized===false){
    presentDecision();
    const recorded=data.status==='EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED';
    title.textContent=recorded?'Reality · Recovery permission recorded':'Reality · Recovery authorization required';
    detail.textContent='Your existing shift is still authorized. The previous attempt stopped before switching workers.';
    limits.textContent='One fresh preparation for the same blocker, benchmark only. This does not approve installation or start a new shift.';
    evidenceDetails.hidden=false;evidence.textContent='Original work: '+String(data.source_ref||'');
    receipt.textContent=recorded?'Approval receipt: '+String(data.authorization_receipt_sha256||''):'';
    message.textContent=recorded?'Permission recorded. Worker activity has not been verified.':'The preparation limit was reached. Review and authorize one fresh preparation.';
    check.textContent='Check recovery status';
    if(!recorded){recoveryPacket=data;recovery.hidden=false;recovery.disabled=false;}
    publishPending(recorded?0:1);
    return;
   }
   if(data.status==='SIGNED_RELEASE_EXACT_OWNER_PACKET_PREPARED'&&
      data.release_switch_attempted===false&&valid(data.release_preparation)){
    const p=data.release_preparation;
    if(blockedMaintenanceShift===p.shift_id){
     publishPending(null);hide();return;
    }
    if(expectedShift&&(p.shift_id!==expectedShift||(!isolated(p)&&p.runtime_scope.diagnostic_only!==true&&p.runtime_scope.isolated_frozen_ci_only!==true)||
       p.runtime_scope.additional_source_authority)){
     publishPending(null);
     title.textContent='Reality · no recovery approval for this shift';
     detail.textContent='The decision I found is not a verified diagnostic recovery for this exact shift.';
     evidenceDetails.hidden=true;message.textContent='Nothing was approved or restarted.';return;
    }
    publishPending(1);
    // A verified outstanding decision is surfaced directly in the existing chat.
    // No synthetic conversation turn, automatic approval, or automatic scroll.
    presentDecision();
    title.textContent='Reality · approval required';
    check.textContent='Recheck release qualification';
    detail.textContent='The tested worker is ready for an exact approval. If you approve, Reality will attempt to activate this version for your existing shift.';
    evidenceDetails.hidden=false;
    evidenceDetails.open=!automatic;
    receipt.textContent='';
    evidence.textContent='Commit '+p.release_sha+' · branch '+p.release_ref+' · '+p.capability_key+
     ' · target '+p.scheduled_alias+' · original '+(p.runtime_scope.original_work_id||'unverified')+
     ' · packet '+p.request_id+' · fingerprint '+p.proposal_fingerprint;
    if(uncertain){message.textContent='An earlier approval outcome is uncertain. No repeat approval is allowed here.';return;}
    const extra=p.runtime_scope.additional_source_authority==='EXACT_SOURCE_ADMISSION_ONLY'&&p.runtime_scope.additional_source_authority_minutes===480;
    if(isolated(p)){
     detail.textContent='Approve one independent review of the saved checkpoint on this isolated preview.';
     limits.textContent='One review only. No new shift, live work, replay, installation or production changes.';
     approve.textContent='Approve one isolated checkpoint review';
     revokeTests.hidden=true;
    }else if(p.runtime_scope.isolated_frozen_ci_only===true){
     detail.textContent='Choose one exact frozen-test approval, or authorize up to four independently qualified isolated tests on this shift.';
     limits.textContent='The delegation ends after four approvals, after four hours, when the shift ends, or when you revoke it, whichever comes first. No installation, external publication, production or governance changes.';
     approve.textContent='Approve this exact isolated test';
     delegate.textContent='Authorize up to four isolated tests on this shift';
     delegate.hidden=false;delegate.disabled=false;revokeTests.hidden=false;
    }else if(extra){
     detail.textContent='Authorize admission of this exact previously selected source and activate its tested Preview worker: '+p.runtime_scope.source_ref;
     limits.textContent='Source admission only, for at most 8 hours after approval. Existing shift and maintenance warrant preserved. No review execution, publication, installation or production change authorized.';
     approve.textContent='Approve exact source admission and Preview release';
    }else{
     limits.textContent='Preview only. No new shift, production change, original-job settlement or extra work authority.';
     approve.textContent='Approve exact Preview release';
    }
    packet=p;approve.hidden=false;approve.disabled=false;
    if(!isolated(p)&&p.runtime_scope.diagnostic_only===true&&p.runtime_scope.activation_artifact?.artifact_sha256){
     delegate.textContent='Authorize qualified diagnostic activation until warrant completion';
     delegate.hidden=false;delegate.disabled=false;
     detail.textContent='I need your standing authorization to activate independently qualified diagnostic releases for this existing maintenance warrant, so I can investigate and resolve my own blockers without asking you to approve every release.';
     limits.textContent+=' Optional standing grant: qualified diagnostic Preview activation for this exact original and existing maintenance warrant until its completion, earlier revocation or its authorized end. Each release still requires independent qualification and a fresh one-use activation claim. No production, schema installation or business execution.';
    }
    message.textContent='Independently qualified. Your exact approval is required. Nothing has been activated.';
   }else{
    publishPending(data.status==='GOVERNED_RELEASE_EXISTING_EXACT_APPROVAL_READ'?0:null);
    if(automatic)hide();
    else if(data.status!=='GOVERNED_RELEASE_EXISTING_EXACT_APPROVAL_READ')presentPreparationBlocker(data);
    else message.textContent=report(data);
   }
  }catch{if(started===epoch&&signed()){publishPending(null);if(automatic)hide();else presentPreparationBlocker(null);}}
  finally{busy=false;check.disabled=false;if(started!==epoch&&signed())sync();}
 }
 check.addEventListener('click',()=>void prepareRelease());
 approve.addEventListener('click',async()=>{
  if(!signed()||busy||uncertain||!packet||approve.disabled||packet.shift_id===blockedMaintenanceShift)return;
  const p=packet,started=epoch;busy=true;uncertain=true;
  approve.disabled=true;check.disabled=true;
  message.textContent='Requalifying and recording your exact approval once…';
  try{
   const extra=p.runtime_scope.additional_source_authority==='EXACT_SOURCE_ADMISSION_ONLY'&&p.runtime_scope.additional_source_authority_minutes===480;
   const decision=extra?{intent:'OWNER_APPROVE_EXACT_SOURCE_ADMISSION_RELEASE',request_id:p.request_id,proposal_fingerprint:p.proposal_fingerprint}:
    {intent:'OWNER_APPROVE_EXACT_RELEASE',request_id:p.request_id,proposal_fingerprint:p.proposal_fingerprint};
   const {data}=await request(decision);
   if(started!==epoch||!signed())return;
   if(data?.production_changed!==false||data.original_job_completed!==false)throw Error('Unverified');
   if(data.status==='GOVERNED_RELEASE_SWITCH_DELIVERED_AWAITING_SIGNED_WORKER_WAKE'&&
      HASH.test(data.owner_approval_receipt_sha256||'')&&data.signed_worker_new_release_observed===false){
    publishPending(0);
    title.textContent='Reality · Upgrade delivered';
    detail.textContent='Your approval was recorded, and Reality reported delivery of the corrected Preview worker.';
    const queued=data.governed_trigger_observation?.wake_queued===true;
    message.textContent=queued?
     'The next worker request is queued to continue your existing authorized work. The next checks are whether the worker actually runs and whether the original job passes independent verification. You do not need to approve this release again.':
     'The next step is to verify worker execution and reconcile the original work. Delivery does not prove the job is complete. You do not need to approve this release again.';
    evidenceDetails.hidden=false;evidenceDetails.open=false;
    receipt.textContent='Approval receipt: '+data.owner_approval_receipt_sha256;
    discussionSubject=p.shift_id;discuss.hidden=false;
    check.textContent='Recheck release qualification';
   }else if(isolated(p)&&data.status==='ISOLATED_CHECKPOINT_OWNER_APPROVAL_RECORDED_AWAITING_SIGNED_WAKE'&&
      data.release_switch_attempted===false&&data.dispatch_attempted===false&&HASH.test(data.approval_receipt_sha256||'')){
    publishPending(0);
    title.textContent='Reality · One-time approval recorded';
    detail.textContent='Your approval covers only this exact isolated checkpoint review.';
    message.textContent='Approval recorded. The signed worker has not yet been verified.';
    evidenceDetails.hidden=false;
    receipt.textContent='Approval receipt: '+data.approval_receipt_sha256;
   }else if(data.status==='EXACT_FROZEN_TEST_APPROVED_FOR_ISOLATED_CLAIM'&&HASH.test(data.approval_receipt_sha256||'')){
    publishPending(0);message.textContent='Exact isolated test approved. No test run or installation has been confirmed.';
    receipt.textContent='Approval receipt: '+data.approval_receipt_sha256;
   }else message.textContent=report(data)+'. Do not repeat approval; reconcile existing authority and effects.';
  }catch{if(started===epoch){publishPending(null);message.textContent='Approval or delivery outcome uncertain. Do not repeat. Check verified status.';}}
  finally{busy=false;clear();check.disabled=false;}
 });
 delegate.addEventListener('click',async()=>{
  if(!signed()||busy||uncertain||!packet||delegate.disabled||packet.shift_id===blockedMaintenanceShift)return;
  const p=packet,started=epoch;busy=true;uncertain=true;
  delegate.disabled=true;approve.disabled=true;check.disabled=true;
  const testOnly=p.runtime_scope.isolated_frozen_ci_only===true;
  message.textContent=testOnly?'Recording your bounded isolated-test delegation…':'Recording your bounded standing authority and activating the independently qualified diagnostic release…';
  try{
   const {data}=await request({intent:testOnly?'OWNER_DELEGATE_ISOLATED_MAINTENANCE_TESTS':'OWNER_DELEGATE_DIAGNOSTIC_BENCHMARK_ACTIVATION',request_id:p.request_id,proposal_fingerprint:p.proposal_fingerprint});
   if(started!==epoch||!signed())return;
   if(testOnly&&data.status==='OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_ACTIVE'&&
      HASH.test(data.grant_receipt_sha256||'')&&data.max_test_admissions===4&&data.dispatch_attempted===false){
    uncertain=false;publishPending(0);revokeTests.hidden=false;
    receipt.textContent='Delegation receipt: '+data.grant_receipt_sha256;
    message.textContent='Delegation recorded. No test was run and no release was switched.';
    return;
   }
   if(['DELEGATED_ACTIVATION_QUEUED_AWAITING_INDEPENDENT_READBACK','DELEGATED_ACTIVATION_GRANT_RECORDED_DISPATCH_UNVERIFIED'].includes(data.status))publishPending(0);
   else publishPending(null);
   message.textContent=report(data)+'. Check independent worker evidence; activation is not settlement.';
  }catch{if(started===epoch){publishPending(null);message.textContent='Delegation or activation outcome uncertain. Do not repeat; reconcile verified state.';}}
  finally{busy=false;clear();check.disabled=false;}
 });
 revokeTests.addEventListener('click',async()=>{
  if(!signed()||busy||revokeTests.hidden)return;
  const started=epoch;busy=true;revokeTests.disabled=true;
  try{
   const {data}=await request({intent:'OWNER_REVOKE_ISOLATED_MAINTENANCE_TESTS'});
   if(started!==epoch||!signed())return;
   if(data.status!=='OWNER_ISOLATED_MAINTENANCE_TEST_DELEGATION_REVOKED'||data.dispatch_attempted!==false)
    throw Error('UNVERIFIED_REVOCATION');
   uncertain=false;clear();message.textContent='Isolated-test delegation revoked. This does not undo a test already claimed.';
  }catch{if(started===epoch)message.textContent='Revocation wasn’t verified. Check the shift authority before relying on it.';}
  finally{busy=false;revokeTests.disabled=false;}
 });
 recovery.addEventListener('click',async()=>{
  if(!signed()||busy||uncertain||!recoveryPacket||recovery.disabled)return;
  const p=recoveryPacket,started=epoch;
  busy=true;recovery.disabled=true;check.disabled=true;
  message.textContent='Recording permission for one fresh preparation…';
  try{
   const {data}=await request({intent:'OWNER_AUTHORIZE_ONE_RECOVERY_PREPARATION',request_id:p.request_id,
    recovery_receipt_sha256:p.recovery_receipt_sha256});
   if(started!==epoch||!signed())return;
   if(data?.status!=='EXACT_RECOVERY_PREPARATION_AUTHORIZATION_RECORDED'||data.request_id!==p.request_id||
      data.recovery_receipt_sha256!==p.recovery_receipt_sha256||!HASH.test(data.authorization_receipt_sha256||'')||
      data.release_switch_attempted!==false||data.execution_authorized!==false||data.installation_authorized!==false)
    throw Error('Unverified');
   title.textContent='Reality · Recovery permission recorded';publishPending(0);
   receipt.textContent='Approval receipt: '+data.authorization_receipt_sha256;
   message.textContent='Permission recorded. Worker activity has not been verified.';
  }catch{if(started===epoch){publishPending(null);message.textContent='Permission not verified. Check recovery status before taking another action.';}}
  finally{busy=false;clear();check.disabled=false;}
 });
 dismiss.addEventListener('click',hide);
 function sync(){
  if(!signed()){revokeTests.hidden=true;epoch++;sessionPreparationStarted=false;blockedMaintenanceShift=null;clear();hide();discussionSubject=null;discuss.hidden=true;evidenceDetails.hidden=true;evidence.textContent='';receipt.textContent='';message.textContent='';title.textContent='Reality · release qualification';detail.textContent='Check the independently tested release for your existing authorized shift.';check.textContent='Check release qualification';return;}
  card.hidden=dismissed;
  if(!dismissed&&!thread.contains(card))thread.append(card);
  // Once per authenticated page session, reuse the existing server-bound
  // preparation intent. It may record evidence but cannot approve or switch.
  // No timers, new worker, replay of uncertain effects, or additional authority.
  if(!sessionPreparationStarted&&!busy&&!uncertain)void prepareRelease({automatic:true});
 }
 new MutationObserver(sync).observe(ready,{attributes:true,attributeFilter:['style']});
 sync();
})();
