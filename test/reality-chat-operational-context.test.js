import test from 'node:test';
import assert from 'node:assert/strict';
import {workSnapshot,inspectionContext,fitOrdinaryRequest} from '../src/reality-chat-operational-context-v1.js';
import {shiftRpc} from '../src/reality-governed-shift-boundary-v1.js';
import {collectOptionalChatEvidence} from '../src/reality-chat-optional-evidence-v1.js';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
const owner=crypto.randomUUID();
const row={owner_id:owner,status:'OWNER_WORK_QUALIFICATION_STATUS_READ_ONLY',read_only:true,job_started:false,
 execution_authorized:false,installation_authorized:false,production_changed:false,pending_discoveries:3,
 discoveries_with_current_evidence_binding:1,qualified_evidence_jobs:0,active_shifts:0,saved_chat_review_packets:0,
 verified_original_completions:2,qualified_shift_proposals:null};
test('authenticated work read preserves unknowns, rejects another owner and does not imply execution',async()=>{
 const result=await shiftRpc({url:'https://mock.invalid',secretKey:'mock'},'reality_read_owner_work_qualification_status_v1',{p_owner:owner},{
  fetchImpl:async(url,options)=>{assert.deepEqual(JSON.parse(options.body),{p_owner:owner});return Response.json(row)}});
 const snapshot=workSnapshot(result,owner);
 assert.equal(snapshot.counts.active_shifts,0);
 assert.equal(snapshot.counts.qualified_shift_proposals,null);
 assert.equal(snapshot.counts.verified_original_completions,2);
 assert.ok(!JSON.stringify(snapshot).includes(owner));
 for(const change of [{execution_authorized:true},{owner_id:'wrong'},{active_shifts:null},{pending_discoveries:-1}]){
  assert.equal(workSnapshot({...row,...change},owner),null);
 }
});
test('failed reader stays unknown without losing a successful source',async()=>{
 const evidence=await collectOptionalChatEvidence([
 {id:'work_qualification',read:async()=>workSnapshot(row,owner),validate:Boolean,fallback:null},
 {id:'originals',read:async()=>{throw Error('secret')},validate:Boolean,fallback:null}]);
 const ctx=inspectionContext(evidence);
 assert.equal(ctx.work.counts.pending_discoveries,3);
 assert.equal(ctx.continuity_readback_available,false);
 assert.deepEqual(ctx.read_failures,[{reader:'originals',reason:'READ_UNAVAILABLE'}]);
 assert.ok(!JSON.stringify(ctx).includes('secret'));
});
test('oversized follow-up fits actual trial validator without replay or removing core evidence',async()=>{
 const input={authority:{granted:false},governed_signal:{packet_id:'keep'},system_context:{
  operational_inspection:inspectionContext({values:{work_qualification:workSnapshot(row,owner)},unavailable:['originals']}),
  universe_context_entries:[{event_kind:'unrelated',summary:'例'.repeat(35000)}],
  operational_assertion_reference_facts:[{id:'proof'}],conversation_continuity:{recent_exchanges:['one','two']}}};
 const payload={model:PPF_TRIAL_MODEL,max_output_tokens:2400,input:[{role:'system',content:'Read only'},
 {role:'user',content:[{type:'input_text',text:JSON.stringify(input)}]},{role:'user',content:'Which connection is missing?'}]};
 const project='txqgqqievsttobujcsli',calls=[];
 const {fetchImpl}=bindPpfOpenAiTrial({trial:{owner,trial:crypto.randomUUID()},owner,lane:'chat',
 ordinaryChat:{lease:crypto.randomUUID()},db:{strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'mock'},
 fetchImpl:async url=>{calls.push(url);return Response.json(null)}});
 const send=()=>fetchImpl('https://api.openai.com/v1/responses',{method:'POST',body:JSON.stringify(payload)});
 await assert.rejects(send(),/REQUEST_NOT_SUPPORTED/);assert.equal(calls.length,0);
 fitOrdinaryRequest(payload,input);
 const fitted=JSON.parse(payload.input[1].content[0].text);
 assert.equal(fitted.system_context.operational_inspection.work.counts.pending_discoveries,3);
 assert.equal(fitted.system_context.operational_assertion_reference_facts[0].id,'proof');
 assert.equal(fitted.governed_signal.packet_id,'keep');
 assert.equal(payload.input.at(-1).content,'Which connection is missing?');
 await assert.rejects(send(),/CAP_OR_AUTHORITY_UNAVAILABLE/);
 assert.equal(calls.length,1);assert.match(calls[0],/ordinary_chat_meter_v1$/);
 payload.input[2].content='a'.repeat(97000);
 assert.throws(()=>fitOrdinaryRequest(payload,input),/TOO_LARGE/);
});
