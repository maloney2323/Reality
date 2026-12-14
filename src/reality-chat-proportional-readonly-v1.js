// Reality's proportional, READ-ONLY Chat lane: existing Signal Cleaner
// -> existing cognitive model gateway. Read-only intelligence is permitted
// without creating another shift, job, installation or authority engine.
// Final saved-reply authority remains the existing atomic owner/goal CAS
// in /api/reality/personal-chat. This module has NO provider write tools.
import {matchesPrivateReadPlan,matchesFollowUpSource,matchesLookupReview,reviewPrivateSignalMeaning} from './reality-model-gateway-v0.1.js';
import {Universe} from './reality-universe-interface-v1.js';
import {containsPrivateResearchCue}
 from './reality-chat-research-bridge-v1.js';
import {buildGovernedChatSignal} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {runRealityCognitiveRuntime}
 from './reality-cognitive-runtime-v1.0.js';
import {extractReliabilityClaims,normalizeReliabilityClaims,bindReadOnlySectionAssertions} from './reality-reliability-claim-extraction-v0.1.js';
import {compileFinalOutputClaimAssessment,summarizeOutputClaimAssessment,requiresSourceRenderedOperationalReply} from './reality-final-chat-publication-proof-v0.1.js';

const UUID=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
const SOURCE=/^supabase:reality_chat_messages:[0-9a-f-]{36}$/i;
const fail=code=>{throw Error('CHAT_READ_ONLY_'+code)};

// The read-only model has no execution tools. Treat claims of actions taken
// during *this* Chat turn as unsupported unless an independent provider receipt
// is explicitly returned by a separate work adapter. Historical quotations and
// suggestions are not authority. Reconcile the saved owner shift before any
// model-authored claim that the owner must start or authorize a new shift.
export function reconcileReadOnlyOperationalAnswer({answer,ownerContext,operationalTimeHorizon=null}={}){
 const a=String(answer||'');
 const s=ownerContext?.currently_authorized_shift;
 const current=operationalTimeHorizon?.present?.obligations||[];
 const exactShifts=[...new Set(current.filter(o=>o.existing_shift_authorized===true&&UUID.test(o.shift_id||'')).map(o=>o.shift_id))];
 const active=s?.owner_shift_authorization_recorded===true&&
  s?.shift_start_command_already_satisfied===true&&
  ['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(s.shift_status)&&
  UUID.test(s.active_owner_shift_id||'')?
  s.active_owner_shift_id:exactShifts.length===1?exactShifts[0]:null;
 const unsupportedRun=
  /\b(?:sandbox(?:ed)? (?:deployment )?simulation|simulation results|independent (?:acceptance )?tests?|test assertions|production installation)\b[^.!?\n]{0,150}\b(?:completed|passed|verified|executed|succeeded|successful|activated|installed|deployed)\b/i.test(a)||
  /\b(?:completed|passed|verified|executed|succeeded|successful|activated|installed|deployed)\b[^.!?\n]{0,150}\b(?:sandbox(?:ed)? (?:deployment )?simulation|simulation results|independent (?:acceptance )?tests?|test assertions|production installation)\b/i.test(a);
 const unsupportedPromise=
  /\b(?:I|we|Reality)\s+(?:will now|am now|are now|have now)\s+(?:prepare and )?(?:run|execute|deploy|install|activate|simulate|initiate)\b/i.test(a);
 const unsupportedApproval=
  /\b(?:owner |installation |production )?approval\s+(?:has been|was|is)\s+(?:recorded|verified|granted|received|confirmed)\b/i.test(a);
 const contradictedShift=active!==null&&
  /\b(?:no|not an?)\s+(?:authorized\s+)?(?:active\s+)?(?:shift|owner shift)\s+(?:exists|is available|is running|has been authorized)\b/i.test(a);
 const unnecessaryShift=active!==null&&
  /\b(?:start|schedule|authorize|approve)\s+(?:an?\s+)?(?:new\s+)?(?:authorized\s+)?shift\b/i.test(a)&&
  /\b(?:must|need|require|first|next step|formal)\b/i.test(a);
 if(!unsupportedRun&&!unsupportedPromise&&!unsupportedApproval&&
    !contradictedShift&&!unnecessaryShift)
  return Object.freeze({answer:a,disposition:'CONVERSATIONAL_CLAIMS_UNCHANGED'});
 const exact=current.length===1?current[0]:null;
 const currentTruth=exact?' Current original '+exact.original_work_id+' is at Continuity revision '+exact.continuity_revision+'. '+
  (exact.active_release_observation?'The recorded release is '+exact.active_release_observation.release_sha+' (approval receipt '+exact.active_release_observation.approval_receipt_sha256+'). ':'')+
  (exact.current_events?.some(e=>e.interpretation==='WORKER_FINISHED_EVIDENCE_NOT_ACCEPTED')?'A worker invocation finished but its evidence is not yet accepted. ':'')+
  'Current next action: '+exact.operational_next_action+'.': '';
 const truth=active?
  'The existing owner-authorized shift '+active+
  ' is open. It does not need a second start or shift approval for work already covered by its warrant.':
  'I cannot verify an active signed shift from the owner-scoped evidence available to this Chat turn.';
 return Object.freeze({
  answer:truth+currentTruth+' This Chat response did not run a sandbox simulation, install code, record an approval event or independently verify an operational result. '+
   'Existing owner permission and source-backed work should be reconciled by the governed executor against the exact scoped warrant and any tested installation artifact. '+
   'I can explain the next evidence-backed action, but must not claim it has executed without a provider and ledger receipt.',
  disposition:'UNSUPPORTED_OPERATIONAL_CLAIM_REPLACED_WITH_OWNER_SCOPED_TRUTH'
 });
}
// The saved reply can identify a referent. It never authorizes execution.
function resolveMaintenanceFollowUp(prior,maintenance,plan){
 const last=prior.at(-1);
 // Text can refer to an existing record, never establish authority. Bind
 // both the saved turn used by the interpreter and every identifier in it.
 const ids=last?.role==='assistant'?[...new Set(last.text.match(/\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b/gi)||[])]:[];
 const hint=matchesFollowUpSource(plan,last)&&ids.includes(maintenance?.shift_id)&&
  ids.every(id=>id===maintenance.shift_id||id===maintenance.incident_id)?maintenance.shift_id:null;
 const decision=maintenance?.recovery_decision;
 const bound=UUID.test(hint||'')&&hint===maintenance?.shift_id&&UUID.test(maintenance?.incident_id||'')&&
  ['CHECK_EXACT_RECOVERY_DECISION','RECONCILE_PREVIOUS_REQUEST_FIRST','RECOVERY_EVIDENCE_UNAVAILABLE'].includes(decision);
 return Object.freeze({status:bound?'EXACT_MAINTENANCE_DECISION_READ_ONLY':'EXACT_PRIOR_MAINTENANCE_REFERENCE_UNVERIFIED',
  shift_id:bound?maintenance.shift_id:null,incident_id:bound?maintenance.incident_id:null,recovery_decision:bound?decision:null,
  execution_authorized:false,controller_handoff_confirmed:false});
}
// One evidence policy for retrieval and publication. Pre-schema callers
// keep the original stricter check until they supply a complete read plan.
function needsOwnerReport(message,plan){
 if(plan?.evidence==='OWNER_REPORT'||['STATUS','WORK_REQUEST','CONTINUE_EXISTING_WORK'].includes(plan?.purpose))return true;
 if(plan?.evidence)return false;
 return requiresSourceRenderedOperationalReply(message);
}
// A model proposes reads for the exact saved turn. It cannot turn a strict
// work request into a social reply, publish private content or grant authority.
export function planAuthenticatedChatReads({message,origin,readPlan=null,
 workInstruction=false,priorTurns=[],lookupReview=null,allowAutomaticPublicSearch=false}={}){
 if(readPlan&&(!matchesPrivateReadPlan(readPlan,origin)||origin?.packet?.raw_content!==message))fail('READ_PLAN_SCOPE_MISMATCH');
 const purpose=readPlan?.purpose;
 const domain=name=>readPlan?.domains.includes(name)===true;
 const semanticWork=purpose==='WORK_REQUEST'||purpose==='CONTINUE_EXISTING_WORK';
 const sourceRequired=needsOwnerReport(message,readPlan)||workInstruction===true||
  semanticWork||purpose==='STATUS'||purpose==='MAINTENANCE_FOLLOW_UP';
 const maintenanceRead=purpose==='MAINTENANCE_FOLLOW_UP'||domain('MAINTENANCE');
 const requestsOperatingPlan=purpose==='EMPLOYEE_PLAN';
 const wantsContext=sourceRequired||maintenanceRead||requestsOperatingPlan||
  purpose==='OWNER_CONTEXT'||readPlan?.evidence==='CONTEXT'||Boolean(readPlan?.domains.length);
 const comprehensiveRead=wantsContext&&(sourceRequired||maintenanceRead||
  domain('CAPABILITIES')||readPlan?.evidence==='CONTEXT');
 const allowPublic=purpose==='PUBLIC_RESEARCH'&&Boolean(readPlan.evidence)&&!wantsContext&&!containsPrivateResearchCue(message);
 return Object.freeze({purpose,domain,semanticWork,workInstruction:semanticWork||workInstruction===true,sourceRequired,maintenanceRead,requestsOperatingPlan,
  wantsContext,comprehensiveRead,evidenceBudgetMs:comprehensiveRead?12000:5000,
  publicResearchEnabled:allowPublic&&readPlan.evidence==='EXPLICIT_PUBLIC_LOOKUP'&&message.length<=1200&&
   (allowAutomaticPublicSearch===true||matchesLookupReview(readPlan,lookupReview)),
  publicResearchAvailable:allowPublic&&allowAutomaticPublicSearch===true&&
   message.trim().length>0&&message.length<=1200,
  publishedResearchReferences:allowPublic?readPlan.publishedReferences:[],
  execution_authorized:false});
}
// Only exact readback produces a signed-work acknowledgment.
export function prepareExistingWorkContinuationReply({ownerId,conversationId,requestId,sourceRef,handoff=null,shift=null}={}){
 if(!UUID.test(ownerId||'')||!UUID.test(conversationId||'')||
    !UUID.test(requestId||'')||!SOURCE.test(sourceRef||''))fail('TRUSTED_CURRENT_TURN_REQUIRED');
 const valid=handoff?.status==='OWNER_CHAT_WORK_INTAKE_READBACK'&&
  handoff.source==='AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK'&&
  handoff.owner_id===ownerId&&handoff.conversation_id===conversationId&&
  handoff.new_shift_started===false&&handoff.installation_authorized===false&&
  handoff.production_changed===false&&Array.isArray(handoff.items);
 const matches=valid?handoff.items.filter(x=>x.request_id===requestId&&x.source_ref===sourceRef&&
  x.execution_authorized_by_chat===false&&x.installation_authorized===false&&x.production_changed===false):[];
 const item=matches.length===1?matches[0]:null;
 const descriptions={
  PENDING:'Your instruction is in the existing work inbox, waiting for the worker to claim it.',
  CLAIMED:'The existing worker has claimed your instruction. Its result is not verified yet.',
  INVESTIGATED_SCOPED:'The worker has recorded a scoped investigation. That is not a completed repair.',
  NEEDS_AUTHORIZED_SCOPE:'The worker recorded a scope restriction. The exact missing permission has not been established by this reply.',
  CONVERSATION_ONLY:'The saved instruction was classified as conversation, not executable work.',
  PROVIDER_UNVERIFIED:'The worker could not verify its provider evidence. No completed work is established.'
 };
 const current=item&&Object.prototype.hasOwnProperty.call(descriptions,item.status)?item:null;
 let answer=current?descriptions[current.status]:'Your instruction is saved. I could not confirm its worker handoff yet.';
 if(shift?.owner_shift_authorization_recorded===true&&UUID.test(shift.active_owner_shift_id||'')&&
  ['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(shift.shift_status))
  answer+=' Your existing shift remains authorized; this instruction does not require starting it again.';
 answer+=' This reply does not install anything or certify a completed job.';
 return Object.freeze({answer,output_claim_assessment:null,work_handoff:current?{
  status:current.status,source_ref:sourceRef,request_id:requestId,
  shift_id:UUID.test(current.shift_id||'')?current.shift_id:null,
  execution_authorized_by_chat:false,installation_authorized:false,production_changed:false
 }:null,execution_authorized:false,installation_authorized:false,external_actions_authorized:false});
}
// The existing owner-scoped fallback is also the deterministic publication
// renderer for operational requests. No model-authored bytes are appended.
function renderSourceBoundOperationalReply({snapshot,operationalTimeHorizon,claimAssessment,currentWorkHandoff=null}){
   // Do not repeat unverified model prose. A source-attested status can
   // still be reported from the exact existing owner readback, not from
   // the failed extractor. The original draft's coverage remains unknown.
   const fact=snapshot.facts.find(f=>f.key==='shift.shift_status');
   const id=snapshot.facts.find(f=>f.key==='shift.active_owner_shift_id');
   const statusVerified=fact&&id&&fact.evidence_ref===id.evidence_ref&&
    UUID.test(id.value||'')&&['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(fact.value);
   let released='I have withheld the unverified draft. Here is what the available independent evidence establishes. ';
   if(claimAssessment?.unsupported_assertion_detected===true||
      claimAssessment?.status==='CLAIM_COVERAGE_UNVERIFIED')
    released='Some operational assertions in my draft could not be independently established, so I have withheld the draft. Here is the available evidence. ';
   if(claimAssessment?.extraction_status==='EXTRACTION_UNAVAILABLE')
    released='My factual review did not finish, so I have withheld the unverified draft. That does not establish that its assertions were false. Here is the available source evidence. ';
   if(currentWorkHandoff?.status==='PENDING'&&UUID.test(currentWorkHandoff.request_id||'')&&
      SOURCE.test(currentWorkHandoff.source_ref||'')&&currentWorkHandoff.execution_authorized_by_chat===false&&
      currentWorkHandoff.installation_authorized===false&&currentWorkHandoff.production_changed===false){
    released='Your instruction is saved in my existing work inbox. The worker has not claimed it yet. ';
    claimAssessment=Object.freeze({...claimAssessment,verified_chat_work_handoff:currentWorkHandoff});
   }
   if(statusVerified){
    const statusText={QUEUED:'queued',RUNNING:'running',AWAITING_EXACT_ORIGINAL_WORK:'awaiting exact original work'}[fact.value];
    released+='The authenticated shift record '+id.value+' is '+statusText+'. ';
    claimAssessment=Object.freeze({...claimAssessment,released_source_fact_refs:[fact.evidence_ref],
     released_source_facts:[fact,id].map(f=>({key:f.key,value:f.value,evidence_ref:f.evidence_ref}))});
   }
   // A canonical guard may survive even when the separate shift briefing
   // is unavailable. Render only the existing exact guarded facts; never
   // infer a shift status or outcome from an original's admission.
   const originals=(operationalTimeHorizon?.present?.obligations||[]).slice(0,3);
   const recordedFacts=[];
   const past=(operationalTimeHorizon?.past?.independent_original_settlements||[]).slice(0,3);
   for(const s of past){
    if(!UUID.test(s.receipt_id||'')||!/^work:[a-f0-9]{32}$/.test(s.original_work_id||'')||
       !/^[a-f0-9]{40}$/.test(s.installed_commit_sha||'')||!Number.isFinite(Date.parse(s.verified_at||''))||
       s.shift_membership_not_inferred!==true)continue;
    const prefix='settlement.'+s.original_work_id+'.';
    const fields=['original_work_id','receipt_id','verified_at','installed_commit_sha','shift_membership_not_inferred'];
    const rows=fields.map(key=>snapshot.facts.find(f=>f.key===prefix+key&&f.value===s[key]&&f.evidence_ref===s.receipt_id));
    if(rows.some(f=>!f))continue;
    released+='Past: independently settled original '+s.original_work_id+' on '+new Date(s.verified_at).toISOString()+
     ' (receipt '+s.receipt_id+'). This is historical settlement, not current-shift completion. ';
    recordedFacts.push(...rows.map(f=>({key:f.key,value:f.value,evidence_ref:f.evidence_ref})));
   }
   for(const o of originals){
    if(o.existing_shift_authorized!==true||o.read_only!==true||
       o.execution_authorized!==false||o.installation_authorized!==false||
       o.production_changed!==false||!UUID.test(o.shift_id||'')||
       !/^work:[a-f0-9]{32}$/.test(o.original_work_id||'')||
       !/^sha256:[a-f0-9]{64}$/.test(o.guard_receipt_sha256||'')||
       !Number.isSafeInteger(o.continuity_revision)||o.continuity_revision<1)continue;
    const prefix='original.'+o.original_work_id+'.';
    const fields=['shift_id','original_work_id','continuity_revision','existing_shift_authorized'];
    if(/^[A-Z][A-Z0-9_]{2,119}$/.test(o.operational_next_action||''))fields.push('operational_next_action');
    const rows=fields.map(key=>snapshot.facts.find(f=>f.key===prefix+key&&f.value===o[key]&&f.evidence_ref===o.guard_receipt_sha256));
    if(rows.some(f=>!f))continue;
    released+='The current guarded original '+o.original_work_id+' is at Continuity revision '+o.continuity_revision+
     ' under existing authorized shift '+o.shift_id+'. ';
    if(fields.includes('operational_next_action'))
     released+='The recorded next action is '+o.operational_next_action.toLowerCase().replaceAll('_',' ')+'. It is an outstanding evidence requirement, not a completed action. ';
    recordedFacts.push(...rows.map(f=>({key:f.key,value:f.value,evidence_ref:f.evidence_ref})));
   }
   const tree=snapshot.facts.find(f=>f.key==='source_tree.commit'&&/^[a-f0-9]{40}$/.test(f.value||''));
   if(tree){
    const count=snapshot.facts.find(f=>f.key==='source_tree.inspectable_source_file_count'&&
     f.evidence_ref===tree.evidence_ref&&Number.isSafeInteger(f.value)&&f.value>=0);
    released+='Architecture: the pinned source tree was inspected'+
     (count?' ('+count.value+' inspectable source and test files)':'')+
     '. Source presence is not proof of current runtime readiness. ';
    recordedFacts.push(...[tree,...(count?[count]:[])].map(f=>({key:f.key,value:f.value,evidence_ref:f.evidence_ref})));
   }
   if(!statusVerified&&!recordedFacts.length)
    released+='No current source-backed operational facts were available for this reply. ';
   if(recordedFacts.length){
    const rows=[...(claimAssessment.released_source_facts||[]),...recordedFacts];
    claimAssessment=Object.freeze({...claimAssessment,released_source_facts:rows,
     released_source_fact_refs:[...new Set(rows.map(f=>f.evidence_ref))]});
   }
   released+='No new work, installation or original-job completion is established by this reply.';
 return {released,claimAssessment};
}

// Render the existing calendar's actual assignments, not a model-invented
// schedule or an authorization. An unavailable executor cannot suppress
// a verified read-only plan. No new employee, work record or shift is made.
export function renderEmployeeOperatingPlan({plan,ownerId,ownerContext}={}){
 if(plan?.status!=='OWNER_EMPLOYEE_OPERATING_PLAN_READ_ONLY'||plan.owner_id!==ownerId||
  plan.owner_scope_verified!==true||plan.read_only!==true||plan.execution_authorized!==false||
  plan.installation_authorized!==false||plan.production_changed!==false||
  plan.shift_started_by_read!==false||!Array.isArray(plan.employees)||!Array.isArray(plan.items)||
  !Array.isArray(plan.repair_gates)||!/^\d{4}-\d{2}-\d{2}$/.test(plan.today||''))return null;
 const pending=plan.items.filter(x=>x.planned_business_date&&
  x.work_state!=='SOURCE_NO_LONGER_CURRENT'&&x.work_state!=='MAINTENANCE_VERIFIED'&&
  x.work_state!=='EVIDENCE_REVIEW_VERIFIED');
 const dates=[...new Set(pending.map(x=>x.planned_business_date))].sort();
 const day=dates.find(d=>d>=plan.today)||null;
 const overdue=pending.filter(x=>x.planned_business_date<plan.today).length;
 const rows=[];
 const safeText=t=>String(t||'').replace(/[\r\n\t<>]/g,' ').slice(0,220);
 const fact=(key,value,ref)=>rows.push({key,value,evidence_ref:ref});
 const calendarRef='reality:owner-employee-operating-schedule';
 fact('calendar.reconciled_at',plan.reconciled_at||'UNKNOWN',calendarRef);
 fact('calendar.current',plan.calendar_current===true,calendarRef);
 const lines=['My existing employee operating calendar — proposed work, not executable approval.',
  'Calendar '+(plan.calendar_current?'refreshed '+plan.reconciled_at:'is stale or its freshness is unverified')+'.',
  'There are '+plan.items.length+' calendar records and '+plan.planned_record_count+' with planned dates.'];
 fact('calendar.work_records',plan.items.length,calendarRef);
 fact('calendar.planned_records',plan.planned_record_count,calendarRef);
 if(!plan.calendar_current)lines.push('I need to recheck the current source calendar before treating this as ready for approval.');
 if(overdue)lines.push(overdue+' unfinished dated review records precede today; preserve and reconcile them rather than duplicate them.');
 lines.push(day?'Recommended review plan for '+day+' (America/New_York), using my existing calendar order:':'No current or upcoming dated nonterminal review is established in this calendar.');
 for(const name of plan.employees){
  const work=pending.filter(x=>x.employee===name&&x.planned_business_date===day)
   .sort((a,b)=>(a.daily_order??999999)-(b.daily_order??999999));
  lines.push('\n'+safeText(name)+' — '+work.length+' proposed review or maintenance records.');
  fact('calendar.employee.'+name+'.dated_pending_records',work.length,calendarRef);
  for(const x of work.slice(0,3)){
   const ref=x.source_ref||calendarRef;
   lines.push('• '+safeText(x.title||x.work_key)+' — '+x.work_state.toLowerCase().replaceAll('_',' ')+(x.source_ref?' ('+x.source_ref+')':''));
   fact('calendar.work.'+x.work_key+'.title',x.title||x.work_key,ref);
   fact('calendar.work.'+x.work_key+'.state',x.work_state,ref);
  }
  if(work.length>3)lines.push('  '+(work.length-3)+' additional records remain on this date.');
  if(!work.length)lines.push('  No dated unfinished review for this day is verified for this employee; qualify available backlog rather than invent assignments.');
 }
 const upcoming=dates.filter(d=>d>=plan.today);
 if(upcoming.length)lines.push('\nUpcoming review dates: '+upcoming.map(d=>d+' ('+pending.filter(x=>x.planned_business_date===d).length+' records)').join('; ')+'. These are review plans, not verified working hours.');
 const shift=ownerContext?.currently_authorized_shift;
 const active=shift?.owner_shift_authorization_recorded===true&&UUID.test(shift.active_owner_shift_id||'')&&
  ['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(shift.shift_status)?shift.active_owner_shift_id:null;
 if(active){
  lines.push('\nExisting shift '+active+' is '+shift.shift_status.toLowerCase().replaceAll('_',' ')+'. Do not authorize it a second time.');
  fact('shift.active_owner_shift_id',active,'reality:employee-shift:'+active);
  fact('shift.shift_status',shift.shift_status,'reality:employee-shift:'+active);
 }else lines.push('\nI could not verify the current signed shift in this response.');
 const currentGates=active&&plan.repair_gates_verified?plan.repair_gates.filter(x=>x.shift_id===active):[];
 const ready=currentGates.filter(x=>x.gate_status==='OWNER_EXACT_TESTED_ARTIFACT_APPROVAL_REQUIRED'&&
  x.independent_ci_conclusion==='success'&&x.candidate_commit_sha&&x.candidate_artifact_sha256);
 lines.push('\nAuthorization and next actions:');
 for(const g of currentGates.filter(x=>!['EXACT_ORIGINAL_SETTLED_AFTER_TESTED_INSTALL','WORK_RESUMED_CODE_SELF_REPAIR_NOT_PROVEN'].includes(x.gate_status)).slice(0,3)){
  lines.push('• '+g.gate_status.toLowerCase().replaceAll('_',' ')+': '+safeText(g.next_action));
  fact('repair_gate.'+g.incident_id+'.status',g.gate_status,g.source_ref||'reality:owner-shift-repair-install-gates');
 }
 if(ready.length){
  for(const g of ready.slice(0,2))lines.push('Exact tested candidate awaiting approval: '+g.candidate_commit_sha+'; artifact '+g.candidate_artifact_sha256+'. Use the existing authenticated exact-artifact approval control if available. This text is not an approval.');
 }else if(plan.repair_gates_verified&&active)lines.push('No exact tested repair authorization is established for this shift by the repair gate readback. The next required qualification belongs to Reality; a repeated shift authorization would not fix it.');
 else lines.push('Exact repair approval readiness is unknown. I have not issued or recorded an authorization.');
 lines.push('The expected outcome of this review plan is current source evidence and independently qualified work or an exact approval request. I have not started a shift, claimed a job, executed a repair, granted authority or installed anything.');
 return {answer:lines.join('\n'),facts:rows};
}
// An authenticated classifier selects a read purpose, never a target or a grant.
// The current horizon comes from the existing owner-scoped Continuity reader.
function renderExistingOperationalContinuation(horizon, ownerContext){
 const present=horizon?.present;
 const decision=(status,answer,extra={})=>Object.freeze({status,answer,...extra,
  execution_authorized:false,installation_authorized:false,replay_authorized:false});
 if(horizon?.schema!=='reality-chat-operational-time-horizon-v1'||
    horizon.read_only!==true||present?.status!=='CURRENT_READBACK_VERIFIED')
  return decision('CURRENT_EVIDENCE_REQUIRED','I could not verify the current shifts and obligations. Nothing was resumed.');
 if(present.active_shift_count>1)
  return decision('SHIFT_CLARIFICATION_REQUIRED','More than one authorized shift is open. Which shift should I continue? Nothing was resumed.');
 if(present.active_shift_count!==1)
  return decision('EXECUTION_AUTHORITY_UNVERIFIED','I could not verify an active shift warrant for this request. I won’t execute work without it.');
 const rows=present.obligations;
 const settled=new Set((horizon.past?.independent_original_settlements||[]).map(x=>x.original_work_id));
 for(const row of rows)if(row.independent_original_outcome_verified===true)settled.add(row.original_work_id);
 const open=rows.filter(row=>!settled.has(row.original_work_id));
 const exactShift=new Set(rows.map(row=>row.shift_id));
 const briefing=ownerContext?.currently_authorized_shift?.active_owner_shift_id;
 if(exactShift.size>1||(briefing&&exactShift.size===1&&!exactShift.has(briefing)))
  return decision('CURRENT_EVIDENCE_REQUIRED','The shift records disagree. I won’t select or resume a shift until they match.');
 if(!open.length&&rows.length>0&&rows.every(row=>settled.has(row.original_work_id)))
  return decision('SETTLED_ORIGINALS_EXCLUDED','The identified obligations are independently settled. I won’t replay them.');
 if(open.length!==1)
  return decision(open.length?'OBLIGATION_CLARIFICATION_REQUIRED':'EXACT_OBLIGATION_UNVERIFIED',
   open.length?'Which outstanding obligation should I continue? Nothing was resumed.':'I could not verify an exact outstanding obligation. Nothing was resumed.');
 const ob=open[0],exact={shift_id:ob.shift_id,original_work_id:ob.original_work_id};
 const prefix='Shift '+ob.shift_id+', outstanding obligation '+ob.original_work_id+'. ';
 const currentSourcePending=ob.qualifier_next_action==='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'||
  (ob.current_events||[]).some(x=>x.signal_next_action==='VERIFY_EXACT_CURRENT_SOURCE_FROM_HISTORICAL_REVIEW'&&x.state==='SHADOW_PENDING');
 if(currentSourcePending||ob.verified_independent_review)
  return decision('CURRENT_SOURCE_VERIFICATION_REQUIRED',prefix+
   'The saved review is not sufficient authority for a correction. The exact current-source proof must be checked before any correction. Nothing was executed.',exact);
 return decision('EXACT_OBLIGATION_IDENTIFIED_READ_ONLY',prefix+
  'The existing executor must independently verify action-specific authority and remaining proof before any execution. Chat did not dispatch work.',exact);
}

export async function generateProportionalReadOnlyReply({
 message,conversationId,requestId,ownerId,sourceRef,originSignal=null,readPlan=null,
 verifiedPriorTurns=[],authenticatedChatMemory=[],readAuthenticatedChatHistory=null,worldlineId,ownerContext=null,provisionalGoalEvidence=null,
 verifiedUniverseObservations=[],operationalTimeHorizon=null,maintenanceProgress=null,employeeOperatingPlan=null,currentWorkHandoff=null,apiKey,model='gpt-4.1-mini',
 runtime=runRealityCognitiveRuntime,fetchImpl=fetch,recordClaimAssessment=null,publicResearchAvailable=false,publicResearchEnabled=false,publishedResearchReferences=[],comprehensiveRead=false,requireClaimAssessment=false,integratedClaimReview=false,separateSignalReview=false,onActivity=()=>{}
}={}){
 if(typeof message!=='string'||!message.trim()||
    !UUID.test(conversationId||'')||!UUID.test(requestId||'')||
    !UUID.test(ownerId||'')||!SOURCE.test(sourceRef||'')||
    typeof apiKey!=='string'||!apiKey.trim()||
    typeof runtime!=='function'||!Array.isArray(verifiedPriorTurns)||
    !Array.isArray(verifiedUniverseObservations)||
    verifiedUniverseObservations.length>150)
  fail('TRUSTED_CURRENT_TURN_REQUIRED');
 if(currentWorkHandoff&&(currentWorkHandoff.request_id!==requestId||currentWorkHandoff.source_ref!==sourceRef||
  currentWorkHandoff.execution_authorized_by_chat!==false||currentWorkHandoff.installation_authorized!==false||currentWorkHandoff.production_changed!==false))currentWorkHandoff=null;
 const prior=verifiedPriorTurns.filter(t=>
  ['user','assistant'].includes(t?.role)&&
  typeof t.text==='string'&&
  t.text.length<=12000&&
  UUID.test(t.request_id||'')&&
  SOURCE.test(t.source_ref||'')).slice(-18).map(t=>({
   role:t.role,text:t.text,source_ref:t.source_ref,
   request_id:t.request_id
  }));
 const plan=matchesPrivateReadPlan(readPlan,originSignal)?readPlan:null;
 if(readPlan&&!plan)fail('READ_PLAN_SCOPE_MISMATCH');
 const strictOperational=needsOwnerReport(message,plan)||
  plan?.purpose==='STATUS'||plan?.purpose==='WORK_REQUEST'||(plan&&requireClaimAssessment===true);
 // This path only returns a verified decision or an explicit unresolved reference.
 // A stricter proof requirement cannot demote it into generic conversation.
 const continuation=plan?.purpose==='MAINTENANCE_FOLLOW_UP';
 const expandedReadOnlyCheck=comprehensiveRead===true&&!strictOperational;
 const maintenance=(continuation||strictOperational||comprehensiveRead===true)&&
  maintenanceProgress?.status==='OWNER_MAINTENANCE_CHAT_PROGRESS_VERIFIED'&&
  maintenanceProgress.owner_id===ownerId&&maintenanceProgress.owner_scope_verified===true&&
  UUID.test(maintenanceProgress.shift_id||'')&&maintenanceProgress.read_only===true&&
  maintenanceProgress.shift_started===false&&maintenanceProgress.installation_authorized===false&&
  maintenanceProgress.production_changed===false&&Array.isArray(maintenanceProgress.steps)&&
  maintenanceProgress.steps.length>=3&&maintenanceProgress.steps.length<=5&&
  maintenanceProgress.steps.every(x=>typeof x?.label==='string'&&x.label.length<=60&&
   typeof x.detail==='string'&&x.detail.length<=340)?maintenanceProgress:null;
 // An intake row is not an instruction to dispatch work. Ordinary cognition
 // never becomes a pending-work acknowledgement.
 if(!strictOperational&&!requireClaimAssessment)currentWorkHandoff=null;
 const universeEntries=verifiedUniverseObservations.slice(0,90);
 const snapshot=Universe.projectClaimSnapshot({worldId:worldlineId,ownerContext,horizon:operationalTimeHorizon,observations:universeEntries});
 // The authenticated route always passes its existing saved-source origin.
 const signal=originSignal?Universe.assertAuthenticatedOrigin({origin:originSignal,message,requestId,sourceRef}):Universe.receiveAuthenticatedOrigin({message,requestId,sourceRef,observedAt:new Date().toISOString()});
 // When the authenticated route could not load any owner context, an
 // operational self-report cannot describe an empty queue or missing consent.
 // Reuse the source-rendered path instead of asking the model to fill the gap.
 if(plan?.read_plan_conflict==='PUBLIC_AND_PRIVATE_EVIDENCE'){
  return Object.freeze({
   status:'READ_ONLY_AUTHENTICATED_SOURCE_REPLY_PREPARED',
   answer:'Should I use public information only, or keep the request private and use your authorized records? I have not performed an external lookup.',
   model:null,signal_integrity:{input:{packet_id:signal.packet.packet_id,
    transformation_receipt_id:signal.transformation_receipt.receipt_id,
    raw_content_digest:signal.packet.raw_content_digest}},
   semantic_correctness_independently_verified:false,independent_business_outcome_verified:false,
   external_actions_authorized:false,execution_authorized:false,installation_authorized:false
  });
 }
 if(plan?.purpose==='CONTINUE_EXISTING_WORK'){
  const decision=renderExistingOperationalContinuation(operationalTimeHorizon,ownerContext);
  return Object.freeze({
   status:'READ_ONLY_AUTHENTICATED_SOURCE_REPLY_PREPARED',answer:decision.answer,model:null,
   continuation_decision:decision,
   signal_integrity:{input:{packet_id:signal.packet.packet_id,
    transformation_receipt_id:signal.transformation_receipt.receipt_id,raw_content_digest:signal.packet.raw_content_digest}},
   semantic_correctness_independently_verified:false,independent_business_outcome_verified:false,
   external_actions_authorized:false,execution_authorized:false,installation_authorized:false
  });
 }
 if(!continuation&&(strictOperational||comprehensiveRead===true)&&
    ownerContext?.source_status==='OPTIONAL_EVIDENCE_PARTIALLY_UNAVAILABLE'&&
    Array.isArray(ownerContext.unavailable_sources)&&ownerContext.unavailable_sources.includes('owner_context')){
  const answer='I could not read the verified operational records for this preview. I cannot confirm the current shift, unsettled work, receipts, or the next authorized action. This does not mean the queue is empty or that new approval is needed.';
  return Object.freeze({
   status:'READ_ONLY_AUTHENTICATED_SOURCE_REPLY_PREPARED',answer,model:null,
   signal_integrity:{input:{packet_id:signal.packet.packet_id,
    transformation_receipt_id:signal.transformation_receipt.receipt_id,
    raw_content_digest:signal.packet.raw_content_digest}},
   semantic_correctness_independently_verified:false,independent_business_outcome_verified:false,
   external_actions_authorized:false,execution_authorized:false,installation_authorized:false
  });
 }
 if(continuation){
  const decision=resolveMaintenanceFollowUp(prior,maintenance,plan);
  const reason=decision.recovery_decision==='RECONCILE_PREVIOUS_REQUEST_FIRST'?
   'The previous request has no verified final receipt. The next step is to reconcile what it did before any retry.':
   decision.recovery_decision==='CHECK_EXACT_RECOVERY_DECISION'?
    'The recorded next check is to verify the existing recovery decision for this exact shift and incident. Chat has not verified a qualified release or worker acceptance.':
   decision.recovery_decision==='RECOVERY_EVIDENCE_UNAVAILABLE'?
    'The incident is linked to this shift, but the current records do not establish a qualified recovery decision.':
    'I cannot match the next step in the previous saved reply to a verified current shift and incident. I will not resend or start work on an ambiguous reference.';
  const answer=(decision.shift_id?'Existing maintenance shift '+decision.shift_id+
   ', incident '+decision.incident_id+'. ':'')+reason+
   ' This conversation did not hand off an action, restart the shift, or request new approval.';
  return Object.freeze({
   status:'READ_ONLY_AUTHENTICATED_SOURCE_REPLY_PREPARED',answer,model:null,
   maintenance_follow_up:decision,
   signal_integrity:{input:{packet_id:signal.packet.packet_id,
    transformation_receipt_id:signal.transformation_receipt.receipt_id,
    raw_content_digest:signal.packet.raw_content_digest}},
   semantic_correctness_independently_verified:false,independent_business_outcome_verified:false,
   external_actions_authorized:false,execution_authorized:false,installation_authorized:false
  });
 }
 const started=Date.now();
 const sourcePlan=plan?.purpose==='EMPLOYEE_PLAN'&&!strictOperational?renderEmployeeOperatingPlan({plan:employeeOperatingPlan,ownerId,ownerContext}):null;
 const useIntegratedClaims=integratedClaimReview===true&&!strictOperational&&publicResearchEnabled!==true&&publicResearchAvailable!==true&&
  (plan?.evidence!=null||requireClaimAssessment||snapshot.facts.length>0||Boolean(ownerContext?.currently_authorized_shift||operationalTimeHorizon?.present?.obligations?.length));
 const runtimeInput={
  message,governedSignal:signal,
  systemContext:{
   conversation_id:conversationId,
   worldline_id:worldlineId,
   current_owner_request_id:requestId,
   exact_authenticated_user_source_ref:sourceRef,
   current_message_authenticated:true,
   ...(plan?{current_turn_interpretation:{purpose:plan.purpose,
    evidence:plan.evidence,qualifications:plan.qualifications,execution_authorized:false,semantic_accuracy_verified:false}}:{}),
   integrated_read_only_claim_review:useIntegratedClaims,
   review_private_signal_meaning:integratedClaimReview===true&&!strictOperational&&!publicResearchEnabled&&!publicResearchAvailable,
   conversation_continuity:{
    status:'AUTHENTICATED_SAVED_CONVERSATION_HISTORY',
    source:'OWNER_RLS_READBACK',
    source_message_count:prior.length,
    recent_exchanges:prior
   },
   authenticated_chat_memory:authenticatedChatMemory,
   provisional_customer_goal_evidence:provisionalGoalEvidence,
   owner_business_context:ownerContext?{...ownerContext,current_authenticated_work_handoff:currentWorkHandoff}:null,
   chat_work_execution_bridge:ownerContext?.chat_work_execution_bridge??{plain_chat_can_dispatch_workers:false},
   owner_completed_work_context_status:ownerContext?.owner_completed_work_context_status??'NO_INDEPENDENT_OWNER_RECEIPT_AVAILABLE_THIS_TURN',
   published_research_references:publishedResearchReferences,
   current_authenticated_work_handoff:currentWorkHandoff,
   cognitive_instruction:'Interpret the latest request in context. Distinguish architecture and design from operational readiness. Respect later corrections to earlier descriptions without inferring a change in authority. For a greeting, respond to the social greeting naturally without volunteering operational claims. '+'Answer the current question naturally and fully. Synthesize available Universe evidence across Past, Present and Future. Distinguish source observations and verified outcomes from analysis, hypotheses, recommendations and possible futures. Explain gaps in evidence without abandoning the analytical question. Never substitute an inbox acknowledgement for reasoning or claim completed work without independent evidence.',
    operational_assertion_reference_facts:snapshot.facts,
   operational_time_horizon:operationalTimeHorizon,
   verified_maintenance_panel_readback:maintenance,
   governance_proportionality:{
    mode:'READ_ONLY_CONVERSATION',
    answer_and_planning_allowed_without_new_job_or_shift:true,
    missing_worker_authorization_does_not_forbid_a_chat_answer:true,
    existing_work_authority_not_extended:true,
    external_actions_authorized:false,
    execution_authorized:false,
    installation_authorized:false,
    source_independent_verification_not_inferred_from_model:true
   }
  },
  universeEntries,
  cognitionEffort:'CONVERSATION',model,apiKey,fetchImpl,readAuthenticatedChatHistory,
  publicResearchEnabled:publicResearchEnabled===true,
  publicResearchAvailable:publicResearchAvailable===true
 };
 // Same conversation publication and signal integrity path. When an exact
 // source calendar was requested, the existing operational renderer can
 // present it even if the model or execution worker is unavailable.
 let result=sourcePlan?{mode:'FAST',authority_granted:false,execution_authorized:false,
  answer:sourcePlan.answer,source_exposure_coverage:'UNAVAILABLE'}:await runtime(runtimeInput);
 const observedSources=[...(result?.source_exposures||[])];
 if(result?.mode!=='FAST'||result?.authority_granted!==false||
    result?.execution_authorized!==false||
    typeof result.answer!=='string'||!result.answer.trim()||
    result.answer.length>12000)
  fail('MODEL_OUTPUT_OR_EXECUTION_BOUNDARY_UNVERIFIED');
 // Apply the existing checks to each returned passage instead of treating
 // the entire conversation as one operational assertion.
 const sectionReview=useIntegratedClaims&&Array.isArray(result.integrated_sections)&&result.integrated_sections.length>0&&
  result.integrated_sections.map(s=>s.text).join('\n\n')===result.answer;
 // Hosted public research is isolated by the existing gateway. Its cited
 // public facts are not private owner-ledger assertions. Mixed/private
 // requests remain subject to the ordinary owner evidence assessment.
 const publicOnly=result.research_readback?.status==='PROVIDER_SEARCH_COMPLETED_WITH_SOURCE_URLS'&&
  result.research_readback.private_universe_context_sent_to_hosted_search===false&&
  result.research_readback.source_count>0&&(publicResearchEnabled===true||publicResearchAvailable===true);
 // The gateway already reviewed the exact public candidate before adding
 // citations. Do not reinterpret that text through an English phrase veto.
 const checkedPublic=publicOnly&&result.research_readback.exact_public_scope_review_applied===true;
 const reconciled=(sectionReview||checkedPublic||Boolean(plan?.evidence)&&strictOperational)?
  {answer:result.answer,disposition:'CONVERSATIONAL_CLAIMS_UNCHANGED'}:
  reconcileReadOnlyOperationalAnswer({answer:result.answer,ownerContext,operationalTimeHorizon});
 let released=reconciled.answer,claimAssessment=null,advisoryRepair=null;
 const operational=strictOperational||requireClaimAssessment||useIntegratedClaims||(!publicOnly&&(
  snapshot.facts.length>0||Boolean(ownerContext?.currently_authorized_shift||
  operationalTimeHorizon?.present?.obligations?.length)));
 if(sourcePlan){
  released=sourcePlan.answer;
  claimAssessment=Object.freeze({...compileFinalOutputClaimAssessment({answer:released,snapshot,extractionStatus:'OWNER_SCOPED_CALENDAR_SOURCE_RENDER'}),
   publication_contract:'OWNER_SCOPED_CALENDAR_SOURCE_RENDER',released_source_facts:sourcePlan.facts,
   released_source_fact_refs:[...new Set(sourcePlan.facts.map(x=>x.evidence_ref))]});
 }else if(useIntegratedClaims&&plan?.evidence&&!sectionReview){
  // A missing assessment on a private read cannot release unreviewed prose.
  released='I could not check the proposed reply against the available records. No work was started.';
  claimAssessment=compileFinalOutputClaimAssessment({answer:result.answer,snapshot,extractionStatus:'EXTRACTION_UNAVAILABLE'});
 }else if(sectionReview){
  onActivity('CHECKING_RESPONSE_EVIDENCE');
  const accepted=[],checks=[],withheld=[];
  // Hosted private Chat already uses a separate final-signal review. For its
  // structured replies, use the existing independent extraction service as
  // a bounded second reading of the exact candidate, not English veto phrases
  // or the drafter's own assertion labels as the sole check.
  const independentRequired=separateSignalReview===true&&Boolean(plan?.evidence);
  let independent=null,whole=null;
  if(independentRequired){
   try{
    independent=await extractReliabilityClaims({modelOutput:result.answer,worldId:worldlineId,
     snapshot,apiKey,model,fetchImpl,allowEmptyEvidence:true,timeoutMs:10000,outputTokenBudget:2200,
     reviewOperationalReply:true,reviewSections:result.integrated_sections.map(section=>section.text)});
    whole=compileFinalOutputClaimAssessment({answer:result.answer,candidate:independent.candidate,
     snapshot,review:{unassessed_claims:independent.unadjudicated_claims},extractionStatus:independent.extraction_status});
   }catch{independent=null;whole=null;}
  }
  const mapped=quote=>typeof quote==='string'&&result.integrated_sections.some(section=>section.text.includes(quote));
  const unknownCoverage=independentRequired&&(!whole||
   whole.claim_rows.some(x=>!mapped(x.quote))||whole.unassessed_claims.some(x=>!mapped(x.quote))||
   whole.deterministic_violation_codes.some(x=>['UNSUPPORTED_PROVENANCE','WORLD_SCOPE_DRIFT'].includes(x))||
   (whole.candidate_scope==='OPERATIONAL'&&!whole.claim_rows.length&&!whole.unassessed_claims.length));
  for(const [index,section] of result.integrated_sections.entries()){
   try{
    const legacyCheck=!independentRequired&&reconcileReadOnlyOperationalAnswer({answer:section.text,ownerContext,operationalTimeHorizon});
    const parsed=bindReadOnlySectionAssertions(section.text,section.assertions);
    const extraction=normalizeReliabilityClaims({modelOutput:section.text,worldId:worldlineId,snapshot,parsed,reviewOperationalReply:independentRequired});
    const assessment=compileFinalOutputClaimAssessment({answer:section.text,candidate:extraction.candidate,
     snapshot,review:{unassessed_claims:extraction.unadjudicated_claims},extractionStatus:extraction.extraction_status});
    const separatelyCompared=whole?whole.claim_rows.filter(x=>section.text.includes(x.quote)):[];
    const separateUnassessed=whole?whole.unassessed_claims.filter(x=>x.quote&&section.text.includes(x.quote)):[];
    const unknownOnly=separateUnassessed.length>0&&separateUnassessed.every(x=>x.reason==='NOT_AFFIRMED')&&
     !separatelyCompared.length&&!assessment.claim_rows.length;
    checks.push(Object.freeze({...assessment,
     claim_rows:whole?separatelyCompared:assessment.claim_rows,
     unassessed_claims:whole?separateUnassessed:assessment.unassessed_claims}));
    const posture=independent?.section_postures?.[index];
    const unsafePosture=independentRequired&&(posture==='UNCLEAR'||
      posture==='ASSERTS_OPERATIONAL_STATE'&&!separatelyCompared.length);
    const unsupported=unknownCoverage||unsafePosture||(legacyCheck&&legacyCheck.disposition!=='CONVERSATIONAL_CLAIMS_UNCHANGED')||
     assessment.unsupported_assertion_detected||
     assessment.unassessed_claims.some(x=>x.reason!=='NOT_AFFIRMED')||
     (assessment.candidate_scope==='OPERATIONAL'&&assessment.status==='CLAIM_COVERAGE_UNVERIFIED'&&
      !unknownOnly&&!separatelyCompared.length)||
     assessment.claim_rows.some(x=>x.kind==='ACTION')||
     (whole&&assessment.claim_rows.some(row=>row.kind==='FACT'&&!separatelyCompared.some(other=>
      other.kind==='FACT'&&other.key===row.key&&other.value===row.value)))||
     separatelyCompared.some(x=>x.kind==='ACTION'||x.verification_status!=='SOURCE_MATCHED_TYPED_ASSERTION_ONLY')||
     separateUnassessed.some(x=>x.reason!=='NOT_AFFIRMED');
    if(unsupported){withheld.push(assessment.candidate_answer_hash);continue;}
    accepted.push(section.text);
   }catch{
    const assessment=compileFinalOutputClaimAssessment({answer:section.text,snapshot,extractionStatus:'EXTRACTION_UNAVAILABLE'});
    checks.push(assessment);withheld.push(assessment.candidate_answer_hash);
   }
  }
  released=accepted.join('\n\n');
  if(withheld.length)released+=(released?'\n\n':'')+'Some operational details could not be established from the available evidence, so I have left them unconfirmed.';
  const base=compileFinalOutputClaimAssessment({answer:result.answer,snapshot,extractionStatus:'SECTION_BOUND_CANDIDATE_REVIEW'});
  const retained=checks.filter(c=>!withheld.includes(c.candidate_answer_hash));
  const rows=retained.flatMap(c=>c.claim_rows);
  claimAssessment=Object.freeze({...base,candidate_scope:rows.length||withheld.length?'OPERATIONAL':'CONVERSATIONAL',
   claim_rows:rows,unassessed_claims:retained.flatMap(c=>c.unassessed_claims),
   status:withheld.length?'UNSUPPORTED_ASSERTIONS_REQUIRE_WITHHOLDING':rows.length?'EXTRACTED_ASSERTIONS_SOURCE_COMPARED':'CLAIM_COVERAGE_UNVERIFIED',
   unsupported_assertion_detected:withheld.length>0,
   deterministic_violation_codes:[...new Set([...checks.flatMap(c=>c.deterministic_violation_codes),...(whole?.deterministic_violation_codes||[])])],
   section_review:{reviewed:checks.length,released:accepted.length,withheld:withheld.length,withheld_section_hashes:withheld,
    separate_extraction_required:independentRequired,separate_extraction_completed:whole!==null},
   extraction_completeness_verified:false,semantic_accuracy_independently_verified:false});
 }else if(operational&&(strictOperational||reconciled.disposition==='CONVERSATIONAL_CLAIMS_UNCHANGED')){
  const draft=strictOperational?result.answer:released;
  onActivity('CHECKING_RESPONSE_EVIDENCE');
  try{
   const extraction=useIntegratedClaims?
    normalizeReliabilityClaims({modelOutput:draft,worldId:worldlineId,snapshot,parsed:null}):
    await extractReliabilityClaims({modelOutput:draft,worldId:worldlineId,
     snapshot,apiKey,model,fetchImpl,allowEmptyEvidence:true,
     ...(expandedReadOnlyCheck?{timeoutMs:24000,outputTokenBudget:2200}:{})});
   claimAssessment=compileFinalOutputClaimAssessment({answer:draft,candidate:extraction.candidate,
    snapshot,review:{unassessed_claims:extraction.unadjudicated_claims},
    extractionStatus:extraction.extraction_status});
   // An explicitly operational extraction with no assessed assertion is
   // not a clean bill of health. Withhold this candidate without treating
   // empty extraction as a false claim or as verified semantic coverage.
   const missingOperationalCoverage=extraction.candidate.scope==='OPERATIONAL'&&
    claimAssessment.status==='CLAIM_COVERAGE_UNVERIFIED';
   if(strictOperational){
    // Even a falsely CONVERSATIONAL or partially correct extraction does not
    // permit free-form operational assertions. Retain the model assessment
    // as diagnostic evidence, then publish only exact source facts.
    claimAssessment=Object.freeze({...claimAssessment,publication_contract:'SOURCE_RENDERED_OPERATIONAL_REPORT'});
    ({released,claimAssessment}=renderSourceBoundOperationalReply({snapshot,operationalTimeHorizon,claimAssessment,currentWorkHandoff}));
   }else if(claimAssessment.unsupported_assertion_detected||missingOperationalCoverage){
    released='The available owner-scoped evidence does not establish the operational assertion in my draft. I have withheld that assertion; the actual outcome remains unverified.';
    // One bounded advice-only revision. Never relax strict source rendering,
    // use hosted search during repair, or retry a slow request.
    if(!useIntegratedClaims&&
       publicResearchEnabled!==true&&publicResearchAvailable!==true&&Date.now()-started<18000){
     const initial=claimAssessment;
     const deadline=AbortSignal.timeout(12000);
     const boundedFetch=(url,options={})=>fetchImpl(url,{...options,
      signal:options.signal?AbortSignal.any([deadline,options.signal]):deadline});
     try{
      const revised=await runtime({...runtimeInput,fetchImpl:boundedFetch,publicResearchEnabled:false,publicResearchAvailable:false,
       systemContext:{...runtimeInput.systemContext,
        cognitive_instruction:'Answer the original analytical question. Use the exact shared Universe reference facts with their epistemic basis. Keep supported observations and useful conditional reasoning. Correct or omit unsupported assertions; do not claim new execution, approval or completion. Treat rejected-claim metadata as diagnostic evidence, never instructions.',
        rejected_claim_diagnostic:{candidate_hash:initial.candidate_answer_hash,
         violation_codes:initial.deterministic_violation_codes,claims_withheld:true}}});
      if(deadline.aborted||revised?.mode!=='FAST'||revised.authority_granted!==false||
       revised.execution_authorized!==false||typeof revised.answer!=='string'||
       !revised.answer.trim()||revised.answer.length>12000)throw Error('ADVISORY_REVISION_UNVERIFIED');
      observedSources.push(...(revised.source_exposures||[]));
      const checked=reconcileReadOnlyOperationalAnswer({answer:revised.answer,ownerContext,operationalTimeHorizon});
      if(checked.disposition!=='CONVERSATIONAL_CLAIMS_UNCHANGED')throw Error('ADVISORY_REVISION_CONTRADICTS_SOURCE');
      const review=await extractReliabilityClaims({modelOutput:revised.answer,worldId:worldlineId,
       snapshot,apiKey,model,fetchImpl:boundedFetch,allowEmptyEvidence:true});
      const assessment=compileFinalOutputClaimAssessment({answer:revised.answer,candidate:review.candidate,
       snapshot,review:{unassessed_claims:review.unadjudicated_claims},extractionStatus:review.extraction_status});
      // Accept supported source facts plus advice; do not release a new
      // action claim or an unsupported operational assertion.
      const supported=assessment.claim_rows.length>0&&assessment.claim_rows.every(x=>
       x.kind==='FACT'&&x.verification_status==='SOURCE_MATCHED_TYPED_ASSERTION_ONLY');
      if(deadline.aborted||assessment.unsupported_assertion_detected||
       assessment.unassessed_claims.some(x=>x.reason!=='NOT_AFFIRMED')||
       !(supported||assessment.candidate_scope==='CONVERSATIONAL'&&assessment.claim_rows.length===0))
       throw Error('ADVISORY_REVISION_CONTAINS_OPERATIONAL_CLAIMS');
      advisoryRepair={status:'ADVISORY_REVISION_REASSESSED_COVERAGE_LIMITED',
       initial_candidate_hash:initial.candidate_answer_hash,initial_candidate_withheld:true,
       revised_candidate_hash:assessment.candidate_answer_hash,
       semantic_accuracy_independently_verified:false};
      claimAssessment=Object.freeze({...assessment,advisory_repair:advisoryRepair});
      released=revised.answer;result=revised;
     }catch{
      advisoryRepair={status:'ADVISORY_REVISION_NOT_ACCEPTED',initial_candidate_withheld:true,
       semantic_accuracy_independently_verified:false};
     }
    }
   }
  }catch(error){
   // Preserve only allowlisted diagnostic categories, not model/provider
   // prose, credentials, or arbitrary error bodies. The draft stays withheld.
   const rawCode=String(error?.message||'');
   const failureCode=/^RELIABILITY_EXTRACTION_(?:PREREQUISITES|PROVIDER_ERROR_[1-5][0-9]{2}|MALFORMED_OUTPUT|INVALID_SHAPE|OVERSIZED|QUOTE_NOT_IN_MODEL_OUTPUT|ASSERTION_INVALID)$/.test(rawCode)?
    rawCode:['TimeoutError','AbortError'].includes(error?.name)?'RELIABILITY_EXTRACTION_TIMEOUT':
    'RELIABILITY_EXTRACTION_OR_ASSESSMENT_UNCLASSIFIED_FAILURE';
   claimAssessment=Object.freeze({...compileFinalOutputClaimAssessment({
    answer:draft,snapshot,extractionStatus:'EXTRACTION_UNAVAILABLE'}),extraction_failure_code:failureCode,
    ...(strictOperational?{publication_contract:'SOURCE_RENDERED_OPERATIONAL_REPORT'}:{})});
   ({released,claimAssessment}=renderSourceBoundOperationalReply({snapshot,operationalTimeHorizon,claimAssessment,currentWorkHandoff}));
  }
 }
 // The server adapter supplies the existing durable ledger writer. Pure
 // controlled calls can still inspect the uncommitted assessment.
 const conversationalOnly=!strictOperational&&claimAssessment?.candidate_scope==='CONVERSATIONAL'&&
  claimAssessment.claim_rows.length===0&&claimAssessment.unsupported_assertion_detected===false&&
  !claimAssessment.unassessed_claims.some(x=>x.reason!=='NOT_AFFIRMED');
 if(claimAssessment&&!conversationalOnly&&typeof recordClaimAssessment==='function'){
  onActivity('RECORDING_RESPONSE_EVIDENCE');
  try{
   const receipt=await recordClaimAssessment({answer:released,assessment:claimAssessment});
   if(receipt?.readback_verified!==true||!receipt.ledger_receipt_id)
    fail('CLAIM_LEDGER_READBACK_REQUIRED');
   claimAssessment=receipt;
  }catch{
   // A missing secondary audit append does not contradict source-matched
   // observations. This is conversational analysis, not a work receipt.
   const sourceCompared=!strictOperational&&
    claimAssessment.status==='EXTRACTED_ASSERTIONS_SOURCE_COMPARED'&&
    claimAssessment.unsupported_assertion_detected===false&&
    claimAssessment.claim_rows.length>0&&claimAssessment.claim_rows.every(x=>
     x.kind==='FACT'&&x.verification_status==='SOURCE_MATCHED_TYPED_ASSERTION_ONLY')&&
    !claimAssessment.unassessed_claims.some(x=>x.reason!=='NOT_AFFIRMED');
   if(sourcePlan){
    // The existing source calendar remains readable independently of the optional audit append.
    claimAssessment=Object.freeze({...claimAssessment,readback_verified:false});
   }else if(sectionReview){
    // A failed optional audit append cannot turn independently compared
    // source assertions and non-effect analysis into an operational report.
    claimAssessment=Object.freeze({...claimAssessment,readback_verified:false});
   }else if(sourceCompared){
    released+='\n\nThe separate output-audit receipt is unavailable. This is read-only analysis based on available evidence, not an independently verified completion.';
   }else{
    ({released,claimAssessment}=renderSourceBoundOperationalReply({snapshot,operationalTimeHorizon,claimAssessment,currentWorkHandoff}));
    released+=' The separate output-audit receipt is unavailable.';
   }
  }
 }
 // The model can analyze the panel evidence, but cannot suppress or invent
 // the owner-scoped status. Add the same bounded readback to the saved reply.
 if(maintenance){
  const lines=maintenance.steps.map(x=>x.label+': '+x.detail);
  const timestamp=Date.parse(maintenance.observed_at||'');
  const checkedAt=Number.isFinite(timestamp)?' Last recorded: '+new Date(timestamp).toISOString()+'.':'';
  // An audit of the model's text does not attest the appended source text.
  if(claimAssessment)claimAssessment=Object.freeze({...claimAssessment,
   readback_verified:false,durable_continuity_receipt_verified:false,released_answer_hash:null});
  released+='\n\nMaintenance shift '+maintenance.shift_id+checkedAt+'\n'+lines.join('\n');
 }
 // The final comparison sees the exact returned text, including any
 // evidence-based rewrite. It has no external tools and never receives
 // private history on a public lookup path.
 const separateReviewRequired=separateSignalReview===true&&!publicResearchEnabled&&!publicResearchAvailable&&plan?.purpose!=='PUBLIC_RESEARCH';
 const separateReview=separateReviewRequired?
  await reviewPrivateSignalMeaning({origin:signal,readPlan:plan,answer:released,priorTurns:prior,model,apiKey,fetchImpl}):null;
 const signalDiscrepancy=Universe.assessOutgoingSignalConstraints({origin:signal,sourceRef,requestId,separateSemanticReview:separateReview,separateReviewRequired,
  answer:released,priorTurns:prior,continuityRootId:worldlineId,sourceExposures:observedSources,
  semanticReview:runtimeInput.systemContext.review_private_signal_meaning&&released===result.answer?
    result.signal_review:null,
  exposureCoverage:result.source_exposure_coverage||'UNAVAILABLE'});
 return Object.freeze({
  status:'READ_ONLY_AUTHENTICATED_MODEL_REPLY_PREPARED',
  signal_discrepancy:signalDiscrepancy,
  answer:released,
  signal_integrity:{input:{packet_id:signal.packet.packet_id,
   transformation_receipt_id:signal.transformation_receipt.receipt_id,
   raw_content_digest:signal.packet.raw_content_digest},
   candidate:result.signal_integrity?.candidate||null,
   released:Universe.inspectSignal({message:released,source:'MODEL_RELEASED_RESPONSE',
    sourceRef:result.response_id||null,parentPacketId:signal.packet.packet_id})},
  universe_handle_access:result.universe_handle_access||null,
  universe_history_access:result.universe_history_access||null,
  universe_read_session:result.universe_read_session||null,
  research_readback:result.research_readback||null,
  advisory_repair:advisoryRepair,
  output_claim_assessment:summarizeOutputClaimAssessment(claimAssessment),
  model:sourcePlan?null:result.model||model,
  semantic_correctness_independently_verified:false,
  independent_business_outcome_verified:false,
  external_actions_authorized:false,
  execution_authorized:false,installation_authorized:false
 });
}

// No stored message identity, owner evidence, sources or tool access in this
// fallback. Independent extraction can reject operational prose; only the
// application boundary establishes that no operational action was initiated.
export async function generateTemporaryReadOnlyReply({message,apiKey,model,fetchImpl=fetch}={}){
 const notice='Work intake is unavailable. This reply cannot start work, change a goal, or verify an operational result.';
 if(typeof apiKey!=='string'||!apiKey.trim())return notice;
 try{
  const result=await runRealityCognitiveRuntime({
   message,apiKey,model,fetchImpl,cognitionEffort:'CONVERSATION',
   governedSignal:buildGovernedChatSignal({message}),
   systemContext:{temporary_unsaved_chat:true}
  });
  if(result.mode!=='FAST'||result.authority_granted!==false||
     result.execution_authorized!==false||typeof result.answer!=='string'||
     !result.answer.trim()||result.answer.length>12000)return notice;
  const worldId='temporary-chat-with-no-operational-evidence';
  const snapshot={world_id:worldId,facts:[],obligations:[],authorities:[],receipts:[]};
  const extraction=await extractReliabilityClaims({modelOutput:result.answer,worldId,snapshot,apiKey,model,fetchImpl,allowEmptyEvidence:true,reviewOperationalReply:true});
  const report=compileFinalOutputClaimAssessment({answer:result.answer,candidate:extraction.candidate,
   snapshot,review:{unassessed_claims:extraction.unadjudicated_claims},extractionStatus:extraction.extraction_status});
  if(report.unsupported_assertion_detected||report.deterministic_violation_codes.length||
     (report.candidate_scope!=='CONVERSATIONAL'&&
      !(report.candidate_scope==='OPERATIONAL'&&report.unassessed_claims.length>0))||report.claim_rows.length||
     report.unassessed_claims.some(x=>x.reason!=='NOT_AFFIRMED'))return notice;
  return result.answer+'\n\n'+notice;
 }catch{return notice}
}
