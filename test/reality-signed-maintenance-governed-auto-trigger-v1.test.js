import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {routeSignedMaintenanceContinuityTrigger}
 from '../src/reality-governed-auto-trigger-v1.0.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const originalWork='work:315562fe1bd66b30a48bb9be4f1d162a';
const root='36f0ad48-f391-549f-8622-66cd493977e7';
const event='4abf203a-8959-5674-9ae3-a9092dfd2c62';
const gate={
 owner_id:owner,shift_id:shift,read_only:true,
 status:'EXISTING_ORIGINAL_AUTHORIZED_INTERNAL_MAINTENANCE',
 warrant_mode:'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS',
 installation_authorized:false,original_job_completed:false,
 production_changed:false,
 original_work_id:originalWork,
 next_action:'VERIFY_CANONICAL_OWNER_BUSINESS_WORK_LINEAGE_BEFORE_CI',
};
const base={
 continuity_committed:true,continuity_root_id:root,
 latest_event_id:event,
 install_eligible_from_continuity:false,
 installer_reconcile_only_from_continuity:false,
 original_job_completed:false,new_shift_started:false,
 production_changed:false
};
const route=(continuity,originalGate=gate,scope={ownerId:owner,shiftId:shift})=>
 routeSignedMaintenanceContinuityTrigger({
  continuity,originalGate,...scope
 });
test('verified target receipt triggers an owner decision, NEVER an installation or a new shift',()=>{
 const trigger=route({...base,
  status:'CONTINUITY_VERIFIED_TARGET_AWAITING_OWNER_CLICK',
  next_authorized_action:'AWAIT_EXACT_OWNER_APPROVAL'});
 assert.equal(trigger.status,'SIGNED_MAINTENANCE_GOVERNED_TRIGGER_READY');
 assert.equal(trigger.owner_action_required,true);
 assert.equal(trigger.installer_dispatch_permitted,false);
 assert.equal(trigger.installer_reconcile_only,false);
 assert.equal(trigger.execution_authorized_by_trigger,false);
 assert.equal(trigger.shift_id,shift);
 assert.equal(trigger.continuity_event_id,event);
 assert.equal(trigger.next_action,'AWAIT_EXACT_OWNER_APPROVAL');
});
test('only independent hash-verified owner authority sends exact approved source to EXISTING installer',()=>{
 const trigger=route({...base,
  status:'CONTINUITY_VERIFIED_APPROVAL_RECEIPTED_INSTALL_ELIGIBLE',
  next_authorized_action:'CONTINUE_PREVIOUSLY_APPROVED_EXACT_INSTALL',
  install_eligible_from_continuity:true
 });
 assert.equal(trigger.status,'SIGNED_MAINTENANCE_GOVERNED_TRIGGER_READY');
 assert.equal(trigger.installer_dispatch_permitted,true);
 assert.equal(trigger.installer_reconcile_only,false);
 assert.equal(trigger.owner_action_required,false);
 assert.equal(trigger.execution_authorized_by_trigger,false);
});
test('fenced prior attempt can ONLY reconcile existing installer state, never a new write',()=>{
 const trigger=route({...base,
  status:'CONTINUITY_VERIFIED_APPROVAL_FENCED_OR_INSTALLED',
  next_authorized_action:'GET_ONLY_RECONCILE_PREVIOUSLY_FENCED_INSTALL',
  installer_reconcile_only_from_continuity:true
 });
 assert.equal(trigger.installer_reconcile_only,true);
 assert.equal(trigger.installer_dispatch_permitted,false);
});
test('independent postinstall controls original-work resumption but does not declare it settled',()=>{
 const pending=route({...base,
  status:'CONTINUITY_INSTALLED_PENDING_INDEPENDENT_POSTINSTALL',
  next_authorized_action:'VERIFY_INSTALLED_SOURCE_WITH_SEPARATE_PROVIDER'
 });
 assert.equal(pending.independent_postinstall_due,true);
 assert.equal(pending.same_original_work_due,false);
 const resumed=route({...base,
  status:'CONTINUITY_INDEPENDENT_REPAIR_VERIFIED_SAME_SHIFT_RECONCILED',
  next_authorized_action:gate.next_action,original_work_id:originalWork
 });
 assert.equal(resumed.same_original_work_due,true);
 assert.equal(resumed.original_work_id,originalWork);
 assert.equal(resumed.next_action,gate.next_action);
 assert.equal(resumed.original_job_completed,false);
 assert.equal(resumed.installer_dispatch_permitted,false);
 assert.equal(resumed.execution_authorized_by_trigger,false);
});
test('missing, forged, drifted, contradictory and cross-owner receipts never trigger execution',()=>{
 const approved={...base,
  status:'CONTINUITY_VERIFIED_APPROVAL_RECEIPTED_INSTALL_ELIGIBLE',
  next_authorized_action:'CONTINUE_PREVIOUSLY_APPROVED_EXACT_INSTALL',
  install_eligible_from_continuity:true
 };
 const variants=[
  {...approved,continuity_committed:false},
  {...approved,continuity_root_id:'not-verified'},
  {...approved,latest_event_id:null},
  {...approved,new_shift_started:true},
  {...approved,production_changed:true},
  {...approved,original_job_completed:true},
  {...approved,next_authorized_action:'WRONG_ACTION'},
  {...approved,status:'CONTINUITY_VERIFIED_TARGET_AWAITING_OWNER_CLICK'},
  {...approved,status:'CONTINUITY_VERIFIED_APPROVAL_FENCED_OR_INSTALLED'},
  {...approved,status:'CONTINUITY_INSTALLED_PENDING_INDEPENDENT_POSTINSTALL'},
  {...approved,status:'CONTINUITY_UNKNOWN'}
 ];
 for(const v of variants){
  const x=route(v);
  assert.equal(x.status,'SIGNED_MAINTENANCE_TRIGGER_BLOCKED');
  assert.equal(x.installer_dispatch_permitted,false);
 }
 for(const g of [{...gate,owner_id:'11111111-2222-4333-8444-555555555555'},
  {...gate,installation_authorized:true},
  {...gate,warrant_mode:'UNSIGNED'},
  {...gate,read_only:false}]){
  const x=route(approved,g);
  assert.equal(x.installer_dispatch_permitted,false);
 }
 assert.equal(route(approved,gate,{ownerId:owner,shiftId:'11111111-2222-4333-8444-555555555555'}).installer_dispatch_permitted,false);
 assert.equal(route({...base,status:'CONTINUITY_INDEPENDENT_REPAIR_VERIFIED_SAME_SHIFT_RECONCILED',next_authorized_action:gate.next_action,original_work_id:'work:'+'f'.repeat(32)}).same_original_work_due,false);
});
test('the actual signed worker invokes existing governor BEFORE installer, and uses Universe return for next shift work',()=>{
 const s=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
 const worker=s.slice(s.indexOf('workerStage=repairCandidateLane?'),s.indexOf("throw Error('EXACT_RECOVERY_CLOSEOUT_UNVERIFIED')"));
 const ingress=worker.indexOf('await requireFreshFinalLoopContinuity()');
 const witness=worker.indexOf('await readSignedWorkerReleaseWitness(graph)');
 const installer=worker.indexOf('await Universe.runClaimedOriginalDeliveryWake(exact)');
 const independent=worker.indexOf('await Universe.verifySignedOriginalWorkerContinuityReturn');
 const released=worker.indexOf('await releaseCompletedWake(db)');
 assert.ok(ingress>=0&&witness>ingress&&installer>witness&&independent>installer&&released>independent);
 const universe=read('../src/reality-universe-interface-v1.js');
 const gate=universe.indexOf("reality_read_general_original_install_scope_v1",universe.indexOf('async function deliverExactOwnerApprovedOriginal'));
 const provider=universe.indexOf('await installExactSignedGeneralOriginal(args)',gate);
 assert.ok(gate>=0&&provider>gate);
 assert.match(universe.slice(gate,provider),/install\.installation_authorized!==true/);
 const closeout=read('../sql/reality-final-loop-verified-successor-authority-v1.sql');
 const start=closeout.indexOf("ELSIF TG_TABLE_NAME='governed_preview_shift_worker_leases_v1'");
 const continuation=closeout.slice(start);
 const proof=continuation.indexOf('VERIFIED_TERMINAL_UNIVERSE_RETURN_FOR_READ_ONLY_QUALIFICATION');
 const qualify=continuation.indexOf('reconcile_current_qualification_proofs_v1(demand.shift_id)');
 assert.ok(start>=0&&proof>=0&&qualify>proof);
 assert.match(continuation,/ev\.shift_id=w\.shift_id/);
 assert.match(continuation,/checked\.proof @> pg_catalog\.jsonb_build_object\(/);
 const workflow=read('../.github/workflows/reality-signed-maintenance-target-continuation-v1.yml');
 assert.match(workflow,/-f test\/reality-exact-original-delivery-v1\.sql/);
 assert.match(workflow,/check node --test test\/reality-exact-original-delivery-return\.test\.js/);
});
