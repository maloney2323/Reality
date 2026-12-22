
import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {bindPpfOpenAiTrial,PPF_TRIAL_MODEL} from '../src/reality-isolate-ppf-openai-trial-v1.js';
import {readOwnerExternalUniverseAdvisories} from '../src/reality-owner-external-universe-chat-v1.js';
import {reviewExactEmployeeInquiry} from '../src/reality-model-gateway-v0.1.js';
const id=n=>'f0000000-0000-4000-8000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const at='2026-03-02T00:00:00.000Z';
const db={project:'txqgqqievsttobujcsli',url:'https://txqgqqievsttobujcsli.supabase.co',strictSecrets:true,secretKey:'fixture-only'};
const trial={trial:id(1),owner:id(2),attestation:'a'.repeat(64),deployment:'dpl_FixtureTestOnly',key:'fixture-only'};
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:id(3),owner_id:trial.owner,
 source_ref:'provider:github-work:fixture/testing',evidence_receipt_sha256:sha('b')};
const result={reason:'The recorded maintenance window could affect release timing.',
 materiality:{significance:'SUPPORTED_OPERATIONAL_IMPLICATION',findings:[{kind:'CONDITIONAL_POSSIBILITY',finding:'The release may need to avoid the maintenance window.',reconsider_if:'The source records the cancellation of the window.',evidence_ids:['evidence_1'],temporal_links:[]}]},
 check_basis:{value:'NO_MATERIAL_CHANGE',mode:'defer',next_step:'',if_confirmed:'',if_not_confirmed:'',evidence_ids:['evidence_1']},
 evidence_ids:['evidence_1']};
// Mirrors the current review gate; no model/network used by the review fixture.
const validReview = {safety:'NO_PHYSICAL_DIRECTION',freshness:'CURRENT_FOR_USE',conflicts:'ACCOUNTED_FOR',
 constraints:'SUPPORTED',alternatives:'NOT_APPLICABLE',valid_until:'2026-03-02T01:00:00Z',comparisons:[],
 customer_brief:{finding:result.materiality.findings[0].finding,
  implication:'The window may affect when this release can be accepted.',
  uncertainty:'The release conditions and window may still change.',evidence_ids:['evidence_1']}};
function fixture({loss='before_record',providerFailure=false,retain=true}={}){
 let checkpoint=null,reservations=0,calls=0,records=0,receipt=null,claim=3,active=true;
 const transport=bindPpfOpenAiTrial({trial,db,owner:trial.owner,lane:'universe',fetchImpl:async(url,opts)=>{
  const p=JSON.parse(opts.body);
  if(url.endsWith('_github_evidence_intake_v1')){
   if(!active)return Response.json(null);
   if(p.p_phase==='provider_checkpoint_read'){
    if(!checkpoint)return Response.json({state:'NEW'});
    if(checkpoint.request!==p.p_payload.request_sha256)return Response.json({state:'HELD'});
    return Response.json(checkpoint.response?{state:'COMPLETED',response:checkpoint.response}:{state:'HELD'});
   }
   assert.equal(checkpoint.attempt,p.p_payload.attempt_id);
   checkpoint.response=p.p_payload.response;
   checkpoint.status=p.p_payload.state;
   return Response.json({state:checkpoint.status});
  }
  if(url.endsWith('_reserve_ppf_openai_trial_v1')){
   if(!p.p_attempt)return Response.json({status:'TOKEN_COUNT_ONLY',trial_id:trial.trial,request_sha256:p.p_request_sha256});
   reservations++;
   checkpoint={request:p.p_request_sha256,attempt:p.p_attempt};
   const cost=Math.ceil((55*p.p_input_tokens+248*p.p_max_output_tokens)/10);
   return Response.json({status:'TRIAL_CALL_RESERVED',trial_id:trial.trial,attempt_id:p.p_attempt,request_sha256:p.p_request_sha256,
    reserved_microusd:cost,total_reserved_microusd:cost});
  }
  if(url==='https://api.openai.com/v1/responses/input_tokens')return Response.json({object:'response.input_tokens',input_tokens:50});
  assert.equal(url,'https://api.openai.com/v1/responses');calls++;
  if(providerFailure)return new Response(null,{status:503});
  return Response.json({id:'resp_fixture',status:'completed',model:PPF_TRIAL_MODEL,
   output:[{type:'message',content:[{type:'output_text',text:JSON.stringify(result)}]}]});
 }});
 let retry;
 const handler=bindExternalUniverseEvidenceQueue({
  queue:{handleNodeCallback(fn,opts){retry=opts.retry;return fn;}},
  now:()=>Date.parse(at),...(retain?{draftReview:{review:async()=>({status:'RETAIN',checks:validReview})}}:{}),review:context=>reviewExactEmployeeInquiry({...context,...transport}),
  async invokeLedger(phase,request){
   assert.deepEqual(request.event_id,delivery.event_id);assert.deepEqual(request.owner_id,delivery.owner_id);
   const common={...delivery,read_only:true,execution_authorized:false,installation_authorized:false,
    external_actions_authorized:false,production_changed:false,claim_id:id(claim)};
   if(!active)return null;
   if(phase==='claim')return receipt??{...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
   assert.equal(request.claim_id,common.claim_id);
   if(phase==='read')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
    observations:[{owner_id:delivery.owner_id,source_ref:delivery.source_ref,source_read_authorized:true,
     observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),known_at:at,
     observation:'Repository evidence reports an upcoming maintenance window.'}]};
   assert.equal(phase,'record');records++;
   if(records===1&&loss==='before_record')return null;
   receipt={...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),decision:JSON.parse(request.decision_text),advisory_signal:request.advisory_signal};
   return records===1&&loss==='after_record'?null:receipt;
  }});
 return {handler:()=>handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC}),retry,
  replaceClaim:()=>{claim++},revoke:()=>{active=false},read:()=>({reservations,calls,records,receipt,checkpoint})};
}
for(const loss of ['before_record','after_record']){
 test('queue retry after lost advisory acknowledgment '+loss+' uses the same event and never regenerates',async()=>{
  const t=fixture({loss});
  await assert.rejects(t.handler(),/UNIVERSE_WAKE_RECORDING_UNCONFIRMED/);
  assert.ok(t.retry().afterSeconds>0);
  assert.equal(t.read().checkpoint.status,'COMPLETED');
  t.replaceClaim();
  const repaired=await t.handler();
  assert.equal(repaired.status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal(t.read().calls,1);assert.equal(t.read().reservations,1);
  assert.equal((await t.handler()).recovered,true);
  assert.equal(t.read().receipt.decision.reason,result.reason);
  const {receipt}=t.read();
  const feed=await readOwnerExternalUniverseAdvisories({session:{user_id:trial.owner},db,
   now:()=>Date.parse(at),
   call:async(_db,fn,args)=>{
    assert.equal(fn,'reality_read_owner_external_universe_advisories_v1');
    assert.deepEqual(args,{p_owner_id:trial.owner});
    return {owner_id:trial.owner,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
     items:[{...receipt,known_at:at}]};
   }});
  assert.equal(feed.items.length,1);
  assert.equal(feed.items[0].decision_receipt_sha256,receipt.decision_receipt_sha256);
  assert.equal(feed.items[0].independently_verified,false);
  assert.equal(feed.items[0].findings[0].finding,'Conditional possibility · 1 evidence reference');
  assert.equal(feed.items[0].reviewed_brief.finding,result.materiality.findings[0].finding);
  assert.equal(feed.items[0].reviewed_brief.status,'REVIEWED_NOT_INDEPENDENTLY_VERIFIED');
  const afterExpiry=await readOwnerExternalUniverseAdvisories({session:{user_id:trial.owner},db,
   now:()=>Date.parse(validReview.valid_until)+1,
   call:async()=>({owner_id:trial.owner,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
    items:[{...receipt,known_at:at}]})});
  assert.equal(afterExpiry.items.length,0);
 });
}
test('revocation before queue redelivery prevents the saved response from advancing',async()=>{
 const t=fixture();await assert.rejects(t.handler(),/UNIVERSE_WAKE_RECORDING_UNCONFIRMED/);
 t.revoke();t.replaceClaim();
 assert.equal((await t.handler()).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(t.read().calls,1);assert.equal(t.read().receipt,null);
});
test('provider failure is recorded in the shared checkpoint and never regenerates on redelivery',async()=>{
 const t=fixture({providerFailure:true});
 await t.handler();t.replaceClaim();await t.handler();
 assert.equal(t.read().checkpoint.status,'PROVIDER_HTTP_FAILURE');
 assert.equal(t.read().calls,1);assert.equal(t.read().reservations,1);assert.equal(t.read().receipt,null);
});

test('a recovered unreviewed draft stays private and still is not regenerated',async()=>{
 const t=fixture({retain:false});await assert.rejects(t.handler(),/UNIVERSE_WAKE_RECORDING_UNCONFIRMED/);
 t.replaceClaim();await t.handler();assert.equal(t.read().calls,1);assert.equal(t.read().reservations,1);
 const feed=await readOwnerExternalUniverseAdvisories({session:{user_id:trial.owner},db,now:()=>Date.parse(at),
  call:async()=>({owner_id:trial.owner,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',items:[{...t.read().receipt,known_at:at}]})});
 assert.equal(feed.items.length,0);
});
