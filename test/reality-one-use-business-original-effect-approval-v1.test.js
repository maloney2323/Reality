import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {verifyExactBusinessEffectPacket,exactOwnerEffectReceiptReadback,qualifyOwnerEffectHandoffReadback}
 from '../api/reality/personal-exact-business-effect-approval.js';

const owner='11111111-1111-4111-8111-111111111111';
const original='work:'+'a'.repeat(32);
const body={original_work_id:original,job_class:'customer_relations',
 effect_type:'CUSTOMER_SEND',target_ref:'customer@example.org',
 payload_text:'This is a proposed exact customer update, not sent.'};
const hash='sha256:'+'b'.repeat(64);
const good={
 status:'EXACT_BUSINESS_EFFECT_OWNER_REVIEW_STAGED',
 owner_id:owner,packet_id:'22222222-2222-4222-8222-222222222222',
 shift_id:'33333333-3333-4333-8333-333333333333',
 original_work_id:original,job_class:body.job_class,effect_type:body.effect_type,
 target_ref:body.target_ref,payload_sha256:hash,
 source_epoch_fingerprint:'c'.repeat(64),
 registered_execution_adapter:'reality_registered_customer_send_v1',
 proposal_fingerprint:'sha256:'+'d'.repeat(64),
 owner_approval_ready:true,owner_approval_granted:false,
 execution_authorized:false,effect_reserved:false,original_job_completed:false,
 new_shift_started:false,production_changed:false
};
test('one exact packet can be staged only with matching owner, original, class, effect, target and digest',()=>{
 assert.equal(verifyExactBusinessEffectPacket(good,owner,body,hash),true);
 for(const patch of [
  {owner_id:'44444444-4444-4444-8444-444444444444'},
  {original_work_id:'work:'+'0'.repeat(32)},{job_class:'marketing'},
  {effect_type:'PROCUREMENT_COMMIT'},{target_ref:'other@example.org'},
  {payload_sha256:'sha256:'+'a'.repeat(64)},
  {execution_authorized:true},{effect_reserved:true},
  {owner_approval_granted:true},{original_job_completed:true},
  {production_changed:true},{new_shift_started:true}
 ])assert.equal(verifyExactBusinessEffectPacket({...good,...patch},owner,body,hash),false);
});
test('owner approval and worker reservation are separate and one-use; no shadow original table',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122002000_one_use_business_effect_approval_reservation_v1.sql',import.meta.url),'utf8');
 assert.match(sql,/owner_business_original_effect_approvals_v1/);
 assert.match(sql,/AWAITING_EXACT_OWNER_APPROVAL/);
 assert.match(sql,/APPROVED_ONE_USE_NOT_EXECUTED/);
 assert.match(sql,/PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY/);
 assert.match(sql,/governed_preview_shift_worker_leases_v1/);
 assert.match(sql,/source_epoch_fingerprint/);
 assert.match(sql,/reality_owner_approve_exact_business_original_effect_v1/);
 assert.match(sql,/reality_claim_approved_business_original_effect_v1/);
 assert.match(sql,/reality_read_owner_exact_business_effect_preflight_v1/);
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/revoke all on function/);
 assert.doesNotMatch(sql,/\bcreate table.*?(?:original_jobs|job_history|another_shift)/i);
});
test('payload stays private, hashed and pinned to same exact proposed effect',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122003000_business_effect_exact_payload_persistence_v1.sql',import.meta.url),'utf8');
 assert.match(sql,/effect_payload text/);
 assert.match(sql,/sha256\(pg_catalog.convert_to\(effect_payload,'UTF8'\)\)/);
 assert.match(sql,/p_payload_sha256 is distinct from/);
 assert.match(sql,/p_effect_payload,v->>'registered_executor_adapter'/);
 assert.match(sql,/drop function if exists public\.reality_stage_exact_business_original_effect_review_v1/);
 assert.doesNotMatch(sql,/grant\s+execute\s+on\s+function[^;]*\bto\s+authenticated/i);
});
test('Reality Chat requires two explicit owner clicks and cannot claim or execute from browser',()=>{
 const ui=readFileSync(new URL('../reality-chat-continuous-qualification-v1.js',import.meta.url),'utf8');
 const endpoint=readFileSync(new URL('../api/reality/personal-exact-business-effect-approval.js',import.meta.url),'utf8');
 assert.match(ui,/PREPARE_EXACT_BUSINESS_EFFECT/);
 assert.match(ui,/APPROVE_EXACT_BUSINESS_EFFECT/);
 assert.match(ui,/Approve exactly this one effect/);
 assert.match(ui,/stage\.addEventListener\('click'/);
 assert.match(ui,/approve\.addEventListener\('click'/);
 assert.doesNotMatch(ui,/claim_approved_business_original_effect_v1/);
 assert.match(endpoint,/assertSameOrigin\(req\)/);
 assert.match(endpoint,/authenticatedChatSession/);
 assert.match(endpoint,/VERCEL_ENV!=='preview'/);
 assert.match(endpoint,/model_execution_authorized:false/);
 assert.match(endpoint,/effect_executed:false/);
 assert.doesNotMatch(endpoint,/reality_claim_approved_business_original_effect_v1/);
});

test('signed worker preflights only the exact owner-approved original without reserving execution',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122004000_signed_worker_next_approved_business_effect_v1.sql',import.meta.url),'utf8');
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 const boundary=readFileSync(new URL('../src/reality-governed-shift-boundary-v1.js',import.meta.url),'utf8');
 assert.match(sql,/governed_preview_shift_worker_leases_v1/);
 assert.match(sql,/APPROVED_ONE_USE_NOT_EXECUTED/);
 assert.match(sql,/reality_read_owner_exact_business_effect_preflight_v1/);
 assert.match(sql,/registered_execution_adapter/);
 assert.match(sql,/effect_reserved',false/);
 assert.match(sql,/handler_installed_and_verified_by_read',false/);
 assert.doesNotMatch(sql,/\b(update|insert into|delete from)\s+reality_internal\./i);
 const lane=worker.match(/if\(process\.env\.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY===EXACT_BUSINESS_EFFECT_PREFLIGHT\)\{([\s\S]*?)\n  \}\n  if\(/)?.[1];
 assert.ok(lane,'the real signed worker must bind the exact preflight lane');
 assert.match(lane,/!canonicalEventRuntime\|\|claimedEvidenceCapability\|\|claimedParentStage\|\|claimedSourceAdmission/);
 assert.match(lane,/await readExactSignedBusinessEffectPreflight\(\{\s*db,delivery:governedWakeScope,claim:canonicalWakeClaim,\s*workerRunId:actualWorkerRunId,workerLeaseId:governedWakeClaimId\s*\}\)/);
 assert.match(lane,/handoff\.status!=='EXACT_APPROVED_BUSINESS_EFFECT_REGISTERED_HANDLER_REQUIRED'/);
 assert.match(lane,/!await attestCompletion\(db\)\|\|!await releaseCompletedWake\(db\)/);
 assert.match(lane,/return res\.status\(202\)\.json\(handoff\)/);
 assert.doesNotMatch(worker,/reality_(?:claim_approved_business_original_effect|read_next_signed_business_effect_handoff)_v1/);
 assert.match(boundary,/read_exact_signed_business_effect_preflight_v1/);
});

test('independent owner receipt readback resolves lost approval response without second approval click',()=>{
 const packet='22222222-2222-4222-8222-222222222222';
 const receipt={
  status:'OWNER_EXACT_BUSINESS_EFFECT_RECEIPT_READBACK',
  owner_id:owner,packet_id:packet,shift_id:'33333333-3333-4333-8333-333333333333',
  original_work_id:original,proposal_fingerprint:'sha256:'+'c'.repeat(64),
  authority_state:'APPROVED_ONE_USE_NOT_EXECUTED',
  approval_request_id:'44444444-4444-4444-8444-444444444444',
  approval_receipt_sha256:'sha256:'+'d'.repeat(64),
  approval_verified:true,effect_reserved:false,read_only:true,
  execution_authorized_by_read:false,provider_effect_performed:false,
  original_job_completed:false,production_changed:false
 };
 assert.equal(exactOwnerEffectReceiptReadback(receipt,owner,packet),true);
 assert.equal(exactOwnerEffectReceiptReadback({...receipt,owner_id:packet},owner,packet),false);
 assert.equal(exactOwnerEffectReceiptReadback({...receipt,approval_verified:false},owner,packet),false);
 assert.equal(exactOwnerEffectReceiptReadback({...receipt,effect_reserved:true},owner,packet),false);
 assert.equal(exactOwnerEffectReceiptReadback({...receipt,provider_effect_performed:true},owner,packet),false);
 assert.equal(exactOwnerEffectReceiptReadback({...receipt,
  status:'EXACT_BUSINESS_EFFECT_OWNER_PACKET_NOT_FOUND',approval_verified:false,
  effect_reserved:false},owner,packet),true);
});
test('owner receipt status is read-only and never discloses exact payload or grants provider permissions',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122005000_owner_business_effect_approval_independent_readback_v1.sql',import.meta.url),'utf8');
 const endpoint=readFileSync(new URL('../api/reality/personal-exact-business-effect-approval.js',import.meta.url),'utf8');
 const ui=readFileSync(new URL('../reality-chat-continuous-qualification-v1.js',import.meta.url),'utf8');
 assert.match(sql,/current_user<>'service_role'/);
 assert.match(sql,/EXACT_BUSINESS_EFFECT_OWNER_PACKET_NOT_FOUND/);
 assert.doesNotMatch(sql,/'effect_payload',p\.effect_payload/);
 assert.match(sql,/execution_authorized_by_read',false/);
 const postRead=endpoint.match(/const handoff=qualifyOwnerEffectHandoffReadback\(confirm,receipt,\{([\s\S]*?)\}\);\s*if\(!handoff\)[\s\S]*?return safe\(res,receipt\.status,200,handoff\);/);
 assert.ok(postRead,'approval must fail closed when exact receipt readback fails');
 assert.match(postRead[1],/\bowner,\s*packetId:body\.packet_id,requestId:body\.approval_request_id,\s*proposalFingerprint:body\.proposal_fingerprint/);
 const getRead=endpoint.match(/if\(req\.method==='GET'\)\{([\s\S]*?)\n  \}\n  const body=/)?.[1];
 assert.ok(getRead,'authenticated GET must have an independent read-only path');
 assert.match(getRead,/shiftRpc\(db,'reality_read_owner_exact_business_effect_receipt_v1'/);
 assert.match(getRead,/if\(!exactOwnerEffectReceiptReadback\(read,owner,req\.query\.packet_id\)\)/);
 assert.doesNotMatch(getRead,/\.\.\.read|\b(?:effect_payload|payload_text|target_ref|execution_authorized)\s*:/);
 assert.match(endpoint,/independent_approval_readback_verified:true/);
 assert.match(ui,/Check saved effect approval status/);
 assert.match(ui,/approval_verified===true/);
 assert.doesNotMatch(ui,/claim_approved_business_original_effect_v1/);
});

test('post-approval readback requires the exact receipt, request, packet and proposal, and cannot start execution',()=>{
 const ids={owner,packetId:good.packet_id,requestId:'44444444-4444-4444-8444-444444444444',
  proposalFingerprint:good.proposal_fingerprint};
 const receipt={approval_receipt_sha256:hash,original_work_id:original};
 const read={status:'OWNER_EXACT_BUSINESS_EFFECT_RECEIPT_READBACK',owner_id:owner,
  packet_id:ids.packetId,shift_id:good.shift_id,original_work_id:original,
  proposal_fingerprint:ids.proposalFingerprint,approval_request_id:ids.requestId,
  approval_receipt_sha256:hash,authority_state:'APPROVED_ONE_USE_NOT_EXECUTED',
  approval_verified:true,effect_reserved:false,read_only:true,execution_authorized_by_read:false,
  provider_effect_performed:false,original_job_completed:false,production_changed:false,
  effect_payload:'must stay private',target_ref:'must stay private'};
 assert.deepEqual(qualifyOwnerEffectHandoffReadback(read,receipt,ids),{
  packet_id:ids.packetId,original_work_id:original,approval_receipt_sha256:hash,
  independent_approval_readback_verified:true,itemized_owner_approval_recorded:true,
  effect_reserved:false,execution_started:false,provider_effect_performed:false,
  next_action:'SIGNED_WORKER_MUST_INDEPENDENTLY_RESERVE_EXACT_APPROVED_EFFECT'
 });
 for(const patch of [
  {owner_id:ids.requestId},{packet_id:ids.requestId},{approval_request_id:ids.packetId},
  {proposal_fingerprint:hash},{approval_receipt_sha256:ids.proposalFingerprint},
  {original_work_id:'work:'+'e'.repeat(32)},{execution_authorized_by_read:true},
  {provider_effect_performed:true},{read_only:false}
 ])assert.equal(qualifyOwnerEffectHandoffReadback({...read,...patch},receipt,ids),null);
 const reserved=qualifyOwnerEffectHandoffReadback({...read,
  authority_state:'PROVIDER_EFFECT_RESERVED_RECONCILE_ONLY',effect_reserved:true},receipt,ids);
 assert.equal(reserved.next_action,'RECONCILE_EXACT_EXISTING_RESERVATION_NO_REPLAY');
 assert.equal(reserved.execution_started,false);
});
