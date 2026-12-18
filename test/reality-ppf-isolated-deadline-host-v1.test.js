import test from 'node:test';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {configureIsolatedUniverseDeadline} from '../src/reality-ppf-isolated-deadline-host-v1.js';
import {bindDeadlineQualification} from '../src/reality-ppf-deadline-qualification-binding-v1.js';
import {DEADLINE_TOPIC} from '../src/reality-ppf-deadline-delivery-adapter-v1.js';
import {DEADLINE_CONFIRMATION_TOPIC} from '../src/reality-ppf-deadline-recoverable-ingress-v1.js';

const project='txqgqqievsttobujcsli';
const owner='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const source='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const id='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const sha='sha256:'+'a'.repeat(64);
const claim='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const digest=value=>'sha256:'+createHash('sha256').update(value).digest('hex');
const exactSource='supabase:reality_chat_messages:'+source;
const base=Date.parse('2026-12-16T01:00:00Z');
const url='https://'+project+'.supabase.co';
const env={
 VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_PERSONAL_CHAT_SUPABASE_URL:url,
 REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-only-not-a-real-key',
 REALITY_ISOLATE_UNIVERSE_DEADLINE_DELIVERY:JSON.stringify({owner,attestation:'b'.repeat(64)}),
 VERCEL_DEPLOYMENT_ID:'isolated_fixture'
};
const entry={status:'CURRENT',expectation:{expectationId:id,ownerId:owner,sourceId:source,
 dueAt:new Date(base).toISOString(),continuityHead:sha,expectationReceipt:sha,revision:1,
 kind:'OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE'}};

test('delivery mode cannot run on a different branch, production or a CEO rehearsal',async()=>{
 for(const override of [{VERCEL_ENV:'production'},{VERCEL_GIT_COMMIT_REF:'main'},
  {REALITY_ISOLATE_CEO_REVIEW_REHEARSAL:'configured'},{REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'wrongproject'}]){
  await assert.rejects(configureIsolatedUniverseDeadline({env:{...env,...override},
   makeQueue:async()=>assert.fail('unsafe environment acquired queue')}),/NOT_CONFIGURED/);
 }
});
test('existing authenticated queue passes the exact saved request to the private Ledger and does not manufacture a grant',async()=>{
 const payload=await scheduledPayload();
 const operations=[];
 const host=await configureIsolatedUniverseDeadline({
  env:{...env,OPENAI_API_KEY:'fixture'},now:()=>base+1000,readDatabase:()=>({project,url,strictSecrets:true,secretKey:'fixture'}),
  makeQueue:async()=>({handleNodeCallback:fn=>fn,send:async()=>assert.fail('this is a consumer, not a publisher')}),
  async fetchImpl(target,options){
   assert.equal(target,url+'/rest/v1/rpc/reality_isolate_universe_deadline_delivery_v1');
   const {p_capability,p_owner,p_op,p_args}=JSON.parse(options.body);
   assert.equal(p_capability,'b'.repeat(64));
   assert.equal(p_owner,owner);
   operations.push(p_op);
   let result;
   if(p_op==='read'){assert.deepEqual(p_args,[id]);result=entry;}
   if(p_op==='observe'){
    assert.deepEqual(p_args,[id,sha]);
    result={status:'OBSERVATION_RECORDED',receipt:sha,executionAuthorized:false,
     observedAt:new Date(base+1000).toISOString(),sourceCurrent:true};
   }
   if(p_op==='universe'){
    assert.equal(p_args[0],'claim');assert.equal(p_args[1],owner);assert.equal(p_args[2],id);
    result=null;
   }
   return {ok:true,json:async()=>result};
  }
 });
 assert.equal((await host.callback(payload,{topicName:DEADLINE_CONFIRMATION_TOPIC})).status,'UNIVERSE_DEADLINE_TOPIC_REJECTED');
 assert.deepEqual(operations,[]);
 const r=await host.callback(payload,{topicName:DEADLINE_TOPIC});
 assert.equal(r.universe_wake.status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(r.universe_wake.execution_authorized,false);
 assert.deepEqual(operations,['read','observe','read','universe']);
});

async function scheduledPayload(){
 let payload;
 const sdk=fn=>fn;
 await bindDeadlineQualification({
  environment:'preview',enabled:true,scope:'saved-request',now:()=>base-1000,
  ledger:{async query(sql){
   return {rows:[{value:sql.includes('publication')?{
    status:'PUBLICATION_PENDING',expectation_id:id,expectation_receipt_sha256:sha,message_id:'fixture',
    execution_authorized:false
   }:entry}]};
  }},queue:{handleNodeCallback:sdk,async send(_t,body){payload=body;return {messageId:'fixture'};}}
 }).publishSaved({ownerId:owner,sourceId:source,expectationId:id});
 assert.ok(payload);
 return payload;
}

test('isolated deadline uses the common reasoner against its exact saved expectation, never spends a second call on redelivery',async()=>{
 const payload=await scheduledPayload();
 const observationsAt=new Date(base+1000).toISOString();
 const dueAt=new Date(base).toISOString();
 const common={event_id:id,owner_id:owner,source_ref:exactSource,kind:'TEMPORAL_OBSERVATION',
  evidence_receipt_sha256:sha,read_only:true,execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,production_changed:false};
 const savedText='A replacement seal is expected at the receiving dock by the cutoff.';
 const savedExpectation={kind:'OWNER_RECORDED_EXPECTATION',known_at:new Date(base-60000).toISOString(),
  untrusted_text:savedText,truncated:false};
 let modelCalls=0,claims=0,records=0,receipt=null,observations=0;
 const config={
  now:()=>base+1000,readDatabase:()=>({project,url,strictSecrets:true,secretKey:'fixture'}),
  makeQueue:async()=>({handleNodeCallback:fn=>fn}),
  async fetchImpl(target,options){
   if(target==='https://api.openai.com/v1/responses'){
    modelCalls++;
    const body=JSON.parse(options.body);
    assert.equal(body.text.format.name,'reality_standalone_universe_inquiry');
    const input=JSON.parse(body.input.at(-1).content);
    const temporal=input.universe_ppf.temporal_observation;
    assert.equal(temporal.outcome_status,'UNKNOWN');
    assert.equal(temporal.non_occurrence_verified,false);
    assert.equal(temporal.saved_expectation,undefined);
    const evidence=JSON.parse(input.evidence[0].source.untrusted_observation);
    assert.deepEqual(evidence.saved_expectation,savedExpectation);
    assert.equal(evidence.non_occurrence_verified,false);
    const response={reason:'The expected seal has no independently known outcome.',evidence_ids:['evidence_1'],
     materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
     check_basis:{value:'NO_MATERIAL_CHANGE',mode:'defer',next_step:'',if_confirmed:'',
      if_not_confirmed:'',evidence_ids:['evidence_1']}};
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(response)})};
   }
   assert.equal(target,url+'/rest/v1/rpc/reality_isolate_universe_deadline_delivery_v1');
   const {p_op,p_args}=JSON.parse(options.body);
   let result;
   if(p_op==='read')result=entry;
   else if(p_op==='observe')result={status:observations++?'OBSERVATION_ALREADY_RECORDED':'OBSERVATION_RECORDED',
    receipt:sha,executionAuthorized:false,observedAt:observationsAt,sourceCurrent:true};
   else{
    const [phase,o,expectation,ref,observation,lease,basis,decision]=p_args;
    assert.deepEqual([o,expectation,ref,observation],[owner,id,exactSource,sha]);
    if(phase==='claim'){
     if(!receipt)claims++;
     result=receipt??{...common,claim_id:claim,scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
      model_inquiry_authorized:true,status:'UNIVERSE_EVIDENCE_WAKE_LEASED'};
    }else{
     assert.equal(lease,claim);
     if(phase==='read')result={...common,claim_id:claim,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[{owner_id:owner,source_read_authorized:true,source_ref:exactSource,observation_receipt_sha256:sha,
       evidence_basis_sha256:sha,known_at:observationsAt,effective_at:dueAt,saved_expectation:savedExpectation,
       temporal:{source_id:source,expectation_id:id,source_head_sha256:sha,expectation_receipt_sha256:sha,
        observation_receipt_sha256:sha,due_at:dueAt,known_at:observationsAt,source_current:true}}]};
     else{
      assert.equal(phase,'record');records++;
      assert.match(basis,/^sha256:[a-f0-9]{64}$/);
      assert.equal(JSON.parse(decision).mode,'defer');
      receipt={...common,claim_id:claim,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
       decision:JSON.parse(decision),basis_sha256:basis,decision_sha256:digest(decision),decision_receipt_sha256:sha};
      result=receipt;
     }
    }
   }
   return {ok:true,json:async()=>result};
  }
 };
 const paused=await configureIsolatedUniverseDeadline({...config,env});
 const metadata={topicName:DEADLINE_TOPIC};
 assert.equal((await paused.callback(payload,metadata)).status,'OBSERVATION_RECORDED');
 assert.deepEqual([modelCalls,claims,records],[0,0,0]);
 const active=await configureIsolatedUniverseDeadline({...config,env:{...env,OPENAI_API_KEY:'fixture'}});
 const first=await active.callback(payload,metadata);
 assert.equal(first.universe_wake.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(first.universe_wake.recovered,false);
 assert.equal((await active.callback(payload,metadata)).universe_wake.recovered,true);
 assert.deepEqual([modelCalls,claims,records],[1,1,1]);
});
