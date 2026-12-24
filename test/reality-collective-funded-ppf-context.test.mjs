import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import test from 'node:test';
import {buildCollectiveWorkInquiryPacket} from '../src/build-collective-work-inquiry.mjs';
import {bindCollectiveWorkPpf} from '../src/run-collective-work-ppf.mjs';
import {inspectSignalIntegrity as inspect} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
const hash=v=>'sha256:'+createHash('sha256').update(v).digest('hex');
const uid=i=>'00000000-0000-0000-0000-'+String(i).padStart(12,'0');
const now='2026-12-23T22:00:00Z', then='2026-12-23T20:00:00Z';
const scope={owner_id:uid(1),inventory_sha256:hash('inventory'),deployment_id:'dpl_testonly',trial_id:uid(2),
 approval_receipt_sha256:hash('approval'),capability:'c'.repeat(64)};
const fixture=()=>{
 const snapshot={status:'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',execution_authorized:false,job_readiness_verified:false,
  approval_receipt_sha256:scope.approval_receipt_sha256,archive_receipt_sha256:hash('archive'),
  manifest_sha256:hash('manifest'),snapshot_sha256:hash('snapshot'),observed_at:now,
  members:Array.from({length:128},(_,i)=>({title:'Finding '+i,source_family:'case',
   first_discovered_at:then,member_sha256:hash('member'+i),evidence_sha256:hash('evidence'+i),
   disposition:i<65?'NEEDS_CURRENT_VALIDATION':'SETTLED_NO_REPLAY'}))};
 snapshot.ppf_context={...scope,status:'EXACT_FUNDED_COLLECTIVE_PPF_CONTEXT_CURRENT',read_only:true,
  execution_authorized:false,new_source_access_authorized:false,as_known_at:now,context_sha256:hash('context'),
  manifest_sha256:snapshot.manifest_sha256,archive_receipt_sha256:snapshot.archive_receipt_sha256,snapshot_sha256:snapshot.snapshot_sha256,
  entries:[{member_sha256:hash('member64'),kind:'VERIFIED_EXPERIENCE',record_receipt_sha256:hash('receipt'),known_at:then,
   statement:'An independently checked former outcome confirms recovery; current applicability remains unknown.'}]};
 return snapshot;
};
test('history rides its unchanged page and crosses the first cleaner without changing routing',()=>{
 const snapshot=fixture();
 const packet=buildCollectiveWorkInquiryPacket({snapshot,inspect,observedAt:now,scope});
 assert.equal(packet.evidence.length,8);
 const row=JSON.parse(packet.evidence[7].observation);
 assert.equal(row.authorized_historical_context[0].applies_to_reference,'w065');
 assert.equal(row.authorized_historical_context[0].kind,'VERIFIED_EXPERIENCE');
 assert.equal(packet.signal_receipts[7].digest,hash(JSON.stringify(packet.evidence[7].observation)));
 assert.equal(packet.ppf_context_sha256,snapshot.ppf_context.context_sha256);
 assert.equal(packet.citations.length,65);
 assert.equal(packet.execution_authorized,false);
 assert.equal(packet.job_readiness_verified,false);
 assert.ok(!packet.evidence[7].observation.includes(hash('receipt')));
});
test('scope substitution, future-known history, and settled evidence do not pass',()=>{
 for(const alter of [
  s=>{s.ppf_context.owner_id=uid(3);}, s=>{s.ppf_context.inventory_sha256=hash('other');},
  s=>{s.ppf_context.context_sha256='';},s=>{s.ppf_context.entries[0].known_at='2026-12-24T20:00:00Z';},
  s=>{s.ppf_context.entries[0].member_sha256=hash('member66');}
 ]){
  const snapshot=fixture();alter(snapshot);
  assert.equal(buildCollectiveWorkInquiryPacket({snapshot,inspect,observedAt:now,scope}),null);
 }
});
test('optional rollout preserves legacy packet, explicit rollout does not degrade silently',async()=>{
 const snapshot=fixture();delete snapshot.ppf_context;
 const legacy=buildCollectiveWorkInquiryPacket({snapshot,inspect,observedAt:now});
 assert.equal(legacy.evaluation_scope,'COLLECTIVE_INDEX_ONLY');
 const run=bindCollectiveWorkPpf({readNativeSnapshot:async()=>snapshot,requireContext:true,
  invokePermit:async()=>assert.fail('no permit'),inspect,validateDecision:()=>assert.fail('no decision'),
  existingPpfReview:async()=>assert.fail('no reasoning without authorized context'),apiKey:'fixture'});
 assert.equal((await run(scope)).status,'COLLECTIVE_SNAPSHOT_NOT_ADMITTED');
});
test('context is carried through permit phases, final cleaner, and output, and withdrawal is held',async()=>{
 for(const withdraw of [false,true]){
  const snapshot=fixture(),calls=[],seen=[]; let reads=0;
  const run=bindCollectiveWorkPpf({readNativeSnapshot:async()=>++reads===2&&withdraw?
   {...snapshot,ppf_context:null}:snapshot,requireContext:true,apiKey:'fixture',
   inspect:x=>{seen.push(x.source);return inspect(x);},validateDecision:x=>x,
   invokePermit:async p=>{
    calls.push(p.p_phase);
    assert.equal(p.p_ppf_context_sha256,snapshot.ppf_context.context_sha256);
    if(p.p_phase==='preflight')return {status:'WORK_BATCH_TOKEN_COUNT_ONLY',model_call_allowed:false};
    if(p.p_phase==='reserve')return {status:'WORK_BATCH_MODEL_CALL_RESERVED',model_call_allowed:true,
     execution_authorized:false,attempt_id:p.p_attempt,trial_id:p.p_trial,event_id:p.p_trial,request_sha256:p.p_request};
    return {status:'WORK_BATCH_MODEL_RESPONSE_SAVED',attempt_id:p.p_attempt,model_call_allowed:false};
   },
   fetchImpl:async url=>Response.json(url.endsWith('/input_tokens')?{object:'response.input_tokens',input_tokens:10}:
    {id:'resp_fixture',status:'completed',model:'gpt-5.4-2026-03-05',output:[],usage:{input_tokens:5,output_tokens:2}}),
   existingPpfReview:async ({evidence,fetchImpl,model})=>{
    const rv=await fetchImpl('https://api.openai.com/v1/responses',{method:'POST',redirect:'error',body:JSON.stringify({
     model,store:false,max_output_tokens:30,text:{format:{name:'reality_standalone_universe_inquiry',strict:true}},
     input:[{role:'system',content:'fixture'},{role:'user',content:JSON.stringify({evidence})}]
    })});
    assert.equal(rv.ok,true);return {findings:[]};
   }
  });
  const v=await run(scope);
  assert.deepEqual(calls,['preflight','reserve','record']);
  assert.equal(seen.at(-1),'MODEL_INVESTIGATION');
  assert.equal(v.status,withdraw?'COLLECTIVE_PPF_CONTEXT_CHANGED':'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED');
  assert.equal(v.ppf_context_sha256,withdraw?undefined:snapshot.ppf_context.context_sha256);
  assert.equal(v.execution_authorized,false);
 }
});