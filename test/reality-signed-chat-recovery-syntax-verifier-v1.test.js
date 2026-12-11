import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {parseOnlyModule,compareFrozenCandidateSyntax,reproduceFrozenBoundaryFailure,independentlyVerifySignedRecoverySyntax}
 from '../src/reality-signed-chat-recovery-syntax-verifier-v1.js';
const uuid=n=>'11111111-2222-4333-8444-'+String(n).padStart(12,'0');
const hash='sha256:'+'a'.repeat(64), sha='b'.repeat(40);
const work='work:'+'c'.repeat(32), target='src/recovery-fixture.js';
const baseline='export function validateClaim(){\n return true;\n}\n';
const find=' return true;\n',bad=' return true;\n}\n';
const bytes=Buffer.from(baseline),blob=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
const flags={installation_authorized:false,original_job_completed:false,production_changed:false};
const db={strictSecrets:true,project:'fixture'};
const env={VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'fixture',VERCEL_GIT_COMMIT_SHA:sha};
const q={status:'SIGNED_CHAT_RECOVERY_QUARANTINE_CANDIDATE_READ',trigger_id:uuid(1),original_work_id:work,
 target_review_receipt_sha256:hash,independent_target_review_verified:true,phase:'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED',
 spec_sha256:hash,release_sha:sha,...flags,candidate:{original_work_id:work,spec_sha256:hash,candidate_sha256:hash,
 base_sha:sha,source_blob_sha:blob,target_path:target,find,replace:bad}};
test('independent parser catches real duplicated brace, and never executes candidate code',()=>{
 assert.equal(parseOnlyModule('throw new Error("must not execute");'),'VALID_SYNTAX');
 assert.equal(parseOnlyModule('export function f(){} }'),'INVALID_SYNTAX');
 const proof=compareFrozenCandidateSyntax(baseline,find,bad);
 assert.equal(proof.candidate,'INVALID_SYNTAX');assert.equal(proof.candidate_executed,false);
 assert.equal(compareFrozenCandidateSyntax(baseline,find,' return false;\n').candidate,'VALID_SYNTAX');
 assert.equal(compareFrozenCandidateSyntax(baseline,'not present',bad),null);
 assert.equal(compareFrozenCandidateSyntax(baseline+baseline,find,bad),null);
 assert.equal(compareFrozenCandidateSyntax(baseline,find,bad,()=> 'PARSE_PROVIDER_UNAVAILABLE'),null);
});
test('same frozen source and actual signed worker record negative proof through existing ledger',async()=>{
 let calls=[];
 const result=await independentlyVerifySignedRecoverySyntax({db,env,shiftId:uuid(2),workerRunId:uuid(3),
  fetchImpl:async(url,options)=>{assert.match(url,/^https:\/\/api\.github\.com\/repos\/maloney2323\/Reality\/contents\//);
   assert.equal(options.method,'GET');assert.equal(options.headers.authorization,undefined);
   return {ok:true,json:async()=>({path:target,sha:blob,size:bytes.length,encoding:'base64',content:bytes.toString('base64')})}},
  call:async(_db,method,args)=>{calls.push(method);if(method.includes('read_next_'))return q;
   assert.equal(method,'reality_record_signed_chat_recovery_syntax_v1');
   assert.equal(args.p_candidate_sha256,hash);assert.equal(args.p_source_blob_sha,blob);
   assert.equal(args.p_proof.candidate,'INVALID_SYNTAX');assert.equal(args.p_proof.candidate_executed,false);
   return {status:'SIGNED_RECOVERY_INVALID_SYNTAX_SAME_ORIGINAL_RECOMPILED',
    original_work_id:work,trigger_id:q.trigger_id,syntax_receipt_sha256:hash,...flags};}});
 assert.equal(calls.length,2);assert.equal(result.status,'SIGNED_RECOVERY_INVALID_SYNTAX_SAME_ORIGINAL_RECOMPILED');
 assert.equal(result.full_goal_feature_accepted,false);assert.equal(result.installation_authorized,false);
});
test('modified source, production, unverified dependency and unavailable parser never write a proof',async()=>{
 for(const variant of ['blob','production','dependency','parser']){
  const result=await independentlyVerifySignedRecoverySyntax({db,env:variant==='production'?{...env,VERCEL_ENV:'production'}:env,
   shiftId:uuid(2),workerRunId:uuid(3),parse:variant==='parser'?()=> 'PARSE_PROVIDER_UNAVAILABLE':parseOnlyModule,
   call:async(_db,method)=>{assert.match(method,/read_next_/);return variant==='dependency'?{...q,independent_target_review_verified:false}:q;},
   fetchImpl:async()=>({ok:true,json:async()=>({path:target,sha:blob,size:bytes.length,encoding:'base64',
    content:variant==='blob'?Buffer.from('different bytes').toString('base64'):bytes.toString('base64')})})});
  assert.notEqual(result.status,'SIGNED_RECOVERY_INVALID_SYNTAX_SAME_ORIGINAL_RECOMPILED');
  assert.equal(result.installation_authorized,false);
 }
});
test('broker and ledger keep the old fenced candidate immutable and use a distinct quarantine reference',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122025030_signed_chat_recovery_independent_parse_v1.sql',import.meta.url),'utf8');
 const broker=readFileSync(new URL('../supabase/functions/reality-chat-recovery-quarantine-broker-v1/index.ts',import.meta.url),'utf8');
 const worker=readFileSync(new URL('../api/reality/governed-employee-shift-worker.js',import.meta.url),'utf8');
 for(const token of ['prior_qualification_receipt','prior_provider_effect_not_replayed','prior_syntax_epoch',
  'syntax_revision_epoch','-syntax-r1','security invoker','w.state=\'ACTIVE\'','p_worker_run_id','target_review_receipt_sha256'])
  assert.ok(sql.includes(token),token);
 assert.ok(broker.includes("s.phase==='SIGNED_CHAT_RECOVERY_PUBLISH_FENCED'||s.syntax_verified===true"));
 assert.ok(broker.includes("s.quarantine_epoch>0?'-syntax-r'+s.quarantine_epoch:''"));
 assert.ok(broker.includes('RECOVERY_FENCED_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY'));
 const universe=readFileSync(new URL('../src/reality-universe-interface-v1.js',import.meta.url),'utf8');
 const lane=universe.slice(universe.indexOf("if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE')"),
  universe.indexOf("if(env.REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY==='PREPARE_EXACT_VERIFIED_ORIGINAL_INSTALL_REVIEW')"));
 assert.match(worker,/Universe\.runClaimedSignedChatGoal\(chatAction\)/);
 assert.ok(lane.indexOf('await independentlyVerifySignedRecoverySyntax')>=0&&
  lane.indexOf('await independentlyVerifySignedRecoverySyntax')<lane.indexOf('await stageNextSignedChatRecoveryQuarantine'));
 const exact=readFileSync(new URL('../sql/reality-exact-signed-chat-goal-acceptance-v1.sql',import.meta.url),'utf8');
 assert.match(exact,/q->'syntax_verified' IS DISTINCT FROM 'true'::jsonb THEN RETURN NULL;END IF;/);
 assert.doesNotMatch(sql,/security definer|installation_authorized',true|original_job_completed',true/);
});

test('exact splice-boundary reproduction changes only the independently proven anchor, not model replacement',()=>{
 const substantive=' return false;\n}\n';
 const proof=reproduceFrozenBoundaryFailure(baseline,find,substantive);
 // A duplicated brace around an otherwise identical source is a no-op, not a repair.
 assert.equal(reproduceFrozenBoundaryFailure(baseline,find,bad),null);
 assert.equal(proof.classification,'DUPLICATED_FROZEN_CLOSING_DELIMITER');
 assert.equal(proof.boundary_line,'}\n');
 assert.equal(proof.additional_source_lines,1);
 assert.equal(proof.candidate_executed,false);assert.equal(proof.functional_acceptance_verified,false);
 assert.notEqual(proof.original_candidate_sha256,proof.corrected_candidate_sha256);
 assert.equal(proof.unchanged_replacement_sha256,'sha256:'+createHash('sha256').update(substantive).digest('hex'));
 assert.equal(reproduceFrozenBoundaryFailure(baseline,find,' return false;\n'),null);
 assert.equal(reproduceFrozenBoundaryFailure(baseline+baseline,find,bad),null);
 assert.equal(reproduceFrozenBoundaryFailure(baseline,find,' const x = ;\n}\n'),null);
 assert.equal(reproduceFrozenBoundaryFailure(baseline,find,' return true;\n }\n'),null);
 assert.equal(reproduceFrozenBoundaryFailure(baseline,find,bad,()=> 'PARSE_PROVIDER_UNAVAILABLE'),null);
});
test('exhausted same-original recovery becomes an evidence-bound incident, then distinct independent reproduction and recompile',()=>{
 const sql=readFileSync(new URL('../supabase/migrations/20261122032000_signed_chat_exhausted_syntax_investigation_v1.sql',import.meta.url),'utf8');
 const investigator=readFileSync(new URL('../src/reality-shift-continuity-auto-investigation-v1.js',import.meta.url),'utf8');
 const compiler=readFileSync(new URL('../src/reality-chat-new-development-worker-v1.js',import.meta.url),'utf8');
 for(const term of ['signed_chat_syntax_exhaustion_evidence_v1','SIGNED_CHAT_RECOVERY_SYNTAX_STALLED',
  'source_evidence=reality_internal.signed_chat_syntax_exhaustion_evidence_v1',
  'prior_provider_effect_not_replayed','j.investigated_at<sh.started_at',
  'prior_proof->>\'proposed_sha256\'=proof->>\'proposed_sha256\'',
  'independent_boundary_reproduction','syntax_investigation_receipt_sha256',
  'SIGNED_RECOVERY_SYNTAX_INVESTIGATION_RECOMPILED_SAME_ORIGINAL','-syntax-r','rev+1',
  'candidate_executed','new_original_admitted', 'FOR UPDATE'.toLowerCase()])assert.ok(sql.includes(term),term);
 assert.match(investigator,/SIGNED_CHAT_RECOVERY_SYNTAX_STALLED/);
 assert.match(investigator,/Two independently parsed candidates failed/);
 assert.match(compiler,/syntax_investigation_receipt_sha256/);
 assert.match(compiler,/visibleRanges:frozenExcerpt\.ranges/);
 assert.match(compiler,/next\.replace===derived\.replace/);
 assert.match(compiler,/parseOnlyModule\(next\.proposed\)==='VALID_SYNTAX'/);
 assert.doesNotMatch(sql,/security definer|installation_authorized',true|original_job_completed',true/i);
});

test('signed quarantine parses its own exact candidate before first publication and reconciles an existing fence without another parse',async()=>{
 const {Universe}=await import('../src/reality-universe-interface-v1.js');
 const owner=uuid(4),shift=uuid(5),run=uuid(6),lease=uuid(7),event=uuid(8);
 const cfg={...env,VERCEL_GIT_COMMIT_REF:'repair/fixture-signed-stage',
  REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
  REALITY_SIGNED_WORKER_TARGET_CAPABILITY_KEY:'STAGE_EXACT_SIGNED_CHAT_RECOVERY_QUARANTINE'};
 const current={...db,url:'https://fixture.supabase.co',secretKey:'fixture-inert-key-for-test-only'};
 const delivery={kind:'RESUME',owner_id:owner,shift_id:shift,event_id:event,release_sha:sha};
 const claim={...flags,status:'CANONICAL_GOVERNED_WAKE_DURABLY_CLAIMED',event_id:event,shift_id:shift,
  original_work_id:work,worker_run_id:run,execution_authorized:false};
 const release={status:'SIGNED_WORKER_RELEASE_WAKE_DURABLY_RECORDED',worker_run_id:run,shift_id:shift,release_sha:sha,release_activated:false};
 for(const mode of ['invalid','foreign','valid','fenced','fenced_unknown']){
  const seen=[];
  const result=await Universe.runClaimedSignedChatGoal({db:current,env:cfg,delivery,claim,release,runId:run,leaseId:lease,
   call:async(_db,method,args)=>{
    seen.push(method);assert.equal(args.p_event,event);assert.equal(args.p_lease,lease);
    if(method==='reality_read_exact_signed_chat_quarantine_v1')return {...q,owner_id:mode==='foreign'?uuid(9):owner,
     message_id:uuid(10),source_ref:'supabase:reality_chat_messages:'+uuid(10),quarantine_epoch:0,feature_epoch:0,
     phase:mode.startsWith('fenced')?'SIGNED_CHAT_RECOVERY_PUBLISH_FENCED':'SIGNED_CHAT_RECOVERY_TARGET_REVIEWED',
     candidate:{...q.candidate,replace:mode==='valid'?' return false;\n':bad}};
    if(method==='reality_observe_exact_fenced_chat_transition_v1'){
     assert.equal(mode,'fenced_unknown');
     return {...flags,status:'EXACT_SIGNED_FENCED_TRANSITION_OBSERVED',wake_event_id:event,
      incident_id:uuid(12),original_work_id:work,evidence_sha256:hash,durable_chat_goal_receipt_reobserved:true,
      provider_effect_known:false,provider_effect_replayed:false,execution_authorized:false};
    }
    assert.equal(method,'reality_record_exact_signed_chat_recovery_syntax_v1');
    assert.equal(args.p_candidate_sha256,hash);
    assert.equal(args.p_proof.candidate_executed,false);
    return {...flags,original_work_id:work,trigger_id:q.trigger_id,syntax_receipt_sha256:hash,
     status:args.p_proof.candidate==='VALID_SYNTAX'?'SIGNED_RECOVERY_PARSE_ONLY_VERIFIED':'SIGNED_RECOVERY_INVALID_SYNTAX_SAME_ORIGINAL_RECOMPILED'};
   },
   fetchImpl:async(url,opts)=>{
    seen.push(opts.method);
    if(opts.method==='GET')return {ok:true,json:async()=>({path:target,sha:blob,size:bytes.length,encoding:'base64',content:bytes.toString('base64')})};
    assert.equal(opts.method,'POST');
    assert.match(url,/reality-chat-recovery-quarantine-broker-v1$/);
    assert.equal(JSON.parse(opts.body).event_id,event);
    if(mode==='fenced_unknown')return {ok:true,json:async()=>({...flags,status:'RECOVERY_FENCED_PROVIDER_EFFECT_UNVERIFIED_NO_REPLAY',
     broker_read_only_diagnosis:'GITHUB_READBACK_NOT_VERIFIED',provider_effect_settled:false,write_replay_authorized:false,
     source_installed:false,feature_acceptance_verified:false,independent_ci_verified:false,new_shift_started:false})};
    return {ok:true,json:async()=>({...flags,status:'SIGNED_CHAT_RECOVERY_QUARANTINE_PROVIDER_RECEIPTED',
     original_work_id:work,trigger_id:q.trigger_id,quarantine_receipt_sha256:hash,artifact_commit_sha:sha,
     pr_url:'https://github.com/maloney2323/Reality/pull/1',provider_readback_verified:true,wake_event_id:event,
     durable_quarantine_receipt_reobserved:true,source_installed:false,feature_acceptance_verified:false,
     independent_ci_verified:false,new_shift_started:false})};
   }});
  const read='reality_read_exact_signed_chat_quarantine_v1',record='reality_record_exact_signed_chat_recovery_syntax_v1';
  assert.deepEqual(seen,{foreign:[read],invalid:[read,'GET',record],valid:[read,'GET',record,'POST'],fenced:[read,read,'POST'],
    fenced_unknown:[read,read,'POST','reality_observe_exact_fenced_chat_transition_v1']}[mode]);
  if(mode==='fenced_unknown')assert.equal(result.status,'EXACT_SIGNED_FENCED_TRANSITION_OBSERVED');
  assert.equal(result.installation_authorized,false);
  assert.equal(result.original_job_completed,false);
 }
});
