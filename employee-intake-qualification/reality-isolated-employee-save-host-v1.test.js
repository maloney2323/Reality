import assert from 'node:assert/strict';
import test from 'node:test';
import {createHash} from 'node:crypto';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';
import {EMPLOYEE_SAVE_KIND,EMPLOYEE_SAVE_TOPIC} from '../src/reality-isolated-employee-save-continuation-v1.js';

test('configured preview binds the original writer and publisher to retry of the same parent',async()=>{
 const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
 const sha=c=>'sha256:'+c.repeat(64);
 const hash=s=>createHash('sha256').update(s).digest('hex');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const seed='b'.repeat(64),owner_id=id(1),intent_id=id(2),scope_revision=sha('a');
 const source_ref='provider:reality-employee-work:'+'b'.repeat(64);
 const scoped={kind:EMPLOYEE_SAVE_KIND,owner_id,intent_id,source_ref};
 const prepared={...scoped,intent_receipt_sha256:sha('c'),execution_authorized:false,status:'EMPLOYEE_SAVE_PREPARED'};
 const child={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id,source_ref,event_id:id(3),evidence_receipt_sha256:sha('d')};
 const input={...scoped,expected_revision:sha('e'),update:{title:'Changed exact item',
  evidence_sha256:sha('f'),source_observed_at:'2026-12-19T11:00:00Z'}};
 const now=()=>Date.parse('2026-12-19T12:00:00Z');
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'dpl_queue_first_fixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-chat-seal-value',REALITY_STANDALONE_OPENAI_API_KEY:'fixture-no-calls',
  REALITY_ISOLATE_EXACT_EMPLOYEE_DELIVERY:JSON.stringify({owner:owner_id,scope_revision,delivery_seed:seed,
   expires_at:'2026-12-19T13:00:00Z',queue_first_save:true})};
 const cap=hash('reality-employee-save:'+seed+':'+intent_id);
 const db={project,url,strictSecrets:true,secretKey:'fixture-not-secret'};
 const pending=[];let attempted=0,saves=0,published=false,prepareCalls=0;
 const makeQueue=()=>({
  handleNodeCallback(fn,{retry}){
   return async ()=>{
    const parent=pending.shift();
    assert.equal(parent.topic,EMPLOYEE_SAVE_TOPIC);
    try{return await fn(parent.notice,{topicName:parent.topic});}
    catch(error){assert.equal(retry().afterSeconds,35);pending.push(parent);return {status:'RETRY'};}
   };
  },
  async send(topic,notice,opts){
   if(notice.kind===EMPLOYEE_SAVE_KIND){pending.push({topic,notice});return {messageId:'parent'};}
   assert.deepEqual(notice,child);
   assert.equal(opts.idempotencyKey,'external-universe-evidence:'+child.event_id);
   if(++attempted===1)throw Error('first child never accepted');
   return {messageId:'same-child'};
  }
 });
 const fetchImpl=async(endpoint,{body})=>{
  const x=JSON.parse(body);
  if(endpoint===url+'/rest/v1/rpc/reality_isolated_employee_save_continuation_v1'){
   assert.equal(x.p_capability,cap);assert.equal(x.p_scope_revision,scope_revision);
   if(x.p_phase==='prepare'){prepareCalls++;assert.deepEqual(x.p_payload,input);}
   if(x.p_phase==='commit'){
    if(!saves)saves++;
    return {ok:true,json:async()=>({...prepared,status:'EMPLOYEE_SAVE_COMMITTED',delivery:child})};
   }
   return {ok:true,json:async()=>prepared};
  }
  assert.equal(endpoint,url+'/rest/v1/rpc/reality_isolated_exact_employee_publication_v1');
  assert.equal(x.p_capability,hash('reality-employee-work:'+seed+':'+child.event_id));
  assert.deepEqual(x.p_payload,child);
  if(x.p_phase==='ack')published=true;
  return {ok:true,json:async()=>({status:published?'EXACT_EMPLOYEE_EVENT_PUBLISHED':'EXACT_EMPLOYEE_EVENT_PENDING',
    delivery:child,execution_authorized:false})};
 };
 const host=await configureIsolatedExternalUniverse({env,now,makeQueue,fetchImpl,readDatabase:()=>db});
 assert.equal(await host.enqueueEmployeeSave(input,'0'.repeat(64)),null);
 assert.equal(prepareCalls,0);
 assert.equal((await host.enqueueEmployeeSave(input,cap)).status,'EMPLOYEE_SAVE_QUEUED_NOT_YET_CONFIRMED');
 assert.equal(saves,0);assert.equal(prepareCalls,1);
 assert.equal((await host.callback()).status,'RETRY');
 assert.equal((await host.callback()).status,'EMPLOYEE_SAVE_PUBLISHED');
 assert.equal(saves,1);assert.equal(prepareCalls,1);assert.equal(published,true);
});
