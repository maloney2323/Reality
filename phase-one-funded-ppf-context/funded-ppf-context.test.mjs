import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindFundedSameScopePpfContext as bind} from './bind-funded-same-scope-ppf-context.draft.mjs';
import {projectExternalOutcomeExperience} from '../qualified-runtime/src/reality-learning-chain-v0.1.js';
const sha=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const now='2026-12-23T16:45:00Z',as_known_at='2026-12-23T16:35:00Z';
const delivery={owner_id:'01234567-2222-3333-4444-222222222222',event_id:'a1234567-2222-3333-4444-222222222222',
 source_ref:'provider:reality-employee-work:synthetic',evidence_receipt_sha256:sha('observation')};
const claim={claim_id:'b1234567-2222-3333-4444-222222222222',snapshot_sha256:sha('checkpoint')};
const scope={owner_id:delivery.owner_id,approval_receipt_sha256:sha('approval')};
const exact={...delivery,claim_id:claim.claim_id};
const row={...delivery,observation_receipt_sha256:delivery.evidence_receipt_sha256,source_read_authorized:true,known_at:as_known_at,observation:'Exact current inventory observation'};
const evidence={...exact,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',read_only:true,execution_authorized:false,
 model_inquiry_authorized:true,observations:[row]};
const prior={...delivery,read_only:true,execution_authorized:false,independently_verified:false,
 anchor_receipt_sha256:sha('prior observation'),decision_receipt_sha256:sha('earlier advisory'),
 known_at:'2026-12-23T16:00:00Z',findings:[{kind:'prior advisory hypothesis'}]};
const o={owner_id:delivery.owner_id,source_ref:delivery.source_ref,observation_id:'a1234567-2222-3333-4444-333333333333',
  receipt_sha256:sha('prior evidence'),source_read_authorized:true,claim:'Prior reconciliation counted the discrepancy',
  known_at:'2026-12-23T16:00:00Z',effective_at:'2026-12-23T15:55:00Z'};
const v={owner_id:delivery.owner_id,source_ref:'provider:independent:synthetic',verification_id:'b1234567-2222-3333-4444-333333333333',
 target_observation_id:o.observation_id,target_receipt_sha256:o.receipt_sha256,receipt_sha256:sha('independent proof'),source_read_authorized:true,
 schema:'reality-independent-external-outcome-readback-v1',read_only:true,execution_authorized:false,standing:'CURRENT_VERIFIED',
 disposition:'CONFIRMED',target_claim_sha256:sha(JSON.stringify(o.claim)),verified_at:'2026-12-23T16:03:00Z',known_at:'2026-12-23T16:09:00Z'};
const item={observation:o,verification:v};
const offer={offer_ref:sha('forecast opportunity'),evidence_id:'evidence_1',outcome_claim:row.observation,
 available_until:'2026-12-23T17:00:00Z',execution_authorized:false};
const native={...exact,status:'EXACT_FUNDED_PPF_CONTEXT_CURRENT',snapshot_sha256:claim.snapshot_sha256,
 approval_receipt_sha256:scope.approval_receipt_sha256,
 context_sha256:sha('native scope and exact context'),as_known_at,prior_findings:prior,external_experiences:[item],
 experience_basis_sha256:sha('exact experiences'),durable_experience_stamp_sha256:sha('exact experience stamp'),
 forecast_offer:offer,new_source_access_authorized:false,execution_authorized:false,read_only:true};
const fresh={...evidence,selected_option_id:'read_1',selected_observation:{...row,observation:'Authorized selected current check'}};
const harness=(initial=native)=>{
 let current=initial,reads=0;
 const ports=bind({scope,delivery,claim,readNativeCurrentContext:async()=>{reads++;return current;},
  projectExperience:projectExternalOutcomeExperience,now:()=>Date.parse(now)});
 return {ports,set:x=>{current=x;},reads:()=>reads};
};
test('reopens existing typed context slots while preserving exact fresh-read anchor',async()=>{
 const f=harness();
 const p=await f.ports.projectRead(exact,evidence);
 assert.equal(p.prior_findings,prior);assert.deepEqual(p.external_experiences,[item]);assert.equal(p.forecast_offer,offer);
 const selected={...exact,evidence_option_id:'read_1'};
 const follow=await f.ports.projectRead(selected,fresh);
 assert.equal(follow.selected_observation,fresh.selected_observation);
 assert.deepEqual(follow.external_experiences,p.external_experiences);
 assert.equal((await f.ports.currentNativeFence(exact)).ppf_context_sha256,native.context_sha256);
});
test('invalid/cross-owner or replacement approval never produces source access',async()=>{
 const f=harness();
 assert.equal(await f.ports.projectRead({...exact,owner_id:'01234567-2222-3333-4444-333333333333'},evidence),null);assert.equal(f.reads(),0);
 f.set({...native,approval_receipt_sha256:sha('stale')});
 assert.equal(await f.ports.projectRead(exact,evidence),null);
 f.set({...native,new_source_access_authorized:true});
 assert.equal(await f.ports.projectRead(exact,evidence),null);
 f.set({...native,prior_findings:{...prior,source_ref:'provider:other:unknown'}});
 assert.equal(await f.ports.projectRead(exact,evidence),null);
});
test('unknown history is not invented and non-authorized forecast remains absent',async()=>{
 const f=harness({...native,prior_findings:null,external_experiences:[],experience_basis_sha256:null,forecast_offer:null});
 const r=await f.ports.projectRead(exact,evidence);
 assert.deepEqual(r.external_experiences,[]);assert.equal(r.prior_findings,null);assert.equal(Object.hasOwn(r,'forecast_offer'),false);
});
test('later or withdrawn verification, shifted basis, or expired opportunity holds before retry',async()=>{
 const f=harness();
 assert.ok(await f.ports.projectRead(exact,evidence));
 f.set({...native,external_experiences:[{...item,verification:{...v,known_at:'2026-12-23T16:40:00Z'}}]});
 assert.equal(await f.ports.projectRead(exact,evidence),null);
 f.set({...native,context_sha256:sha('new basis')});
 assert.equal(await f.ports.currentNativeFence(exact),null);
 f.set({...native,forecast_offer:{...offer,available_until:'2026-12-23T16:44:00Z'}});
 assert.equal(await f.ports.currentNativeFence(exact),null);
 f.set(null);
 assert.equal(await f.ports.projectRead(exact,evidence),null);
});
test('selected read and forecast cannot manufacture a new original anchor',async()=>{
 const f=harness();
 assert.equal(await f.ports.projectRead({...exact,evidence_option_id:'read_1'},fresh),null);
 const other={...evidence,observations:[{...row,observation:'not the independently permitted forecast anchor'}]};
 assert.equal(await f.ports.projectRead(exact,other),null);
});
