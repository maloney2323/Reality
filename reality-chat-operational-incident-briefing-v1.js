/* Reality Chat automatically surfaces Reality's own operational incidents.
 * This is an OWNER-ONLY ledger projection, not a saved assistant turn or a
 * synthetic customer notification. A model cannot grant repair authority.
 */
(()=>{
 'use strict';
 const thread=document.getElementById('privateTranscript');
 const signed=document.getElementById('privateReady');
 if(!thread||!signed||document.getElementById('realityOwnerIncidentChat'))return;
 const node=(tag,cls,value)=>{
  const e=document.createElement(tag);
  if(cls)e.className=cls;
  if(value!==undefined)e.textContent=String(value);
  return e;
 };
 // Operational events remain readable in Work but must not push the
 // conversation and composer out of the mobile viewport.
 const root=node('details','rx-owner-incidents');
 root.id='realityOwnerIncidentChat';
 root.setAttribute('aria-label','Blockers and recovery for the signed-in owner');
 const header=node('summary','rx-owner-incidents-head');
 header.append(node('strong','','Blockers · Recovery and continuation'));
 const refresh=node('button','rx-owner-incidents-refresh','Check recovery progress');
 refresh.type='button';
 const status=node('p','rx-owner-incidents-status',
  'Checking Reality’s existing owner-scoped incident ledger…');
 const workerReceipt=node('p','rx-owner-worker-receipt',
  'Checking independent signed-worker execution receipts…');
 const repairReceipt=node('p','rx-owner-preview-repair-status',
  'Checking automatic preview repair and independently resumed work…');
 const continuityStatus=node('p','rx-owner-worker-receipt',
  'Checking for stalled employee work and pending capability investigations…');
 const continuityCards=node('div','rx-owner-incidents-items');
 const qualifiedWorkStatus=node('p','rx-owner-worker-receipt',
  'Checking qualified executable employee work and independent job receipts…');
 const qualifiedWorkCards=node('div','rx-owner-incidents-items');
 const cards=node('div','rx-owner-incidents-items');
 const description=node('p','rx-owner-incidents-caption',
  'For this signed-in owner only. Incident evidence is not a customer message, original-job authorization or independent repair receipt.');
 const recoveryHistory=node('details','rx-owner-incident-details');
 recoveryHistory.append(node('summary','','Verified resumption and previous recovery'));
 const historyCards=node('div','rx-owner-incidents-items');
 recoveryHistory.append(historyCards);
 const supportingWork=node('details','rx-owner-incident-details');
 supportingWork.append(node('summary','','Supporting qualified work'),qualifiedWorkStatus,qualifiedWorkCards);
 const focus=node('p','rx-owner-incidents-caption',
  'Reality must investigate the blocker, qualify and verify the correction, and resume the same unfinished work within its existing authority. A proposal, a queued worker, or a test alone is not a completed recovery.');
 const activeStatus=node('p','rx-owner-incidents-status','Unresolved blockers: evidence not yet available.');
 root.append(header,refresh,focus,activeStatus,continuityStatus,continuityCards,cards,workerReceipt,repairReceipt,status,recoveryHistory,supportingWork,description);
 // A status card INSIDE the conversation, separate from saved dialog and
 // model turns. Reuse the original evidence readers and the existing
 // session/visibility events; no polling schedule or hidden commands.
 const discovery=node('details','rx-owner-incidents');
 function placeDiscovery(hasAdvisory){
  const host=hasAdvisory?thread:(document.getElementById('realityChatPanelWork')||thread);
  if(discovery.parentNode!==host)host.append(discovery);
 }
 discovery.id='realityOwnerUniverseDiscovery';
 discovery.hidden=true;
 const discoveryHeading=node('summary','','Universe · Understanding cycle');
 const discoveryItems=node('div','rx-owner-incidents-items');
 let seenDiscovery='';
 // A server-backed Reality message, not a generated assistant turn and
 // never a modal. Do not expand the discovery panel or move chat focus.
 const githubReview=node('article','bubble bot rx-owner-incident');
 githubReview.id='realityGithubDiscoveryReviewMessage';
 githubReview.setAttribute('aria-label','Reality · GitHub discovery approval');
 githubReview.hidden=true;
 let githubReviewConversation=null,githubReviewExpiry=0,githubReviewTimer=null,githubReviewGeneration=0;
 let githubReviewRead=null,githubReviewDecision=false;
 const clearGithubReview=()=>{
  if(githubReviewTimer!==null)clearTimeout(githubReviewTimer);
  githubReviewTimer=null;
  githubReviewConversation=null;githubReviewExpiry=0;
  githubReview.hidden=true;githubReview.replaceChildren();
  if(githubReview.parentNode===thread)thread.removeChild(githubReview);
 };
 const attachGithubReview=()=>{
  if(githubReview.hidden)return;
  if(!isSigned()||!isChat()||window.realityActiveConversationId?.()!==githubReviewConversation||
     Date.now()>=githubReviewExpiry){clearGithubReview();return;}
  if(githubReview.parentNode!==thread)thread.append(githubReview);
 };
 new MutationObserver(attachGithubReview).observe(thread,{childList:true});
 const githubHold=node('article','bubble bot rx-owner-incident');
 githubHold.id='realityGithubDiscoveryHoldMessage';
 githubHold.hidden=true;
 let holdConversation=null;
 const clearGithubHold=()=>{
  holdConversation=null;githubHold.hidden=true;githubHold.replaceChildren();
  if(githubHold.parentNode)githubHold.parentNode.removeChild(githubHold);
 };
 const attachGithubHold=()=>{
  if(githubHold.hidden)return;
  if(!isSigned()||!isChat()||window.realityActiveConversationId?.()!==holdConversation){clearGithubHold();return;}
  const work=document.getElementById('realityChatPanelWork')||thread;
  if(githubHold.parentNode!==work)work.append(githubHold);
 };
 new MutationObserver(attachGithubHold).observe(thread,{childList:true});

 discovery.append(discoveryHeading,discoveryItems);
 const progressCard=node('article','bubble bot');
 progressCard.id='realityMaintenanceChatProgress';
 progressCard.setAttribute('aria-label','Reality maintenance shift update');
 progressCard.hidden=true;
 const progressHeading=node('strong','','Reality · Maintenance shift update');
 const progressSteps=node('ol','');
 const progressTime=node('p','rx-owner-incidents-caption');
 const recoveryHint=node('p','rx-owner-incidents-caption');
 recoveryHint.setAttribute('role','status');recoveryHint.setAttribute('aria-live','polite');
 const recoveryCheck=node('button','rx-owner-incidents-refresh','Check recovery & approval');
 recoveryCheck.type='button';recoveryCheck.hidden=true;
 progressCard.append(progressHeading,progressSteps,progressTime,recoveryHint,recoveryCheck);
 let progressBusy=false,progressAgain=false,progressFingerprint='';
 function attachProgressCard(){
  if(!progressCard.hidden&&progressCard.parentNode!==thread)thread.append(progressCard);
 }
 new MutationObserver(attachProgressCard).observe(thread,{childList:true});
 async function updateMaintenanceProgress({checkDecision=false}={}){
  if(!isChat()||!isSigned()||document.visibilityState==='hidden')return;
  if(progressBusy){if(checkDecision)recoveryHint.textContent='A check is already in progress. Nothing has been approved.';else progressAgain=true;return;}
  const conversation=window.realityActiveConversationId?.();
  const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
  if(!uuid.test(conversation||''))return;
  progressBusy=true;recoveryCheck.disabled=true;
  if(checkDecision)recoveryHint.textContent='Checking the existing shift and its recovery evidence…';
  try{
   const r=await fetch('/api/reality/personal-chat?maintenance_update=1&conversation_id='+encodeURIComponent(conversation),{
    method:'GET',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(11000)});
   const body=await r.json();
   if(!isSigned()||window.realityActiveConversationId?.()!==conversation)return;
   if(!r.ok||body.ok!==true||body.conversation_id!==conversation||
      body.execution_authorized_by_chat!==false||body.installation_authorized!==false||
      body.production_changed!==false)throw Error('MAINTENANCE_CHAT_PROGRESS_UNAVAILABLE');
   const p=body.maintenance_shift_progress;
   if(p===null){progressCard.hidden=true;progressSteps.replaceChildren();progressTime.textContent='';
    recoveryHint.textContent='';recoveryCheck.hidden=true;progressFingerprint='';return;}
   if(p?.status!=='OWNER_MAINTENANCE_CHAT_PROGRESS_VERIFIED'||!uuid.test(p.shift_id||'')||
      p.owner_scope_verified!==true||p.read_only!==true||p.shift_started!==false||
      p.installation_authorized!==false||p.production_changed!==false||
      !['CHECK_EXACT_RECOVERY_DECISION','RECONCILE_PREVIOUS_REQUEST_FIRST','RECOVERY_EVIDENCE_UNAVAILABLE'].includes(p.recovery_decision)||
      !Array.isArray(p.steps)||p.steps.length<3||p.steps.length>5||p.steps.some(s=>
       typeof s?.label!=='string'||s.label.length>60||
       typeof s.detail!=='string'||s.detail.length>340))
    throw Error('MAINTENANCE_CHAT_PROGRESS_UNVERIFIED');
   const fingerprint=JSON.stringify([p.shift_id,p.incident_id,p.steps]);
   if(fingerprint!==progressFingerprint){
    const atBottom=thread.scrollHeight-thread.scrollTop-thread.clientHeight<80;
    progressSteps.replaceChildren(...p.steps.map(s=>{
     const row=node('li','');
     row.append(node('strong','',s.label+': '),document.createTextNode(s.detail));
     return row;
    }));
    progressTime.textContent=p.incident_id&&p.observed_at?
     'Blocker last recorded '+when(p.observed_at):'Source-backed status · no new approval';
    progressFingerprint=fingerprint;
    progressCard.hidden=false;attachProgressCard();
    if(atBottom)thread.scrollTop=thread.scrollHeight;
   }else attachProgressCard();
   recoveryCheck.hidden=false;
   if(p.recovery_decision==='RECONCILE_PREVIOUS_REQUEST_FIRST'){
    window.dispatchEvent(new CustomEvent('reality:maintenance-release-check-blocked',{detail:{shift_id:p.shift_id}}));
    recoveryHint.textContent=(checkDecision?'Still blocked. ':'')+
     'There’s no approval for you yet. I need to verify what the previous request did. Your existing approval is still valid.';
   }else if(p.recovery_decision==='RECOVERY_EVIDENCE_UNAVAILABLE'){
    if(checkDecision)window.dispatchEvent(new CustomEvent('reality:maintenance-release-check-blocked',{detail:{shift_id:p.shift_id}}));
    recoveryHint.textContent='I can’t verify a recovery decision for this shift yet. Don’t approve or start another shift.';
   }else if(checkDecision){
    recoveryHint.textContent='Checking for a verified recovery decision for this shift. Nothing is approved by this check.';
    const report=outcome=>{
     if(!isSigned()||window.realityActiveConversationId?.()!==conversation)return;
     recoveryHint.textContent=outcome==='already-running'?'The release check is already running. Nothing has been approved.':
      outcome==='previous-uncertain'?'The previous approval outcome is not verified. Do not submit it again.':
      'Release check finished. See the release qualification card for the result. This check did not approve or restart anything.';
    };
    window.dispatchEvent(new CustomEvent('reality:chat-maintenance-release-requested',{detail:{shift_id:p.shift_id,report}}));
   }else recoveryHint.textContent='Check whether this shift has a verified recovery decision for you.';
  }catch{
   if(!isSigned()||window.realityActiveConversationId?.()!==conversation)return;
   if(!progressCard.hidden){
    progressSteps.replaceChildren(node('li','','I can’t verify the latest shift progress. No resume or restart is confirmed.'));
    progressTime.textContent='';progressFingerprint='';
    recoveryHint.textContent='The recovery check couldn’t be verified. No shift was started or approved.';
   }
  }finally{
   progressBusy=false;recoveryCheck.disabled=false;
   if(progressAgain){progressAgain=false;void updateMaintenanceProgress();}
  }
 }
 recoveryCheck.addEventListener('click',()=>void updateMaintenanceProgress({checkDecision:true}));
 new MutationObserver(()=>{
  if(!isSigned()){githubReviewGeneration++;githubReviewRead=null;clearGithubReview();clearGithubHold();discovery.hidden=true;discoveryItems.replaceChildren();seenDiscovery='';progressCard.hidden=true;progressSteps.replaceChildren();progressTime.textContent='';
   recoveryHint.textContent='';recoveryCheck.hidden=true;progressFingerprint='';}
 }).observe(signed,{attributes:true,attributeFilter:['style']});
 const workPanel=document.getElementById('realityChatPanelWork');
 if(workPanel)workPanel.prepend(root);
 else thread.parentNode.insertBefore(root,thread);
 let busy=false,seen=null;
 const isChat=()=>document.body?.dataset?.realityRoute==='chat'||
  window.location.pathname==='/chat';
 const isSigned=()=>signed.style.display==='block';
 const when=s=>{
  if(!s)return 'time not verified';
  const d=new Date(s);return Number.isFinite(d.getTime())?
   d.toLocaleString():'time not verified';
 };
 const makeHandoffText=item=>{
  const status=item?.governed_original_handoff_status;
  if(!status||status==='HANDOFF_READBACK_UNAVAILABLE')
   return 'Governed original handoff: not yet verified. No repair permission is inferred.';
  const display={
   UNASSESSED:'Checking current evidence and existing original authority',
   RECOVERED_PREVIOUSLY_NO_REPLAY:'Previously recovered · no duplicate repair',
   WAITING_FOR_CURRENT_INDEPENDENT_FAILURE:'Verify the worker has truly recovered before taking another action',
   ORIGINAL_WARRANT_AND_FROZEN_PROOF_REQUIRED:'Blocked · current independent failure and exact original authorization required',
   EXISTING_ORIGINAL_RECOVERY_ELIGIBLE:'Existing authorized original found · eligible for guarded continuation',
   EXISTING_ORIGINAL_RECOVERY_CLAIMED:'Exact original recovery claim is in progress',
   EXISTING_ORIGINAL_OBLIGATION_PRESERVED:'Original recovery obligation preserved · existing governor controls further execution',
   ORIGINAL_RECOVERY_PROOF_FAILED_NEEDS_REVIEW:'Blocked · independent original recovery proof failed'
  }[status];
  return 'Governed original handoff: '+(display||'Unverified');
 };
 const render=(item)=>{
  const card=node('article','rx-owner-incident');
  const heading=node('strong','','Reality detected an operational issue');
  const status=node('p','rx-owner-incident-phase',item.stage);
  const observed=node('p','',item.error_summary+
   ' · Last observed '+when(item.observed_at)+
   ' · '+item.occurrence_count+' recorded failure'+
   (item.occurrence_count===1?'':'s'));
  const investigation=node('p','',
   'Employee: '+(item.assigned_employee||'not yet assigned')+
   ' · Independent review: '+(item.independent_reviewer||'not yet assigned'));
  const findings=node('p','',item.outcome);
  const next=node('p','rx-owner-incident-next','Next: '+item.next_action);
  card.append(heading,status,observed,investigation,findings);
  if(item.self_repair_completed===true&&
     item.bounded_preview_self_repair_cycle_proven===true){
   const proof=item.bounded_preview_self_repair;
   card.append(node('p','rx-owner-incident-proof',
    'AUTO-REPAIR VERIFIED FOR THIS PREVIEW SCHEDULER DEFECT. '+
    'Actual signed-worker run: '+proof.worker_run_id+
    ' · Same original investigation: '+proof.original_capability_claim_id+
    ' · Independent work receipt: '+proof.original_work_receipt_sha256+
    ' · No production or customer actions'));
  }
  const handoffText=makeHandoffText(item);
  if(handoffText)card.append(node('p','rx-owner-incident-handoff',handoffText));
  card.append(next);
  if(item.operational_continuity_verified&&item.operational_recovery_receipt_sha256){
   card.append(node('p','rx-owner-incident-proof',
    'Independent operational continuity receipt: '+
    item.operational_recovery_receipt_sha256+
    ' · Externally corrected, NOT self-repaired'));
  }
  const details=node('details','rx-owner-incident-details');
  details.append(node('summary','','Investigation and required proof'));
  if(item.investigation_scope)details.append(
   node('p','','Employee investigation scope: '+item.investigation_scope));
  if(item.independent_test_requirement)details.append(
   node('p','','Independent reviewer must verify: '+
    item.independent_test_requirement));
  card.append(details);
  const discuss=node('button','rx-owner-incident-discuss','Discuss this in Chat');
  discuss.type='button';
  discuss.addEventListener('click',()=>{
   const input=document.getElementById('privatePrompt');
   if(!input)return;
   input.value='Reality, explain the current verified status of your operational incident '+
    item.incident_id+'. What exactly failed, what did you investigate, '+
    'what can you repair within existing governance, what independent '+
    'receipt exists, and what will you do next? Distinguish a recovered '+
    'worker from an autonomous self-repair.';
   input.focus();
   input.scrollIntoView({behavior:'smooth',block:'center'});
  });
  card.append(discuss);
  return card;
 };
 const renderContinuity=item=>{
  const card=node('article','rx-owner-incident');
  card.append(node('strong','','Reality · Work continuity incident'),
   node('p','rx-owner-incident-phase',item.phase),
   node('p','',item.error_summary+' · '+when(item.observed_at)),
   node('p','rx-owner-incidents-caption','Existing shift: '+item.shift_id+' · Incident: '+item.incident_id),
   node('p','','Employee: '+(item.assigned_employee||'not assigned yet')+
    ' · Independent reviewer: '+(item.independent_reviewer||'not yet assigned')));
  if(item.diagnosis)
   card.append(node('p','','Provisional diagnosis (not independent proof): '+item.diagnosis));
  if(item.proposed_upgrade)
   card.append(node('p','','Proposed capability upgrade (NOT installed): '+
    item.proposed_upgrade));
  if(item.independent_test_requirement)
   card.append(node('p','','Independent test needed: '+
    item.independent_test_requirement));
  if(item.investigation_receipt_sha256)
   card.append(node('p','rx-owner-incident-proof',
    'Investigation receipt: '+item.investigation_receipt_sha256+
    ' · Repair not yet proven; installation not authorized'));
  const exactGate=item.exact_code_repair_install_gate;
  if(exactGate){
   if(exactGate.authorized_original_work_id)card.append(node('p','rx-owner-incidents-caption','Existing original: '+exactGate.authorized_original_work_id));
   card.append(node('p','rx-owner-incident-phase',
    'Independent code repair + installation gate: '+exactGate.status),
    node('p','rx-owner-incident-next',
     'Next verified step: '+exactGate.next_action));
   if(exactGate.independent_ci_run_id)
    card.append(node('p','rx-owner-incident-proof',
     'Independent CI run: '+exactGate.independent_ci_run_id+
     ' · exact candidate: '+(exactGate.candidate_commit_sha||'not verified')));
   if(exactGate.candidate_artifact_sha256)
    card.append(node('p','rx-owner-incident-proof',
     'Exact candidate digest: '+exactGate.candidate_artifact_sha256+
     ' · Specific authenticated artifact approval is required before installation'));
  }else{
   card.append(node('p','rx-owner-incident-next',
    'Exact code repair approval gate unavailable. Do not infer testing or installation authority.'));
  }
  if(item.work_resumption_verified===true&&
    item.independent_resumption_receipt_sha256)
   card.append(node('p','rx-owner-incident-proof',
    'ORIGINAL WORK RESUMPTION VERIFIED · Signed worker '+
    item.verified_worker_run_id+' · Same source investigation '+
    item.verified_original_inquiry_claim_id+' · Receipt '+
    item.independent_resumption_receipt_sha256+
    ' · This does NOT prove Reality repaired its own code'));
  card.append(node('p','rx-owner-incident-next','Next: '+item.next_action));
  const discuss=node('button','rx-owner-incident-discuss','Discuss this stall in Chat');
  discuss.type='button';
  discuss.addEventListener('click',()=>{
   const input=document.getElementById('privatePrompt');
   if(!input)return;
   input.value='Reality, review your recorded shift-continuity incident '+
    item.incident_id+'. Explain the source-backed stall, your investigation, '+
    'which employee owns the next test, what capability improvement is proposed, '+
    'what has been independently verified, what existing authority permits, '+
    'and how you will resume the original work without claiming an unverified repair.';
   input.focus();input.scrollIntoView({behavior:'smooth',block:'center'});
  });
  card.append(discuss);
  return card;
 };
 const renderQualifiedEvidenceJob=item=>{
  const article=node('article','rx-owner-incident');
  article.append(node('strong','','Qualified employee work · '+item.employee),
   node('p','rx-owner-incident-phase',
    item.phase==='COMPLETED_INDEPENDENTLY_VERIFIED'?
     'Source report independently verified by two signed worker runs':
     item.phase==='QUALIFIED_EXECUTABLE'?
     'Qualified and waiting for signed execution':
     item.phase==='SUBMITTED_AWAITING_INDEPENDENT_RECHECK'?
     'Evidence deliverable submitted · Independent source recheck pending':
     item.phase==='REQUALIFICATION_CLAIMED'?
      'Changed GitHub source · Same job being safely requalified':
     item.phase),
   node('p','','Current work: '+item.objective));
  if(item.current_source_title)
   article.append(node('p','','Verified source title: '+item.current_source_title));
  const sourceLink=document.createElement('a');
  sourceLink.href=item.source_ref;
  sourceLink.textContent='View cited GitHub source';
  sourceLink.target='_blank';sourceLink.rel='noopener noreferrer';
  article.append(sourceLink);
  if(item.independent_receipt_sha256)
   article.append(node('p','rx-owner-incident-proof',
    'Independent receipt: '+item.independent_receipt_sha256+
    ' · Execution worker: '+item.execution_worker_run_id+
    ' · Independent reviewing worker: '+item.review_worker_run_id));
  if(item.followup_proof_still_required)
   article.append(node('p','rx-owner-incident-next',
    'Additional proof still needed: '+item.followup_proof_still_required));
  if(item.blocker)
   article.append(node('p','rx-owner-incident-next',
    'Execution blocker: '+item.blocker));
  if(item.recovery_receipt_sha256)
   article.append(node('p','rx-owner-incident-proof',
    'Same-job recovery attempt '+item.recovery_attempts+
    ' · Original failure preserved · Receipt: '+item.recovery_receipt_sha256+
    ' · This is NOT a code repair'));
  if(item.last_failure_reason)
   article.append(node('p','rx-owner-incident-next',
    'Previous verified blocker: '+item.last_failure_reason));
  article.append(node('p','rx-owner-incidents-caption',
   'Read-only source deliverable. Not a code installation or settled customer job.'));
  return article;
 };
 const githubTrial='PPF-GITHUB-OWNER-TRIAL-01';
 const showGithubReview=async()=>{
  const id=window.realityActiveConversationId?.();
  if(!isSigned()||!isChat()||document.visibilityState==='hidden'||
     !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(id??'')){
   githubReviewGeneration++;githubReviewRead=null;clearGithubReview();return;
  }
  attachGithubReview();
  if(githubReviewDecision||githubReviewRead?.id===id)return;
  const generation=++githubReviewGeneration;
  githubReviewRead={id,generation};
  const current=()=>generation===githubReviewGeneration&&isSigned()&&isChat()&&id===window.realityActiveConversationId?.();
  const mayAct=a=>current()&&document.visibilityState!=='hidden'&&
   githubReviewConversation===id&&!githubReview.hidden&&Date.parse(a.expires_at)>Date.now()&&!githubReviewDecision;
  const decode=async r=>{
   const envelope=r.ok?await r.json():null;
   const a=envelope?.github_trial_review;
   return a?.kind===githubTrial&&a.repository_id==='1388852445'&&a.repository==='maloney2323/Reality'&&
    a.model==='gpt-5.4-2026-03-05'&&a.maximum_usd==='1.00'&&
    /^sha256:[a-f0-9]{64}$/.test(a.scope_fingerprint??'')&&a.trial_started===false&&a.provider_called===false&&
    a.installation_authorized===false&&Date.parse(a.expires_at)>Date.now()&&
    ['PENDING','APPROVED','REVOKED'].includes(a.state)?{...a,firstCapture:envelope.github_first_capture?.status}:null;
  };
  const render=a=>{
   if(!current())return;
   if(!a){clearGithubReview();return;}
   const message=node('p','rx-owner-incidents-caption',
    a.state==='PENDING'?'Awaiting your decision.':a.state==='APPROVED'?
    a.firstCapture==='QUEUED'?'First GitHub capture queued. Discovery is not confirmed yet.':
    a.firstCapture==='READY'?'Consent recorded. Start below when you’re ready.':
    'Consent recorded. This did not start the trial.':'Consent withdrawn. It cannot start or continue this trial.');
   const reviewedScope=a.advisory_review_scope==='REVIEW_EXACT_CAPTURE_V1';
   githubReview.replaceChildren(node('strong','','Reality · Approval request'),
    node('p','','Review the isolated GitHub discovery scope'),
    node('p','','Read only public issues and pull requests in maloney2323/Reality, up to 20 of each. Compact public excerpts and your optional follow-up on a saved finding may be sent to OpenAI gpt-5.4-2026-03-05. The shared limit for discovery and its Chat follow-up is $1 total, at most eight calls. No repository writes, private logs, other repositories, or shifts.'),
    node('p','',reviewedScope?'This includes one evidence review of a finding from the exact capture under the same $1 cap. It does not allow a new investigation or a reconsideration call.':'This older scope does not authorize the advisory review required for a new run.'),
    node('p','rx-owner-incidents-caption','Expires '+when(a.expires_at)+'. This does not install or activate anything.'),message);
   githubReviewConversation=id;githubReviewExpiry=Date.parse(a.expires_at);
   if(githubReviewTimer!==null)clearTimeout(githubReviewTimer);
   githubReviewTimer=setTimeout(attachGithubReview,Math.max(0,githubReviewExpiry-Date.now()));
   githubReview.hidden=false;
   attachGithubReview();
   if(a.state==='REVOKED')return;
   if(reviewedScope&&a.state==='APPROVED'&&a.firstCapture==='READY'){
    const start=node('button','rx-owner-incidents-refresh','Start one GitHub discovery run');
    start.type='button';
    start.addEventListener('click',async()=>{
     if(!mayAct(a)||start.disabled)return;
     githubReviewDecision=true;start.disabled=true;
     try{
      const r=await fetch('/api/reality/personal-chat?github_trial_capture='+githubTrial,{
       method:'POST',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(9000),
       headers:{'content-type':'application/json'},body:JSON.stringify({scope_fingerprint:a.scope_fingerprint})
      });
      const captured=(await r.json())?.capture;
      if(!current())return;
      if(!r.ok||captured?.status!=='QUEUED')throw Error('QUEUE_SEND_UNCONFIRMED');
      render({...a,firstCapture:'QUEUED'});
     }catch{
      if(current())message.textContent='Queue delivery is unconfirmed. Retry checks the same exact capture, never creates another.';
     }finally{start.disabled=false;githubReviewDecision=false;}
    });
    githubReview.append(start);
   }
   for(const action of a.state==='PENDING'&&reviewedScope?['approve','revoke']:['revoke']){
    const button=node('button','rx-owner-incidents-refresh',action==='approve'?'Approve this exact scope':a.state==='PENDING'?'Decline':'Withdraw consent');
    button.type='button';
    button.addEventListener('click',async()=>{
     if(!mayAct(a)||button.disabled)return;
     githubReviewDecision=true;button.disabled=true;
     try{
      const r=await fetch('/api/reality/personal-chat?github_trial_consent='+githubTrial,{
       method:'POST',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(5000),
       headers:{'content-type':'application/json'},body:JSON.stringify({action,scope_fingerprint:a.scope_fingerprint})
      });
      const result=await decode(r);
      if(!result)throw Error('CONNECTION_UNCONFIRMED');
      render(result);
      // Redraw the existing findings from Ledger after a successful withdrawal.
      if(action==='revoke')void update();
      else {githubReviewDecision=false;void showGithubReview();}
     }catch{
      if(current())message.textContent='The decision could not be confirmed. Reopen Reality Chat to recheck the exact scope.';
     }finally{button.disabled=false;githubReviewDecision=false;}
    });
    githubReview.append(button);
   }
  };
  try{
   const r=await fetch('/api/reality/personal-chat?github_trial_review='+githubTrial,{
    method:'GET',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(5000)
   });
   render(await decode(r));
  }catch{if(current())clearGithubReview();}
  finally{if(githubReviewRead?.generation===generation)githubReviewRead=null;}
 };
 // This signed hold readback is independent of the approval form and never grants authority.
 const recoveryNotice=node('article','bubble bot rx-owner-incident');
 recoveryNotice.id='realityExactDiscoveryRecovery';
 let recoveryEpoch=0;
 const loadRecoveryNotice=async()=>{
  const epoch=++recoveryEpoch;
  recoveryNotice.remove();
  if(signed.style.display!=='block')return;
  try{
   const r=await fetch('/api/reality/personal-verified-work?view=discovery-recovery',{
    credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(5500)
   });
   const v=r.ok?await r.json():null;
   const h=v?.recovery;
   if(epoch!==recoveryEpoch||signed.style.display!=='block'||
      v?.ok!==true||v.execution_authorized!==false||h?.execution_authorized!==false||
      h.status!=='EXACT_WORK_RECOVERY_NEEDS_RECONCILIATION'||h.updated_scope_review_ready!==false||
      !Number.isSafeInteger(h.matched_count)||h.matched_count<0||h.matched_count>=128||
      !Number.isSafeInteger(h.unmatched_count)||h.matched_count+h.unmatched_count!==128||
      !Number.isSafeInteger(h.revalidation_scope_draft_count)||h.revalidation_scope_draft_count<0||
      h.revalidation_scope_draft_count>h.unmatched_count)return;
   recoveryNotice.replaceChildren(node('strong','','Reality · Discovery paused'),
    node('p','rx-owner-incidents-caption',h.matched_count+' findings still match the approved evidence. '+h.unmatched_count+
    ' need reconciliation. The original investigation is preserved.'),
    node('p','rx-owner-incidents-caption','The updated evidence is not covered by the original approval. No action is needed from you until Reality can present the revised scope.'));
   if(h.revalidation_scope_draft_count>0)
    recoveryNotice.append(node('p','rx-owner-incidents-caption','Reality identified '+h.revalidation_scope_draft_count+
     ' unresolved findings for a revised evidence review. That review is not ready for approval yet.'));
   thread.append(recoveryNotice);
  }catch{/* A failed read never creates or replaces an approval. */}
 };
 new MutationObserver(()=>{void loadRecoveryNotice();})
  .observe(signed,{attributes:true,attributeFilter:['style']});
 window.addEventListener('pageshow',()=>{void loadRecoveryNotice();});
 void loadRecoveryNotice();
 const batchReview=node('article','bubble bot rx-owner-incident');
 batchReview.id='realityBacklogBatchReview';
 let batchGeneration=0,batchPending=false;
 const clearBatch=()=>{batchGeneration++;batchReview.remove();batchReview.replaceChildren();};
 new MutationObserver(()=>{if(!isSigned())clearBatch();}).observe(signed,{attributes:true,attributeFilter:['style']});
 async function showBacklogBatchReview(){
  if(!isSigned()||!isChat()||batchPending||document.visibilityState==='hidden')return;
  const explicitReview=new URL(location.href).searchParams.get('backlog_review')==='1';
  const id=window.realityActiveConversationId?.();
  const generation=++batchGeneration;
  const current=()=>generation===batchGeneration&&id===window.realityActiveConversationId?.()&&isSigned()&&isChat();
  const path='/api/reality/personal-chat?backlog_batch_consent=1';
  const decode=async response=>{
   const envelope=response.ok?(await response.json()):null;
   const b=envelope?.batch;
   if(b)b.funded_connected=envelope.funded_connected===true;
   return b?.read_only===true&&b.independent_verification_in_scope===true&&
    ['model_spend_authorized','job_started','shift_authorized','installation_authorized','external_writes_authorized'].every(k=>b[k]===false)&&
    Number.isSafeInteger(b.finding_count)&&b.finding_count>0&&b.finding_count<=1000&&
    Number.isSafeInteger(b.source_count)&&b.source_count>0&&b.source_count<=b.finding_count&&
    Number.isSafeInteger(b.unresolved_count)&&b.unresolved_count>=0&&
    Number.isSafeInteger(b.not_current_count)&&b.not_current_count>=0&&
    Number.isSafeInteger(b.settled_no_replay_count)&&b.settled_no_replay_count>=0&&
    b.unresolved_count+b.not_current_count+b.settled_no_replay_count===b.finding_count&&
    /^sha256:[0-9a-f]{64}$/.test(b.inventory_sha256??'')&&/^sha256:[0-9a-f]{64}$/.test(b.manifest_sha256??'')&&
    b.max_read_intents===2*b.finding_count&&/^sha256:[0-9a-f]{64}$/.test(b.scope_fingerprint??'')&&
    ['BACKLOG_REVIEW_WAITING_FOR_EVIDENCE_CONNECTION','BACKLOG_READ_ONLY_REVIEW_READY','BACKLOG_READ_ONLY_CONSENT_RECORDED','BACKLOG_READ_ONLY_CONSENT_REVOKED'].includes(b.status)?b:null;
  };
  const render=b=>{
   if(!current()||!b)return;
   const ready=b.unresolved_count>0&&b.funded_connected===true&&b.status==='BACKLOG_READ_ONLY_REVIEW_READY'&&Date.parse(b.binding_expires_at)>Date.now();
   const approved=b.status==='BACKLOG_READ_ONLY_CONSENT_RECORDED'&&Date.parse(b.consent_expires_at)>Date.now();
   if(!explicitReview&&!ready&&!approved&&b.status!=='BACKLOG_READ_ONLY_CONSENT_REVOKED'){batchReview.remove();return;}
   const info=node('p','rx-owner-incidents-caption',ready?
    'Investigate '+b.unresolved_count+' unresolved findings from the original '+b.finding_count+'. '+
    'Settled and outdated findings are excluded from investigation. OpenAI may receive short evidence excerpts. Maximum total cost: $1. No jobs or shifts will start.':
    approved?'Discovery approved. Waiting for Reality to start.':
    b.status==='BACKLOG_READ_ONLY_CONSENT_REVOKED'?'Consent revoked.':
    'Discovery approval is not available right now.');
   batchReview.replaceChildren(node('strong','','Reality · Discovery approval'),info);
   if(batchReview.parentNode!==thread)thread.append(batchReview);
   if(ready){
    const cents=100;
    const button=node('button','rx-owner-incidents-refresh','Approve');button.type='button';
    button.setAttribute('aria-label','Approve discovery with a maximum total OpenAI cost of one US dollar');
    button.disabled=true;
    const contextNote=node('p','rx-owner-incidents-caption','Checking the exact evidence scope…');
    batchReview.append(contextNote,button);
    const manifest=b.manifest_sha256,inventory=b.inventory_sha256;
    let displayedReview=null;
    const validFundedReview=f=>f?.status==='WORK_BATCH_FUNDED_REVIEW_READY'&&f.cap_cents===cents&&
      f.finding_count===b.finding_count&&b.inventory_sha256===inventory&&f.inventory_sha256===inventory&&
      f.manifest_sha256===manifest&&f.currency==='USD'&&f.model_spend_authorized===false&&f.execution_authorized===false&&
      /^sha256:[0-9a-f]{64}$/.test(f.approval_fingerprint??'')&&Date.parse(f.expires_at)>Date.now()&&
      Date.parse(f.expires_at)<=Date.parse(b.binding_expires_at)&&Array.isArray(f.optional_context??[])&&
      (f.optional_context??[]).length<=4&&(f.optional_context??[]).every(x=>
       ['HISTORICAL_JUDGMENT','VERIFIED_LESSON','VERIFIED_SETTLEMENT_LESSON'].includes(x?.kind)&&
       typeof x.source_ref==='string'&&x.source_ref.length>0&&x.source_ref.length<=240&&
       /^sha256:[0-9a-f]{64}$/.test(x.receipt??''));
    const postFunded=async body=>{
     const r=await fetch(path,{method:'POST',credentials:'same-origin',cache:'no-store',
      headers:{'content-type':'application/json'},signal:AbortSignal.timeout(15000),body:JSON.stringify(body)});
     return r.ok?(await r.json())?.funded:null;
    };
    // Read-only review is shown before a single owner click. A changed
    // historical scope cannot be silently approved after the button is tapped.
    void postFunded({action:'prepare',cap_cents:cents}).then(f=>{
     if(!current()||!validFundedReview(f)){
      if(current())contextNote.textContent='The exact evidence scope is unavailable. Nothing has been approved.';
      return;
     }
     const options=f.optional_context??[];
     displayedReview={fingerprint:f.approval_fingerprint,context:JSON.stringify(options)};
     const labels={HISTORICAL_JUDGMENT:'Historical judgment',VERIFIED_LESSON:'Verified outcome',
      VERIFIED_SETTLEMENT_LESSON:'Independently settled outcome'};
     contextNote.textContent=options.length?
      'Also review '+options.map(x=>labels[x.kind]+': '+x.source_ref).join('; ')+'. No historical permission carries forward.':
      'No additional historical context is included.';
     button.disabled=false;
    }).catch(()=>{if(current())contextNote.textContent='The exact evidence scope is unavailable. Nothing has been approved.';});
    button.addEventListener('click',async event=>{
     if(!event.isTrusted||!current()||batchPending||!displayedReview||document.visibilityState==='hidden'||
        Date.parse(b.binding_expires_at)<=Date.now())return;
     batchPending=true;button.disabled=true;
     let submitting=false;
     try{
      const f=await postFunded({action:'prepare',cap_cents:cents});
      if(!current()||document.visibilityState==='hidden')return;
      if(!validFundedReview(f)||f.approval_fingerprint!==displayedReview.fingerprint||
       JSON.stringify(f.optional_context??[])!==displayedReview.context){
       displayedReview=null;
       throw Error('FUNDED_BATCH_REVIEW_CHANGED');
      }
      submitting=true;
      const a=await postFunded({action:'approve',cap_cents:cents,scope_fingerprint:f.approval_fingerprint});
      if(!a||a.status!=='WORK_BATCH_FUNDED_CONSENT_RECORDED'||a.cap_cents!==cents||
       a.model_spend_authorized!==true||a.execution_authorized!==false)throw Error('FUNDED_BATCH_APPROVAL_NOT_CONFIRMED');
      if(current())render({...b,status:'BACKLOG_READ_ONLY_CONSENT_RECORDED',consent_expires_at:a.expires_at});
     }catch{
      if(current())info.textContent=submitting?'Could not confirm approval. Refresh Reality Chat to check its status.':
       'The review changed or expired. Nothing was approved.';
     }finally{batchPending=false;if(!submitting&&displayedReview)button.disabled=false;}
    });
    return;
   }
   if(!approved)return;
   const button=node('button','rx-owner-incidents-refresh','Withdraw batch approval');
   button.type='button';
   button.addEventListener('click',async()=>{
    if(!current()||batchPending||document.visibilityState==='hidden'||
       Date.now()>=Date.parse(b.consent_expires_at))return;
    batchPending=true;button.disabled=true;
    try{
     const result=await decode(await fetch(path,{method:'POST',credentials:'same-origin',cache:'no-store',
      headers:{'content-type':'application/json'},signal:AbortSignal.timeout(12000),
      body:JSON.stringify({action:'revoke',scope_fingerprint:b.scope_fingerprint})}));
     if(!result||result.inventory_sha256!==b.inventory_sha256||result.scope_fingerprint!==b.scope_fingerprint)
      throw Error('BATCH_REVIEW_NOT_CONFIRMED');
     render(result);
    }catch{if(current())info.textContent='The decision could not be confirmed. Nothing is assumed to have started.';}
    finally{batchPending=false;button.disabled=false;}
   });
   batchReview.append(button);
  };
  try{render(await decode(await fetch(path,{method:'GET',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(6000)})));}
  catch{if(current())clearBatch();}
 }
 window.addEventListener('reality:private-session-ready',()=>void showBacklogBatchReview());
 window.addEventListener('reality:saved-chat-readback',()=>void showBacklogBatchReview());
 window.addEventListener('reality:chat-work-opened',()=>void showBacklogBatchReview());
 document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible')void showBacklogBatchReview();});
 void showBacklogBatchReview();

 const update=async()=>{
  if(busy||!isChat()||!isSigned())return;
  busy=true;refresh.disabled=true;
  let holdReadbackProcessed=false;
  discovery.hidden=true;discoveryItems.replaceChildren();
  try{
   const id=window.realityActiveConversationId?.();
   if(!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(id||''))
    throw Error('OWNER_CONVERSATION_SCOPE_UNVERIFIED');
   discoveryItems.replaceChildren(node('p','rx-owner-incidents-caption',
    'Discovery readback unavailable until the current evidence loads.'));
   discovery.hidden=false;
   placeDiscovery(false);
   const result=await fetch(
    '/api/reality/personal-chat?conversation_id='+encodeURIComponent(id)+
     '&incident_readback=1',{
      method:'GET',credentials:'same-origin',cache:'no-store',
      signal:AbortSignal.timeout(12000)
     });
   const data=await result.json().catch(()=>null);
   if(result.ok&&data?.ok===true&&isSigned()&&id===window.realityActiveConversationId?.()){
    const proof=data.universe_discovery_readback;
    const safe=v=>v?.advisory_only===true&&v.independently_verified===false&&v.absence_established===false&&
      v.execution_authorized===false&&v.installation_authorized===false&&v.external_actions_authorized===false;
    const available=proof?.status==='OWNER_EXTERNAL_UNIVERSE_ADVISORIES_READ_ONLY'&&
      proof.coverage==='CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY'&&safe(proof)&&
      Array.isArray(proof.items)&&proof.items.length<=5&&proof.items.every(safe);
    discoveryItems.replaceChildren(node('p','rx-owner-incidents-caption',available?
      'Only saved advisory records from current authorized sources. No claim about what is missing outside those records.':
      'Discovery readback unavailable. Nothing about broader business conditions is inferred.'));
    // A held review is a separate historical status, never an advisory,
    // customer brief, or new permission to read evidence or start work.
    const holds=data.conversation_id===id&&Array.isArray(data.universe_discovery_holds)&&
      data.universe_discovery_holds.length<=5?data.universe_discovery_holds:[];
    const heldCards=[];
    for(const h of holds){
     if(!['NO_SUPPORTED_FINDING','DRAFT_WITHHELD'].includes(h?.disposition)||
      h.review_status!=='UNCERTAIN'||h.source_ref!=='provider:github-work:maloney2323/Reality'||
      !/^sha256:[a-f0-9]{64}$/.test(h.evidence_receipt_sha256??'')||
      !Number.isFinite(Date.parse(h.reviewed_at))||Date.parse(h.reviewed_at)>Date.now()||
      h.additional_evidence!=='NO_AUTHORIZED_READ_OPTION'||h.execution_authorized!==false||
      h.independently_verified!==false||h.learning_recorded!==false)continue;
     const held=node('article','rx-owner-incident');
     held.append(node('strong','','Reality · Discovery held'),
      node('p','',h.disposition==='NO_SUPPORTED_FINDING'?
       'The sampled GitHub evidence did not support an operational finding.':
       'The draft did not clear the final Governed Signal Cleaner.'),
      node('p','','The final review remained uncertain. This run had no authorized follow-up read.'),
      node('p','rx-owner-incidents-caption','Source: maloney2323/Reality · Reviewed '+when(h.reviewed_at)),
      node('p','rx-owner-incidents-caption','Evidence receipt: '+h.evidence_receipt_sha256),
      node('p','rx-owner-incidents-caption','No finding, independent verification, learning, or action was released.'));
     heldCards.push(held);
    }
    if(heldCards.length){
     holdConversation=id;githubHold.replaceChildren(...heldCards);githubHold.hidden=false;attachGithubHold();
    }else clearGithubHold();
    holdReadbackProcessed=true;
    if(available){
      for(const item of proof.items){
       const card=node('article','rx-owner-incident');
       const addCorrectionHistory=(parent)=>{
        const h=item.correction_history;
        if(h?.status!=='INDEPENDENT_CORRECTION_RECORDED'||!item.superseded_decision_receipt_sha256||
          h.previous_decision_receipt_sha256!==item.superseded_decision_receipt_sha256||
          h.correction_receipt_sha256!==item.evidence_receipt_sha256||
          h.revised_decision_receipt_sha256!==item.decision_receipt_sha256||
          ![h.previous_decision_receipt_sha256,h.correction_receipt_sha256,h.revised_decision_receipt_sha256]
            .every(x=>typeof x==='string'&&/^sha256:[a-f0-9]{64}$/.test(x)))return;
        const prior=h.before;
        if(prior&&[prior.finding,prior.uncertainty].every(x=>typeof x==='string'&&x.trim()&&x.length<=220)&&
           typeof prior.evidence_receipt_sha256==='string'&&/^sha256:[a-f0-9]{64}$/.test(prior.evidence_receipt_sha256)){
         parent.append(node('strong','','Before · earlier interpretation'),
          node('p','',prior.finding),node('p','','Evidence available then: '+prior.evidence_receipt_sha256),
          node('p','','Uncertainty then: '+prior.uncertainty));
        }else parent.append(node('p','','Earlier interpretation text is not available.'));
        parent.append(node('strong','','What changed · independent correction'),
         node('p','','This receipt corrects the earlier basis. It does not verify the revised interpretation or authorize action.'));
       };
       if(item.correction_notice_only===true){
        card.append(node('strong','','Earlier advisory corrected'),node('p','',item.reason));
        const correction=node('details','rx-owner-incident-details');
        correction.append(node('summary','','Correction evidence'),
         node('p','','Previous decision receipt: '+item.superseded_decision_receipt_sha256),
         node('p','','Independent correction receipt: '+item.evidence_receipt_sha256),
         node('p','','Revised advisory receipt: '+item.decision_receipt_sha256));
        addCorrectionHistory(correction);
        card.append(correction);discoveryItems.append(card);continue;
       }
       card.append(node('strong','',item.record_check_only?'Record comparison · no physical action':
        item.summary_only?'Unverified finding':'Unverified suggestion'),
        node('p','',item.question_or_suggestion||(item.summary_only?'Recommendation text withheld.':'No additional action suggested.')),
        node('p','',item.reason));
       const brief=item.reviewed_brief;
       if(brief?.status==='REVIEWED_NOT_INDEPENDENTLY_VERIFIED'&&
          [brief.finding,brief.implication,brief.uncertainty].every(s=>typeof s==='string'&&s.trim()&&s.length<=220)){
        card.append(node('strong','',item.correction_history?'After · revised interpretation':'What Reality found'),node('p','',brief.finding),
         node('strong','','Why it matters'),node('p','',brief.implication),
         node('strong','','What is uncertain'),node('p','',brief.uncertainty));
        const scenarios=brief.conditional_futures;
        if(scenarios&&[scenarios.if_confirmed,scenarios.if_not_confirmed].every(x=>typeof x==='string'&&x.length<=140)){
         card.append(node('strong','','Possible futures · conditional'),
          node('p','','If confirmed: '+scenarios.if_confirmed),node('p','','If unconfirmed: '+scenarios.if_not_confirmed));
        }
        if(Array.isArray(brief.questions)&&brief.questions.length>0&&brief.questions.length<=4&&
           brief.questions.every(x=>typeof x==='string'&&x.length<=140)){
         card.append(node('strong','','Questions that could change this finding'));
         for(const question of brief.questions)card.append(node('p','',question));
        }
       }
       if(item.summary_only&&Number.isInteger(item.question_count)&&item.question_count>0)
        card.append(node('p','','Open questions considered: '+item.question_count+'. No additional reads authorized.'));
       const courses=item.conditional_courses;
       if(item.question_or_suggestion&&courses&&[courses.if_confirmed,courses.if_not_confirmed]
         .every(s=>typeof s==='string'&&s.trim()&&s.length<=140)){
        card.append(node('strong','',item.record_check_only?'What the records could establish':'How the answer could change the recommendation'),
         node('p','','If confirmed: '+courses.if_confirmed),
         node('p','',(item.record_check_only?'If ruled out: ':'If unconfirmed: ')+courses.if_not_confirmed));
       }
       const horizon={PAST:'Past',PRESENT:'Present',FUTURE:'Future'};
       let hasTemporalClaim=false;
       for(const f of item.findings||[]){
        if(typeof f?.finding!=='string'||!f.finding.trim())continue;
        card.append(node('p','',f.finding));
        if(typeof f.reconsider_if==='string'&&f.reconsider_if.trim())
         card.append(node('p','rx-owner-incidents-caption','Revisit if: '+f.reconsider_if));
        for(const link of f.temporal_links||[]){
         if(!Object.hasOwn(horizon,link?.from)||!Object.hasOwn(horizon,link?.to)||
           typeof link.assessment!=='string'||!link.assessment.trim())continue;
         if(!hasTemporalClaim)card.append(node('strong','','Past, present and future · saved reasoning'));
         hasTemporalClaim=true;
         card.append(node('p','rx-owner-incidents-caption',
          horizon[link.from]+' → '+horizon[link.to]+' (advisory): '+link.assessment));
        }
       }
       if(!hasTemporalClaim)card.append(node('p','rx-owner-incidents-caption',
        'No past, present or future relationship is available in this saved advisory.'));
       const evidence=node('details','rx-owner-incident-details');
       evidence.append(node('summary','','Evidence and continuity'),
        node('p','rx-owner-incidents-caption','Source: '+item.source_ref+' · Recorded or known at '+when(item.known_at)),
        node('p','rx-owner-incidents-caption','Evidence receipt: '+item.evidence_receipt_sha256),
        node('p','rx-owner-incidents-caption','Decision receipt: '+item.decision_receipt_sha256),
        node('p','rx-owner-incidents-caption','Detailed inquiry and revision history: not available in this readback.'),
        node('p','rx-owner-incidents-caption','Independent outcome and verified learning transfer: not available in this readback.'));
       if(typeof item.superseded_decision_receipt_sha256==='string'&&
          /^sha256:[a-f0-9]{64}$/.test(item.superseded_decision_receipt_sha256)){
        evidence.append(node('p','','Earlier advisory corrected. Previous decision receipt: '+item.superseded_decision_receipt_sha256),
         node('p','','Independent correction receipt: '+item.evidence_receipt_sha256));
       }
       addCorrectionHistory(evidence);
       card.append(evidence);
       if(!item.record_check_only){
       const ask=node('details','rx-owner-incident-details');
       ask.append(node('summary','','Ask Reality about this'));
       const form=node('form','rx-owner-incidents-items');
       const input=node('textarea','');
       input.setAttribute('aria-label','Question about this saved discovery');
       input.maxLength=2000;input.required=true;
       const send=node('button','rx-owner-incidents-refresh','Ask about this discovery');
       send.type='submit';
       const reply=node('p','rx-owner-incidents-caption');
       reply.setAttribute('aria-live','polite');
       let attempt=null;
       form.append(input,send,reply);ask.append(form);card.append(ask);
       const reviewSource=node('button','rx-owner-incidents-refresh','Review a separate source check');
       reviewSource.type='button';reviewSource.hidden=true;
       const approvalPanel=node('div','rx-owner-incidents-items');card.append(reviewSource,approvalPanel);
       reviewSource.addEventListener('click',async()=>{
        if(!attempt||!attempt.saved||reviewSource.disabled||!isSigned()||id!==window.realityActiveConversationId?.())return;
        const request=attempt,receipt=item.decision_receipt_sha256;
        const selection={nonce:request.nonce,receipt_sha256:receipt};
        const live=()=>request===attempt&&isSigned()&&!discovery.hidden&&id===window.realityActiveConversationId?.();
        const questionParams=new URLSearchParams({conversation_id:id,request_id:request.requestId,
         universe_fresh_evidence_choices:'1',discovery_nonce:request.nonce,discovery_receipt:receipt});
        const status=node('p','rx-owner-incidents-caption','Checking separately authorized options…');
        reviewSource.disabled=true;approvalPanel.replaceChildren(status);
        const requestWrite=async body=>{
         const r=await fetch('/api/reality/personal-chat',{method:'POST',credentials:'same-origin',cache:'no-store',
          headers:{'content-type':'application/json',accept:'application/json'},signal:AbortSignal.timeout(75000),
          body:JSON.stringify({conversation_id:id,request_id:request.requestId,discovery_question:selection,...body})});
         const data=await r.json().catch(()=>null);
         if(!r.ok||data?.ok!==true)throw Error('SOURCE_CHECK_NOT_CONFIRMED');
         return data;
        };
        try{
         const r=await fetch('/api/reality/personal-chat?'+questionParams.toString(),
          {method:'GET',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(10000)});
         const options=await r.json().catch(()=>null);
         const entry=options?.entries?.[0],target=options?.targets?.[0];
         if(!live())return;
         if(!r.ok||options.status!=='EXACT_SAVED_WORK_FRESH_CHOICES'||options.entries?.length!==1||
          options.targets?.length!==1||entry.entry_kind!=='SAVED_CHAT_INQUIRY'||entry.entry_id!==request.requestId||
          target.target_receipt_sha256!==item.evidence_receipt_sha256)throw Error('NO_EXACT_SOURCE_CHOICES');
         const approvalId=entry.approval_id||crypto.randomUUID();
         const details={entry_kind:entry.entry_kind,entry_id:request.requestId,approval_id:approvalId,
          source_head_sha256:options.source_head_sha256,target_event_id:target.target_event_id,
          target_receipt_sha256:target.target_receipt_sha256};
         status.textContent='One optional read of the exact original Calendar record. Approval does not perform the read.';
         if(entry.state==='REVOKED'||entry.state==='CLOSED'){status.textContent='This source check is not available.';return;}
         const approve=node('button','rx-owner-incidents-refresh','Approve this exact read');
         const run=node('button','rx-owner-incidents-refresh','Run the approved read');
         const revoke=node('button','rx-owner-incidents-refresh','Revoke approval');
         for(const button of [approve,run,revoke])button.type='button';
         approve.hidden=entry.state==='APPROVED';run.hidden=revoke.hidden=!approve.hidden;
         approvalPanel.append(approve,run,revoke);
         approve.addEventListener('click',async()=>{
          if(!live()||approve.disabled)return;
          approve.disabled=true;
          try{
           const proof=await requestWrite({universe_fresh_evidence_approval:{action:'approve',...details}});
           if(!live()||proof.status!=='EXACT_SAVED_WORK_FRESH_APPROVED'||proof.approval_id!==approvalId)return;
           approve.hidden=true;run.hidden=revoke.hidden=false;
           status.textContent='Approved. Nothing was read yet.';
          }catch{if(live())status.textContent='Approval was not confirmed.';}
          finally{approve.disabled=false;}
         });
         revoke.addEventListener('click',async()=>{
          if(!live()||revoke.disabled)return;
          revoke.disabled=true;
          try{
           const proof=await requestWrite({universe_fresh_evidence_approval:{action:'revoke',...details}});
           if(live()&&proof.status==='EXACT_SAVED_WORK_FRESH_REVOKED'){
            run.hidden=revoke.hidden=true;status.textContent='Approval revoked.';
           }
          }catch{if(live())status.textContent='Revocation was not confirmed.';}
          finally{revoke.disabled=false;}
         });
         run.addEventListener('click',async()=>{
          if(!live()||run.disabled)return;
          run.disabled=true;
          try{
           const result=await requestWrite({saved_work_advisory:true,approved_fresh_read_id:approvalId});
           if(!live())return;
           if(result.status==='EXACT_DISCOVERY_FOLLOW_UP_NOT_RUN'&&result.provider_read_performed===false)
            status.textContent='No additional source read was made on this request.';
           else if(result.status==='EXACT_DISCOVERY_FOLLOW_UP_EVIDENCE_READ_ONLY'&&result.execution_authorized===false&&
              result.independently_verified===false&&result.selected_discovery_receipt_sha256===receipt)
            status.textContent=result.answer;
           else throw Error('SOURCE_CHECK_NOT_CONFIRMED');
           run.hidden=true;
          }catch{if(live())status.textContent='The exact follow-up was not confirmed. No action was authorized.';}
          finally{run.disabled=false;}
         });
        }catch{if(live())status.textContent='No current separately approvable read for this advisory.';}
        finally{reviewSource.disabled=false;}
       });
       form.addEventListener('submit',async e=>{
        e.preventDefault();
        const question=String(input.value??'').trim();
        if(!question||send.disabled||!isSigned()||id!==window.realityActiveConversationId?.()||
           discovery.hidden)return;
        const receipt=item.decision_receipt_sha256;
        if(!/^sha256:[a-f0-9]{64}$/.test(receipt??''))return;
        send.disabled=true;reply.textContent='Reading the exact saved advisory…';
        try{
         if(!attempt||attempt.question!==question){
          const nonce=crypto.randomUUID();
          const raw='discovery-question-v1|'+id+'|'+nonce+'|'+receipt;
          const h=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(raw))),
           x=>x.toString(16).padStart(2,'0')).join('');
          const requestId=h.slice(0,8)+'-'+h.slice(8,12)+'-8'+h.slice(13,16)+'-8'+h.slice(17,20)+'-'+h.slice(20,32);
          attempt={question,nonce,requestId};
         }
         const result=await fetch('/api/reality/personal-chat',{
          method:'POST',credentials:'same-origin',cache:'no-store',signal:AbortSignal.timeout(75000),
          headers:{'content-type':'application/json',accept:'application/json'},
          body:JSON.stringify({conversation_id:id,request_id:attempt.requestId,message:question,
           discovery_question:{nonce:attempt.nonce,receipt_sha256:receipt}})});
         const answered=await result.json().catch(()=>null);
         if(!isSigned()||id!==window.realityActiveConversationId?.()||discovery.hidden)return;
         if(!result.ok||answered?.ok!==true||answered.read_only_conversation!==true||
            answered.original_request_id!==attempt.requestId||answered.selected_discovery_receipt_sha256!==receipt||
            answered.independently_verified!==false||answered.provider_read_performed!==false||
            answered.execution_authorized!==false||answered.continuity?.current_answer_persisted!==true||typeof answered.answer!=='string')
          throw Error('EXACT_DISCOVERY_ANSWER_NOT_CONFIRMED');
         reply.textContent=answered.answer;attempt.saved=true;
         if(/^provider:google-calendar:[a-f0-9]{64}$/.test(item.source_ref??''))reviewSource.hidden=false;
        }catch{
         if(isSigned()&&id===window.realityActiveConversationId?.()&&!discovery.hidden)
          reply.textContent='The exact discovery answer could not be confirmed. No source check or action was started.';
        }finally{send.disabled=false;}
       });
       }
       const expires=Date.parse(item.valid_until);
       if(Number.isFinite(expires)&&typeof setTimeout==='function'){
        const expire=()=>{
         if(!card.isConnected)return;
         const left=expires-Date.now();
         if(left<=0)card.replaceChildren(node('p','','This advisory needs current evidence before reuse.'));
         else setTimeout(expire,Math.min(left,2147483647));
        };
        discoveryItems.append(card);
        if(expires<=Date.now())card.replaceChildren(node('p','','This advisory needs current evidence before reuse.'));
        else setTimeout(expire,Math.min(expires-Date.now(),2147483647));
       }else discoveryItems.append(card);
      }
      if(proof.withheld_count>0)discoveryItems.append(node('p','','Some advice is withheld pending current evidence or review.'));
      else if(!proof.items.length)discoveryItems.append(node('p','','No saved advisory in this readback. That does not mean there are no opportunities.'));
      discoveryItems.append(node('p','rx-owner-incidents-caption','Benchmark: awaiting a verified report.'));
    }
    const fingerprint=available?proof.items.map(x=>x.decision_receipt_sha256).join(','):'';
    if(fingerprint&&fingerprint!==seenDiscovery)discovery.open=true;
    if(!fingerprint)discovery.open=false;
    seenDiscovery=fingerprint;
    discovery.hidden=false;
    placeDiscovery(Boolean(fingerprint));
   }
   const feed=data?.operational_incidents_readback;
   if(!result.ok||data.ok!==true||
    data.execution_authorized_by_chat!==false||
    data.installation_authorized!==false||
    data.production_changed!==false||
    feed?.status!=='OWNER_OPERATIONAL_INCIDENT_CHAT_BRIEFING_READ_ONLY'||
    feed.owner_scope_verified!==true||feed.read_only!==true||
    feed.owner_chat_only!==true||
    feed.original_job_authorized_by_chat!==false||
    feed.installation_authorized!==false||
    !Array.isArray(feed.items)||feed.items.length>5||
    feed.count!==feed.items.length||
    feed.items.some(x=>
      x.owner_chat_only!==true||
      (x.self_repair_completed!==false&&
       !(x.self_repair_completed===true&&
         x.bounded_preview_self_repair_cycle_proven===true&&
         x.self_repair_scope==='KNOWN_SAFE_PREVIEW_SCHEDULER_PERMISSION_GATE_ONLY'))||
      (x.bounded_preview_self_repair_cycle_proven===true&&
       x.self_repair_completed!==true)||
      x.original_job_authorized_by_chat!==false||
      x.install_authorized_by_chat!==false||
      x.customer_notified!==false))
    throw Error('OWNER_OPERATIONAL_BRIEFING_READBACK_UNVERIFIED');
   const actual=feed.signed_worker_delivery;
   if(!actual||typeof actual!=='object'||
    actual.scheduler_success_alone_proves_execution!==false||
    actual.actual_worker_process_attested!==true&&
      actual.actual_worker_process_attested!==false||
    typeof actual.next_action!=='string')
     throw Error('SIGNED_WORKER_ACTUAL_EXECUTION_EVIDENCE_UNVERIFIED');
   const stageText={
    SIGNED_WORKER_PROCESS_COMPLETED:'Signed worker process finished',
    SIGNED_WORKER_FAILURE_RECORDED:'Signed worker process failed',
    SIGNED_WORKER_STARTED_NO_FINAL_RECEIPT:'Signed worker started · final receipt pending',
    SIGNED_WORKER_STALLED_OR_FINAL_RECEIPT_MISSING:
      'Signed worker start observed · final receipt missing beyond the bounded window',
    SIGNED_WORKER_PROCESS_NOT_YET_ATTESTED:
      'Scheduler dispatch is not proof that the signed worker started'
   }[actual.phase]||'Signed worker process status not independently verified';
   workerReceipt.textContent='Actual worker: '+stageText+
    '. '+actual.next_action;
   const repair=feed.bounded_preview_auto_repair;
   if(!repair||typeof repair!=='object'||
    !Array.isArray(repair.items)||repair.items.length>6||
    repair.count!==repair.items.length||
    repair.historical_external_correction_not_reclassified!==true)
    throw Error('OWNER_PREVIEW_AUTONOMOUS_REPAIR_STATUS_UNVERIFIED');
   if(repair.count){
    const r=repair.items[0];
    const label={
     PATCH_APPLIED_AWAITING_WORKER:
      'Known preview fault corrected; waiting for the actual signed worker',
     WORKER_ATTESTED_AWAITING_ORIGINAL:
      'Signed worker recovered; original authorized work still needs independent verification',
     WORKER_RESTORED_NO_ORIGINAL_TO_RESUME:
      'Signed worker recovered; there was no unfinished authorized original to resume',
     INDEPENDENT_WORKER_AND_ORIGINAL_VERIFIED:
      'Automatic preview repair, signed worker and resumed original work independently verified',
     BLOCKED_UNRECOGNIZED_SCOPE:
      'Blocked: the failure does not match an approved safe repair recipe',
     BLOCKED_EVIDENCE_OR_WORKER_MISSING:
      'Blocked: required independent repair evidence is missing'
    }[r.phase]||'Unverified repair state';
    repairReceipt.textContent='Automatic preview recovery: '+label+
     '. '+r.next_action+
     ' · Receipt: '+r.receipt_sha256;
   }else{
    repairReceipt.textContent=
     'Automatic preview recovery: no current self-repair attempt recorded. '+
     'The historical scheduler correction was external and remains classified that way.';
   }
   if(!['OWNER_EXACT_REPAIR_INSTALL_GATE_VERIFIED_READ_ONLY',
      'EXACT_REPAIR_INSTALL_GATE_READBACK_UNAVAILABLE']
      .includes(feed.exact_repair_install_gate_read_status)||
     !Number.isSafeInteger(feed.exact_repair_install_gate_count)||
     feed.exact_repair_install_gate_count>8)
    throw Error('EXACT_ARTIFACT_REPAIR_GATE_READBACK_UNVERIFIED');
   const q=feed.qualified_employee_evidence_work;
   if(!q||!Array.isArray(q.items)||q.items.length>12||
    !q.counts||!Number.isSafeInteger(q.counts.total)||
    !['OWNER_SOURCE_QUALIFIED_EMPLOYEE_WORK_READ_ONLY',
      'QUALIFIED_EMPLOYEE_WORK_READBACK_UNAVAILABLE'].includes(q.status)||
    q.original_customer_job_completed!==false||
    q.source_report_only!==true||
    q.items.some(x=>x.original_customer_job_completed!==false||
     x.code_repair_installed!==false||x.production_changed!==false||
     x.evidence_job_completed!==(x.phase===
      'COMPLETED_INDEPENDENTLY_VERIFIED')))
    throw Error('OWNER_QUALIFIED_EMPLOYEE_SOURCE_WORK_PROOF_UNVERIFIED');
   qualifiedWorkStatus.textContent=
    q.status==='QUALIFIED_EMPLOYEE_WORK_READBACK_UNAVAILABLE'?
    'Qualified employee work evidence unavailable; no job completion assumed.':
    'Reality employee work · '+q.counts.total+' qualified source evidence jobs · '+
    q.counts.independently_completed+' independently verified deliverable'+
     (q.counts.independently_completed===1?'':'s')+
    ' · '+q.counts.qualified_executable+' ready · '+
    q.counts.blocked+' blocked. These are not customer-job or code-install receipts.';
   qualifiedWorkCards.replaceChildren(...q.items.slice(0,5).map(renderQualifiedEvidenceJob));
   const stalls=feed.shift_continuity_incidents;
   if(!Array.isArray(stalls)||stalls.length>8||
    feed.shift_continuity_count!==stalls.length||
    !['OWNER_SHIFT_CONTINUITY_INCIDENTS_VERIFIED_READ_ONLY',
      'OWNER_SHIFT_CONTINUITY_EVIDENCE_UNAVAILABLE']
      .includes(feed.shift_continuity_read_status)||
    stalls.some(x=>x.owner_chat_only!==true||
     x.repair_executed!==false||
     x.self_repair_proven!==false||
     x.installation_authorized!==false||
     x.customer_job_completed!==false||
     (x.exact_code_repair_install_gate!==null&&
      (x.exact_code_repair_install_gate?.installation_authorized_by_read!==false||
       x.exact_code_repair_install_gate?.new_self_repair_proven!==false||
       x.exact_code_repair_install_gate?.production_changed!==false))))
    throw Error('OWNER_SHIFT_CONTINUITY_STALL_EVIDENCE_UNVERIFIED');
   continuityStatus.textContent=
    feed.shift_continuity_read_status===
     'OWNER_SHIFT_CONTINUITY_EVIDENCE_UNAVAILABLE'?
     'Stalled-work watchdog evidence is temporarily unavailable; no repair or healthy state is assumed.':
     stalls.length?
     'Reality detected '+stalls.length+' signed-shift continuity issue'+
      (stalls.length===1?'':'s')+
      '. Diagnosis and upgrade proposals are not independently verified repairs.':
     'Stalled-work watchdog: no source-backed continuity incident recorded.';
   // Existing owner ledger only. A verified resumption is not a verified
   // autonomous code repair; unresolved installation gates remain visible.
   const resumed=stalls.filter(x=>x.phase==='RECOVERED_AFTER_OBSERVATION'&&
    x.work_resumption_verified===true&&Boolean(x.independent_resumption_receipt_sha256)&&
    (!x.exact_code_repair_install_gate||['WORK_RESUMED_CODE_SELF_REPAIR_NOT_PROVEN',
     'EXACT_ORIGINAL_SETTLED_AFTER_TESTED_INSTALL'].includes(x.exact_code_repair_install_gate.status)));
   const openStalls=stalls.filter(x=>!resumed.includes(x));
   const recovered=feed.items.filter(x=>(x.operational_continuity_verified===true&&
    Boolean(x.operational_recovery_receipt_sha256))||
    (x.self_repair_completed===true&&x.bounded_preview_self_repair_cycle_proven===true));
   const openWorkerIncidents=feed.items.filter(x=>!recovered.includes(x));
   continuityCards.replaceChildren(...openStalls.map(renderContinuity));
   cards.replaceChildren(...openWorkerIncidents.map(render));
   historyCards.replaceChildren(...resumed.map(renderContinuity),...recovered.map(render));
   recoveryHistory.hidden=resumed.length+recovered.length===0;
   seen=JSON.stringify(feed.items);
   const partial=feed.shift_continuity_read_status==='OWNER_SHIFT_CONTINUITY_EVIDENCE_UNAVAILABLE';
   activeStatus.textContent=partial?
    'Blocker readback incomplete · '+openWorkerIncidents.length+' unresolved worker records observed; shift blockers unknown.':
    'Unresolved records in this readback: '+openStalls.length+' shift continuity · '+openWorkerIncidents.length+
    ' worker recovery. Records may relate to the same underlying failure.';
   if(!partial&&openStalls.length+openWorkerIncidents.length===0)
    activeStatus.textContent='No unresolved blocker in the current returned records. This does not certify all systems healthy.';
   status.textContent=feed.count?
    'Reality automatically forwarded '+feed.count+
    ' saved operational incident'+(feed.count===1?'':'s')+
    ' into your owner Chat briefing. These are ledger-backed facts, not model guesses.':
    'No operational incident is currently recorded in this owner-scoped worker ledger. Other systems are not assumed healthy.';
   if(!feed.count)cards.replaceChildren();
  }catch{
   if(!holdReadbackProcessed)clearGithubHold();
   if(discovery.parentNode!==thread||!isSigned()){discovery.hidden=true;discoveryItems.replaceChildren();}
   status.textContent='Reality cannot independently read its current operational incident status. No recovery or repair is assumed.';
   activeStatus.textContent='Current blockers unknown · recovery evidence unavailable.';
   cards.replaceChildren();historyCards.replaceChildren();recoveryHistory.hidden=true;seen=null;
   workerReceipt.textContent='Worker execution evidence unavailable. A successful cron dispatch alone never proves completed work.';
   repairReceipt.textContent='Automatic repair receipt unavailable. No completed repair or resumed original job is assumed.';
   continuityStatus.textContent='Stalled-work incident evidence unavailable; no healthy state is inferred.';
   qualifiedWorkStatus.textContent='Qualified employee work evidence unavailable; no verified deliverables assumed.';
   qualifiedWorkCards.replaceChildren();
   continuityCards.replaceChildren();
  }finally{busy=false;refresh.disabled=false;}
 };
 refresh.addEventListener('click',()=>{void update()});
 window.addEventListener('reality:saved-chat-readback',()=>{void update();void updateMaintenanceProgress();void showGithubReview()});
 document.addEventListener('visibilitychange',()=>{
  if(document.visibilityState==='visible'){void update();void updateMaintenanceProgress();void showGithubReview();}
 });
 window.addEventListener('reality:chat-work-opened',()=>{if(document.visibilityState==='visible'){void update();void showGithubReview();}});
 void update();
 void showGithubReview();
 // Auth may finish after the view script loads; read the same owner ledger on
 // the next visible signed-in refresh rather than pretending the user logged in.
 window.addEventListener('reality:private-session-ready',()=>{void update();void updateMaintenanceProgress();void showGithubReview()});
 void updateMaintenanceProgress();
})();
