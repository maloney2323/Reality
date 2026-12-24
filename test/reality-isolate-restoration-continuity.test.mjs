// No-credit composition rehearsal. Native queue, settlement, and authorization
// readbacks below are synthetic ports. This does not demonstrate live activation,
// owner execution approval, automatic recovery, settlement, or learning writes.
import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,sign} from 'node:crypto';
import {bindIsolatedApprovedWorkBatchQueue,APPROVED_WORK_BATCH_WAKE_KIND}
 from '../src/reality-isolated-approved-work-batch-queue-v1.js';
import {verifyIndependentProviderOutcome,canonicalProviderOutcomeReceipt}
 from '../src/reality-final-loop-provider-outcome-proof-v1.js';
import {projectVerifiedSettlementLearning,createUniverseLearningUpdate}
 from '../src/reality-learning-chain-v0.1.js';
import {projectGuardedUniverseExperience}
 from '../src/reality-final-loop-universe-feedback-v1.js';
import {buildCollectiveWorkInquiryPacket} from '../src/build-collective-work-inquiry.mjs';
import {inspectSignalIntegrity} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';

const uuid=x=>x.repeat(8)+'-'+x.repeat(4)+'-4'+x.repeat(3)+'-8'+x.repeat(3)+'-'+x.repeat(12);
const sha=x=>'sha256:'+x.repeat(64);
const owner=uuid('a'),shift=uuid('b'),root=uuid('c'),verifier=uuid('d');
const outcome=uuid('e'),settlement=uuid('f'),retn=uuid('1'),parent=uuid('2'),worldline=uuid('3');
const oldApproval=sha('4'),newApproval=sha('5'),inventory=sha('6'),source='https://github.com/maloney2323/Reality/pull/307';
const original='work:'+'a'.repeat(32), current='dpl_fixtureCurrent', time='2026-12-23T22:00:00Z';
const topic='reality-universe-external-evidence-v1';
const originalPins=Array.from({length:40},(_,i)=>'sha256:'+i.toString(16).padStart(64,'0'));
const approval=(deployment_id,approval_receipt_sha256)=>({kind:APPROVED_WORK_BATCH_WAKE_KIND,owner_id:owner,
 deployment_id,inventory_sha256:inventory,approval_receipt_sha256,after_event:null});
const event={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:owner,event_id:uuid('9'),
 source_ref:'provider:reality-employee-work:'+'b'.repeat(64),evidence_receipt_sha256:sha('b')};

test('same-checkpoint queue refuses old authority and does not publish through a held archive',async()=>{
 let currentConsent=false,revalidationProven=false;
 const calls=[],existingCheckpoint={inventory_sha256:inventory,originalApproval:oldApproval,pins:originalPins.slice()};
 const published=new Set();
 const bound=bindIsolatedApprovedWorkBatchQueue({
  owner,preview:current,queue:{send:async()=>assert.fail('no new wake needed in this fixture')},
  readNotices:async wake=>{
   assert.equal(wake.inventory_sha256,existingCheckpoint.inventory_sha256);
   return published.has(event.event_id)?[]:[event];
  },
  prepareApprovedArchive:async wake=>{
   calls.push('archive');
   assert.equal(wake.inventory_sha256,existingCheckpoint.inventory_sha256);
   assert.equal(wake.approval_receipt_sha256,newApproval);
   assert.deepEqual(existingCheckpoint.pins,originalPins);
   if(!revalidationProven)return {status:'ARCHIVE_EXACT_SNAPSHOT_HOLD',execution_authorized:false};
   return {status:'ARCHIVE_SIGNED_DISPATCH_RECOVERED',archive_receipt_sha256:sha('7'),
    dispatch_receipt_sha256:sha('8'),execution_authorized:false};
  },
  publishOriginal:async e=>{
   calls.push('publish');assert.deepEqual(e,event);assert.equal(published.has(e.event_id),false);
   published.add(e.event_id);return {status:'EXACT_EMPLOYEE_EVENT_PUBLISHED',execution_authorized:false};
  },
  funded:{
   resolve:async wake=>currentConsent&&wake.approval_receipt_sha256===newApproval?
    {trial_id:uuid('8'),approval_receipt_sha256:newApproval,execution_authorized:false}:null,
   investigate:async wake=>{
    calls.push('advisory');assert.equal(wake.inventory_sha256,inventory);
    return {status:'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED',resolved_originals:0,
     execution_authorized:false,job_readiness_verified:false};
   },
   save:async()=>({status:'COLLECTIVE_ADVISORY_DURABLY_SAVED'})
  }
 });
 const run=wake=>bound.deliverAuthenticated(wake,{topicName:topic});
 assert.equal((await run(approval('dpl_fixtureEarlier',oldApproval))).status,'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED');
 assert.equal((await run(approval(current,newApproval))).status,'EXACT_WORK_BATCH_WAKE_NOT_ADMITTED');
 assert.deepEqual(calls,[]);
 currentConsent=true;
 assert.equal((await run(approval(current,newApproval))).status,'EXACT_WORK_BATCH_HELD_FOR_EVIDENCE_RECONCILIATION');
 assert.deepEqual(calls,['archive']);
 revalidationProven=true;
 assert.equal((await run(approval(current,newApproval))).count,1);
 assert.equal((await run(approval(current,newApproval))).count,0);
 assert.equal(calls.filter(x=>x==='publish').length,1);
 assert.deepEqual(existingCheckpoint.pins,originalPins);
});

const scope={provider_id:'fixture-provider',owner_id:owner,shift_id:shift,original_work_id:original,
 reservation_receipt_sha256:sha('1'),effect_id:uuid('4'),attempt_nonce:uuid('5'),payload_sha256:sha('2')};
const challenge=uuid('6');
const pair=generateKeyPairSync('ed25519');
const pem=pair.publicKey.export({type:'spki',format:'pem'});
const signed=(overrides={})=>{
 const receipt={schema:'reality-provider-attempt-observation-v1',...scope,challenge,state:'COMMITTED',sequence:1,
  effect_count:1,committed_attempt_nonce:scope.attempt_nonce,observed_at:time,...overrides};
 const signature=sign(null,Buffer.from(canonicalProviderOutcomeReceipt(receipt)),pair.privateKey).toString('base64');
 return {receipt,signature};
};
const check=envelope=>verifyIndependentProviderOutcome({envelope,expected:scope,challenge,trustedPublicKey:pem,now:Date.parse(time)});
const facts=()=>({owner_id:owner,shift_id:shift,original_work_id:original,source_ref:source,
 source_outcome_event_id:outcome,parent_settlement_receipt_id:settlement,independent_verifier_worker_run_id:verifier,
 verification_status:'VERIFIED',observation:'ORIGINAL_INDEPENDENTLY_SETTLED',result:'SUCCESS',expected:true,
 policy_mutation_authorized:false,capability_improvement_measured:false,execution_authorized:false,production_changed:false});
const anchor=()=>({schema:'reality-verified-experience-anchor-v1',owner_id:owner,shift_id:shift,continuity_root_id:root,
 original_work_id:original,source_ref:source,source_outcome_event_id:outcome,parent_settlement_receipt_id:settlement,
 independent_verifier_worker_run_id:verifier,return_event_id:retn,parent_event_id:parent,worldline_id:worldline,
 content_sha256:sha('3'),lineage_sha256:sha('4'),prior_lineage_sha256:sha('5'),assertion_time:time,effective_time:time,
 read_only:true,execution_authorized:false,policy_mutation_authorized:false});

test('provider observation is independent but is not a canonical settlement or authority',()=>{
 const proof=check(signed());
 assert.equal(proof.status,'PROVIDER_EFFECT_COMMITTED_VERIFIED');
 assert.equal(proof.original_job_completed,false);
 assert.equal(proof.execution_authorized,false);
 assert.equal(proof.replay_authorized,false);
 assert.equal(check(signed({original_work_id:'work:'+'b'.repeat(32)})).provider_outcome_verified,false);
 assert.equal(check(signed({attempt_nonce:uuid('7')})).provider_outcome_verified,false);
 assert.equal(projectVerifiedSettlementLearning({experience:proof,anchor:anchor(),ownerId:owner,shiftId:shift,rootId:root}).learning_delta,null);
});

test('current Continuity plus exact settlement becomes factual context, not a measured learning gain',()=>{
 const e=facts(),a=anchor();
 assert.equal(projectVerifiedSettlementLearning({experience:e,anchor:{...a,parent_settlement_receipt_id:uuid('7')},
  ownerId:owner,shiftId:shift,rootId:root}).learning_delta,null);
 const lesson=projectVerifiedSettlementLearning({experience:e,anchor:a,ownerId:owner,shiftId:shift,rootId:root});
 assert.equal(lesson.status,'LEARNING_DELTA_DERIVED_FROM_DURABLE_VERIFIED_SETTLEMENT');
 assert.equal(lesson.derived_delta_persisted,false);
 assert.equal(lesson.next_qualification_application_verified,false);
 assert.equal(lesson.capability_improvement_measured,false);
 const update=createUniverseLearningUpdate({verifiedOutcome:lesson.verified_outcome,learningDelta:lesson.learning_delta,
  bitemporalLedgerEntry:{ledger_entry_hash:sha('6')},cognitiveStateId:'fixture-state'});
 assert.equal(update.kind,'UNIVERSE_LEARNING_UPDATE');
 assert.equal(update.continuity_root_id,root);
 assert.equal(update.learning_delta_hash,lesson.learning_delta.learning_delta_hash);

 const continuity={owner_id:owner,shift_id:shift,continuity_root_id:root,continuity_head_sha256:sha('7'),revision:4,
  read_only:true,execution_authorized:false,transition_committed:false,original_job_completed:false};
 const guard={...continuity,status:'FINAL_LOOP_SHARED_CONTINUITY_GUARD_VERIFIED_READ_ONLY',observation_sha256:sha('8'),handoffs:[
  {source_ref:source,original_work_id:original,continuity_identity_verified:true,qualifier_digest_verified:true,
   independent_original_outcome_verified:true,universe_return_verified:true,execution_authorized:false}
 ]};
 const feedback={...continuity,status:'FINAL_LOOP_UNIVERSE_CONTINUITY_FEEDBACK_VERIFIED_READ_ONLY',
  shared_continuity_guard_crosschecked:true,observations:[{
   source_kind:'CANONICAL_FINAL_LOOP_ATOMIC_UNIVERSE_SETTLEMENT_READBACK',source_ref:source,original_work_id:original,
   entry_id:'reality:final-loop:universe:'+outcome,original_job_completed:true,independent_original_settlement_verified:true,
   execution_authorized:false,installation_authorized:false,production_changed:false,
   verified_experience:{...e,learning_status:'RECORDED',signal_cleaner_transformation_receipt_id:'tr:'+'c'.repeat(32),
    signal_cleaner_claims_truth:false,learning_chain_projection:lesson}
 }]};
 assert.equal(projectGuardedUniverseExperience({ownerId:owner,feedback,guard:{...guard,revision:3}}).verified_experiences.length,0);
 const returned=projectGuardedUniverseExperience({ownerId:owner,feedback,guard,sourceRef:source}).verified_experiences;
 assert.equal(returned.length,1);
 assert.equal(returned[0].disposition,'HISTORICAL_VERIFIED_SETTLEMENT_DO_NOT_REPLAY');
 assert.equal(returned[0].next_qualification_application_verified,false);

 // Fixture stands in for a NEW exact owner-reviewed context grant. A canonical
 // settlement readback alone would not authorize this admission in production.
 const next={owner_id:owner,inventory_sha256:sha('a'),deployment_id:current,trial_id:uuid('8'),approval_receipt_sha256:sha('8')};
 const snapshot={status:'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',execution_authorized:false,job_readiness_verified:false,
  approval_receipt_sha256:next.approval_receipt_sha256,archive_receipt_sha256:sha('9'),
  manifest_sha256:sha('b'),snapshot_sha256:sha('c'),observed_at:'2026-12-24T00:00:00Z',
  members:Array.from({length:128},(_,i)=>({title:'Finding '+i,source_family:'case',first_discovered_at:time,
   member_sha256:'sha256:'+(1000+i).toString(16).padStart(64,'0'),evidence_sha256:sha('d'),
   disposition:i<55?'NEEDS_CURRENT_VALIDATION':'SETTLED_NO_REPLAY'}))};
 assert.equal(buildCollectiveWorkInquiryPacket({snapshot,scope:next,observedAt:snapshot.observed_at,inspect:inspectSignalIntegrity}),null);
 snapshot.ppf_context={...next,status:'EXACT_FUNDED_COLLECTIVE_PPF_CONTEXT_CURRENT',read_only:true,
  execution_authorized:false,new_source_access_authorized:false,as_known_at:snapshot.observed_at,context_sha256:sha('e'),
  manifest_sha256:snapshot.manifest_sha256,archive_receipt_sha256:snapshot.archive_receipt_sha256,snapshot_sha256:snapshot.snapshot_sha256,
  entries:[{member_sha256:null,kind:'VERIFIED_EXPERIENCE',record_receipt_sha256:sha('f'),known_at:time,
   statement:'A separate historical original was independently settled; this does not authorize replay.'}]};
 const packet=buildCollectiveWorkInquiryPacket({snapshot,scope:next,observedAt:snapshot.observed_at,inspect:inspectSignalIntegrity});
 assert.equal(JSON.parse(packet.evidence[0].observation).authorized_historical_context[0].kind,'VERIFIED_EXPERIENCE');
 assert.equal(packet.routed_count,55);
 assert.equal(packet.execution_authorized,false);
 assert.equal(packet.job_readiness_verified,false);
});