// Authenticated, readback-verified Reality Chat -> installed-capability router.
// Only the signed user message can be classified. Models NEVER grant authority.
import {validUuid} from './reality-private-chat-store-v0.1.js';
import {readOwnerGovernedBuild,queueOwnerGovernedBuild}
 from './reality-governed-build-chat-connection-v1.0.js';
import {shiftDatabase,shiftRpc,assertShiftReadback}
 from './reality-governed-shift-boundary-v1.js';
import {classifyChatWorkIntent} from './reality-chat-work-intent-v1.js';
import {readOwnerChatWorkHandoff} from './reality-private-chat-work-readback-v1.js';
import {continueRileyCorrectiveModelIntoIndependentCI}
 from './reality-riley-auto-corrective-ci-bridge-v1.js';
import {admitOwnerNewDevelopment,readOwnerNewDevelopment}
 from './reality-chat-new-development-adapter-v1.js';
import {generateNextSignedChatDevelopmentDraft}
 from './reality-chat-new-development-worker-v1.js';
import {continueChatNewDevelopmentCandidate}
 from './reality-chat-new-development-publisher-v1.js';

const workId=x=>/^work:[a-f0-9]{32}$/.test(String(x||''));
const SOURCE=/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i;
const fail=(code,status=409)=>{throw Object.assign(new Error(code),{status})};

// A precise saved owner command, never a model-only explanation or approval.
export function isExplicitSignedShiftContinuation(message){
 const t=String(message||'').trim();
 if(!t||t.length>6000||
    !/^(?:reality\s*[,.:]?\s*)?(?:please\s+)?(?:continue|resume|run|finish|execute)\s+.{0,140}(?:shift|existing|original)/i.test(t))
  return false;
 // A prohibition is not a request to install. Previously the word
 // "install" anywhere, including "DO NOT install", rejected the owner's
 // signed existing-shift command before it reached the governed worker.
 // Keep affirmative high-consequence instructions on their own authority
 // path. Only an explicitly NEGATED sentence can contain these words.
 // Splitting adversatives prevents "do not install BUT deploy" from being
 // mistaken for a safe continuation. The worker remains independently
 // fenced by its service-role owner warrant, including installation scope.
 const statements=t.split(/(?:[.!?]+(?=\s|$)|\n+|;\s*|\b(?:but|however|instead|then|also|afterward)\b)/i);
 return statements.every(part=>{
  const clause=part.trim();
  if(!/\b(?:install|deploy|production|approve)\b/i.test(clause))
   return true;
  if(!/^(?:do\s+not|don't|never)\b/i.test(clause))
   return false;
  // A conditional or later permission is not an unqualified prohibition.
  if(/\b(?:unless|except|as\s+soon\s+as|go\s+ahead\s+and|please\s+(?:install|deploy|approve))\b/i.test(clause))
   return false;
  return true;
 });
}

// These are INSTALLED server adapters, not model-suggested permissions.
// A new capability can register its adapter without adding job numbers or
// client-side branch/path rules. "Website edit" isn't registered yet.
export const CHAT_WORK_CAPABILITIES=Object.freeze([
 Object.freeze({id:'governed-employee-shift-proposal',
  description:'Prepare a reviewable proposal for a new employee shift, never create, schedule, start or authorize a shift. Existing shift continuation and status are distinct.',
  effect:'read-only shift proposal',authorizes_installation:false}),
 Object.freeze({id:'governed-original-discovery',
  description:'Queue discovery of an independently eligible existing original development job tied to the signed-in confirmed user goal. Does not install or settle.',
  effect:'owner-scoped investigation',authorizes_installation:false}),
 Object.freeze({id:'governed-original-engineering',
  description:'Build or repair source code for an explicitly referenced, already admitted and owner-authorized original software-engineering job. Reuse Reality\'s existing model-written corrective candidate and independently tested isolated GitHub CI. No new feature outside the original warrant, no installation.',
  effect:'isolated source candidate and independent CI',authorizes_installation:false}),
 Object.freeze({id:'governed-chat-new-development',
  description:'Create a genuinely new isolated Reality code development task from the currently saved explicit owner build instruction. No prior job or shift borrowed. Model code generation and independent verification are separate; production installation never authorized.',
  effect:'new isolated development admission only',authorizes_installation:false}),
 Object.freeze({id:'governed-existing-shift-continuation',
  description:'Investigate, resume or restore existing authorized operations using the SAME owner maintenance shift. Natural-language objectives that explicitly direct existing-shift work belong here, not unrelated new development. Records bounded intent only; no new shift, installation approval or completion.',
  effect:'signed existing-worker wake only',authorizes_installation:false}),
 Object.freeze({id:'owner-employee-shift-briefing',
  description:'Read actual employee shift authorization, current work and steps from the owner-scoped independent ledger. Read only.',
  effect:'read only',authorizes_installation:false}),
]);
function sourceTurn({session,conversationId,requestId,messages}={}){
 if(!validUuid(session?.user_id)||!validUuid(conversationId)||!validUuid(requestId)||
    !Array.isArray(messages))fail('CHAT_WORK_OWNER_SOURCE_UNVERIFIED',401);
 const verified=messages.filter(x=>x.request_id===requestId&&x.role==='user'&&
   SOURCE.test(x.source_ref||'')&&typeof x.text==='string'&&x.text.trim());
 if(verified.length!==1)fail('CHAT_WORK_SIGNED_USER_TURN_REQUIRED',403);
 return verified[0];
}
// Literal identity syntax is not language interpretation. Mask entire URLs
// so an anchor/query on another URL cannot become a local issue reference.
function workAnchors(text){
 const anchors=[];
 const plain=String(text||'').replace(/https?:\/\/[^\s<>"'`]+/giu,url=>{
  const clean=url.replace(/[),.;!]+$/u,'');
  if(/^https:\/\/github\.com\/[^/]+\/[^/]+\/(?:issues|pull)\//iu.test(clean))
   anchors.push(clean);
  return ' ';
 });
 for(const m of plain.matchAll(/(?<![\p{L}\p{N}_/#:@-])(?:work:[a-f0-9]{32}|#[1-9]\d*)(?![\p{L}\p{N}_/#:@-]|\.\d)/gu))
  anchors.push(m[0]);
 return [...new Set(anchors)];
}
function anchorsMatch(anchors,issue,original){
 const number='#'+issue.split('/').at(-1);
 return anchors.length>0&&anchors.every(a=>a===issue||a===original||a===number);
}
function priorWorkTurns(messages,current){
 // Only earlier immutable owner rows from this authenticated conversation.
 // Exclude model prose, later turns, and rows without verifiable ordering.
 const now=Date.parse(current.created_at||'');
 if(!Number.isFinite(now))return [];
 return messages.filter(m=>m.role==='user'&&m.request_id!==current.request_id&&
   validUuid(m.request_id)&&SOURCE.test(m.source_ref||'')&&
   typeof m.text==='string'&&m.text.length<=6000&&Date.parse(m.created_at||'')<now&&
   workAnchors(m.text).length)
  .slice(-8).map(({source_ref,text})=>({source_ref,text}));
}
async function readOwnerEmployeeShift({
 session,env=process.env,dbFactory=shiftDatabase,callRpc=shiftRpc
}={}){
 if(env.VERCEL_ENV!=='preview')throw Error('SHIFT_PREVIEW_SCOPE_UNAVAILABLE');
 const db=dbFactory(env);
 if(!db?.strictSecrets||db.url!==session.config?.url||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw Error('SHIFT_OWNER_PROJECT_MISMATCH');
 const read=assertShiftReadback(await callRpc(db,'reality_read_owner_employee_shifts_v1',
  {p_owner_id:session.user_id}));
 const shifts=Array.isArray(read.shifts)?read.shifts:[];
 const current=shifts.find(x=>['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK'].includes(x.status)&&
  !x.closed_at)||shifts[0]||null;
 return Object.freeze({
  status:current?'OWNER_SHIFT_INDEPENDENTLY_READ':'NO_SHIFT_FOUND',
  shift_id:current?.shift_id||null,
  shift_status:current?.status||null,
  authorized_at:current?.authorized_at||null,
  owner_bound:true,read_only:true,
  work_step_count:Array.isArray(current?.steps)?current.steps.length:null,
  independent_shift_completion_proven:false,
 });
}
export async function inspectSavedChatWork({
 session,conversationId,requestId,messages,
 readBuild=readOwnerGovernedBuild,
 readShift=readOwnerEmployeeShift,readWork=readOwnerChatWorkHandoff,
 readNew=readOwnerNewDevelopment,classify=classifyChatWorkIntent
}={}){
 const verified=sourceTurn({session,conversationId,requestId,messages});
 const priorTurns=priorWorkTurns(messages,verified);
 let intent;
 try{intent=await classify({message:verified.text,
   registeredCapabilities:CHAT_WORK_CAPABILITIES,priorTurns});
 }catch{
  return Object.freeze({status:'CHAT_WORK_INTENT_UNAVAILABLE',
   request_id:requestId,source_ref:verified.source_ref,
   action_eligible:false,execution_started:false,
   installation_authorized:false,production_changed:false});
 }
 const common={
  request_id:requestId,source_ref:verified.source_ref,
  intent_kind:intent.kind,objective:intent.objective||null,
  source_quote:intent.source_quote||null,
  capability_id:intent.capability_id||null,
  action_eligible:false,execution_started:false,
  installation_authorized:false,production_changed:false
 };
 if(intent.kind==='CONVERSATION'||intent.kind==='UNCERTAIN')
  return Object.freeze({...common,status:intent.status==='CONVERSATION_ONLY'?
   'CHAT_WORK_CONVERSATION_ONLY':'CHAT_WORK_INTENT_NEEDS_CLARIFICATION'});
 if(intent.capability_id==='governed-employee-shift-proposal'){
  const proposal=intent.shift_proposal;
  if(intent.kind!=='WORK_REQUEST'||intent.explicit_request!==true||
     typeof intent.source_quote!=='string'||!intent.source_quote.trim()||
     intent.source_quote.length>500||!verified.text.includes(intent.source_quote)||
     !Number.isSafeInteger(proposal?.duration_hours)||
     proposal.duration_hours<1||proposal.duration_hours>12||
     typeof proposal.all_employees!=='boolean')
   return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
    message:'The shift planner supports one shift in whole-hour lengths from 1 to 12 hours. Confirm the length and whether you want the current selection or all employees. Nothing was scheduled or started.'});
  return Object.freeze({...common,status:'CHAT_WORK_SHIFT_PROPOSAL_READY',
   shift_proposal:Object.freeze({duration_hours:proposal.duration_hours,all_employees:proposal.all_employees,
    completion_bound:true,execution_authorized:false,installation_authorized:false,production_changed:false}),
   execution_authorized:false,new_shift_started:false});
 }
 if(intent.capability_id==='governed-existing-shift-continuation'&&
    intent.kind==='WORK_REQUEST'&&intent.explicit_request===true&&
    intent.action_eligible===true&&typeof intent.source_quote==='string'&&
    intent.source_quote.length>0&&intent.source_quote.length<=500&&
    verified.text.includes(intent.source_quote)){
  // The classification is a routing candidate only. The existing database
  // dispatcher must independently bind the saved turn, active warrant and
  // exact maintenance receipts before recording any continuation intent.
  return Object.freeze({...common,status:'CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',
   explicit_request:true,action_eligible:true});
 }
 const developing=['governed-chat-new-development','governed-original-engineering']
  .includes(intent.capability_id);
 if(developing&&intent.action_eligible===true&&
    (intent.kind!=='WORK_REQUEST'||intent.explicit_request!==true||
     typeof intent.source_quote!=='string'||!intent.source_quote.trim()||
     intent.source_quote.length>500||!verified.text.includes(intent.source_quote)))
  return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION'});
 const reference=developing?workAnchors(verified.text):null;
 if(intent.capability_id==='governed-chat-new-development'&&intent.action_eligible===true&&
    (intent.work_target!=='NEW'||intent.prior_source_ref||reference.length))
  return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
   message:'Is this new work or a request about an existing job? No work was started.'});
 if(intent.capability_id==='governed-original-engineering'&&intent.action_eligible===true&&
    intent.work_target!=='EXISTING')
  return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
   message:'Which existing job do you mean? No work was started.'});
 if(intent.capability_id==='governed-chat-new-development'&&
    intent.kind==='WORK_REQUEST'&&intent.explicit_request===true&&
    intent.action_eligible===true){
  // Fresh signed Chat wording admits its OWN new source. No automatic
  // assignment of an unrelated prior repair or an existing shift warrant.
  let prior=null;
  try{prior=await readNew({session,conversationId})}catch{
   return Object.freeze({...common,status:'CHAT_WORK_NEW_DEVELOPMENT_READBACK_UNAVAILABLE'});
  }
  if(prior?.status!=='OWNER_CHAT_NEW_DEVELOPMENT_READBACK'||
     prior.owner_id!==session.user_id||
     prior.conversation_id!==conversationId||
     !Array.isArray(prior.items))
   return Object.freeze({...common,status:'CHAT_WORK_NEW_DEVELOPMENT_READBACK_UNAVAILABLE'});
  const matched=prior.items.filter(x=>
    x.request_id===requestId&&x.source_ref===verified.source_ref);
  if(matched.length>1)
   return Object.freeze({...common,status:'CHAT_WORK_NEW_DEVELOPMENT_DUPLICATE_SOURCE'});
  if(matched.length===1)return Object.freeze({...common,
   status:'CHAT_WORK_NEW_DEVELOPMENT_ALREADY_ADMITTED',
   original_work_id:matched[0].original_work_id,
   development_phase:matched[0].phase,
   development_evidence:matched[0].evidence||null});
  return Object.freeze({...common,
   status:'CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE',
   action_eligible:true,
   original_work_id:null,
   development_phase:'NOT_YET_ADMITTED',
   new_shift_started:false});
 }
 if(intent.capability_id==='governed-original-engineering'&&
    intent.kind==='WORK_REQUEST'&&intent.action_eligible===true){
  let read=null;
  try{read=await readWork({session,conversationId})}catch{}
  if(read?.status!=='OWNER_CHAT_WORK_INTAKE_READBACK'||
     read.owner_id!==session.user_id||read.conversation_id!==conversationId||
     read.installation_authorized!==false||
     read.production_changed!==false||
     !Array.isArray(read.items))
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_READBACK_UNAVAILABLE'});
  const entries=read.items.filter(x=>x.request_id===requestId&&
    x.source_ref===verified.source_ref);
  if(entries.length>1)
   return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
    message:'More than one work record matches. Which exact job should I use?'});
  if(!entries.length)
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_INTAKE_PENDING'});
  const item=entries[0];
  if(item.status!=='INVESTIGATED_SCOPED')
   return Object.freeze({...common,status:item.status==='PENDING'||item.status==='CLAIMED'?
    'CHAT_WORK_ENGINEERING_INVESTIGATION_PENDING':'CHAT_WORK_ENGINEERING_SOURCE_UNQUALIFIED',
    handoff_status:item.status});
  const selected=Array.isArray(item.selected_source_refs)?
   item.selected_source_refs:[];
  const chains=Array.isArray(item.work_chain)?item.work_chain:[];
  if(selected.length>1||chains.length>1)
   return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
    message:'More than one original matches. Which exact job should I use?'});
  if(selected.length!==1||chains.length!==1||
     chains[0].source_ref!==selected[0]||
     !/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/[1-9]\d*$/.test(selected[0])||
     !workId(chains[0].original_work_id)||
     chains[0].shift_id!==item.shift_id)
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_SOURCE_UNQUALIFIED'});
  // Match complete identifiers, never substring matches or English verbs.
  // The current scoped intake record is required even for a contextual
  // reference. A model can point to prior evidence, not create or move it.
  const prior=priorTurns.find(t=>t.source_ref===intent.prior_source_ref);
  const priorAnchors=prior?workAnchors(prior.text):[];
  const currentMatches=anchorsMatch(reference,selected[0],chains[0].original_work_id);
  // A contextual reference cannot pick from conflicting signed history.
  const priorMatches=anchorsMatch(priorAnchors,selected[0],chains[0].original_work_id)&&
   anchorsMatch(priorTurns.flatMap(t=>workAnchors(t.text)),selected[0],chains[0].original_work_id);
  // A number in the current turn may name a different original even without
  // a canonical anchor (for example, a plain issue number). Never fall back
  // to history in that case. A number alone is not proof of work identity.
  const contextualOnly=!/\p{Nd}/u.test(verified.text);
  const exactSource=reference.length?
   currentMatches&&(!intent.prior_source_ref||priorMatches):contextualOnly&&priorMatches;
  if(!exactSource)
   return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
    message:'Which exact existing job do you mean? The work reference could not be verified.'});
  const stage=chains[0].current_evidence_stage;
  if(stage==='ORIGINAL_SETTLEMENT_RECEIPT_PRESENT')
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_ALREADY_SETTLED',
    original_work_id:chains[0].original_work_id,stage});
  if(stage==='CORRECTIVE_CI_PASSED_AWAITING_EXACT_INSTALL_GATE')
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_TESTED_AWAITING_EXACT_APPROVAL',
    original_work_id:chains[0].original_work_id,stage,
    independent_run_url:chains[0].corrective_ci_url||null});
  if(!['CORRECTIVE_MODEL_DRAFT_AWAITING_INDEPENDENT_CI',
        'CORRECTIVE_CANDIDATE_STAGED_INDEPENDENT_CI_PENDING']
       .includes(stage))
   return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_PREPARING_DRAFT',
    original_work_id:chains[0].original_work_id,stage});
  return Object.freeze({...common,status:'CHAT_WORK_ENGINEERING_SCOPED_CI_READY',
    action_eligible:true,original_work_id:chains[0].original_work_id,
    shift_id:item.shift_id,source_ref:verified.source_ref,
    original_source_ref:selected[0],stage});
 }
 if(!intent.capability_id)
  return Object.freeze({...common,status:'CHAT_WORK_CAPABILITY_GAP',
   capability_gap:true,reviewed_not_executed:true});
 if(intent.capability_id==='owner-employee-shift-briefing'){
  try{
   const briefing=await readShift({session});
   return Object.freeze({...common,
    status:'CHAT_WORK_READ_ONLY_EVIDENCE_AVAILABLE',
    briefing,capability_gap:false,work_receipt_verified:false});
  }catch{
   return Object.freeze({...common,status:'CHAT_WORK_EXECUTOR_READBACK_UNAVAILABLE'});
  }
 }
 if(intent.capability_id!=='governed-original-discovery'||
    intent.kind!=='WORK_REQUEST'||intent.action_eligible!==true)
  return Object.freeze({...common,status:'CHAT_WORK_NOT_EXECUTABLE'});
 // Discovery finds an eligible original; it cannot substitute one when
 // the signed instruction names, or explicitly refers back to, a job.
 if(workAnchors(verified.text).length||intent.prior_source_ref)
  return Object.freeze({...common,status:'CHAT_WORK_INTENT_NEEDS_CLARIFICATION',
   message:'This request refers to an existing job. Which exact original should I use?'});
 let eligible=null;
 try{eligible=await readBuild({session})}catch{
  return Object.freeze({...common,status:'CHAT_WORK_EXECUTOR_READBACK_UNAVAILABLE'});
 }
 const sameConversation=eligible?.original_conversation_id===conversationId;
 if(sameConversation&&eligible?.queued===true&&workId(eligible.original_work_id))
  return Object.freeze({...common,status:'ORIGINAL_JOB_ALREADY_QUEUED',
   original_work_id:eligible.original_work_id});
 const ready=sameConversation&&eligible?.phase==='NOT_QUEUED'&&
  eligible.eligible_for_investigation===true&&workId(eligible.original_work_id);
 if(ready)return Object.freeze({...common,
  status:'EXISTING_ORIGINAL_DISCOVERY_ELIGIBLE',
  action_eligible:true,original_work_id:eligible.original_work_id});
 return Object.freeze({...common,status:'CHAT_WORK_NEEDS_A_VERIFIED_EXECUTION_ADAPTER',
  capability_gap:true});
}
export async function authorizeSavedChatExistingOriginal({
 session,conversationId,requestId,messages,
 inspect=inspectSavedChatWork,queue=queueOwnerGovernedBuild
}={}){
 const state=await inspect({session,conversationId,requestId,messages});
 if(state.status!=='EXISTING_ORIGINAL_DISCOVERY_ELIGIBLE'||
    state.action_eligible!==true||
    state.capability_id!=='governed-original-discovery')
  fail('CHAT_WORK_NO_VERIFIED_ELIGIBLE_ORIGINAL',409);
 const response=await queue({session,expectedOriginalWorkId:state.original_work_id});
 if(response?.original_work_id!==state.original_work_id||
    response?.installation_authorized!==false||
    response?.production_changed===true)
  fail('CHAT_WORK_EXECUTOR_OWNER_RECEIPT_UNVERIFIED',503);
 return Object.freeze({status:response.worker_dispatch_started===true?
   'CHAT_WORK_ORIGINAL_DISCOVERY_DISPATCHED':
   'CHAT_WORK_ORIGINAL_DISCOVERY_QUEUED_BLOCKED',
  original_work_id:state.original_work_id,request_id:requestId,
  source_ref:state.source_ref,
  capability_id:'governed-original-discovery',
  queue_id:response.queue_id||null,
  dispatch_requested:response.worker_dispatch_started===true,
  worker_execution_verified:false,execution_started:false,
  installation_authorized:false,production_changed:false});
}


// Explicit saved owner build instruction -> SAME already-governed original's
// pre-existing corrective CI broker. This endpoint never creates a job or
// shift, writes production, or installs a candidate. The broker performs its
// own independent service-role/current-source/one-shot provider checks.
export async function continueVerifiedChatEngineering({
 session,conversationId,requestId,messages,
 inspect=inspectSavedChatWork,
 dbFactory=shiftDatabase,callRpc=shiftRpc,
 continueCI=continueRileyCorrectiveModelIntoIndependentCI,
 env=process.env,fetchImpl=fetch
}={}){
 sourceTurn({session,conversationId,requestId,messages});
 const eligibility=await inspect({session,conversationId,requestId,messages});
 if(eligibility?.status!=='CHAT_WORK_ENGINEERING_SCOPED_CI_READY'||
    eligibility.action_eligible!==true||
    eligibility.capability_id!=='governed-original-engineering'||
    !workId(eligibility.original_work_id)||!validUuid(eligibility.shift_id)||
    eligibility.source_ref!==messages.find(x=>x.role==='user'&&
      x.request_id===requestId)?.source_ref)
  fail('CHAT_WORK_ENGINEERING_NO_VERIFIED_CURRENT_ORIGINAL',409);
 if(env.VERCEL_ENV!=='preview')fail('CHAT_WORK_ENGINEERING_PREVIEW_ONLY',403);
 const db=dbFactory(env);
 if(!db?.strictSecrets||db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    db.url!==session.config?.url)
  fail('CHAT_WORK_ENGINEERING_OWNER_PROJECT_MISMATCH',403);
 // Check the specific existing source against the current owner-warranted
 // graph BEFORE invoking a broker which is already independently fenced.
 const graph=await callRpc(db,'reality_read_current_shift_execution_graph_v1',
  {},{fetchImpl});
 const engineering=graph?.jobs?.filter(j=>
   j.original_kind==='REAL_ENGINEERING_REPAIR_ORIGINAL'&&
   !['SETTLED','ALREADY_SETTLED'].includes(j.phase))||[];
 const same=engineering.filter(j=>
   j.original_work_id===eligibility.original_work_id&&
   j.source_ref===eligibility.original_source_ref);
 if(graph?.status!=='OWNER_SHIFT_UNIFIED_EXECUTION_GRAPH_VERIFIED'||
    graph.owner_id!==session.user_id||
    graph.shift_id!==eligibility.shift_id||
    graph.installation_authorized!==false||
    graph.production_changed!==false||
    engineering.length!==1||same.length!==1)
  fail('CHAT_WORK_ENGINEERING_CURRENT_WARRANT_DRIFT',409);
 const result=await continueCI({db,env,fetchImpl});
 if(result?.installation_authorized!==false||
    result.original_job_completed!==false||
    result.production_changed!==false||
    result.new_shift_started!==false||
    result.original_work_id!=null&&result.original_work_id!==eligibility.original_work_id)
  fail('CHAT_WORK_ENGINEERING_PROVIDER_ORIGINAL_MISMATCH',503);
 const candidateStarted=result?.status==='CORRECTIVE_CANDIDATE_STAGED_AWAITING_INDEPENDENT_CI'||
   result?.status==='CORRECTIVE_CI_PASSED_EXACT_INSTALL_REVIEW_REQUIRED';
 return Object.freeze({
  status:candidateStarted?'CHAT_WORK_ENGINEERING_CI_DISPATCH_VERIFIED':
   'CHAT_WORK_ENGINEERING_CI_NOT_YET_VERIFIED',
  broker_status:result?.status||'UNVERIFIED',
  original_work_id:eligibility.original_work_id,
  shift_id:eligibility.shift_id,
  request_id:requestId,source_ref:eligibility.source_ref,
  candidate_started:result?.status==='CORRECTIVE_CANDIDATE_STAGED_AWAITING_INDEPENDENT_CI',
  independent_ci_verified:result?.independent_ci_verified===true,
  independent_run_url:result?.independent_run_url||null,
  execution_started:candidateStarted,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false
 });
}

// A signed, direct Chat request is sufficient for isolated build admission.
export async function authorizeSavedChatNewDevelopment({
 session,conversationId,requestId,messages,
 inspect=inspectSavedChatWork,admit=admitOwnerNewDevelopment
}={}){
 const source=sourceTurn({session,conversationId,requestId,messages});
 const review=await inspect({session,conversationId,requestId,messages});
 if(review?.status==='CHAT_WORK_NEW_DEVELOPMENT_ALREADY_ADMITTED'&&
    workId(review.original_work_id))
  return Object.freeze({...review,request_id:requestId,
   source_ref:source.source_ref,execution_started:false,
   installation_authorized:false,original_job_completed:false,
   production_changed:false,new_shift_started:false});
 if(review?.status!=='CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE'||
    review.action_eligible!==true||
    review.capability_id!=='governed-chat-new-development'||
    typeof review.source_quote!=='string'||
    typeof review.objective!=='string')
  fail('CHAT_WORK_NEW_DEVELOPMENT_NO_SIGNED_INSTRUCTION',409);
 const result=await admit({session,conversationId,requestId,messages,
  sourceQuote:review.source_quote,expectedObjective:review.objective});
 if(result?.status!=='CHAT_WORK_NEW_DEVELOPMENT_DURABLY_ADMITTED'||
    result.request_id!==requestId||
    result.source_ref!==source.source_ref||
    !workId(result.original_work_id)||
    result.installation_authorized!==false||
    result.production_changed!==false||result.new_shift_started!==false)
  fail('CHAT_WORK_NEW_DEVELOPMENT_ADMISSION_RECEIPT_UNVERIFIED',503);
 return result;
}


// A signed Chat turn routes through Reality's installed worker transport.
// It does not create a new executor or allow model-written authority.
export async function continueSignedExistingEmployeeShift({
 session,conversationId,requestId,messages,classifiedIntent=null,
 env=process.env,dbFactory=shiftDatabase,callRpc=shiftRpc
}={}){
 const source=sourceTurn({session,conversationId,requestId,messages});
 const semantic=classifiedIntent?.status==='CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE'&&
   classifiedIntent.intent_kind==='WORK_REQUEST'&&
   classifiedIntent.capability_id==='governed-existing-shift-continuation'&&
   classifiedIntent.explicit_request===true&&classifiedIntent.action_eligible===true&&
   classifiedIntent.request_id===requestId&&classifiedIntent.source_ref===source.source_ref&&
   classifiedIntent.installation_authorized===false&&classifiedIntent.production_changed===false&&
   typeof classifiedIntent.source_quote==='string'&&classifiedIntent.source_quote.trim()!==''&&
   classifiedIntent.source_quote.length<=500&&source.text.includes(classifiedIntent.source_quote);
 if(!semantic)
  fail('CHAT_WORK_EXISTING_SHIFT_EXPLICIT_CONTINUATION_REQUIRED',409);
 if(env.VERCEL_ENV!=='preview')
  fail('CHAT_WORK_EXISTING_SHIFT_PREVIEW_ONLY',403);
 const db=dbFactory(env);
 if(!db?.strictSecrets||db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    db.url!==session.config?.url)
  fail('CHAT_WORK_EXISTING_SHIFT_OWNER_DATABASE_REQUIRED',403);
 const result=await callRpc(db,'reality_dispatch_existing_chat_maintenance_shift_v1',{
  p_owner_id:session.user_id,p_conversation_id:conversationId,
  p_request_id:requestId,
  p_intent:{
   kind:'WORK_REQUEST',capability_id:'governed-existing-shift-continuation',
   explicit_request:true,source_quote:classifiedIntent.source_quote,
   source_ref:source.source_ref,request_id:requestId
  }
 });
 // A durable intent is not a wake or worker execution receipt.
 if(result?.status==='CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'){
  if(result.owner_id!==session.user_id||result.request_id!==requestId||
     result.source_ref!==source.source_ref||!validUuid(result.shift_id)||
     result.intent_recorded!==true||result.wake_enqueued!==false||
     result.worker_execution_verified!==false||result.execution_authorized!==false||
     result.installation_authorized!==false||result.production_changed!==false||
     result.original_job_completed!==false||result.new_shift_started!==false)
   fail('CHAT_WORK_EXISTING_SHIFT_INTENT_RECEIPT_UNVERIFIED',503);
  return Object.freeze({status:result.status,
   capability_id:'governed-existing-shift-continuation',
   request_id:requestId,source_ref:source.source_ref,shift_id:result.shift_id,
   intent_recorded:true,wake_enqueued:false,worker_execution_verified:false,
   execution_started:false,execution_authorized:false,installation_authorized:false,
   original_job_completed:false,production_changed:false,new_shift_started:false});
 }
 const statuses=new Set(['CHAT_EXISTING_SHIFT_WAKE_ENQUEUED',
  'CHAT_EXISTING_SHIFT_WAKE_ALREADY_QUEUED']);
 if(statuses.has(result?.status)){
  if(result.owner_id!==session.user_id||result.request_id!==requestId||
     result.source_ref!==source.source_ref||!validUuid(result.shift_id)||
     !Number.isSafeInteger(result.network_request_id)||
     result.network_request_id<1||
     result.installation_authorized!==false||
     result.production_changed!==false||
     result.original_job_completed!==false||
     result.new_shift_started!==false||
     result.worker_execution_verified!==false)
   fail('CHAT_WORK_EXISTING_SHIFT_WAKE_RECEIPT_UNVERIFIED',503);
  return Object.freeze({
   status:result.status,capability_id:'governed-existing-shift-continuation',
   request_id:requestId,source_ref:source.source_ref,
   shift_id:result.shift_id,network_request_id:result.network_request_id,
   wake_enqueued:true,worker_execution_verified:false,
   execution_started:false,installation_authorized:false,
   original_job_completed:false,production_changed:false,new_shift_started:false
  });
 }
 if(typeof result?.status==='string'&&
    /^CHAT_EXISTING_SHIFT_[A-Z0-9_]{6,120}$/.test(result.status)&&
    result.installation_authorized===false&&
    result.original_job_completed===false&&
    result.production_changed===false&&result.new_shift_started===false)
  return Object.freeze({
   status:result.status,capability_id:'governed-existing-shift-continuation',
   request_id:requestId,source_ref:source.source_ref,
   wake_enqueued:false,worker_execution_verified:false,
   execution_started:false,installation_authorized:false,
   original_job_completed:false,production_changed:false,new_shift_started:false
  });
 fail('CHAT_WORK_EXISTING_SHIFT_PROVIDER_RECEIPT_UNVERIFIED',503);
}

// One signed Chat instruction -> exactly one installed governed work adapter.
// The model chooses only among registered capabilities; it cannot mint a
// warrant. Reuse the SAME inspection in the chosen adapter, instead of
// classifying a source twice and drifting between inspection and admission.
// This action never grants installation or starts another employee shift.
// Recovery of a previously saved instruction is constrained to the existing
// shift adapter. Unlike the general router it cannot admit a development job,
// dispatch engineering, or select a different original. No replay after an
// already recorded intent, even if subsequent worker evidence is unavailable.
export async function recoverSignedExistingShiftIntent({
 session,conversationId,requestId,messages,
 readStatus=readSignedExistingShiftWakeStatus,readHandoff=readOwnerChatWorkHandoff,
 classify=classifyChatWorkIntent,continueExistingShift=continueSignedExistingEmployeeShift
}={}){
 const signed=sourceTurn({session,conversationId,requestId,messages});
 const args={session,conversationId,requestId,messages};
 const previous=await readStatus(args);
 if(previous?.request_id!==requestId||previous?.source_ref!==signed.source_ref||
    previous?.installation_authorized!==false||previous?.production_changed!==false)
  fail('CHAT_WORK_RECOVERY_SOURCE_UNVERIFIED',503);
 if(['CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED',
     'CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED'].includes(previous.status))
  return previous;
 if(previous.status!=='CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT')
  fail('CHAT_WORK_RECOVERY_READBACK_UNVERIFIED',503);
 const inbox=await readHandoff({session,conversationId});
 const matching=inbox?.items?.filter(x=>x.request_id===requestId&&x.source_ref===signed.source_ref)||[];
 if(inbox?.status!=='OWNER_CHAT_WORK_INTAKE_READBACK'||
    inbox.owner_id!==session.user_id||inbox.conversation_id!==conversationId||
    matching.length!==1||matching[0].status!=='PENDING'||matching[0].development||
    matching[0].execution_authorized_by_chat!==false||
    matching[0].installation_authorized!==false||matching[0].production_changed!==false)
  fail('CHAT_WORK_RECOVERY_PENDING_SOURCE_REQUIRED',409);
 const capability=CHAT_WORK_CAPABILITIES.filter(x=>x.id==='governed-existing-shift-continuation');
 const candidate=await classify({message:signed.text,registeredCapabilities:capability});
 if(candidate?.kind!=='WORK_REQUEST'||candidate.capability_id!==capability[0].id||
    candidate.explicit_request!==true||candidate.action_eligible!==true||
    typeof candidate.source_quote!=='string'||!candidate.source_quote.trim()||
    candidate.source_quote.length>500||!signed.text.includes(candidate.source_quote))
  return Object.freeze({status:'CHAT_EXISTING_SHIFT_RECOVERY_INTENT_NOT_QUALIFIED',
   request_id:requestId,source_ref:signed.source_ref,
   capability_id:capability[0].id,execution_started:false,execution_authorized:false,
   installation_authorized:false,production_changed:false,new_shift_started:false,original_job_completed:false});
 return await continueExistingShift({...args,classifiedIntent:{
  status:'CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE',
  intent_kind:candidate.kind,capability_id:candidate.capability_id,explicit_request:true,
  action_eligible:true,request_id:requestId,source_ref:signed.source_ref,
  source_quote:candidate.source_quote,installation_authorized:false,production_changed:false
 }});
}

export async function processSignedSavedChatWork({
 session,conversationId,requestId,messages,
 inspect=inspectSavedChatWork,
 admitNew=authorizeSavedChatNewDevelopment,
 readNew=readOwnerNewDevelopment,
 queueOriginal=authorizeSavedChatExistingOriginal,
 continueEngineering=continueVerifiedChatEngineering,
 continueExistingShift=continueSignedExistingEmployeeShift
}={}){
 const signed=sourceTurn({session,conversationId,requestId,messages});
 const args={session,conversationId,requestId,messages};
 // Existing shift work is NEVER routed into unrelated new development.
 // A service-only signed-warrant readback is required before dispatch.
 // Never short-circuit interpretation because a saved message starts with
 // a familiar verb. The legacy exact-command check may only veto rerouting.
 const eligible=await inspect(args);
 if(!eligible||typeof eligible.status!=='string')
  fail('CHAT_WORK_PROCESS_INSPECTION_UNVERIFIED',503);
 if(eligible.source_ref!==signed.source_ref||
    eligible.request_id!==requestId||
    eligible.installation_authorized!==false||
    eligible.production_changed!==false)
  fail('CHAT_WORK_PROCESS_SOURCE_OR_AUTHORITY_MISMATCH',503);
 const inspection=async()=>eligible;
 if(isExplicitSignedShiftContinuation(signed.text)&&eligible.action_eligible===true&&
    eligible.capability_id!=='governed-existing-shift-continuation')
  fail('CHAT_WORK_EXISTING_SHIFT_TARGET_CONFLICT',409);
 if(eligible.status==='CHAT_WORK_EXISTING_SHIFT_INTENT_CANDIDATE'&&
    eligible.capability_id==='governed-existing-shift-continuation'&&
    eligible.action_eligible===true&&eligible.explicit_request===true&&
    eligible.intent_kind==='WORK_REQUEST'&&typeof eligible.source_quote==='string'&&
    eligible.source_quote.trim()&&eligible.source_quote.length<=500&&signed.text.includes(eligible.source_quote))
  return await continueExistingShift({...args,classifiedIntent:eligible});
 if(eligible.status==='CHAT_WORK_NEW_DEVELOPMENT_ELIGIBLE'&&
    eligible.capability_id==='governed-chat-new-development'&&
    eligible.action_eligible===true){
  const admitted=await admitNew({...args,inspect:inspection});
  if(admitted?.status!=='CHAT_WORK_NEW_DEVELOPMENT_DURABLY_ADMITTED'||
     !workId(admitted.original_work_id)||
     admitted.request_id!==requestId||
     admitted.source_ref!==signed.source_ref||
     admitted.installation_authorized!==false||
     admitted.production_changed!==false||
     admitted.new_shift_started!==false)
   fail('CHAT_WORK_PROCESS_ADMISSION_RECEIPT_UNVERIFIED',503);
  // Independent owner-scoped service readback. A failed read MUST NOT
  // cause a second admission attempt or erase the committed source identity.
  let read=null;
  try{read=await readNew({session,conversationId})}catch{}
  const matches=read?.status==='OWNER_CHAT_NEW_DEVELOPMENT_READBACK'&&
    read.owner_id===session.user_id&&
    read.conversation_id===conversationId&&
    read.installation_authorized===false&&
    read.production_changed===false&&
    Array.isArray(read.items)?
   read.items.filter(x=>x.request_id===requestId&&
    x.source_ref===signed.source_ref&&
    x.original_work_id===admitted.original_work_id&&
    x.installation_authorized===false&&
    x.production_changed===false):[];
  return Object.freeze({
   status:matches.length===1?
    'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_AND_READ_BACK':
    'CHAT_WORK_NEW_DEVELOPMENT_ADMITTED_READBACK_PENDING',
   capability_id:'governed-chat-new-development',
   request_id:requestId,source_ref:signed.source_ref,
   original_work_id:admitted.original_work_id,
   development_phase:matches.length===1?matches[0].phase:
    admitted.development_phase,
   admission_receipt_verified:true,independent_readback_verified:matches.length===1,
   work_execution_verified:false,execution_started:false,
   installation_authorized:false,original_job_completed:false,
   production_changed:false,new_shift_started:false
  });
 }
 if(eligible.status==='CHAT_WORK_ENGINEERING_SCOPED_CI_READY'&&
    eligible.capability_id==='governed-original-engineering'&&
    eligible.action_eligible===true)
  return await continueEngineering({...args,inspect:inspection});
 if(eligible.status==='EXISTING_ORIGINAL_DISCOVERY_ELIGIBLE'&&
    eligible.capability_id==='governed-original-discovery'&&
    eligible.action_eligible===true)
  return await queueOriginal({...args,inspect:inspection});
 // Existing work, conversational questions and missing capabilities cause
 // no writes. Never infer authority from a model explanation.
 return Object.freeze({...eligible,request_id:requestId,
  source_ref:signed.source_ref,
  execution_started:false,installation_authorized:false,
  production_changed:false,new_shift_started:false});
}


// Advance the SAME saved, authenticated new-development job without depending
// on the unrelated legacy shift worker's cron host or secret. The model cannot
// claim its own authority: the persisted owner/source/readback and the exact
// preview release are independently re-verified before any service write.
// At most one transition per call: queue -> draft -> isolated candidate -> CI.
export async function advanceSignedChatDevelopment({
 session,conversationId,requestId,messages,
 env=process.env,readNew=readOwnerNewDevelopment,
 dbFactory=shiftDatabase,callRpc=shiftRpc,
 generate=generateNextSignedChatDevelopmentDraft,
 publish=continueChatNewDevelopmentCandidate,fetchImpl=fetch
}={}){
 const signed=sourceTurn({session,conversationId,requestId,messages});
 if(env.VERCEL_ENV!=='preview')
  fail('CHAT_WORK_NEW_DEVELOPMENT_PREVIEW_ONLY',403);
 const existing=await readNew({session,conversationId,env,fetchImpl});
 if(existing?.status!=='OWNER_CHAT_NEW_DEVELOPMENT_READBACK'||
    existing.owner_id!==session.user_id||
    existing.conversation_id!==conversationId||
    existing.installation_authorized!==false||
    existing.production_changed!==false||
    !Array.isArray(existing.items))
  fail('CHAT_WORK_NEW_DEVELOPMENT_OWNER_READBACK_REQUIRED',503);
 const matches=existing.items.filter(x=>x.request_id===requestId&&
  x.source_ref===signed.source_ref&&workId(x.original_work_id)&&
  x.installation_authorized===false&&x.production_changed===false);
 if(matches.length!==1)
  fail('CHAT_WORK_NEW_DEVELOPMENT_EXACT_ADMISSION_REQUIRED',409);
 const item=matches[0],db=dbFactory(env);
 if(!db?.strictSecrets||db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    db.url!==session.config?.url)
  fail('CHAT_WORK_NEW_DEVELOPMENT_OWNER_DATABASE_REQUIRED',403);
 const base=Object.freeze({request_id:requestId,source_ref:signed.source_ref,
  original_work_id:item.original_work_id,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false});
 if(item.phase==='QUEUED'){
  const result=await generate({db,env,fetchImpl,callRpc,
   ownerScope:{owner_id:session.user_id,conversation_id:conversationId,
    request_id:requestId}});
  if(result?.original_work_id!=null&&
     result.original_work_id!==item.original_work_id)
   fail('CHAT_WORK_NEW_DEVELOPMENT_DRAFT_IDENTITY_MISMATCH',503);
  if(result?.installation_authorized!==false||
     result.production_changed!==false||
     result.original_job_completed!==false||
     result.new_shift_started!==false)
   fail('CHAT_WORK_NEW_DEVELOPMENT_DRAFT_AUTHORITY_MISMATCH',503);
  return Object.freeze({...base,
   status:result.status==='CHAT_NEW_DEVELOPMENT_CODE_DRAFT_GENERATED'?
    'CHAT_WORK_NEW_DEVELOPMENT_DRAFT_GENERATED':
    'CHAT_WORK_NEW_DEVELOPMENT_DRAFT_BLOCKED',
   development_phase:result.status==='CHAT_NEW_DEVELOPMENT_CODE_DRAFT_GENERATED'?
    'DRAFT_GENERATED':item.phase,
   worker_status:result.status,
   model_generated:result.model_generated===true,
   ...(result.source_path?{source_path:result.source_path}:{})});
 }
 if(['DRAFT_GENERATED','PUBLISH_FENCED','CANDIDATE_STAGED'].includes(item.phase)){
  // The existing broker is a global service worker. Never invoke it from an
  // owner click when it has selected another owner's candidate.
  const selected=await callRpc(db,
   'reality_read_next_chat_new_development_candidate_v2',{},
   {fetchImpl});
  if(selected?.status!=='EXACT_SIGNED_CHAT_NEW_DEVELOPMENT_CANDIDATE'||
     selected.owner_id!==session.user_id||
     selected.conversation_id!==conversationId||
     selected.request_id!==requestId||
     selected.source_sha256==null||
     selected.original_work_id!==item.original_work_id||
     selected.release_sha!==env.VERCEL_GIT_COMMIT_SHA||
     selected.installation_authorized!==false||
     selected.production_changed!==false)
   return Object.freeze({...base,
    status:'CHAT_WORK_NEW_DEVELOPMENT_CANDIDATE_NOT_CURRENT',
    development_phase:item.phase,
    worker_status:'EXACT_CANDIDATE_NOT_FIRST_IN_GOVERNED_QUEUE',
    model_generated:item.model_generated===true});
  const result=await publish({db,env,fetchImpl});
  if(result?.original_work_id!=null&&
     result.original_work_id!==item.original_work_id)
   fail('CHAT_WORK_NEW_DEVELOPMENT_BROKER_IDENTITY_MISMATCH',503);
  if(result?.installation_authorized!==false||
     result.production_changed!==false||
     result.original_job_completed!==false||
     result.new_shift_started!==false)
   fail('CHAT_WORK_NEW_DEVELOPMENT_BROKER_AUTHORITY_MISMATCH',503);
  const ci=result.status==='CHAT_DEVELOPMENT_INDEPENDENT_SOURCE_SYNTAX_CI_VERIFIED';
  const staged=result.status==='NEW_CHAT_DEVELOPMENT_PROVIDER_CANDIDATE_STAGED';
  return Object.freeze({...base,
   status:ci?'CHAT_WORK_NEW_DEVELOPMENT_CI_VERIFIED':
    staged?'CHAT_WORK_NEW_DEVELOPMENT_CANDIDATE_STAGED':
    'CHAT_WORK_NEW_DEVELOPMENT_CANDIDATE_BLOCKED',
   worker_status:result.status,
   development_phase:ci?'CI_VERIFIED':
    staged?'CANDIDATE_STAGED':item.phase,
   model_generated:item.model_generated===true,
   independent_ci_verified:ci,
   ...(result.pr_url?{pr_url:result.pr_url}:{}),
   ...(result.artifact_commit_sha?{artifact_commit_sha:result.artifact_commit_sha}:{}),
   ...(result.ci_run_id?{ci_run_id:result.ci_run_id}:{})});
 }
 return Object.freeze({...base,
  status:'CHAT_WORK_NEW_DEVELOPMENT_TERMINAL_OR_BLOCKED',
  worker_status:item.phase,development_phase:item.phase,
  model_generated:item.model_generated===true,
  independent_ci_verified:item.independent_ci_verified===true});
}


// Owner-scoped, READ-ONLY reconstruction of an exact signed Chat
// development request. This permits persisted status on reload without
// reclassifying, starting a worker, approving or claiming completion.
// Recovery-safe readback of the exact signed employee-shift wake. It never
// replays an HTTP wake, asks for approval, or translates a model's prose
// into executable authority. Chat can rehydrate this after conversation reload.
export async function readSignedExistingShiftWakeStatus({
 session,conversationId,requestId,messages,
 env=process.env,dbFactory=shiftDatabase,callRpc=shiftRpc
}={}){
 const signed=sourceTurn({session,conversationId,requestId,messages});
 // Readback is not intent classification or permission. The saved owner
 // source and exact independently persisted intent receipt determine status.
 if(env.VERCEL_ENV!=='preview')
  fail('CHAT_WORK_EXISTING_SHIFT_PREVIEW_ONLY',403);
 const db=dbFactory(env);
 if(!db?.strictSecrets||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF||
    db.url!==session.config?.url)
  fail('CHAT_WORK_EXISTING_SHIFT_OWNER_DATABASE_REQUIRED',403);
 const result=await callRpc(db,'reality_read_existing_chat_maintenance_wake_v1',{
  p_owner_id:session.user_id,p_conversation_id:conversationId,
  p_request_id:requestId
 });
 if(result?.status==='CHAT_EXISTING_SHIFT_NO_WAKE_RECEIPT'&&
    result.installation_authorized===false&&
    result.original_job_completed===false&&
    result.production_changed===false&&result.new_shift_started===false)
  return Object.freeze({...result,request_id:requestId,
   source_ref:signed.source_ref,wake_enqueued:false,
   worker_execution_verified:false});
 if(result?.status==='CHAT_EXISTING_SHIFT_CONTINUATION_INTENT_RECORDED'){
  if(result.owner_id!==session.user_id||result.conversation_id!==conversationId||
     result.request_id!==requestId||result.source_ref!==signed.source_ref||
     !validUuid(result.shift_id)||result.intent_recorded!==true||result.wake_enqueued!==false||
     result.worker_execution_verified!==false||result.execution_authorized!==false||
     result.installation_authorized!==false||result.original_job_completed!==false||
     result.production_changed!==false||result.new_shift_started!==false)
   fail('CHAT_WORK_EXISTING_SHIFT_READBACK_UNVERIFIED',503);
  return Object.freeze({...result,capability_id:'governed-existing-shift-continuation',
    worker_execution_verified:false,execution_started:false});
 }
 if(result?.status!=='CHAT_EXISTING_SHIFT_WAKE_RECEIPT_VERIFIED'||
    result.owner_id!==session.user_id||
    result.conversation_id!==conversationId||
    result.request_id!==requestId||
    result.source_ref!==signed.source_ref||
    !validUuid(result.shift_id)||
    !Number.isSafeInteger(result.network_request_id)||
    result.network_request_id<1||
    result.wake_enqueued!==true||
    result.worker_execution_verified_for_this_request!==false||
    result.installation_authorized!==false||
    result.original_job_completed!==false||
    result.production_changed!==false||
    result.new_shift_started!==false)
  fail('CHAT_WORK_EXISTING_SHIFT_READBACK_UNVERIFIED',503);
 return Object.freeze({...result,
  capability_id:'governed-existing-shift-continuation',
  worker_execution_verified:false,
  execution_started:false});
}

export async function readSignedChatDevelopmentStatus({
 session,conversationId,requestId,messages,
 readNew=readOwnerNewDevelopment
}={}){
 const signed=sourceTurn({session,conversationId,requestId,messages});
 const r=await readNew({session,conversationId});
 if(r?.status!=='OWNER_CHAT_NEW_DEVELOPMENT_READBACK'||
   r.owner_id!==session.user_id||
   r.conversation_id!==conversationId||
   r.installation_authorized!==false||
   r.original_job_completed!==false||
   r.production_changed!==false||
   r.new_shift_started!==false||
   !Array.isArray(r.items))
  fail('CHAT_WORK_DEVELOPMENT_STATUS_OWNER_READBACK_UNVERIFIED',503);
 const matches=r.items.filter(x=>x.request_id===requestId&&
  x.source_ref===signed.source_ref&&
  x.installation_authorized===false&&
  x.original_job_completed===false&&
  x.production_changed===false&&
  x.new_shift_started===false);
 if(matches.length>1)
  fail('CHAT_WORK_DEVELOPMENT_STATUS_DUPLICATE_SOURCE',503);
 const item=matches[0];
 const base={request_id:requestId,source_ref:signed.source_ref,
  installation_authorized:false,original_job_completed:false,
  production_changed:false,new_shift_started:false};
 if(!item)return Object.freeze({...base,
  status:'CHAT_WORK_NEW_DEVELOPMENT_NOT_ADMITTED',
  development_phase:'NOT_ADMITTED',independent_readback_verified:true,
  model_generated:false,independent_ci_verified:false});
 if(!workId(item.original_work_id))
  fail('CHAT_WORK_DEVELOPMENT_STATUS_WORK_ID_UNVERIFIED',503);
 const evidence=item.evidence&&typeof item.evidence==='object'?
  item.evidence:{};
 const prUrl=typeof evidence.pr_url==='string'&&
  /^https:\/\/github\.com\/maloney2323\/Reality\/pull\/[1-9]\d*$/.test(evidence.pr_url)?
   evidence.pr_url:null;
 const commit=typeof evidence.artifact_commit_sha==='string'&&
  /^[a-f0-9]{40}$/.test(evidence.artifact_commit_sha)?
   evidence.artifact_commit_sha:null;
 const run=Number.isSafeInteger(evidence.ci_run_id)&&
  evidence.ci_run_id>10000?evidence.ci_run_id:null;
 return Object.freeze({...base,
  status:'CHAT_WORK_NEW_DEVELOPMENT_STATUS_READBACK',
  original_work_id:item.original_work_id,
  development_phase:item.phase,
  model_generated:item.model_generated===true,
  independent_ci_verified:item.independent_ci_verified===true,
  independent_readback_verified:true,
  ...(typeof item.objective==='string'&&item.objective.length<=450?
    {objective:item.objective}:{}),
  ...(typeof evidence.target_path==='string'&&
     /^src\/[a-z0-9][a-z0-9._/-]{3,160}\.[cm]?js$/i.test(evidence.target_path)&&
     !evidence.target_path.includes('..')?
    {target_path:evidence.target_path}:{}),
  ...(prUrl?{pr_url:prUrl}:{}),
  ...(commit?{artifact_commit_sha:commit}:{}),
  ...(run?{ci_run_id:run}:{})
 });
}
