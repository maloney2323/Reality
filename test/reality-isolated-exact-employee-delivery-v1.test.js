import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindIsolatedExactEmployeeDelivery} from '../src/reality-isolated-exact-employee-delivery-v1.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const hash=s=>createHash('sha256').update(s).digest('hex');
const at=Date.parse('2026-12-19T00:00:00Z');
const config={owner:id(1),scope_revision:sha('a'),delivery_seed:'b'.repeat(64),expires_at:new Date(at+60000).toISOString()};
const project='txqgqqievsttobujcsli';
const url='https://'+project+'.supabase.co';
const auth={url};
const db={url,project,secretKey:'fixture-only',strictSecrets:true};
const event=(n)=>({kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:config.owner,event_id:id(n),
 source_ref:'provider:reality-employee-work:'+hash('employee-reference-'+n),
 evidence_receipt_sha256:'sha256:'+hash('receipt-'+n)});
const metadata={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};

test('one passive deployment can route later exactly admitted employee events and recover the original advisory',async()=>{
 const accepted=[event(3),event(4)];
 const saved=new Map();
 const reviews=[];
 const invokeLedger=bindIsolatedExactEmployeeDelivery({config,auth,db,now:()=>at,
  async fetchImpl(endpoint,{body}){
   assert.equal(endpoint,url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1');
   const r=JSON.parse(body),p=r.p_payload;
   const exact=accepted.find(x=>x.event_id===p.event_id&&x.source_ref===p.source_ref&&
    x.owner_id===p.owner_id&&x.evidence_receipt_sha256===p.evidence_receipt_sha256);
   if(!exact)return {ok:true,json:async()=>null};
   assert.equal(r.p_scope_revision,config.scope_revision);
   assert.equal(r.p_capability,hash('reality-employee-work:'+config.delivery_seed+':'+p.event_id));
   const common={...exact,claim_id:id(5),read_only:true,execution_authorized:false,installation_authorized:false,
    external_actions_authorized:false,production_changed:false};
   let result;
   if(r.p_phase==='claim')result=saved.get(p.event_id)??{...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
   if(r.p_phase==='read')result={...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
    observations:[{owner_id:p.owner_id,source_ref:p.source_ref,source_read_authorized:true,
     observation_receipt_sha256:p.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),
     known_at:new Date(at).toISOString(),observation:'An employee reported a provisional evidence gap.'}]};
   if(r.p_phase==='record'){
    result={...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:p.basis_sha256,decision_sha256:p.decision_sha256,decision_receipt_sha256:sha('d'),
     decision:JSON.parse(p.decision_text)};
    saved.set(p.event_id,result);
   }
   return {ok:true,json:async()=>result};
  }});
 const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},invokeLedger,now:()=>at,
  review:async input=>{
   assert.equal('objective' in input,false);
   reviews.push(input.evidence);
   return {mode:'defer',reason:'This provisional employee report does not establish an outcome.',
    next_step:'',evidence_ids:['evidence_1']};
  }});
 for(const notice of accepted){
  assert.equal((await handler(notice,metadata)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal((await handler(notice,metadata)).recovered,true);
 }
 await handler({...accepted[1],evidence_receipt_sha256:sha('f')},metadata);
 await handler(event(9),metadata);
 assert.equal(reviews.length,2);
 assert.equal(saved.size,2);
});

test('misbound isolate, owner, scope family, phase or expiry reaches no Ledger endpoint',async()=>{
 let calls=0, now=at;
 const opts={config,auth,db,now:()=>now,fetchImpl:async()=>{calls++;return {ok:true,json:async()=>null}}};
 assert.equal(bindIsolatedExactEmployeeDelivery({...opts,db:{...db,project:'wrong'}}),null);
 const invoke=bindIsolatedExactEmployeeDelivery(opts);
 const x=event(3);
 assert.equal(invoke('claim',{...x,owner_id:id(99)}),null);
 assert.equal(invoke('claim',{...x,source_ref:'provider:github-work:maloney2323/Reality'}),null);
 assert.equal(invoke('recheck_ready',x),null);
 assert.equal(invoke('standing_recover',x),null);
 now+=60000;
 assert.equal(invoke('record',x),null);
 assert.equal(calls,0);
});

test('publisher retries the same admitted notice and leaves unconfirmed delivery unacknowledged',async()=>{
 const x=event(3);
 let failFirst=true, confirmed=false, revoked=false, acknowledgements=0;
 const sent=[];
 const worker=bindIsolatedExactEmployeeDelivery({config,auth,db,now:()=>at,queue:{
  async send(topic,notice,options){
   sent.push({topic,notice,options});
   if(failFirst){failFirst=false;throw Error('simulated acceptance loss');}
   return {messageId:'accepted-one'};
  }
 },async fetchImpl(endpoint,{body}){
  assert.match(endpoint,/reality_isolated_exact_employee_publication_v1$/);
  const {p_payload,p_phase}=JSON.parse(body);
  assert.deepEqual(p_payload,x);
  if(p_phase==='ack'){confirmed=true;acknowledgements++;}
  return {ok:true,json:async()=>revoked?null:{delivery:x,execution_authorized:false,
   status:confirmed?'EXACT_EMPLOYEE_EVENT_PUBLISHED':'EXACT_EMPLOYEE_EVENT_PENDING'}};
 }});
 await assert.rejects(worker.publish(x),/simulated acceptance loss/);
 assert.equal(acknowledgements,0);
 revoked=true;
 assert.equal(await worker.publish(x),null);
 assert.equal(sent.length,1);
 revoked=false;
 assert.equal((await worker.publish(x)).status,'EXACT_EMPLOYEE_EVENT_PUBLISHED');
 assert.equal(acknowledgements,1);
 assert.deepEqual(sent[0],sent[1]);
 assert.equal(sent[1].options.idempotencyKey,'external-universe-evidence:'+x.event_id);
 await worker.publish(x);
 assert.equal(sent.length,2);
});

test('actual isolated queue configuration reaches only the existing exact Ledger for a new employee notice',async()=>{
 const {configureIsolatedExternalUniverse}=await import('../src/reality-isolated-external-universe-host-v1.js');
 const x=event(3);
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'fixture-preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'demo-test-receipt-key',REALITY_STANDALONE_OPENAI_API_KEY:'unused-fixture-only',
  REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY:JSON.stringify(config)};
 const calls=[];
 const wiring={env,now:()=>at,makeQueue:()=>({handleNodeCallback:fn=>fn,send:()=>assert.fail('unexpected send')}),
  readDatabase:()=>db,fetchImpl:async(endpoint,{body})=>{
   assert.equal(endpoint,url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1');
   calls.push(JSON.parse(body));
   return {ok:true,json:async()=>null};
  }};
 const host=await configureIsolatedExternalUniverse(wiring);
 assert.equal(typeof host.publishEmployeeEvidence,'function');
 await host.callback(event(3),metadata);
 await host.callback(event(4),metadata);
 await host.callback({...event(5),owner_id:id(99)},metadata);
 assert.deepEqual(calls.map(r=>r.p_payload.event_id),[id(3),id(4)]);
 assert.equal(calls[0].p_payload.source_ref,x.source_ref);
 assert.ok(calls.every(r=>r.p_phase==='claim'));
 await assert.rejects(configureIsolatedExternalUniverse({...wiring,env:{...env,VERCEL_ENV:'production'}}),
  /NOT_CONFIGURED/);
});

test('authenticated employee ingress admits one durable parent and redelivery recovers the same child after a dropped send',async()=>{
 const x=event(7);
 const cap=hash('reality-employee-work:'+config.delivery_seed+':'+x.event_id);
 let accepted=false, interrupt=true, brokerCalls=0;
 const sends=[];
 const queue={handleNodeCallback:fn=>fn,async send(topic,notice,options){
  sends.push({notice,options});
  if(notice.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&interrupt){
   interrupt=false;throw Error('simulated dropped child queue acceptance');
  }
  return {messageId:'fixture-accepted'};
 }};
 const broker=bindIsolatedExactEmployeeDelivery({config,auth,db,queue,now:()=>at,async fetchImpl(endpoint,{body}){
  assert.match(endpoint,/reality_isolated_exact_employee_publication_v1$/);
  brokerCalls++;
  const result=JSON.parse(body);
  assert.equal(result.p_capability,cap);
  assert.deepEqual(result.p_payload,x);
  if(result.p_phase==='ack')accepted=true;
  return {ok:true,json:async()=>({status:accepted?'EXACT_EMPLOYEE_EVENT_PUBLISHED':'EXACT_EMPLOYEE_EVENT_PENDING',
   delivery:x,execution_authorized:false})};
 }});
 assert.equal(await broker.enqueue(x,'0'.repeat(64)),null);
 assert.equal(brokerCalls,0);
 assert.equal((await broker.enqueue(x,cap)).status,'EMPLOYEE_EVIDENCE_PARENT_ACCEPTED');
 assert.equal(sends[0].options.idempotencyKey,'employee-evidence-publication:'+x.event_id);
 const worker=bindExternalUniverseEvidenceQueue({queue,invokeLedger:()=>assert.fail('publication is not a model call'),
  publishEmployeeEvidence:broker.publish,now:()=>at});
 await assert.rejects(worker(sends[0].notice,metadata),/dropped child queue acceptance/);
 assert.equal(accepted,false);
 assert.equal((await worker(sends[0].notice,metadata)).status,'EXACT_EMPLOYEE_EVENT_PUBLISHED');
 assert.deepEqual(sends[1],sends[2]);
 await worker(sends[0].notice,metadata);
 assert.equal(sends.length,3);
});

test('initial queue acceptance is retried once on the same identity only while authority remains current',async()=>{
 const x=event(8),cap=hash('reality-employee-work:'+config.delivery_seed+':'+x.event_id);
 for(const revoke of [false,true]){
  let claims=0;const sent=[];
  const worker=bindIsolatedExactEmployeeDelivery({config,auth,db,now:()=>at,queue:{async send(topic,data,options){
   sent.push({data,options});
   if(sent.length===1)throw Error('first submission unconfirmed');
   return {messageId:'fixture-accepted'};
  }},async fetchImpl(){
   claims++;
   return {ok:true,json:async()=>revoke&&claims===2?null:{
    status:'EXACT_EMPLOYEE_EVENT_PENDING',delivery:x,execution_authorized:false}};
  }});
  const result=await worker.enqueue(x,cap);
  assert.equal(claims,2);
  if(revoke){assert.equal(result,null);assert.equal(sent.length,1);}
  else{assert.equal(result.status,'EMPLOYEE_EVIDENCE_PARENT_ACCEPTED');assert.deepEqual(sent[0],sent[1]);}
 }
});
