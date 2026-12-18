import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {validateExactUniqueDevelopmentPatch}
 from '../src/reality-chat-new-development-worker-v1.js';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const sql=read('../supabase/migrations/20261122005500_signed_chat_recovery_source_revision_retry_v1.sql');
const worker=read('../api/reality/governed-employee-shift-worker.js');
const model=read('../src/reality-chat-new-development-worker-v1.js');
const universe=read('../src/reality-universe-interface-v1.js');
const exactSql=read('../sql/reality-exact-signed-chat-goal-acceptance-v1.sql');
const boundary=read('../src/reality-governed-shift-boundary-v1.js');
test('independent exact-source validator allows one valid frozen edit',()=>{
 const src='export function original(){return "old";}\n';
 const v=validateExactUniqueDevelopmentPatch(src,{
  find:'function original(){return "old";}',
  replace:'function original(){return "new";}',
  reason:'Repair a bounded existing source operation'
 });
 assert.equal(v.ok,true);
 assert.equal(v.reason,'EXACT_UNIQUE_FROZEN_PATCH_VERIFIED');
 assert.equal(v.proposed,'export function original(){return "new";}\n');
});
test('reject fabricated, duplicate, malformed and identical model patches',()=>{
 const src='const actualUniqueValue = 123456;\nconst repeatedBlock = "a";\nconst repeatedBlock = "a";\n';
 const data=[
  {find:'const notInFrozenSource = 123456;',replace:'const notInFrozenSource = 123457;',reason:'Bounded update to frozen source'},
  {find:'const repeatedBlock = "a";',replace:'const repeatedBlock = "b";',reason:'Bounded update to frozen source'},
  {find:'const actualUniqueValue = 123456;',replace:'const actualUniqueValue = 123456;',reason:'Bounded update to frozen source'},
  {find:'const actualUniqueValue = 123456;',replace:'const bad = "\\0";',reason:'Bounded update to frozen source'}
 ];
 for(const choice of data)assert.equal(
  validateExactUniqueDevelopmentPatch(src,choice).ok,false);
});
test('one verifier-guided model correction, never open ended or model authority',()=>{
 assert.match(model,/role:'patch_line_correction'/);
 assert.match(model,/if\(!derived\.ok\)/);
 assert.match(model,/MODEL_REPEATED_INVALID_LINE_SPAN/);
 assert.match(model,/JSON\.stringify\(raw\.choice\)/);
 assert.match(model,/deriveExactPatchFromFrozenLineSpan\(/);
 assert.match(model,/if\(!derived\.ok\)\s*fail\('MODEL_FROZEN_LINE_SPAN_INVALID'\)/);
 assert.match(model,/if\(!checked\.ok\)\s*fail\('MODEL_BOUNDED_UNIQUE_CODE_CHANGE_NOT_VERIFIED'\)/);
 assert.match(model,/Buffer\.from\(text,'utf8'\)\.length!==bytes\.length/);
 assert.match(model,/text\.includes\('\\0'\)/);
});
test('prior failure memory cannot requeue the same source release or replay arbitrary errors',()=>{
 for(const x of [
  "current_user<>'service_role'",
  "phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED'",
  "'MODEL_BOUNDED_UNIQUE_CODE_CHANGE_NOT_VERIFIED'",
  "source_env_fingerprint'",
  'is distinct from p_release_sha',
  "recovery_revision_count')::integer,0)=0",
  "qualified_candidate is null",
  "quarantine_receipt_sha256 is null",
  "w.message_sha256=pg_catalog.encode(pg_catalog.sha256(",
  "w.development->>'phase'='CI_VERIFIED'",
  "w.development->>'original_work_id'=q.original_work_id",
  "recovery_spec_sha256 is distinct from",
  "SIGNED_CHAT_RECOVERY_SAME_ORIGINAL_REQUEUED_ON_CHANGED_RELEASE",
  "negative_capability_memory",
  "'max_retries_after_revision',1",
  "'installation_authorized',false","'original_job_completed',false",
  "'production_changed',false"
 ]) assert.ok(sql.includes(x),x);
 assert.match(sql,/revoke all on function public\.reality_requeue_signed_chat_recovery_after_upgrade_v1/);
 assert.match(sql,/grant execute on function public\.reality_requeue_signed_chat_recovery_after_upgrade_v1/);
 assert.ok(sql.includes("qualification_receipt=coalesce(qualification_receipt,'{}'::jsonb)||pg_catalog.jsonb_build_object("),
  'corrective claim MUST preserve prior anti-thrashing memory and retry count');
 assert.doesNotMatch(sql,/INSERT INTO reality_internal\.genuine_capability_queue_v1|INSERT INTO public\.reality_chat_messages|new_shift_started',true/i);
});
test('changed-source retry travels through exact signed Universe draft claim, not a global worker retry',()=>{
 assert.match(worker,/Universe\.runClaimedSignedChatGoal\(/);
 assert.match(universe,/generateNextSignedChatDevelopmentDraft\(\{db,env,workerRunId:runId,recoveryMode:true,\s*expectedSignedWake:/);
 assert.match(model,/reality_claim_exact_signed_chat_recovery_draft_v1/);
 const exact=exactSql.slice(exactSql.indexOf('FUNCTION reality_internal.claim_signed_chat_recovery_draft_scoped_v1('),
  exactSql.indexOf('FUNCTION public.reality_claim_exact_signed_chat_recovery_draft_v1('));
 for(const condition of ["b is not null AND phase='SIGNED_CHAT_RECOVERY_MODEL_REJECTED'",
  "trigger_id=(b->'approved_scope'->>'attempt_id')::uuid","original_work_id=b->>'original_work_id'",
  "source_env_fingerprint'<>p_release_sha","'recovery_revision_count',1","'prior_rejection_sha256',rejection_sha",
  'phase=q.phase and claim_id is not distinct from q.claim_id'])
  assert.ok(exact.includes(condition),condition);
 assert.match(boundary,/claim_exact_signed_chat_recovery_draft_v1/);
});
