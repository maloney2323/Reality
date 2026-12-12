// Produce SQL for a data-free Final Loop acceptance branch or disposable
// PostgreSQL. No HTTP, activation, secrets, scheduled work or seed authority.
// Apply as one migration. Never replay migrations with colliding version IDs.
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const read=path=>readFileSync(new URL('../'+path,import.meta.url),'utf8');
const sql=name=>read('sql/reality-final-loop-'+name+'-v1.sql');
const migration=name=>read('supabase/migrations/'+name+'.sql');
const candidate=sql('qualifier-architecture-recovery-connection');

// Extract the complete function definition, including its search path. Fail
// closed on an ambiguous overload or missing delimiter. Reassert the ACL
// explicitly because the original scripts also replace existing functions.
function routine(source,signature,access='service_role'){
 const name=signature.split('(')[0];
 const start='create or replace function '+name+'(';
 const lower=source.toLowerCase();
 const offset=lower.indexOf(start);
 if(offset<0||offset!==lower.lastIndexOf(start))throw Error('Expected one definition for '+name);
 const body=source.slice(offset);
 const tag=body.match(/\bas\s+(\$\w*\$)/i)?.[1];
 const end=tag&&body.indexOf(tag,body.indexOf(tag)+tag.length);
 if(!tag||end<0||!/^\s*;/.test(body.slice(end+tag.length)))throw Error('Missing end of '+name);
 const definition=body.slice(0,end+tag.length)+';';
 if(/security\s+definer/i.test(definition))throw Error('Expected invoker rights for '+name);
 return definition+'\nREVOKE ALL ON FUNCTION '+signature+' FROM PUBLIC,anon,authenticated,service_role;\n'+
  (access?'GRANT EXECUTE ON FUNCTION '+signature+' TO '+access+';':'');
}
function readOnlyTable(file,name){
 const source=migration(file);
 const start=source.indexOf('create table if not exists reality_internal.'+name+'(');
 const end=source.indexOf('\n);',start);
 if(start<0||end<0)throw Error('Missing table '+name);
 return source.slice(start,end+3)+'\nALTER TABLE reality_internal.'+name+' ENABLE ROW LEVEL SECURITY;\n'+
  'REVOKE ALL ON reality_internal.'+name+' FROM PUBLIC,anon,authenticated;\nGRANT SELECT ON reality_internal.'+name+' TO service_role;';
}
export function diagnosticRoutines(){
 const def=(signature,access)=>routine(candidate,signature,access);
 const reserved=sql('reserved-provider-investigation-dispatch');
 return [
  routine(sql('provider-worker-lease-binding'),'public.reality_record_signed_worker_release_wake_v1(uuid,uuid,uuid,text,text,text[],uuid,text)'),
  routine(sql('release-continuation'),'reality_internal.read_final_loop_verified_suspension_v1(uuid,uuid,text,text,text,bigint)'),
  def('reality_internal.read_qualifier_architecture_recovery_demand_v1(uuid)'),
  def('reality_internal.read_final_loop_verified_investigation_v1(uuid,uuid,text,text,text,bigint)'),
  def('reality_internal.read_qualified_diagnostic_test_scope_v1(uuid,text,text)'),
  routine(sql('verified-successor-authority'),'reality_internal.read_final_loop_release_successor_scope_v1(uuid)'),
  routine(sql('verified-successor-authority'),'reality_internal.final_loop_release_successor_matches_v1(uuid,uuid,uuid,text,text,text,bigint)'),
  routine(sql('release-continuation'),'reality_internal.read_final_loop_verified_terminal_review_v1(uuid,uuid,text,text,text,bigint)'),
  def('public.reality_read_qualifier_architecture_diagnostic_v1(uuid)'),
  def('reality_internal.read_qualifier_diagnostic_release_v1(uuid)'),
  def('reality_internal.read_failed_qualifier_diagnostic_retry_v1(uuid)'),
  def('reality_internal.stage_qualifier_diagnostic_event_v1(uuid)',null),
  def('public.reality_claim_canonical_governed_wake_v1(uuid,uuid,text,uuid,uuid,text,text,uuid,uuid)'),
  def('public.reality_claim_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid)'),
  routine(migration('20261117_owner_shift_continuity_stall_incidents_v1'),
   'public.reality_record_shift_continuity_investigation_v1(uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,text,text,text)'),
  routine(migration('20261117_shift_continuity_model_output_diagnostics_v4'),
   'public.reality_block_shift_continuity_investigation_v1(uuid,uuid,uuid,text)'),
  routine(migration('20261122020400_continuity_investigation_validation_evidence_v1'),
   'public.reality_block_shift_continuity_investigation_evidenced_v1(uuid,uuid,uuid,text,jsonb)'),
  def('public.reality_observe_qualifier_architecture_diagnostic_v1(uuid,uuid,uuid,uuid,text)'),
  def('reality_internal.stage_final_loop_independent_investigation_review_v1(uuid)',null),
  def('public.reality_claim_shift_continuity_independent_review_v1(uuid,uuid,uuid)'),
  def('public.reality_record_shift_continuity_independent_review_v1(uuid,uuid,uuid,text,text,timestamptz,uuid,text)'),
  routine(reserved,'public.reality_claim_next_shift_continuity_investigation_v1(uuid,uuid,uuid)'),
  routine(reserved,'public.reality_observe_final_loop_suspension_investigation_v1(uuid,uuid,uuid,uuid,text)')
 ].join('\n');
}
export function reviewBinding(){
 const scope=sql('provider-review-evidence').match(/ADD CONSTRAINT shift_continuity_direct_original_review_scope_v1 CHECK [^;]+;/)?.[0];
 if(!scope)throw Error('Missing original review binding');
 return `ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1
  ALTER COLUMN qualified_job_id DROP NOT NULL,
  ALTER COLUMN previously_reviewed_sha256 DROP NOT NULL,
  DROP CONSTRAINT IF EXISTS shift_continuity_direct_original_review_scope_v1,
  ${scope}
 CREATE UNIQUE INDEX IF NOT EXISTS shift_continuity_direct_original_review_event_once_v1
  ON reality_internal.shift_continuity_independent_reviews_v1(review_event_id) WHERE review_event_id IS NOT NULL;`;
}
export function acceptanceDependencies(){
 const kinds=candidate.match(/ALTER TABLE reality_internal\.final_loop_resume_conditions_v1 DROP CONSTRAINT[^]*?CHECK\(signal_kind IN \([^;]+;/)?.[0];
 const blockers=sql('blocker-incident-handoff').match(/ALTER TABLE reality_internal\.owner_shift_continuity_incidents_v1 DROP CONSTRAINT[^]*?kind_check CHECK [^;]+;/)?.[0];
 if(!kinds||!blockers)throw Error('Missing ledger constraints');
 return [
 `DO $empty$ BEGIN
 IF EXISTS (SELECT FROM reality_internal.governed_employee_shifts_v1)
 OR EXISTS (SELECT FROM reality_internal.governed_worker_release_approvals_v1)
 OR EXISTS (SELECT FROM reality_internal.final_loop_resume_events_v1)
 OR EXISTS (SELECT FROM reality_internal.owner_shift_continuity_incidents_v1)
 THEN RAISE EXCEPTION 'EMPTY_ISOLATED_ACCEPTANCE_DATABASE_REQUIRED'; END IF;
 END $empty$;
 ALTER TABLE reality_internal.signed_worker_actual_runs_v1 ADD COLUMN IF NOT EXISTS interrupted_evidence_failure_v1 jsonb;
 ALTER TABLE reality_internal.final_loop_resume_events_v1
  ADD COLUMN IF NOT EXISTS parent_continuation_stage text, ADD COLUMN IF NOT EXISTS ledger_return_condition_sha256 text,
  ADD COLUMN IF NOT EXISTS predispatch_delivery_recovery_receipt jsonb, ADD COLUMN IF NOT EXISTS current_source_verification_receipt jsonb;
 ALTER TABLE reality_internal.governed_worker_release_approvals_v1 ADD COLUMN IF NOT EXISTS activation_dispatch jsonb;
 ALTER TABLE reality_internal.shift_continuity_independent_reviews_v1 ADD COLUMN IF NOT EXISTS provider_review_scope jsonb;
 ALTER TABLE reality_internal.governed_employee_completion_warrants_v1
  ADD COLUMN IF NOT EXISTS benchmark_activation_delegation_history jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS governed_start_nonce uuid, ADD COLUMN IF NOT EXISTS governed_start_worker_run_id uuid;
 CREATE UNIQUE INDEX IF NOT EXISTS signed_worker_release_exact_lease_v1
  ON reality_internal.governed_signed_worker_release_wakes_v1(worker_lease_id) WHERE worker_lease_id IS NOT NULL;`,
 blockers,kinds,reviewBinding(),
 candidate.match(/ALTER TABLE reality_internal\.shift_continuity_independent_reviews_v1\s+DROP CONSTRAINT IF EXISTS shift_continuity_independent_reviews_v1_status_check,[^;]+;/)[0],
 readOnlyTable('20261122002000_one_use_business_effect_approval_reservation_v1','owner_business_original_effect_approvals_v1'),
 readOnlyTable('20261121230000_business_original_source_executor_contract_v1','business_original_executor_contracts_v1'),
 diagnosticRoutines(),read('sql/reality-confirmed-evidence-read-v1.sql')
 ].join('\n');
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)console.log(acceptanceDependencies());
