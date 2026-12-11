import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {isSignedMaintenanceOriginalLineageMissing}
 from '../src/reality-signed-maintenance-original-lineage-boundary-v1.js';
const hash=x=>'sha256:'+x.repeat(64);
const work='work:315562fe1bd66b30a48bb9be4f1d162a';
const original={
 status:'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE',
 next_action:'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
 canonical_owner_business_original_missing:true,
 case_specific_maintenance_ci_red_attested:false,
 original_job_completed:false,installation_authorized:false,
 production_changed:false,original_work_id:work,
 source_ref:'https://github.com/maloney2323/Reality/pull/307',
 signed_external_review_receipt_sha256:hash('a'),
 scoped_maintenance_case_ci_receipts:[{
  source_ref:'https://github.com/maloney2323/Reality/pull/308',
  case_specific_ci_receipt_sha256:hash('b'),
  original_job_completed:false,repair_installed:false
 }]
};
test('only actual signed no-owner-original lineage is routed to qualification, not invented CI-RED or completion',()=>{
 assert.equal(isSignedMaintenanceOriginalLineageMissing(original),true);
 assert.equal(isSignedMaintenanceOriginalLineageMissing({
  ...original,scoped_maintenance_case_ci_receipts:[]}),true);
});
test('the unrelated PR308 independently verified code RED must not settle or qualify PR307 original work',()=>{
 assert.equal(original.scoped_maintenance_case_ci_receipts[0].source_ref.includes('/308'),true);
 assert.equal(original.case_specific_maintenance_ci_red_attested,false);
 assert.equal(isSignedMaintenanceOriginalLineageMissing({...original,
  next_action:'RUN_CASE_SPECIFIC_INDEPENDENT_MAINTENANCE_CI_RED'}),false);
 assert.equal(isSignedMaintenanceOriginalLineageMissing({...original,
  canonical_owner_business_original_missing:false}),false);
});
test('fail closed on forged owner-original, install, settlement and unsourced evidence',()=>{
 const variants=[
  {status:'EXISTING_ORIGINAL_NOT_AUTHORIZED_BY_MAINTENANCE_SHIFT'},
  {original_job_completed:true},
  {installation_authorized:true},
  {production_changed:true},
  {original_work_id:'work:forgery'},
  {source_ref:'https://github.com/attacker/Reality/pull/307'},
  {signed_external_review_receipt_sha256:null},
  {scoped_maintenance_case_ci_receipts:[{
   case_specific_ci_receipt_sha256:hash('b'),
   original_job_completed:true,repair_installed:false}]},
  {scoped_maintenance_case_ci_receipts:[{
   case_specific_ci_receipt_sha256:hash('b'),
   original_job_completed:false,repair_installed:true}]}
 ];
 for(const bad of variants)
  assert.equal(isSignedMaintenanceOriginalLineageMissing({
   ...original,...bad}),false);
});
test('the running signed worker uses this guard and the existing read-only original gate remains owner-scoped',()=>{
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const universe=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 const start=universe.indexOf('async function stageClaimedOriginalLineage');
 const scope=universe.slice(start,universe.indexOf('\nasync function ',start+1));
 assert.match(worker,/Universe\.stageClaimedOriginalLineage\(/);
 assert.match(worker,/evidence\.original_work_id!==direction\.original_work_id/);
 assert.match(worker,/evidence\.original_claim_admitted!==false/);
 assert.match(scope,/reality_read_exact_signed_original_lineage_scope_v1/);
 assert.match(scope,/delivery\.owner_id!==direction\.owner_id/);
 assert.match(scope,/guard\.continuity_head_sha256!==direction\.continuity_head_sha256/);
 assert.match(scope,/gate\[k\]===direction\[k\]/);
 const release=readFileSync(new URL('../.github/workflows/reality-signed-maintenance-target-continuation-v1.yml',import.meta.url),'utf8');
 assert.match(release,/-f test\/reality-exact-signed-original-lineage-evidence-v1\.sql/);
 const sql=readFileSync(new URL(
  '../supabase/migrations/20261120184500_existing_original_business_linkage_gate_v1.sql',
  import.meta.url),'utf8');
 for(const term of [
  "current_user<>'service_role'",
  "m.maintenance_kind='EMPLOYEE_QUALIFICATION_HANDOFF_STALLED'",
  "m.independent_review_status='NO_ORIGINAL_ADMISSION_CONFIRMED'",
  "m.original_customer_work_id IS NULL",
  "c.shift_id IN(m.origin_shift_id,p_shift_id)",
  "VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI",
  "case_specific_maintenance_ci_red_attested",
  "scoped_maintenance_case_ci_receipts"
 ])assert.ok(sql.includes(term),term);
 assert.doesNotMatch(sql,/update reality_internal|insert into reality_internal|net\.http_post/i);
});

test('worker prioritizes missing exact owner-business original over routed maintenance classification',()=>{
 const worker=readFileSync(new URL(
  '../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const start=worker.indexOf('const originalWorkBlocker=evidence.missing_evidence');
 const end=worker.indexOf("if(!claimedParentStage&&ingressTrigger.status==='FINAL_LOOP_GOVERNED_TRIGGER_EXISTING_CASE_VERIFIER_READY')",start);
 assert.ok(start>=0&&end>start);
 const outcome=worker.slice(start,end);
 assert.match(outcome,/CANONICAL_CUSTOMER_BUSINESS_ORIGINAL_AND_ACCEPTANCE/);
 assert.match(outcome,/p_safe_result:originalWorkBlocker\?\?evidence.status/);
 assert.match(outcome,/original_work_blocker:originalWorkBlocker/);
 const ui=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const missing=ui.indexOf("currentBlocker==='SIGNED_MAINTENANCE_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_REQUIRED'");
 const generic=ui.indexOf("showRileyNextAction('WORK IN PROGRESS",missing);
 assert.ok(missing>=0&&generic>missing);
 assert.match(ui.slice(missing,generic),/maintenance repair does not settle that job/);
});
