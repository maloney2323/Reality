import {isSavedInquiryDecisionBasis} from './reality-universe-cognition-v0.1.js';
// Reality Chat -> existing Universe cognitive read model.
// This adapter is NOT a memory store, independent truth ledger or new engine.
// Durable Continuity is reconstructed from the existing owner-bound Spine;
// current authenticated provider observations are only a present-time window.
// The pluggable LLM receives the SAME Universe projection as Reality does.
import {
 createUniverseSnapshot,materializeCognitiveState,
 deriveCognitiveConsequences,buildReasonerContext,reasonOverUniverse
} from './reality-universe-cognition-v0.1.js';
import {projectCanonicalContinuityIntoUniverse}
 from './reality-continuity-universe-projection-v1.js';
import {mergeCurrentAndDurableUniverseForCognition}
 from './reality-native-universe-v1.0.js';
import {projectArchitectureSelfKnowledge} from './reality-evidence-grounded-self-audit-v1.js';
import {projectComparisonEvidence} from './reality-governed-fragmented-signal-cleaner-v0.1.js';
import {CHAT_WORK_CAPABILITIES} from './reality-saved-chat-work-adapter-v1.js';
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const SHA=/^[a-f0-9]{40}$/i;
const WORK=/^work:[a-f0-9]{32}$/;
const fail=x=>{throw Error('REALITY_CHAT_UNIVERSE_'+x)};
function providerEvidence(e){
 return e&&typeof e==='object'&&!Array.isArray(e)&&
  typeof e.source_kind==='string'&&e.source_kind.length>5&&
  typeof e.source_ref==='string'&&e.source_ref.length>8&&
  typeof e.summary==='string'&&e.summary.length>0&&
  e.execution_authorized!==true&&e.installation_authorized!==true&&
  e.production_changed!==true;
}
export function projectOwnerRealityUniverseForChat({
 rootId,worldlineId,worldId,
 currentObservations=[],continuityHistory=null,
 reconciledOriginals=null
}={}){
 if(!UUID.test(rootId||'')||!UUID.test(worldlineId||'')||
    typeof worldId!=='string'||!worldId.startsWith('personal:chat:')||
    !Array.isArray(currentObservations)||currentObservations.length>100||
    !(continuityHistory===null||
      (Array.isArray(continuityHistory)&&continuityHistory.length<=1000)))
  fail('OWNER_ROOT_OR_EVIDENCE_INVALID');
 // The existing Spine verifier hashes the full chain; it excludes any
 // prior assistant text from external-fact assertions.
 const durable=continuityHistory===null?{
  status:'DURABLE_CONTINUITY_UNAVAILABLE_NOT_ABSENCE',
  verified_history_event_count:null,entries:[]
 }:projectCanonicalContinuityIntoUniverse({
  history:continuityHistory,rootId,worldlineId,limit:48
 });
 // Reserve room for up to 32 historical events when available. Current
 // evidence stays first, but cannot crowd the Past out of a full window.
 const reservedPast=Math.min(32,durable.entries.length);
 const current=currentObservations.filter(providerEvidence).slice(0,Math.min(76,89-reservedPast));
 // Actual adapter registrations in the current server release, not a
 // model-authored capability inventory. Registration is NOT live readiness.
 const caps=CHAT_WORK_CAPABILITIES.map(c=>({
  id:c.id,status:'REGISTERED_CHAT_ADAPTER_RUNTIME_UNVERIFIED',
  source_ref:'src/reality-saved-chat-work-adapter-v1.js',
  description:c.description,effect:c.effect,can_claim_live:false,
  execution_authorized:false,installation_authorized:false
 }));
 const seen=new Set(caps.map(c=>c.id));
 for(const entry of current){
  if(entry.event_kind==='reality_owner_bound_capability_registry'&&
     entry.source_kind==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'&&Array.isArray(entry.registrations)){
   for(const c of entry.registrations.slice(0,100)){
    if(!UUID.test(c?.id||'')||seen.has(c.id)||c.source_ref!=='supabase:universe_capabilities:'+c.id||
       c.execution_authorized!==false||c.installation_authorized!==false||c.can_claim_live!==false)continue;
    seen.add(c.id);
    caps.push({...c,status:'DATABASE_REGISTERED_RUNTIME_UNVERIFIED'});
   }
  }
  if(entry.event_kind==='reality_owner_scoped_existing_capability_audit'&&
     Array.isArray(entry.capabilities)){
   for(const c of entry.capabilities.slice(0,30)){
    const id=String(c?.id||'');
    if(!/^[a-z][a-z0-9_]{2,90}$/.test(id)||seen.has(id))continue;
    seen.add(id);
    caps.push({id,status:String(c.proof_level||'UNVERIFIED'),
     source_ref:c.evidence_ref,
     can_claim_live:c.can_claim_live===true&&
      /VERIFIED|CURRENT_OWNER_SHIFT_OBSERVED/.test(c.proof_level||'')});
   }
  }
  if(entry.event_kind==='reality_pinned_provider_source_capability_inventory'&&
     entry.source_kind==='GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK'&&
     Array.isArray(entry.relevant_existing_source_paths)&&
     SHA.test((entry.source_ref||'').split('/').at(-1))){
   for(const path of entry.relevant_existing_source_paths.slice(0,24)){
    if(typeof path!=='string'||!/^src\/[a-z0-9_./-]+\.js$/.test(path)||
       seen.has(path))continue;
    seen.add(path);
    caps.push({id:path,status:'SOURCE_PRESENT_RUNTIME_UNVERIFIED',
     source_ref:entry.source_ref,can_claim_live:false});
   }
  }
 }
 const source=current.find(e=>e.event_kind==='reality_pinned_provider_source_capability_inventory'&&
  e.source_kind==='GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK');
 const legacyAudit=current.find(e=>e.event_kind==='reality_owner_scoped_existing_capability_audit'&&
  e.source_kind==='AUTHENTICATED_OWNER_SHIFT_AND_CAPABILITY_LEDGER');
 const ownerRegistry=current.find(e=>e.event_kind==='reality_owner_bound_capability_registry'&&
  e.source_kind==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'&&
  e.source_ref==='supabase:universe_capabilities:owner-scoped'&&Array.isArray(e.registrations));
 const architecture=projectArchitectureSelfKnowledge({census:source?.architecture_census,
  capabilityAudit:legacyAudit?.capabilities,registry:ownerRegistry?{
   status:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',registrations:ownerRegistry.registrations,
   coverage:ownerRegistry.registry_coverage,execution_authorized:false}:null});
 const knowledge=durable.knowledge_reconciliation||null;
 const evidence=current.map((e,i)=>({
  id:e.entry_id||e.source_ref,
  kind:'OBSERVED',
  claim:e.summary.slice(0,1400),
  source_refs:[e.source_ref],
  worldline_id:worldlineId,continuity_root_id:rootId,
  status:e.epistemic_status||'CURRENT_SOURCE_OBSERVATION',
  evidence_window:'CURRENT_SOURCE_WINDOW',effective_time:e.effective_time??null,assertion_time:e.assertion_time??null
 }));
 // Include the same bounded, hash-verified historical window BEFORE materializing
 // cognition. Lineage summaries are derived evidence, never external facts or directives.
 const historyEvidence=durable.entries.slice(-Math.min(durable.entries.length,89-current.length)).map(e=>({
  id:e.entry_id,kind:'DERIVED',claim:e.summary,source_refs:[e.source_ref],
  worldline_id:worldlineId,continuity_root_id:rootId,status:e.epistemic_kind,
  evidence_window:'HISTORICAL_LINEAGE',effective_time:e.effective_time,assertion_time:e.assertion_time
 }));
 const jobs=Array.isArray(reconciledOriginals?.jobs)?
  reconciledOriginals.jobs.filter(j=>WORK.test(j?.original_work_id||''))
   .slice(0,12).map(j=>({
    id:j.original_work_id,
    status:j.independently_settled===true?'SETTLED':
     j.phase==='SOURCE_ADMITTED'?'UNRESOLVED':String(j.phase||'UNRESOLVED'),
    source_ref:j.source_ref||null,original_work_id:j.original_work_id,
    source_phase:j.source_admission_phase||j.phase||null
   })):[];
 const outcomes=current.filter(e=>
  e.original_job_completed===true&&
  (e.independent_original_settlement_verified===true||
   e.event_kind==='owner_independent_original_job_final_receipt')&&
  e.production_changed===false).map(e=>({
   id:e.entry_id,kind:'VERIFIED_OUTCOME',
   claim:'Independently settled original job '+e.original_work_id,
   source_refs:[e.source_ref],worldline_id:worldlineId,
   continuity_root_id:rootId,status:'EXACT_ORIGINAL_TERMINAL_RECEIPT',
   evidence_window:'HISTORICAL_LINEAGE',effective_time:e.effective_time??null,assertion_time:e.assertion_time??null
  }));
 // Use only the bounded, receipt-linked evidence passed by the authenticated
 // Final Loop return adapter. This is recall, not policy mutation or new proof.
 const verifiedExperiences=Object.freeze(current.filter(e=>{
  const x=e.verified_experience;
  return e.source_kind==='CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK'&&
   e.original_job_completed===true&&e.independent_original_settlement_verified===true&&
   e.execution_authorized===false&&e.installation_authorized===false&&e.production_changed===false&&
   x?.source_ref===e.source_ref&&WORK.test(x.original_work_id||'')&&
   x.original_work_id===e.original_work_id&&UUID.test(x.source_outcome_event_id||'')&&
   e.entry_id==='reality:final-loop:universe:'+x.source_outcome_event_id&&
   UUID.test(x.parent_settlement_receipt_id||'')&&UUID.test(x.independent_verifier_worker_run_id||'')&&
   x.learning_status==='RECORDED'&&x.policy_mutation_authorized===false&&
   x.capability_improvement_measured===false&&x.execution_authorized===false&&
   typeof x.signal_cleaner_transformation_receipt_id==='string'&&
   x.signal_cleaner_transformation_receipt_id.startsWith('tr:')&&x.signal_cleaner_claims_truth===false;
 }).slice(0,16).map(e=>{
  const x=e.verified_experience;
  return Object.freeze({original_work_id:x.original_work_id,source_ref:x.source_ref,
   source_outcome_event_id:x.source_outcome_event_id,parent_settlement_receipt_id:x.parent_settlement_receipt_id,
   independent_verifier_worker_run_id:x.independent_verifier_worker_run_id,
   signal_cleaner_transformation_receipt_id:x.signal_cleaner_transformation_receipt_id,
   expectation_comparison:projectComparisonEvidence({kind:'EXPECTATION_OUTCOME',observationRef:'independent-settlement:'+x.parent_settlement_receipt_id}),
   learning_status:x.learning_status,policy_mutation_authorized:false,
   ...(e.verified_original_acceptance?.status==='EXACT_FROZEN_ACCEPTANCE_EFFECT_VERIFIED'&&
     e.verified_original_acceptance.receipt_id===x.parent_settlement_receipt_id&&
     e.verified_original_acceptance.outcome_event_id===x.source_outcome_event_id&&
     e.verified_original_acceptance.execution_authorized===false?
      {verified_original_acceptance:e.verified_original_acceptance}:{}),
   capability_improvement_measured:false,execution_authorized:false,
   ...(x.learning_chain_projection?.status==='LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT'&&
     x.learning_chain_projection.learning_delta?.source_outcome_id===x.source_outcome_event_id&&
     x.learning_chain_projection.execution_authorized===false&&x.learning_chain_projection.policy_mutation_authorized===false&&
     typeof x.learning_chain_projection.derived_delta_persisted==='boolean'&&x.learning_chain_projection.capability_improvement_measured===false?
      {learning_chain_projection:x.learning_chain_projection}:{})});
 }));
 const snapshot=createUniverseSnapshot({
  worldId,continuityRootId:rootId,worldlineId,
  evidence:[...evidence,...historyEvidence],capabilities:caps,work:jobs,outcomes,architecture,
  authority:[] // A read model never creates execution authority.
 });
 const state=materializeCognitiveState(snapshot);
 const consequences=deriveCognitiveConsequences(state);
 const reasoner=buildReasonerContext(state,consequences);
 // A successful scoped registry read describes its returned entries only.
 // Source inventory can still be useful when the runtime registry is unavailable.
 const registryEvidence=Object.freeze({
  status:ownerRegistry?'OWNER_SCOPED_REGISTRATION_READBACK':'UNAVAILABLE_NOT_ABSENCE',
  source_ref:ownerRegistry?.source_ref??null,
  returned_registration_count:ownerRegistry?.registrations.length??null,
  coverage:ownerRegistry?.registry_coverage??null,
  implementation_absence_proven:false,execution_authorized:false
 });
 const projection=Object.freeze({
  entry_id:'reality:universe:owner-cognitive-state:'+state.state_id,
  event_kind:'reality_owner_universe_cognitive_projection',
  source_kind:'EXISTING_UNIVERSE_COGNITION_PLUS_HASH_VERIFIED_CONTINUITY',
  source_ref:'continuity-spine:'+rootId,
  epistemic_status:'DERIVED_READ_MODEL_NOT_AN_INDEPENDENT_EXECUTION_RECEIPT',
  assertion_time:new Date().toISOString(),
  summary:'Reality existing Universe cognitive state '+state.state_id+
   '. Current authenticated source observations '+current.length+
   ', validated durable Continuity events '+
   (durable.verified_history_event_count===null?
    'UNAVAILABLE_NOT_ABSENCE':durable.verified_history_event_count)+
   ', source or runtime capability entries '+caps.length+
   ', contradictions '+state.contradictions.length+
   ', unsettled original jobs '+jobs.filter(j=>j.status!=='SETTLED').length+
   '. Source code presence is NOT verified operation. Missing source is UNKNOWN. '+
   'Reuse an existing capability before suggesting another engine. '+
   'No new shift, installation or owner approval was created.',
  universe_snapshot_id:snapshot.snapshot_id,
  universe_state_id:state.state_id,
  universe_evidence_refs:current.map(x=>x.source_ref).slice(0,30),
  existing_capabilities:caps,
  conversational_knowledge_reconciliation:knowledge,
  derived_consequences:reasoner.derived_consequences,
  source_projection_disagreements:
   reconciledOriginals?.source_projection_disagreements||[],
  past_continuity_events:durable.verified_history_event_count,
  evidence_not_promoted_to_verified_outcome:true,
  execution_authorized:false,installation_authorized:false,
  production_changed:false
 });
 return Object.freeze({
  status:'EXISTING_UNIVERSE_PROJECTION_FOR_OWNER_CHAT',
  cognition_context:Object.freeze({...reasoner,
   existing_capabilities:caps,
   verified_operational_experiences:verifiedExperiences,
   persistent_learning_improvement_verified:false,
   capability_registry_evidence:registryEvidence,
   capability_coverage:ownerRegistry?
    'REGISTERED_CHAT_ADAPTERS_OWNER_DATABASE_REGISTRATIONS_AND_AVAILABLE_SOURCE_EVIDENCE':
    'REGISTERED_CHAT_ADAPTERS_AND_AVAILABLE_OWNER_EVIDENCE_ONLY',
   conversational_knowledge_reconciliation:knowledge,
   capability_registration_is_not_execution_authority:true}),
  durable_continuity:durable,
  observations:mergeCurrentAndDurableUniverseForCognition({
   current:[projection,...current],
   durable:durable.entries,limit:90
  }),
  snapshot_id:snapshot.snapshot_id,
  state_id:state.state_id,
  new_ledger_created:false,
  authority_granted:false,installation_authorized:false
 });
}

// Adapt the existing authenticated RLS conversation readback to the
// existing bitemporal memory retriever. Neither prior user statements nor
// assistant replies are externally verified facts or current instructions.
export function projectAuthenticatedChatMemory({messages,requestId,rootId,worldlineId}={}){
 if(!UUID.test(rootId||'')||!UUID.test(worldlineId||'')||!UUID.test(requestId||'')||
 !Array.isArray(messages)||messages.length>240)fail('CHAT_MEMORY_SCOPE_INVALID');
 return Object.freeze(messages.filter(x=>x.request_id!==requestId&&
  UUID.test(x.request_id||'')&&['user','assistant'].includes(x.role)&&
  /^supabase:reality_chat_messages:[0-9a-f-]{36}$/i.test(x.source_ref||'')&&
  typeof x.text==='string'&&x.text.length<=12000&&Number.isFinite(Date.parse(x.created_at||'')))
 .map(x=>Object.freeze({
  entry_id:x.source_ref,source_ref:x.source_ref,continuity_root_id:rootId,worldline_id:worldlineId,
  effective_time:x.created_at,assertion_time:x.created_at,
  event_kind:x.role==='user'?'HISTORICAL_USER_STATEMENT':'HISTORICAL_ASSISTANT_RESPONSE',
  epistemic_kind:'UNVERIFIED',payload:{text:x.text,role:x.role,request_id:x.request_id},
  metadata:{historical_only:true,execution_authorized:false,external_truth_verified:false}
 })));
}


export function projectOwnerCapabilityRegistry(readback){
 if(readback?.status!=='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'||
    readback.execution_authorized!==false||!Array.isArray(readback.registrations))return [];
 return [Object.freeze({
  entry_id:'reality:owner:registered-capabilities',
  event_kind:'reality_owner_bound_capability_registry',
  source_kind:'OWNER_BOUND_CAPABILITY_REGISTRY_READBACK',
  source_ref:'supabase:universe_capabilities:owner-scoped',
  summary:'Authenticated existing capability registrations: '+readback.registrations.length+
   '. Coverage: '+readback.coverage+'. Registration does not establish present runtime readiness or permission.',
  registrations:readback.registrations,registry_coverage:readback.coverage,
  epistemic_status:'DATABASE_REGISTRATION_OBSERVED_RUNTIME_UNVERIFIED',
  execution_authorized:false,installation_authorized:false,production_changed:false
 })];
}

// Reuse only the already authenticated, structured current operational
// observations. This is a bounded comparison input, not another truth ledger.
// A missing field or missing receipt remains unknown.
export function projectUniverseClaimSnapshot({worldId,ownerContext,horizon,observations=[]}){
 const facts=[],refs=new Set();
 if(typeof worldId!=='string'||!worldId.startsWith('personal:chat:')||!Array.isArray(observations)||observations.length>90)fail('CLAIM_SNAPSHOT_SCOPE_INVALID');
 const add=(prefix,object,ref)=>{
  if(!object||typeof ref!=='string'||!ref)return;
  refs.add(ref);
  for(const [key,value] of Object.entries(object)){
   if(!['string','number','boolean'].includes(typeof value)||String(value).length>600)continue;
   facts.push({key:prefix+key,value,world_id:worldId,evidence_ref:ref});
  }
 };
 const shift=ownerContext?.currently_authorized_shift;
 if(shift?.owner_shift_authorization_recorded===true&&UUID.test(shift.active_owner_shift_id||''))
  add('shift.',{active_owner_shift_id:shift.active_owner_shift_id,shift_status:shift.shift_status,
   owner_shift_authorization_recorded:true},'reality:employee-shift:'+shift.active_owner_shift_id);
 // Reserve space for exact historical settlement facts before the
 // potentially long current event trace. Historical receipts never prove
 // a current shift completed or a new action executed.
 for(const s of (horizon?.past?.independent_original_settlements||[]).slice(0,5))
  if(UUID.test(s.receipt_id||'')&&/^work:[a-f0-9]{32}$/.test(s.original_work_id||'')&&
     /^[a-f0-9]{40}$/.test(s.installed_commit_sha||'')&&Number.isFinite(Date.parse(s.verified_at||''))&&
     s.shift_membership_not_inferred===true)
   add('settlement.'+s.original_work_id+'.',s,s.receipt_id);
 for(const o of horizon?.present?.obligations||[]){
  if(!UUID.test(o.shift_id||'')||!/^work:[a-f0-9]{32}$/.test(o.original_work_id||'')||
   !/^sha256:[a-f0-9]{64}$/.test(o.guard_receipt_sha256||'')||o.existing_shift_authorized!==true)continue;
  add('original.'+o.original_work_id+'.',o,o.guard_receipt_sha256);
  if(o.active_release_observation?.approval_receipt_sha256)
   add('release.'+o.original_work_id+'.',o.active_release_observation,o.active_release_observation.approval_receipt_sha256);
  for(const e of o.current_events||[])if(UUID.test(e.event_id||''))
   add('event.'+e.event_id+'.',e,e.event_id);
 }
 // Preserve the existing exact operational facts, then use the SAME
 // authenticated Universe observations provided to conversational cognition.
 // Typed source presence, registration and observed status are not proof
 // of live readiness. Never turn arbitrary prose or model memory into truth.
 const existing=facts.splice(0);
 facts.push(...existing.slice(0,100));
 const byKey=new Map(facts.map(f=>[f.key,f]));
 const conflicted=new Set();
 const record=(key,value,ref,basis)=>{
  if(typeof ref!=='string'||ref.length<8||ref.length>2048||
     !['string','number','boolean'].includes(typeof value)||String(value).length>600||
     (typeof value==='number'&&!Number.isFinite(value)))return;
  if(conflicted.has(key))return;
  const old=byKey.get(key);
  if(old){
   if(old.value!==value){conflicted.add(key);byKey.delete(key);}
   return;
  }
  if(byKey.size>=600)return;
  byKey.set(key,{key,value,world_id:worldId,evidence_ref:ref,epistemic_basis:basis});
 };
 const fields=(prefix,object,keys,ref,basis)=>{
  for(const key of keys)if(object&&Object.hasOwn(object,key))record(prefix+'.'+key,object[key],ref,basis);
 };
 const safeId=x=>typeof x==='string'&&/^[a-zA-Z0-9_:/.-]{1,180}$/.test(x);
 const sha=x=>typeof x==='string'&&/^[a-f0-9]{40}$/.test(x);
 const validPath=x=>typeof x==='string'&&/^(?:src\/|api\/reality\/|test\/)[a-z0-9_./-]+\.(?:js|mjs|css)$/i.test(x)&&!x.includes('..');
 for(const e of observations){
  // Inputs originate only in the authenticated server projector. An
  // observation must retain its existing explicit non-authorizing boundary.
  if(!e||e.execution_authorized!==false||e.installation_authorized!==false||e.production_changed!==false)continue;
  if(e.event_kind==='reality_pinned_provider_source_capability_inventory'&&
     e.source_kind==='GITHUB_PINNED_DEPLOYMENT_SOURCE_TREE_READBACK'&&
     e.epistemic_status==='SOURCE_PATHS_VERIFIED_RUNTIME_EFFECTS_NOT_INFERRED'&&
     typeof e.source_ref==='string'&&e.source_ref.startsWith('https://github.com/maloney2323/Reality/tree/')&&
     sha(e.source_ref.split('/').at(-1))&&Array.isArray(e.relevant_existing_source_paths)){
   const ref=e.source_ref,basis='PINNED_SOURCE_PRESENT_NOT_RUNTIME_PROOF';
   record('source_tree.commit',ref.split('/').at(-1),ref,basis);
   fields('source_tree',e,['inspectable_source_file_count','selected_source_path_count'],ref,basis);
   for(const path of e.relevant_existing_source_paths)if(validPath(path))
    record('source_path.'+path+'.present',true,ref,basis);
  }else if(e.event_kind==='reality_owner_bound_capability_registry'&&
     e.source_kind==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'&&Array.isArray(e.registrations)&&
     e.source_ref==='supabase:universe_capabilities:owner-scoped'){
   const basis='OWNER_REGISTRATION_OBSERVED_NOT_RUNTIME_PROOF';
   fields('capability_registry',e,['registry_coverage'],e.source_ref,basis);
   record('capability_registry.returned_registration_count',e.registrations.length,e.source_ref,basis);
   for(const c of e.registrations){
    if(!UUID.test(c?.id||'')||c.source_ref!=='supabase:universe_capabilities:'+c.id||
       c.execution_authorized!==false||c.installation_authorized!==false||c.can_claim_live!==false)continue;
    fields('registered_capability.'+c.id,c,['registration_status','version','purpose'],c.source_ref,basis);
   }
  }else if(e.event_kind==='reality_owner_scoped_existing_capability_audit'&&
     e.source_kind==='AUTHENTICATED_OWNER_SHIFT_AND_CAPABILITY_LEDGER'&&
     e.source_ref==='reality:self-audit:owner-readback'&&Array.isArray(e.capabilities)&&
     Number.isFinite(Date.parse(e.assertion_time||''))){
   const basis='OWNER_AUDIT_OBSERVED_STATUS_NOT_NEW_OUTCOME';
   fields('self_audit',e,['owner_active_shift_count','full_shift_automation_proven','assertion_time'],e.source_ref,basis);
   for(const c of e.capabilities)if(safeId(c?.id)&&typeof c.proof_level==='string')
    record('audited_capability.'+c.id+'.proof_level',c.proof_level,e.source_ref,basis);
  }else if(e.event_kind==='owner_independent_original_job_final_receipt'&&
     e.source_kind==='SERVICE_VERIFIED_OWNER_SCOPED_EXISTING_FINAL_RECEIPT_LEDGER'&&
     e.epistemic_status==='INDEPENDENT_ORIGINAL_JOB_SETTLEMENT_VERIFIED'&&
     e.original_job_completed===true&&/^work:[a-f0-9]{32}$/.test(e.original_work_id||'')&&
     UUID.test(e.independent_settlement_event_id||'')&&sha(e.installed_commit_sha)&&
     e.source_ref==='supabase:genuine_independent_final_receipts_v1:'+e.independent_settlement_event_id&&
     Number.isFinite(Date.parse(e.assertion_time||''))){
   const key='settlement.'+e.original_work_id,ref=e.independent_settlement_event_id;
   const basis='INDEPENDENT_HISTORICAL_ORIGINAL_SETTLEMENT_NOT_CURRENT_SHIFT_COMPLETION';
   fields(key,{original_work_id:e.original_work_id,receipt_id:ref,verified_at:e.assertion_time,
    installed_commit_sha:e.installed_commit_sha,shift_membership_not_inferred:true},
    ['original_work_id','receipt_id','verified_at','installed_commit_sha','shift_membership_not_inferred'],ref,basis);
  }else if(e.event_kind==='owner_independent_original_job_final_receipt'&&
     e.source_kind==='CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK'&&
     e.original_job_completed===true&&e.independent_original_settlement_verified===true&&
     /^work:[a-f0-9]{32}$/.test(e.original_work_id||'')&&
     typeof e.entry_id==='string'&&UUID.test(e.entry_id.replace('reality:final-loop:universe:',''))&&
     e.entry_id.startsWith('reality:final-loop:universe:')){
   const key='universe_settlement.'+e.original_work_id,ref=e.entry_id;
   const basis='CANONICAL_HISTORICAL_SETTLEMENT_NOT_CURRENT_SHIFT_COMPLETION';
   fields(key,e,['original_work_id','source_ref','independent_original_settlement_verified'],ref,basis);
   const x=e.verified_experience;
   if(x?.original_work_id===e.original_work_id&&x.source_ref===e.source_ref&&
      'reality:final-loop:universe:'+x.source_outcome_event_id===e.entry_id&&
      UUID.test(x.parent_settlement_receipt_id||'')&&x.learning_status==='RECORDED'&&
      x.policy_mutation_authorized===false&&x.capability_improvement_measured===false&&x.execution_authorized===false){
    fields(key,x,['parent_settlement_receipt_id','learning_status','capability_improvement_measured'],x.parent_settlement_receipt_id,basis);
   }
  }else if(e.event_kind==='reality_current_verified_operational_self_visibility'&&
     e.source_kind==='OWNER_SCOPED_CANONICAL_CONTINUITY_AND_SIGNED_RECEIPT_READBACK'){
   const o=e.current_operational_facts;
   if(!o||o.original_work_id!==e.original_work_id||!/^work:[a-f0-9]{32}$/.test(o.original_work_id||'')||
      !UUID.test(o.shift_id||'')||e.source_ref!=='reality:employee-shift:'+o.shift_id||
      !/^sha256:[a-f0-9]{64}$/.test(o.guard_receipt_sha256||'')||o.read_only!==true||
      o.execution_authorized!==false||o.installation_authorized!==false||o.production_changed!==false||
      o.existing_shift_authorized!==true)continue;
   const key='original.'+o.original_work_id;
   fields(key,o,['shift_id','original_work_id','continuity_revision','existing_shift_authorized','warrant_mode'],
    o.guard_receipt_sha256,'CURRENT_GUARDED_CONTINUITY_OBSERVATION');
   fields('future.'+o.original_work_id,o,['operational_next_action','qualifier_next_action'],
    o.guard_receipt_sha256,'RECORDED_NEXT_EVIDENCE_ACTION_NOT_EXECUTION_AUTHORITY');
   const i=o.verified_investigation,r=o.verified_independent_review;
   if(i&&/^sha256:[a-f0-9]{64}$/.test(i.investigation_receipt_sha256||'')&&UUID.test(i.investigation_worker_run_id||''))
    fields('investigation.'+o.original_work_id,i,['incident_id','investigation_worker_run_id','investigation_receipt_sha256'],
     i.investigation_receipt_sha256,'VERIFIED_INVESTIGATION_NOT_ORIGINAL_SETTLEMENT');
   if(r&&i&&r.investigation_worker_run_id===i.investigation_worker_run_id&&
      r.review_worker_run_id!==i.investigation_worker_run_id&&UUID.test(r.review_worker_run_id||'')&&
      /^sha256:[a-f0-9]{64}$/.test(r.receipt_sha256||'')&&r.original_work_id===o.original_work_id&&
      r.continuity_revision===o.continuity_revision&&r.continuity_head_sha256===o.continuity_head_sha256&&
      r.original_job_completed===false&&r.execution_authorized===false)
    fields('review.'+o.original_work_id,r,['review_status','receipt_sha256','review_worker_run_id'],
     r.receipt_sha256,'VERIFIED_DISTINCT_REVIEW_NOT_REPAIR_OR_SETTLEMENT');
  }
 }
 const sharedFacts=[...byKey.values()];
 return {world_id:worldId,facts:sharedFacts,obligations:[],authorities:[],receipts:[],
  source_receipt_ids:[...new Set(sharedFacts.map(f=>f.evidence_ref))],
  coverage:'BOUNDED_AUTHENTICATED_UNIVERSE_PROJECTION_NOT_COMPLETE_INVENTORY',
  conflicting_fact_keys:[...conflicted]};
}


/** Project evidence for one saved request, not eligibility or authorization. */
export function projectSavedWorkEvidence({source,requestId,handoff,registry}={}){
 if(source?.role!=='user'||!UUID.test(requestId||'')||source.request_id!==requestId||
    !/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i.test(source.source_ref||''))return null;
 const observed=projectOwnerCapabilityRegistry(registry)[0];
 const complete=observed?.registry_coverage==='RETURNED_OWNER_BOUND_REGISTRATIONS';
 const partial=observed?.registry_coverage==='BOUNDED_MORE_REGISTRATIONS_EXIST';
 const count=complete||partial?observed.registrations.length:null;
 const registryFinding=partial?'Only part of the scoped registry was read; other registrations may exist.':
  !complete?'The scoped registry could not be verified. Capability availability is unknown.':
  count===0?'The checked owner-scoped registry returned no registrations.':
  'Registrations were found, but their applicability to this request has not been verified.';
 const available=handoff?.source==='AUTHENTICATED_OWNER_SCOPED_SERVICE_READBACK'&&Array.isArray(handoff.items);
 const matches=available?handoff.items.filter(row=>row.request_id===requestId&&row.source_ref===source.source_ref):[];
 const workKnown=available&&matches.length<=1;
 const found=workKnown&&matches.length===1;
 const item=found?matches[0]:null;
 const workFinding=!workKnown?'The exact work handoff could not be verified.':
  found?'A matching work handoff was found; it does not establish execution or settlement.':
   'No matching handoff was found in the returned work records.';
 const condition=(value)=>typeof value==='string'&&/^[A-Z][A-Z0-9_]{2,95}$/.test(value)?value:null;
 const handoffFacts=item?Object.freeze({
  recorded_handoff_status:condition(item.status),
  worker_claim_observed:typeof item.worker_invocation_claimed==='boolean'?item.worker_invocation_claimed:null,
  work_evidence_stages:Object.freeze((Array.isArray(item.work_chain)?item.work_chain:[])
   .filter(row=>row?.shift_id===item.shift_id&&WORK.test(row?.original_work_id||''))
   .map(row=>condition(row.current_evidence_stage)).filter(Boolean).slice(0,4)),
  claim_or_stage_does_not_establish_settlement:true
 }):null;
 const observedCapabilities=(observed?.registrations??[]).slice(0,8).map(x=>Object.freeze({
  purpose:typeof x?.purpose==='string'?x.purpose.slice(0,250):null,
  recorded_status:condition(x?.registration_status)
 }));
 return Object.freeze({
  status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',
  past:'The original request is saved in this conversation.',
  present:workFinding+' '+registryFinding,
  evidence_window:Object.freeze([
   Object.freeze({id:'handoff',observation:workFinding,detail:handoffFacts}),
   Object.freeze({id:'registry',observation:registryFinding,detail:Object.freeze({
    returned_count:count,registration_details:Object.freeze(observedCapabilities),
    details_truncated:count!==null&&count>observedCapabilities.length})})
  ]),
  evidence_refs:Object.freeze([source.source_ref,...(count!==null?[observed.source_ref]:[])]),
  registry_coverage:complete||partial?observed.registry_coverage:null,
  returned_registration_count:count,execution_authorized:false,installation_authorized:false
 });
}

/** Evaluate the evidence from the exact saved request using the existing
 * pluggable Universe reasoner. Nothing here publishes proof or runs work. */
// A private binding may offer an exact fresh read under a separate,
// already reserved saved-turn grant. This never consumes a learning link
// as permission. No binding means no provider IO or additional model call.
export async function prepareSavedWorkFollowUp({binding,ownerId,requestId,source,rows,now}){
 if(!binding)return {row:null};
 const invalid=()=>null;
 const {claimExact,readExact,readFreshEvidence,selectEvidence}=binding;
 if(![claimExact,readExact,readFreshEvidence,selectEvidence].every(fn=>typeof fn==='function')||
    !UUID.test(ownerId??''))return invalid();
 const [{createHash},{readExactUniverseInquiryEvidence},{inspectSignalIntegrity}]=await Promise.all([
  import('node:crypto'),import('./reality-governed-auto-trigger-v1.0.js'),
  import('./reality-governed-fragmented-signal-cleaner-v0.1.js')]);
 const receipt=/^sha256:[0-9a-f]{64}$/;
 const digest=value=>'sha256:'+createHash('sha256').update(JSON.stringify(value)).digest('hex');
 const scope=Object.freeze({kind:'SAVED_CHAT_INQUIRY',owner_id:ownerId,request_id:requestId,
  source_ref:source.source_ref,source_basis_sha256:digest([source.source_ref,source.text])});
 const confined=r=>r?.read_only===true&&r.execution_authorized===false&&
  r.installation_authorized===false&&r.external_actions_authorized===false&&r.production_changed===false&&
  Object.keys(scope).every(k=>r[k]===scope[k]);
 const claim=await claimExact(scope);
 if(claim===null)return {row:null};
 if(!confined(claim)||claim.status!=='SAVED_WORK_FRESH_INQUIRY_RESERVED'||
    claim.follow_up_model_reserved!==true||!UUID.test(claim.claim_id??''))return invalid();
 const req=Object.freeze({...scope,claim_id:claim.claim_id});
 const current=r=>confined(r)&&r.claim_id===req.claim_id;
 const valid=r=>current(r)&&r.status==='SAVED_WORK_FRESH_INQUIRY_CURRENT'&&receipt.test(r.snapshot_sha256??'');
 const initial=await readExact(req);
 if(!valid(initial)||initial.selected_observation!=null||initial.selected_option_id!=null)return invalid();
 const options=initial.authorized_read_options;
 if(!Array.isArray(options)||!options.length||options.length>4||
  options.some((o,i)=>o?.id!=='read_'+(i+1)||o.owner_id!==ownerId||o.read_only!==true||
   o.exact_read_authorized!==true||typeof o.source_ref!=='string'||!o.source_ref||o.source_ref.length>1024||
   o.source_ref===scope.source_ref||!receipt.test(o.basis_sha256??'')||
   typeof o.description!=='string'||!o.description.trim()||o.description.length>240||
   !Number.isInteger(o.max_cost_units)||o.max_cost_units<0||o.max_cost_units>1000))return invalid();
 const sealOptions=digest(options);
 const option=await selectEvidence({evidence:structuredClone(rows.slice(0,7)),
  options:options.map(({id,description,max_cost_units})=>({id,description,max_cost_units}))});
 if(option?.choice==='none')return {row:null};
 const selected=options.find(o=>o.id===option?.choice);
 if(!selected)return invalid();
 const exact=Object.freeze({...req,evidence_option_id:selected.id,evidence_option_sha256:selected.basis_sha256});
 const result=await readExactUniverseInquiryEvidence({request:exact,readExact,readFreshEvidence,current,acquire:true});
 const validSelected=r=>valid(r)&&r.snapshot_sha256===initial.snapshot_sha256&&
  digest(r.authorized_read_options)===sealOptions&&r.selected_option_id===selected.id&&
  r.selected_option_sha256===selected.basis_sha256&&r.selected_observation?.owner_id===ownerId&&
  r.selected_observation.source_ref===selected.source_ref&&r.selected_observation.source_read_authorized===true;
 if(!validSelected(result))return invalid();
 const observed=result.selected_observation;
 const known=Date.parse(observed.known_at??''),effective=observed.effective_at==null?null:Date.parse(observed.effective_at);
 if(!receipt.test(observed.observation_receipt_sha256??'')||!receipt.test(observed.evidence_basis_sha256??'')||
    !Number.isFinite(known)||known>now()||(effective!==null&&!Number.isFinite(effective))||
    typeof observed.observation!=='string'||!observed.observation.trim()||observed.observation.length>1600)return invalid();
 const clean=inspectSignalIntegrity({message:observed.observation,source:'PROVIDER_OBSERVATION',
  sourceRef:observed.source_ref,observedAt:observed.known_at});
 if(!clean||clean.execution_authorized!==false)return invalid();
 const selectedSeal=digest(observed);
 return {
  row:{id:'fresh_observation',observation:observed.observation,detail:{
   known_at:observed.known_at,effective_time:observed.effective_at??null,source_ref:observed.source_ref,
   receipt_sha256:observed.observation_receipt_sha256,evidence_basis_sha256:observed.evidence_basis_sha256,
   content_digest:clean.raw_content_digest}},
  async stillCurrent(){
   const reread=await readExactUniverseInquiryEvidence({request:exact,readExact});
   return validSelected(reread)&&digest(reread.selected_observation)===selectedSeal;
  }
 };
}

export async function reasonAboutSavedWork({source,requestId,readback,memory=null,timeObservations=null,deadlineAdvisories=null,rereadDeadlineAdvisories,ownerId,review,freshEvidenceBinding,now=Date.now}={}){
 if(source?.role!=='user'||source.request_id!==requestId||!UUID.test(requestId||'')||
    readback?.status!=='UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY'||
    readback.execution_authorized!==false||readback.evidence_refs?.[0]!==source.source_ref||
    typeof source.text!=='string'||!source.text.trim()||source.text.length>6000||
    !Array.isArray(readback.evidence_window)||typeof review!=='function')return null;
 const scope='saved-request:'+requestId;
 // Only a current, observed expectation for the exact authenticated turn
 // contributes to this inquiry. Missing and superseded observations are
 // not a business outcome or evidence that nothing happened.
 const scopedDeadline=timeObservations?.status==='OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY'&&
  timeObservations.execution_authorized===false&&timeObservations.model_inquiry_authorized===false&&
  Array.isArray(timeObservations.observations)?timeObservations.observations
   .filter(t=>'supabase:reality_chat_messages:'+t?.source_id===source.source_ref&&
    t.source_current===true&&t.standing==='DUE_OBSERVED_OUTCOME_UNKNOWN'&&t.outcome_status==='UNKNOWN'&&
    t.non_occurrence_verified===false&&t.execution_authorized===false&&
    Number.isFinite(Date.parse(t.known_at??''))&&Number.isFinite(Date.parse(t.due_at??''))&&
    /^sha256:[a-f0-9]{64}$/.test(t.observation_receipt_sha256||''))
   .sort((a,b)=>Date.parse(b.known_at)-Date.parse(a.known_at))[0]:null;
 const currentDeadline=scopedDeadline?[{id:'deadline_observation',
  observation:JSON.stringify(scopedDeadline),detail:{known_at:scopedDeadline.known_at,effective_time:scopedDeadline.due_at}}]:[];
 const readPrior=async packet=>{
  if(!scopedDeadline||typeof rereadDeadlineAdvisories!=='function'||
     packet?.status!=='EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES'||packet.owner_id!==timeObservations.owner_id||
     packet.source_id!==scopedDeadline.source_id||packet.read_only!==true||packet.execution_authorized!==false||
     !Array.isArray(packet.advisories)||packet.advisories.length>2)return null;
  const exact=packet.advisories.filter(row=>row?.event_id===scopedDeadline.expectation_id&&
   row.observation_receipt_sha256===scopedDeadline.observation_receipt_sha256);
  if(exact.length!==1||
     !(Date.parse(exact[0].known_at)>=Date.parse(scopedDeadline.known_at)&&Date.parse(exact[0].known_at)<=now()))
   return null;
  const {projectStandalonePriorAdvisory}=await import('./reality-dynamic-employee-inquiry-worker-v1.js');
  return projectStandalonePriorAdvisory({findings:exact[0].findings,sourceRef:source.source_ref,
   receipt:exact[0].decision_receipt_sha256,knownAt:exact[0].known_at});
 };
 const prior=await readPrior(deadlineAdvisories);
 const priorRows=prior?[{id:'deadline_prior_advisory',observation:JSON.stringify(prior),
  detail:{known_at:prior.known_at,effective_time:null}}]:[];
 const unavailableExperiencePacket=packet=>packet?.status!=='EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES'||
     packet.owner_id!==(ownerId??timeObservations?.owner_id)||
     source.source_ref!=='supabase:reality_chat_messages:'+packet.source_id||
     packet.read_only!==true||packet.execution_authorized!==false||
     typeof rereadDeadlineAdvisories!=='function'||
     !Array.isArray(packet.external_experiences)||packet.external_experiences.length>2;
 const readExperiences=async packet=>{
  if(unavailableExperiencePacket(packet))return null;
  const {projectExternalOutcomeExperience}=await import('./reality-learning-chain-v0.1.js');
  const items=packet.external_experiences.map(item=>
   projectExternalOutcomeExperience({...item,ownerId:packet.owner_id,asOf:now()}));
  return items.every(Boolean)&&new Set(items.map(item=>item.verification_id)).size===items.length?items:null;
 };
 const verifiedBasis=await readExperiences(deadlineAdvisories);
 const experiences=verifiedBasis??[];
 const externalRows=experiences.map((item,i)=>({id:'verified_experience_'+(i+1),
  observation:JSON.stringify(item),detail:{known_at:item.verification_known_at??item.verified_at,effective_time:item.effective_at,
   observation_known_at:item.known_at,verified_at:item.verified_at}}));
 const historical=memory?.execution_authorized===false&&Array.isArray(memory.entries)?
  memory.entries.slice(0,8-currentDeadline.length-priorRows.length-externalRows.length).map((row,index)=>({id:'past_'+(index+1),observation:row.observation,detail:row.detail})):[]; 
 const validMemory=memory?.execution_authorized===false;
 const history_coverage={
  continuity:validMemory&&memory.coverage?.continuity==='BOUNDED_READ'?'BOUNDED_READ':'UNAVAILABLE',
  verified_outcomes:externalRows.length||(validMemory&&memory.coverage?.verified_outcomes==='BOUNDED_READ')?'BOUNDED_READ':'UNAVAILABLE'
 };
 const coreRows=[{id:'objective',observation:source.text,detail:null},...readback.evidence_window,...currentDeadline,...priorRows,...externalRows];
 let followUp;
 try{
  followUp=await prepareSavedWorkFollowUp({binding:freshEvidenceBinding,ownerId,requestId,source,
   rows:[...coreRows,...historical],now});
 }catch{return null;}
 if(!followUp)return null;
 const rows=followUp.row?[...coreRows,followUp.row,...historical.slice(0,Math.max(0,10-coreRows.length))]:
  [...coreRows,...historical];
 const byId=new Map(rows.map(row=>[row.id,row]));
 const state=materializeCognitiveState(createUniverseSnapshot({
  worldId:scope,worldlineId:scope,continuityRootId:scope,
  evidence:rows.map(row=>({kind:'OBSERVED',id:row.id,source_refs:[row.id],
   claim:JSON.stringify({statement:row.observation,details:row.detail}),
   continuity_root_id:scope,worldline_id:scope,
   evidence_window:row.id==='objective'||(row.id.startsWith('past_')||row.id.startsWith('verified_experience_'))?'HISTORICAL_LINEAGE':'CURRENT_SOURCE_WINDOW'}))
 }));
 try{
  const proposal=await reasonOverUniverse({state,reasoner:{reason:async context=>{
   const evidence=context.observations.map(observation=>byId.get(observation.id)).filter(Boolean);
   const answer=await review({evidence,history_coverage});
   return {decisions:answer?[answer]:[]};
  }}});
  const decision=proposal.decisions[0];
  if(prior||verifiedBasis!==null){
   const current=await rereadDeadlineAdvisories();
   if((prior&&JSON.stringify(await readPrior(current))!==JSON.stringify(prior))||
      (verifiedBasis!==null&&JSON.stringify(await readExperiences(current))!==JSON.stringify(verifiedBasis)))return null;
  }
  if(!decision||!['suggest','defer'].includes(decision.mode)||
     !Object.keys(decision).every(key=>['mode','reason','next_step','evidence_ids','kind'].includes(key))||
     typeof decision.reason!=='string'||!decision.reason.trim()||decision.reason.length>440||
     typeof decision.next_step!=='string'||decision.next_step.length>360||
     (decision.mode==='defer'?decision.next_step!=='' : !decision.next_step.trim())||
     !Array.isArray(decision.evidence_ids)||!decision.evidence_ids.some(isSavedInquiryDecisionBasis)||
     new Set(decision.evidence_ids).size!==decision.evidence_ids.length||
     decision.evidence_ids.some(id=>!byId.has(id)))return null;
  if(followUp.stillCurrent&&!await followUp.stillCurrent())return null;
  return Object.freeze({status:decision.mode==='defer'?'UNIVERSE_REVIEW_DEFERRED':'UNIVERSE_INQUIRY_SUGGESTED',
   basis_id:proposal.context.state_id,reason:decision.reason, next_step:decision.next_step||null,
   evidence_ids:Object.freeze([...decision.evidence_ids]),
   independently_verified:false,execution_authorized:false,installation_authorized:false});
 }catch{return null}
}

// Carry a bounded, source-linked historical window, not prior model answers,
// raw provider payloads, or authority. Relevance within it is a model decision.
export function projectSavedWorkMemory({rootId,worldlineId,continuityHistory,
 outcomes=null,knownAt}={}){
 const unavailable=()=>Object.freeze({status:'SCOPED_MEMORY_UNAVAILABLE_NOT_ABSENCE',
  coverage:Object.freeze({continuity:'UNAVAILABLE',verified_outcomes:'UNAVAILABLE'}),
  entries:Object.freeze([]),execution_authorized:false});
 if(!UUID.test(rootId||'')||!UUID.test(worldlineId||'')||!Number.isFinite(Date.parse(knownAt||'')))
  return unavailable();
 let durable=null;
 try{
  if(Array.isArray(continuityHistory)&&continuityHistory.length<=1000)
   durable=projectCanonicalContinuityIntoUniverse({history:continuityHistory,rootId,worldlineId,limit:12});
 }catch{/* No mixed scope, missing parent, or invalid content enters memory. */}
 const rows=[];
 for(const e of durable?.entries??[]){
  if(!Number.isFinite(Date.parse(e.assertion_time||''))||Date.parse(e.assertion_time)>Date.parse(knownAt))continue;
  const candidates=e.conversational_signal_lineage?.knowledge_candidates??[];
  const statements=candidates.slice(0,2).map(x=>x.exact_source_text.slice(0,220));
  const revisions=(durable.knowledge_reconciliation?.possible_corrections??[])
   .filter(r=>r.source?.event_id===e.event_id)
   .slice(0,2).map(r=>Object.freeze({status:r.status,
    correction_text:r.text.slice(0,220),supersession_verified:false}));
  rows.push(Object.freeze({source_ref:e.source_ref,observation:e.summary,
   detail:Object.freeze({known_at:e.assertion_time,effective_time:e.effective_time??null,
    recorded_type:e.event_type,prior_owner_statements:Object.freeze(statements),
    possible_corrections:Object.freeze(revisions),
    epistemic_standing:'RECORDED_CONVERSATION_OR_LINEAGE_NOT_EXTERNAL_TRUTH'})}));
 }
 // A separate, already reconciled owner/shift/root guard supplies these
 // exact settlements. An empty returned window is not global absence.
 const outcomesRead=outcomes?.status==='GUARDED_UNIVERSE_EXPERIENCE_READ_ONLY'&&
  outcomes.execution_authorized===false&&Array.isArray(outcomes.verified_experiences);
 if(outcomesRead){
  for(const row of outcomes.verified_experiences.slice(0,4)){
   if(!UUID.test(row.source_outcome_event_id||'')||!UUID.test(row.parent_settlement_receipt_id||'')||
      row.disposition!=='HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY'||row.execution_authorized!==false||
      !Number.isFinite(Date.parse(row.known_at||''))||Date.parse(row.known_at)>Date.parse(knownAt))continue;
   rows.push(Object.freeze({source_ref:'independent-settlement:'+row.parent_settlement_receipt_id,
    observation:'An original objective in this authorized operating context was independently settled.',
    detail:Object.freeze({known_at:row.known_at??null,effective_time:null,
     acceptance_effect:row.operational_signal_integrity?.verified_original_acceptance?.status??null,
     frozen_effect_comparison:row.operational_signal_integrity?.verified_original_acceptance?.frozen_effect_comparison?.status??null,
     current_applicability_verified:false,replay_authorized:false,
     next_qualification_application_verified:row.next_qualification_application_verified===true})}));
  }
 }
 return Object.freeze({status:durable||outcomesRead?
   'BOUNDED_SCOPED_MEMORY_READ':'SCOPED_MEMORY_UNAVAILABLE_NOT_ABSENCE',
  coverage:Object.freeze({continuity:durable?'BOUNDED_READ':'UNAVAILABLE',
   verified_outcomes:outcomesRead?'BOUNDED_READ':'UNAVAILABLE'}),
  entries:Object.freeze(rows.slice(-8)),execution_authorized:false});
}

