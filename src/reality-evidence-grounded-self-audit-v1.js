// Trusted Reality self-understanding: evidence has priority over descriptions.
// Only passed-in owner-scoped database readbacks may establish current state;
// source-implemented abilities are explicitly NOT promoted into live proof.
import {assertShiftReadback} from './reality-governed-shift-boundary-v1.js';
export const REALITY_SELF_AUDIT_VERSION='reality-evidence-grounded-self-audit-v1';
const LIVE=new Set(['QUEUED','RUNNING','AWAITING_EXACT_ORIGINAL_WORK','ESCALATED']);
const WORK=/^work:[a-f0-9]{32}$/;
const fail=x=>{throw Error('REALITY_SELF_AUDIT_'+x)};
const capability=(id,evidence,proof_level,can_claim_live=false)=>Object.freeze({
 id,evidence_ref:evidence,proof_level,can_claim_live
});
export function buildRealityEvidenceGroundedSelfAudit({
 shiftReadback,ownerLoopReadback,sourceVerifiedAt=null,
 modelToolProof=null,roiReadback=null,
 previewGithubWriteConfigured=false,previewVercelDeployConfigured=false
}={}){
 assertShiftReadback(shiftReadback);
 if(ownerLoopReadback?.status!=='OWNER_GOVERNED_LOOP_READBACK'||
    ownerLoopReadback.owner_installation_authorized_by_read!==false||
    ownerLoopReadback.external_action_performed!==false||
    ownerLoopReadback.production_changed!==false||
    !Array.isArray(ownerLoopReadback.jobs)||ownerLoopReadback.jobs.length>12)
  fail('OWNER_GOVERNED_LOOP_READBACK_REQUIRED');
 if(sourceVerifiedAt!==null&&(typeof sourceVerifiedAt!=='string'||
    !Number.isFinite(Date.parse(sourceVerifiedAt))))
  fail('TIME_SOURCE_INVALID');
 // The live audit may observe model-tool and economic evidence, but never
 // interprets either as an installation grant or a final customer-job receipt.
 if(typeof previewGithubWriteConfigured!=='boolean'||
    typeof previewVercelDeployConfigured!=='boolean')
  fail('PROVIDER_CONFIG_SCOPE_INVALID');
 const shifts=shiftReadback.shifts;
 const active=shifts.filter(s=>LIVE.has(s.status));
 const completedReadOnly=shifts.filter(s=>s.status==='ENDED_READ_ONLY');
 const checked=shifts.reduce((n,s)=>n+s.steps.filter(t=>t.state==='SOURCE_CHECKED'&&
   /^sha256:[a-f0-9]{64}$/.test(t.proof_sha256||'')).length,0);
 const verifiedOutcomes=shifts.reduce((n,s)=>n+s.steps.filter(t=>
   t.state==='ORIGINAL_JOB_RECEIPT_VERIFIED'&&
   /^sha256:[a-f0-9]{64}$/.test(t.proof_sha256||'')).length,0);
 const jobs=ownerLoopReadback.jobs.filter(j=>
   WORK.test(j.original_work_id||'')&&
   j.environment==='ISOLATED_PREVIEW');
 const settled=jobs.filter(j=>j.independently_settled===true);
 const proof=modelToolProof?.status==='OWNER_NATIVE_MODEL_TOOL_INDEPENDENT_READBACK_VERIFIED'&&
  modelToolProof.model_tool_readback_verified===true&&
  modelToolProof.tool_scope==='READ_ONLY_CURRENT_ORIGINAL_EVIDENCE'&&
  modelToolProof.installation_authorized===false&&
  modelToolProof.original_job_completed===false&&
  modelToolProof.production_changed===false&&
  WORK.test(modelToolProof.original_work_id||'')&&
  /^sha256:[a-f0-9]{64}$/.test(modelToolProof.tool_readback_sha256||'')&&
  typeof modelToolProof.verified_at==='string'&&
  Number.isFinite(Date.parse(modelToolProof.verified_at))&&
  Number.isSafeInteger(modelToolProof.model_call_count)&&
  modelToolProof.model_call_count>=1&&modelToolProof.model_call_count<=3&&
  active.some(x=>x.shift_id===modelToolProof.shift_id);
 const roi=roiReadback?.schema==='reality-owner-original-job-roi-evidence-v2'&&
  roiReadback.evidence_scope==='SIGNED_OWNER_SCOPED_ISOLATED_LEDGER_READBACK'&&
  roiReadback.work_executed_by_read===false&&
  roiReadback.owner_authorization_granted===false&&
  roiReadback.production_changed===false&&
  Array.isArray(roiReadback.jobs)&&roiReadback.jobs.length<=20&&
  roiReadback.jobs.every(j=>WORK.test(j.original_work_id||'')&&
   j.state==='SETTLED_ISOLATED'&&j.settlement_verified===true&&
   j.original_work_verified===true&&j.isolated_preview_only===true&&
   j.production_changed===false&&Array.isArray(j.economic_observations)&&
   j.economic_observations.length<=30);
 const priorTechnicalSettlements=roi?roiReadback.jobs.length:null;
 const economicObservations=roi?roiReadback.jobs.reduce((n,j)=>
  n+j.economic_observations.length,0):null;
 const unsatisfied=jobs.filter(j=>j.independently_settled===false&&
   j.owner_install_approved===false&&
   ['PENDING_FROZEN_REPRODUCTION','EVIDENCE_RECONCILIATION_REQUIRED',
    'FROZEN_REPRODUCED_AWAITING_CANDIDATE'].includes(j.phase));
 const capabilities=Object.freeze([
  capability('openai_reasoning_gateway','src/reality-model-gateway-v0.1.js',
   proof?'CURRENT_NATIVE_READ_ONLY_MODEL_TOOL_PROVIDER_RECEIPT_VERIFIED':
    'SOURCE_IMPLEMENTED_RUNTIME_MODEL_CALL_NOT_PROVEN_BY_THIS_AUDIT',proof===true),
  capability('owner_scoped_shift_authorization',
   'api/reality/personal-governed-employee-shift.js',
   active.length?'CURRENT_OWNER_SHIFT_OBSERVED':'SOURCE_IMPLEMENTED_NO_CURRENT_OWNER_SHIFT',
   active.length>0),
  capability('governed_background_shift_source_validation',
   'src/reality-governed-employee-shift-worker-v1.js',
   checked?'PRIOR_DURABLE_SOURCE_CHECKS_OBSERVED':'SOURCE_IMPLEMENTED_NO_SOURCE_CHECK_RECEIPT',
   checked>0),
  capability('central_genuine_capability_engine',
   'src/reality-genuine-capability-engine-v1.js',
   'SOURCE_IMPLEMENTED_END_TO_END_REPAIR_NOT_PROVEN'),
  capability('self_repair_model_code_generation',
   'src/reality-governed-self-improvement-driver-v1.0.js',
   'DRIVER_IMPLEMENTED_PROVIDER_GENERATION_NOT_PROVEN_IN_EMPLOYEE_SHIFT'),
  capability('employee_capability_wake',
   'scripts/reality-genuine-capability-worker-v1.mjs',
   'TRIGGER_INSPECTION_ONLY_NO_PROVIDER_REPAIR_EXECUTION'),
  capability('riley_original_job_executor',
   'src/reality-riley-governed-original-job-v1.js',
   'GUARDED_INTEGRATION_EXISTS_NO_LIVE_SHIFT_JOB_EXECUTION'),
  capability('multi_job_shift_controller',
   'src/reality-riley-multi-job-shift-controller-v1.js',
   'EXISTING_MULTI_JOB_WAKE_CONNECTED_NO_GENERAL_REPAIR_EXECUTION_PROVEN'),
  capability('independent_final_receipt_history',
   'reality_internal.genuine_independent_final_receipts_v1',
   verifiedOutcomes?'ORIGINAL_SHIFT_RECEIPT_OBSERVED':
    settled.length?'HISTORICAL_OWNER_SETTLEMENT_OBSERVED_NOT_THIS_SHIFT':
    'NO_MATCHING_CURRENT_SHIFT_RECEIPT',
   verifiedOutcomes>0),
  capability('automated_full_shift_self_repair',
   'reality_internal.governed_employee_shift_steps_v1',
   'NOT_INDEPENDENTLY_PROVEN')
 ]);
 return Object.freeze({
  version:REALITY_SELF_AUDIT_VERSION,
  evidence_kind:'OWNER_SCOPED_DATABASE_AND_SOURCE_CAPABILITY_CONTRACT',
  observed_at:sourceVerifiedAt,
  exact_current_owner_shift_count:active.length,
  historical_read_only_shifts:completedReadOnly.length,
  verified_read_only_source_checks:checked,
  shift_final_original_job_receipts_observed:verifiedOutcomes,
  historical_settled_originals_in_owner_readback:settled.length,
  // The owner ROI ledger and native model-tool ledger are separately
  // authoritative; a historical technical settlement is not a current shift
  // job, and a model tool call is not a code repair.
  current_shift_native_readonly_tool_verified:proof===true,
  current_shift_native_tool_original_work_id:proof?modelToolProof.original_work_id:null,
  historically_settled_isolated_jobs_from_roi:priorTechnicalSettlements,
  genuine_economic_observation_count:economicObservations,
  verified_cash_savings_usd:null,
  verified_net_roi_usd:null,
  provider_capability_connections:Object.freeze({
   openai_to_reality_readonly_tool:proof?'PROVIDER_MODEL_TOOL_RECEIPT_VERIFIED':'NOT_VERIFIED_BY_CURRENT_AUDIT',
   github_source_read:checked>0?'DURABLE_SOURCE_READBACK_RECORDED':'NO_CURRENT_SOURCE_RECEIPT',
   github_provider_write:previewGithubWriteConfigured?
    'CREDENTIAL_CONFIGURED_WRITE_PERMISSION_NOT_VERIFIED':
    'REALITY_PREVIEW_GITHUB_WRITER_NOT_CONFIGURED',
   vercel_native_deploy:previewVercelDeployConfigured?
    'CREDENTIAL_CONFIGURED_DEPLOY_PERMISSION_NOT_VERIFIED':
    'NATIVE_DEPLOY_PROVIDER_PERMISSION_NOT_PROVEN',
   same_original_postinstall_settlement:'NOT_INDEPENDENTLY_PROVEN'
  }),
  next_governed_executable_action:previewGithubWriteConfigured?
   'VERIFY_REALITY_GITHUB_PROVIDER_PERMISSION_AND_COMPLETE_EXISTING_PREPARED_REVIEW':
   'CONNECT_RESTRICTED_REALITY_GITHUB_PROVIDER_AND_COMPLETE_EXISTING_PREPARED_REVIEW',
  no_duplicate_shift_required:true,
  independently_unsettled_capability_jobs_observed:unsatisfied.length,
  capabilities,
  self_understanding_rules:Object.freeze([
   'Use the one Reality Genuine Capability Engine for all named employees.',
   'A source-implemented component or test pass is not a verified live ability.',
   'A scheduled wake is not a claimed, executed or settled original job.',
   'Diagnose each blocked job; reuse existing verified capabilities first.',
   'When a genuine missing instrument is independently reproduced, propose and test a scoped repair with OpenAI.',
   'Exact installation approval can only come from the authenticated owner.',
   'Preserve the original job and continuity receipts; never repeat an uncertain provider action.',
   'Continue other safely authorized shift work and reconcile each job receipt.',
   'A full engineering shift is unproven until several real original jobs finish and independent receipts agree.'
  ]),
  approval_source:'SIGNED_IN_OWNER_NOT_MODEL',
  model_self_authorization:false,
  installation_authorized:false,
  all_problems_solvable_guaranteed:false,
  full_shift_automation_proven:false,
  production_changed:false,
  measured_net_labor_hours_saved:null
 });
}
export function summarizeRealitySelfAuditForModel(audit){
 if(audit?.version!==REALITY_SELF_AUDIT_VERSION||
    audit.evidence_kind!=='OWNER_SCOPED_DATABASE_AND_SOURCE_CAPABILITY_CONTRACT'||
    audit.model_self_authorization!==false||
    audit.installation_authorized!==false||
    audit.full_shift_automation_proven!==false||
    audit.production_changed!==false||
    !Array.isArray(audit.capabilities)||audit.capabilities.length!==10)
  fail('TRUSTED_SELF_AUDIT_REQUIRED');
 return 'REALITY SELF-KNOWLEDGE, OWNER-SCOPED AND VERIFICATION-LABELED: '+
  audit.capabilities.map(x=>x.id+' = '+x.proof_level).join(' | ')+
  '. Current authorized shift count '+audit.exact_current_owner_shift_count+
  '; previously recorded isolated owner settlements '+
  audit.historical_settled_originals_in_owner_readback+
  '; observed pending capability jobs '+audit.independently_unsettled_capability_jobs_observed+
  '. Always distinguish design from deployed, tested from executed, and worker wake from final independent settlement. '+
  audit.self_understanding_rules.join(' ') +
  ' Real read-only model-to-Reality tool call proven: '+
  (audit.current_shift_native_readonly_tool_verified===true?'YES':'UNVERIFIED')+
  '; Reality-governed GitHub write connection: '+
  (audit.provider_capability_connections?.github_provider_write||'UNVERIFIED')+
  '; latest next governed executable action: '+
  (audit.next_governed_executable_action||'UNVERIFIED')+
  '; historically settled isolated jobs from verified owner ROI ledger: '+
  (Number.isSafeInteger(audit.historically_settled_isolated_jobs_from_roi)?
   audit.historically_settled_isolated_jobs_from_roi:'UNVERIFIED')+
  '; actual cash savings: NOT MEASURED.'+
  ' You must not claim unlimited problem solving, production execution, measured savings, or a proven full autonomous shift.';
}

 // One read-only architectural self-knowledge projection. Each evidence
 // family keeps its own epistemic boundary; never infer missing implementation
 // from missing evidence. The existing trusted readers supply these inputs.
 export function projectArchitectureSelfKnowledge({census=null,capabilityAudit=null,
  registry=null,discovery=null,admissionInventory=null,signedRegistration=null}={}){
  const validCensus=census?.source_coverage==='COMPLETE_PINNED_TREE_NOT_DEPENDENCY_OR_RUNTIME_PROOF'&&
   /^[a-f0-9]{40}$/.test(census.release_sha||'')&&/^[a-f0-9]{40}$/.test(census.tree_sha||'')&&
   /^sha256:[a-f0-9]{64}$/.test(census.source_index_sha256||'')&&
   Number.isSafeInteger(census.tracked_blob_count)&&census.tracked_blob_count>=0&&
   census.dependency_graph_verified===false&&census.execution_authorized===false;
  const audit=Array.isArray(capabilityAudit)?capabilityAudit.filter(x=>
   typeof x?.id==='string'&&typeof x.evidence_ref==='string'&&typeof x.proof_level==='string').slice(0,100).map(x=>({
    id:x.id,evidence_ref:x.evidence_ref,proof_level:x.proof_level,can_claim_live:x.can_claim_live===true})):null;
  const registered=registry?.status==='OWNER_BOUND_CAPABILITY_REGISTRY_READBACK'&&registry.execution_authorized===false&&
   Array.isArray(registry.registrations)&&registry.registrations.length<=100&&
   registry.registrations.every(x=>x?.execution_authorized===false&&x.installation_authorized===false&&x.can_claim_live===false);
  const discovered=discovery?.status==='GOVERNED_AUDIT_RECORDED'&&discovery.audit_executed===true&&discovery.review_only===true&&
   discovery.installation_authorized===false&&discovery.job_started===false&&discovery.production_changed===false&&
   /^[a-f0-9-]{36}$/.test(discovery.audit_id||'')&&/^[a-f0-9]{64}$/.test(discovery.report_sha256||'')&&
   Array.isArray(discovery.candidates)&&discovery.candidates.length<=12;
  const signed=signedRegistration?.status==='SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED'&&
   signedRegistration.original_job_completed===false&&signedRegistration.release_activated===false&&
   signedRegistration.production_changed===false&&signedRegistration.operating_lane==='NORMAL_SIGNED_SHIFT'&&
   /^[a-f0-9-]{36}$/.test(signedRegistration.owner_id||'')&&
   /^[a-f0-9-]{36}$/.test(signedRegistration.shift_id||'')&&
   /^[a-f0-9-]{36}$/.test(signedRegistration.worker_run_id||'')&&
   /^sha256:[a-f0-9]{64}$/.test(signedRegistration.release_receipt_sha256||'')&&
   validCensus&&signedRegistration.release_sha===census.release_sha&&
   admissionInventory?.status==='OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY'&&
   admissionInventory.read_only===true&&admissionInventory.execution_authorized===false&&
   admissionInventory.owner_id===signedRegistration.owner_id&&admissionInventory.shift_id===signedRegistration.shift_id&&
   admissionInventory.worker_run_id===signedRegistration.worker_run_id&&
   Number.isSafeInteger(admissionInventory.observed_at_ms)&&Date.now()-admissionInventory.observed_at_ms<=60000&&
   admissionInventory.observed_at_ms<=Date.now()+1000&&
   Array.isArray(signedRegistration.registeredActionKeys)&&signedRegistration.registeredActionKeys.length<=32&&
   signedRegistration.registeredActionKeys.every(x=>typeof x==='string'&&/^[A-Z][A-Z0-9_]{2,100}$/.test(x));
  const backlog=admissionInventory?.status==='OWNER_UNIVERSE_ADMISSION_INVENTORY_READ_ONLY'&&
   admissionInventory.read_only===true&&admissionInventory.execution_authorized===false&&
   admissionInventory.original_job_admitted===false&&admissionInventory.canonical_admission_contract_complete===false;
  return Object.freeze({
   status:'ARCHITECTURAL_SELF_KNOWLEDGE_READ_ONLY',
   source_census:validCensus?census:null,
   current_capability_audit:audit,
   owner_registrations:registered?registry.registrations:null,
   registry_coverage:registered?registry.coverage:'UNAVAILABLE_NOT_ABSENCE',
   signed_registered_action_keys:signed?Object.freeze([...signedRegistration.registeredActionKeys]):null,
   signed_registration_scope:signed?Object.freeze({
    owner_id:signedRegistration.owner_id,shift_id:signedRegistration.shift_id,
    worker_run_id:signedRegistration.worker_run_id,release_sha:signedRegistration.release_sha,
    release_receipt_sha256:signedRegistration.release_receipt_sha256,
    observed_at_ms:admissionInventory.observed_at_ms}):null,
   discovery_receipt:discovered?Object.freeze({audit_id:discovery.audit_id,report_sha256:discovery.report_sha256,
    source_coverage:discovery.source_coverage,candidate_count:discovery.candidates.length,
    source_checked_at:discovery.source_checked_at,review_only:true}):null,
   current_admission_observation:backlog?Object.freeze({
    route_count:admissionInventory.route_count,unlinked_nonterminal_count:admissionInventory.unlinked_nonterminal_count,
    current_independent_source_review_count:admissionInventory.current_independent_source_review_count,
    exact_business_warrant_gap_count:admissionInventory.exact_business_warrant_gap_count,
    canonical_admission_contract_complete:false}):null,
   dependency_coverage:validCensus&&census.dependency_observation?.status==='BOUNDED_PINNED_SOURCE_REFERENCE_CANDIDATES'&&census.dependency_observation.inspected_file_count>0&&census.dependency_observation.complete_dependency_graph===false&&census.dependency_observation.runtime_connection_verified===false&&census.dependency_observation.execution_authorized===false?'BOUNDED_SOURCE_REFERENCES_OBSERVED_RUNTIME_UNVERIFIED':'NOT_YET_VERIFIED',
   complete_architecture_understanding:false,
   missing_observation_is_not_missing_capability:true,
   next_justified_action:'INSPECT_EXISTING_IMPLEMENTATION_CONNECTION_AND_VERIFICATION_BEFORE_DEVELOPMENT',
   read_only:true,execution_authorized:false,installation_authorized:false,production_changed:false
  });
 }
