import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn,spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {discoveryQuestionRequestId} from '../src/reality-owner-external-universe-chat-v1.js';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import chat from '../api/reality/personal-chat.js';
import {establishVerifiedPasskeySession} from '../src/reality-private-chat-auth-v0.1.js';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

import {GITHUB_CAPTURE_KIND,GITHUB_COLLECTION} from '../src/reality-isolate-github-discovery-intake-v1.js';

const durableDraft=process.env.PPF_DURABLE_DRAFT_FIXTURE==='1';
const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const id=n=>'a0000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=c=>'sha256:'+c.repeat(64);
const quote=x=>"'"+String(x).replaceAll("'","''")+"'";
const j=x=>quote(JSON.stringify(x))+'::jsonb';
const psql=(...args)=>{
 assert.equal(process.env.PGHOST,'127.0.0.1');
 assert.equal(process.env.PGDATABASE,'reality_isolate_discovery_overlay_fixture');
 const r=spawnSync('psql',['-X','-qAt','-v','ON_ERROR_STOP=1',...args],{encoding:'utf8'});
 assert.equal(r.status,0,r.stderr||r.error?.message);
 return r.stdout.trim();
};
const sql=x=>psql('-c',x);
const rpc=x=>JSON.parse(sql('SET ROLE service_role; SELECT '+x)||'null');
const apiResponse=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(s){this.code=s;return this;},json(x){this.data=x;return this;}});

test('GitHub public collection reaches objective-free Universe, signed-in Reality Chat and the shared trial meter',async()=>{
 const owner=id(1),other=id(5),captureId=id(38),laterCapture=id(39),revokedCapture=id(40),midReadCapture=id(41),afterWithdrawal=id(42),sameWithdrawnCapture=id(43);
 const source=GITHUB_COLLECTION;
 const repoApi='https://api.github.com/repos/maloney2323/Reality',repoWeb='https://github.com/maloney2323/Reality';
 let version=1,sourceReads=0,loseInitialPublication=true,firstDecisionReceipt='',withdrawnEvidenceReceipt='';
 const sends=[];
 let revokeDuringRead=false;
 const githubFixtures=(u,o)=>{
  sourceReads++;
  assert.equal(o.method,'GET');assert.equal(o.redirect,'error');assert.equal(o.headers.authorization,undefined);
  const created='2026-08-01T10:00:00Z',updated='2026-08-02T10:01:00Z';
  const row=(n,title,path,state)=>({number:n,title,state,created_at:created,updated_at:updated,
   closed_at:state==='closed'?updated:null,merged_at:null,labels:[],repository_url:repoApi,
   html_url:repoWeb+'/'+path+'/'+n,base:{repo:{id:1388852445,full_name:'maloney2323/Reality'}},body:'Public fixture only.'});
  if(u===repoApi){
   if(revokeDuringRead)sql('UPDATE reality_internal.isolate_github_evidence_capture_intents_v1 SET revoked_at=clock_timestamp() WHERE capture_id='+quote(midReadCapture));
   return Response.json({id:1388852445,full_name:'maloney2323/Reality',private:false,visibility:'public'});
  }
  if(u.startsWith(repoApi+'/issues?'))return Response.json([row(81,version===1?'Packing route labels':version===2?'Packing route labels revised':'Packing route labels confirmed in staging','issues','open')]);
  if(u.startsWith(repoApi+'/pulls?'))return Response.json([row(82,'Inbound workflow note','pull','closed')]);
  assert.fail('Unexpected GitHub endpoint');
 };
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'dpl_DisposableDiscoveryFixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',REALITY_UNIVERSE_PERSISTENCE_KEY:'fixture-only',
  REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,
  REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url};
 const trialId=id(91),trialAttestation='7'.repeat(64);
 const trialEnv={REALITY_ISOLATE_PPF_OPENAI_TRIAL:JSON.stringify({trial:trialId,owner,attestation:trialAttestation,count_is_free:true}),
  REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY:'sk-fixture_not_a_provider_key'};
 const old=new Map([...Object.keys(env),...Object.keys(trialEnv),'REALITY_ISOLATE_GITHUB_DISCOVERY'].map(k=>[k,process.env[k]])),fetchBefore=globalThis.fetch;
 Object.assign(process.env,env);
 let modelCalls=0,draftCalls=0,reviewCalls=0,reviewReadiness=0,durableClaims=0,receiptReads=0,explanations=0;
 let challengedAnchor=null;
 const providerUrl='https://api.openai.com/v1/responses',supabaseMeter=url+'/rest/v1/rpc/reality_isolate_reserve_ppf_openai_trial_v1';
 const countRequests=[];
 const meterRpc=o=>{
  const a=JSON.parse(o.body),lit=x=>x==null?'NULL':typeof x==='number'?String(x):quote(x);
  return Response.json(rpc('public.reality_isolate_reserve_ppf_openai_trial_v1('+
   [a.p_capability,a.p_trial,a.p_owner,a.p_deployment,a.p_lane,a.p_attempt,a.p_request_sha256,a.p_input_tokens,a.p_max_output_tokens].map(lit).join(',')+')'));
 };
 const count=o=>{
  assert.equal(o.headers.authorization,'Bearer '+trialEnv.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY);
  const normalized=JSON.parse(o.body);assert.equal(normalized.model,'gpt-5.4-2026-03-05');
  assert.equal(normalized.max_output_tokens,undefined);assert.equal(normalized.store,undefined);
  countRequests.push(normalized);
  return Response.json({object:'response.input_tokens',input_tokens:1000});
 };
 const generation=o=>{
  assert.equal(o.headers.authorization,'Bearer '+trialEnv.REALITY_ISOLATE_PPF_OPENAI_TRIAL_KEY);
  const data=JSON.parse(o.body),{max_output_tokens,service_tier,store,...prompt}=data;
  assert.equal(service_tier,'default');assert.equal(store,false);assert.deepEqual(prompt,countRequests.shift());
  return data;
 };
 const cfg={env,makeQueue:()=>({handleNodeCallback:f=>f,send:async(topic,notice,options)=>{
  assert.equal(topic,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);sends.push({notice,options});
  if(notice.kind==='EXTERNAL_BUSINESS_OBSERVATION'&&loseInitialPublication){loseInitialPublication=false;throw Error('fixture first send lost');}
  return {messageId:'fixture-only'};
 }}),
  readDatabase:()=>({strictSecrets:true,project,url,secretKey:'fixture-only'}),
  fetchImpl:async(u,o)=>{
   if(u.startsWith(repoApi))return githubFixtures(u,o);
   if(u===supabaseMeter)return meterRpc(o);
   if(u===url+'/rest/v1/rpc/reality_isolate_github_evidence_intake_v1'){
    const a=JSON.parse(o.body);
    const call=payload=>rpc('public.reality_isolate_github_evidence_intake_v1('+
     [a.p_capability,a.p_trial,a.p_owner,a.p_deployment,a.p_phase].map(quote).join(',')+','+j(payload)+')');
    if(durableDraft&&a.p_phase==='record'&&a.p_payload?.draft_reconsideration){
     const {draft_reconsideration,...noProof}=a.p_payload;
     assert.equal(call(noProof),null,'Claimed revision cannot record without exact proof');
    }
    const result=call(a.p_payload);
    if(durableDraft&&a.p_phase==='reconsider_ready'){
     if(a.p_payload.event_id!==challengedAnchor)assert.equal(result,null,'No reviewer without exact allowance');
     else {
      assert.equal(result?.status,'UNIVERSE_DRAFT_REVIEW_CURRENT');
      reviewReadiness++;
     }
    }
    if(durableDraft&&a.p_phase==='reconsider_claim'){
     assert.equal(result?.status,'UNIVERSE_RECONSIDERATION_CLAIMED');durableClaims++;
     assert.equal(call(a.p_payload),null,'One allowance cannot be claimed twice');
    }
    if(durableDraft&&a.p_phase==='reconsider_current')assert.equal(call({...a.p_payload,basis_sha256:h('f')}),null);
    return Response.json(result);
   }
   if(u===providerUrl+'/input_tokens')return count(o);
   if(u===providerUrl){
    const request=generation(o),data=JSON.parse(request.input[1].content);
    if(request.text?.format?.name==='reality_universe_draft_signal_review'){
     assert.ok(durableDraft);reviewCalls++;
     assert.equal(reviewCalls,reviewReadiness,'Native authority must be read before each metered review');
     assert.ok(Array.isArray(data.evidence));
     assert.equal(Object.hasOwn(data,'scope'),false);
     const revised=data.proposal.reason.includes('independent dispatch proof');
     return Response.json({status:'completed',output_text:JSON.stringify(revised?
      {status:'RETAIN',finding_index:null,objection:'',evidence_ids:[]}:
      {status:'OBJECT',finding_index:null,evidence_ids:['evidence_1'],
       objection:'The sources report packing-label work, not completion of any dispatch.'})});
    }
    const revision=Boolean(data.rejected_attempt);
    if(revision){draftCalls++;assert.deepEqual(data.rejected_attempt.evidence_ids,['evidence_1']);}
    else modelCalls++;
    assert.equal(request.store,false);
    assert.equal(Object.hasOwn(data,'objective'),false);
    assert.equal(Object.hasOwn(data,'forecast_offer'),false);
    assert.match(JSON.stringify(data),/Packing route labels/);
    assert.match(JSON.stringify(data),/Inbound workflow note/);
    assert.match(JSON.stringify(data),/partial public window/);
    if(modelCalls===2){assert.match(JSON.stringify(data),/labels revised/);assert.ok(data.evidence.length>1);}
    if(modelCalls===3){assert.match(JSON.stringify(data),/labels confirmed in staging/);assert.doesNotMatch(JSON.stringify(data),/labels revised/);assert.equal(data.evidence.filter(x=>typeof x.source?.untrusted_observation==='string').length,2);assert.ok(withdrawnEvidenceReceipt);assert.ok(!JSON.stringify(data).includes(withdrawnEvidenceReceipt));}
    if(modelCalls===1) assert.doesNotMatch(JSON.stringify(data),/settlement|verified-receipt|POST_OUTCOME_FIXTURE/);

    return Response.json({status:'completed',output_text:JSON.stringify({
     reason:revision?'Packing changes are reported, but independent dispatch proof is still unavailable.':'Packing may walk less; the supplied plan does not establish inbound access.',
     evidence_ids:['evidence_1'],materiality:{significance:'SUPPORTED_OPERATIONAL_IMPLICATION',findings:[{
      kind:'MATERIAL_UNCERTAINTY',finding:'Could packing use the nearer printer without making inbound access harder?',
      reconsider_if:'A floor plan or a walk-through clarifies inbound access.',evidence_ids:['evidence_1'],temporal_links:[{
       from:'PRESENT',to:'FUTURE',assessment:'The proposed location may change how staff reach the printer.',evidence_ids:['evidence_1']}]}]},
     check_basis:{value:'NO_MATERIAL_CHANGE',mode:'defer',next_step:'',if_confirmed:'',if_not_confirmed:'',evidence_ids:[]}
    })});
   }
   assert.equal(u,url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1');
   const a=JSON.parse(o.body);
   return Response.json(rpc('public.reality_isolate_external_universe_delivery_v1('+
    [a.p_capability,a.p_owner,a.p_channel,a.p_path,a.p_phase].map(quote).join(',')+','+j(a.p_payload)+')'));
  }};
 globalThis.fetch=async(u,o)=>{
  if(u===url+'/auth/v1/user')return Response.json({id:o.headers.authorization.endsWith('foreign')?other:owner});
  if(u===url+'/rest/v1/rpc/reality_isolate_github_trial_owner_consent_v1'){
   const a=JSON.parse(o.body),lit=x=>x===null?'NULL':quote(x);
   return Response.json(rpc('public.reality_isolate_github_trial_owner_consent_v1('+
    [a.p_owner,a.p_deployment,a.p_session_sha256,a.p_action,a.p_fingerprint].map(lit).join(',')+')'));
  }
  if(u===url+'/rest/v1/rpc/reality_read_owner_external_universe_advisories_v1'){
   receiptReads++;
   return Response.json(rpc('public.reality_read_owner_external_universe_advisories_v1('+quote(JSON.parse(o.body).p_owner_id)+')'));
  }
  if(u.startsWith(url+'/rest/v1/reality_chat_messages')){
   if(o.method==='POST'){
    const m=JSON.parse(o.body);
    assert.equal(m.user_id,owner);
    const saved=JSON.parse(sql('with r as (insert into public.reality_chat_messages(user_id,conversation_id,request_id,role,content) values('+
     [m.user_id,m.conversation_id,m.request_id,m.role,m.content].map(quote).join(',')+') returning *) select row_to_json(r) from r'));
    return Response.json([saved]);
   }
   const q=new URL(u).searchParams;
   assert.ok(q.has('request_id'));
   return Response.json(JSON.parse(sql("SELECT coalesce(jsonb_agg(to_jsonb(m)),'[]'::jsonb) FROM public.reality_chat_messages m where user_id="+
    quote(q.get('user_id').slice(3))+" and conversation_id="+quote(q.get('conversation_id').slice(3))+" and request_id="+quote(q.get('request_id').slice(3)))));
  }
  if(u===url+'/rest/v1/rpc/reality_publish_conversational_reply_v1'){
   const q=JSON.parse(o.body);
   return Response.json(rpc('to_json(public.reality_publish_conversational_reply_v1('+
    [q.p_user_id,q.p_conversation_id,q.p_request_id,q.p_user_message_id,q.p_content].map(quote).join(',')+'))'));
  }
  if(u===url+'/rest/v1/rpc/reality_read_saved_work_fresh_choices_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_read_saved_work_fresh_choices_v1('+
    [q.p_owner,q.p_conversation,q.p_request,q.p_source].map(quote).join(',')+')'));
  }
  if(u===url+'/rest/v1/rpc/reality_set_saved_work_fresh_approval_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_set_saved_work_fresh_approval_v1('+
    [q.p_owner,q.p_conversation,q.p_request,q.p_source,q.p_head,q.p_kind,q.p_entry,q.p_target,q.p_target_receipt,q.p_approval,q.p_action]
     .map(quote).join(',')+')'));
  }
  if(u===url+'/rest/v1/rpc/reality_saved_chat_fresh_read_v1'){
   const q=JSON.parse(o.body);return Response.json(rpc('public.reality_saved_chat_fresh_read_v1('+
    quote(q.p_phase)+','+quote(q.p_owner)+','+j(q.p)+')'));
  }
  if(u===supabaseMeter)return meterRpc(o);
  if(u===providerUrl+'/input_tokens')return count(o);
  if(u===providerUrl){
   const request=generation(o);
   if(request.text?.format?.name==='reality_universe_select_evidence')
    return Response.json({status:'completed',output_text:'{"choice":"read_1"}'});
   explanations++;
   const context=JSON.parse(request.input[1].content[0].text).system_context;
   assert.equal(context.selected_saved_discovery.source_ref,source);
   assert.equal(context.selected_saved_discovery.independently_verified,false);
   assert.equal(Boolean(context.selected_saved_discovery.approved_fresh_observation),false);
   return Response.json({id:'resp_fixture',model:'synthetic',output_text:'This may shorten travel, but actual inbound access remains unverified.'});
  }
  if(u.startsWith(url+'/rest/v1/rpc/')&&u.includes('/reality_read_'))return Response.json(null);
  assert.fail('unexpected effect '+u);
 };
 try{
  assert.equal(sql("select has_function_privilege('anon','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE') or has_function_privilege('authenticated','public.reality_read_owner_external_universe_advisories_v1(uuid)','EXECUTE')"),'f');
  assert.equal(sql('select count(*) from reality_internal.external_universe_inquiry_v1'),'1'); // Preserved pre-install receipt only.
  // No real keys, evidence or changes are needed to prove passive install.
  await assert.rejects(configureIsolatedExternalUniverse(cfg),/NOT_CONFIGURED/);
  const cookie=async tag=>{
   const r=apiResponse();
   const identity=tag==='foreign'?other:owner;
   const blob=Buffer.from(JSON.stringify({sub:identity,session_id:id(tag==='foreign'?84:85)})).toString('base64url');
   await establishVerifiedPasskeySession(r,{access_token:'synthetic.'+blob+'.'+tag,
    refresh_token:'synthetic-session-refresh-'+tag,expires_in:3600});
   return r.headers['Set-Cookie'].split(';')[0];
  };
  const read=async(c,more={},header={})=>{
   const r=apiResponse(); await chat({method:'GET',headers:{...(c?{cookie:c}:{}),...header},
    query:{conversation_id:id(12),incident_readback:'1',...more}},r);return r;
  };
  const token=await cookie('owner'),foreign=await cookie('foreign');
  assert.equal((await read(null)).code,401);
  assert.deepEqual((await read(token)).data.universe_discovery_readback.items,[]);
  assert.equal(modelCalls,0);
  const rev=h('a'),now="date_trunc('second',clock_timestamp())";
  sql("INSERT INTO reality_internal.owner_routine_delegations_v1(owner_id,enabled,activated_at,expires_at) VALUES("+
   quote(owner)+",true,"+now+"-interval '10 seconds',"+now+"+interval '10 minutes');"+
   "INSERT INTO reality_internal.isolate_github_trial_owner_reviews_v1(trial_id,owner_id,deployment_id,review_from,expires_at) VALUES("+
   [trialId,owner,env.VERCEL_DEPLOYMENT_ID].map(quote).join(',')+",clock_timestamp(),clock_timestamp()+interval '10 minutes');");
  const consent=async(action,scope)=>{
   const response=apiResponse();
   await chat({method:action?'POST':'GET',headers:{cookie:token,origin:'https://isolate.test',host:'isolate.test','content-type':'application/json'},
    query:{[action?'github_trial_consent':'github_trial_review']:'PPF-GITHUB-OWNER-TRIAL-01'},
    ...(action?{body:{action,scope_fingerprint:scope}}:{})},response);
   assert.equal(response.code,200,JSON.stringify(response.data));return response.data.github_trial_review;
  };
  const review=await consent();assert.equal(review.state,'PENDING');
  assert.equal(sql("SELECT count(*) FROM reality_internal.isolate_ppf_openai_trial_v1"),'0');
  assert.equal(sourceReads,0);
  const approved=await consent('approve',review.scope_fingerprint);
  assert.equal(approved.state,'APPROVED');assert.match(approved.approval_receipt,/^sha256:/);
  sql('INSERT INTO reality_internal.isolate_ppf_openai_trial_v1(trial_id,owner_id,deployment_id,capability_sha256,approved_at,expires_at) SELECT '+
   [trialId,owner,env.VERCEL_DEPLOYMENT_ID,'sha256:'+createHash('sha256').update(trialAttestation).digest('hex')].map(quote).join(',')+
   ',approved_at,expires_at FROM reality_internal.isolate_github_trial_owner_reviews_v1 WHERE trial_id='+quote(trialId));
  const seed=(capture,revoked=false)=>sql("INSERT INTO reality_internal.isolate_github_evidence_capture_intents_v1(capture_id,trial_id,owner_id,scope_id,scope_revision,repository_id,delegation_activated_at,allowed_from,expires_at,revoked_at) SELECT "+
   [capture,trialId,owner,id(59),rev,'1388852445'].map(quote).join(',')+
   ",activated_at,clock_timestamp(),clock_timestamp()+interval '8 minutes',"+(revoked?'clock_timestamp()':'NULL')+
   " FROM reality_internal.owner_routine_delegations_v1 WHERE owner_id="+quote(owner));
  seed(captureId);seed(laterCapture);seed(revokedCapture,true);seed(midReadCapture);seed(afterWithdrawal);seed(sameWithdrawnCapture);
  Object.assign(process.env,trialEnv,{REALITY_ISOLATE_GITHUB_DISCOVERY:'1'});
  cfg.env={...env,...trialEnv,REALITY_ISOLATE_GITHUB_DISCOVERY:'1',
   ...(durableDraft?{REALITY_ISOLATE_PPF_DRAFT_REVIEW:'1'}:{})};
  const host=await configureIsolatedExternalUniverse(cfg);
  const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
  assert.equal((await host.enqueueGitHubCapture(revokedCapture)).status,'EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
  assert.equal((await host.callback({kind:GITHUB_CAPTURE_KIND,owner_id:other,capture_id:captureId},meta)).status,'EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
  assert.equal((await host.callback({kind:GITHUB_CAPTURE_KIND,owner_id:owner,capture_id:id(71)},meta)).status,'EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
  assert.equal(sourceReads,0);
  assert.equal((await host.enqueueGitHubCapture(captureId)).status,'EXACT_GITHUB_CAPTURE_ENQUEUED');
  const capture=sends.at(-1).notice;
  assert.deepEqual(capture,{kind:GITHUB_CAPTURE_KIND,owner_id:owner,capture_id:captureId});
  await assert.rejects(host.callback(capture,meta),/first send lost/);
  assert.equal(sql("select count(*) from reality_internal.external_business_observation_outbox_v1 where owner_id="+quote(owner)),'1');
  assert.equal(sourceReads,3);assert.equal(modelCalls,0);
  const failedSend=sends.at(-1);
  assert.equal((await host.callback(capture,meta)).status,'GITHUB_CAPTURE_PUBLISHED');
  assert.equal(sourceReads,3);
  assert.deepEqual(sends.at(-1),failedSend);
  const delivery=sends.at(-1).notice;
  if(durableDraft){
   challengedAnchor=delivery.event_id;
   sql('INSERT INTO reality_internal.ppf_draft_reconsideration_allowances_v1(event_id,owner_id,source_ref,source_receipt_sha256,scope_id,scope_revision,grant_activated_at,approved_at,expires_at) SELECT event_id,owner_id,source_ref,evidence_receipt_sha256,scope_id,scope_revision,grant_activated_at,clock_timestamp(),least(expires_at,clock_timestamp()+interval \'5 minutes\') FROM reality_internal.external_observation_source_scope_v1 WHERE event_id='+quote(delivery.event_id));
  }
  const decision=await host.callback(delivery,meta);
  assert.equal(decision.status,'UNIVERSE_WAKE_DECISION_RECORDED',JSON.stringify(decision));
  firstDecisionReceipt=decision.decision_receipt_sha256;
  assert.equal((await host.callback(delivery,meta)).recovered,true);
  assert.equal(modelCalls,1);
  if(durableDraft){
   assert.equal(draftCalls,1);assert.equal(durableClaims,1);
   assert.equal(reviewCalls,2);assert.equal(reviewReadiness,2);
   assert.match(sql("SELECT receipt#>>'{decision,reason}' FROM reality_internal.external_universe_inquiry_v1 WHERE event_id="+quote(delivery.event_id)),/independent dispatch proof/);
   const joined=sql('SELECT (r.receipt->>\'reconsideration_receipt_sha256\'=a.reconsideration_receipt_sha256 AND r.receipt->>\'decision_sha256\'=a.finalized_decision_sha256 AND a.finalized_at IS NOT NULL) FROM reality_internal.external_universe_inquiry_v1 r JOIN reality_internal.ppf_draft_reconsideration_allowances_v1 a USING(event_id) WHERE r.event_id='+quote(delivery.event_id));
   assert.equal(joined,'t');
  }
  const reply=await read(token);
  assert.equal(reply.code,200,JSON.stringify({error:reply.data?.error,receiptReads}));
  assert.equal(reply.data.universe_discovery_readback.items.length,1);
  assert.equal(reply.data.universe_discovery_readback.items[0].decision_receipt_sha256,decision.decision_receipt_sha256);
  assert.match(reply.data.universe_discovery_readback.items[0].signal.output_transformation,/^tr:/);
  await assertDiscoveryVisibleInExistingChat(reply.data);
  const unrelated=apiResponse();await chat({method:'POST',headers:{cookie:token,origin:'https://isolate.test',host:'isolate.test'},
   query:{},body:{conversation_id:id(12),request_id:id(80),message:'Unrelated question'}},unrelated);
  assert.equal(unrelated.code,409);
  assert.deepEqual((await read(foreign)).data.universe_discovery_readback.items,[]);
  assert.equal((await read(foreign,{owner_id:owner})).data.universe_discovery_readback??null,null);
  assert.equal((await read(token,{}, {'sec-fetch-site':'cross-site'})).data.universe_discovery_readback??null,null);
  // The install smoke above needed neither a grant nor a model. The rest
  // uses disposable explicit approvals and simulated provider/model only.
  const selection={nonce:id(14),receipt_sha256:decision.decision_receipt_sha256};
  const request_id=discoveryQuestionRequestId({conversationId:id(12),nonce:selection.nonce,receipt:selection.receipt_sha256});
  async function follow(body,query={}){
   const r=apiResponse();await chat({method:body?'POST':'GET',headers:{cookie:token,origin:'https://isolate.test',
    host:'isolate.test','content-type':'application/json'},query:{conversation_id:id(12),request_id,...query},
    ...(body?{body:{conversation_id:id(12),request_id,discovery_question:selection,...body}}:{})},r);
   return r;
  }
  const explained=await follow({message:'Why does this matter and what could we check?'});
  assert.equal(explained.code,200,JSON.stringify(explained.data));
  assert.equal(explained.data.selected_discovery_receipt_sha256,firstDecisionReceipt);
  assert.equal(explanations,1);
  assert.equal(sql("select reserved_calls from reality_internal.isolate_ppf_openai_trial_v1"),String(2+3*Number(durableDraft)));
  version=2;
  assert.equal((await host.enqueueGitHubCapture(laterCapture)).status,'EXACT_GITHUB_CAPTURE_ENQUEUED');
  const later=sends.at(-1).notice;
  assert.equal((await host.callback(later,meta)).status,'GITHUB_CAPTURE_PUBLISHED');
  const secondDelivery=sends.at(-1).notice;
  withdrawnEvidenceReceipt=secondDelivery.evidence_receipt_sha256;
  const laterDecision=await host.callback(secondDelivery,meta);
  assert.equal(laterDecision.status,'UNIVERSE_WAKE_DECISION_RECORDED',JSON.stringify(laterDecision));
  assert.equal(sourceReads,6);assert.equal(modelCalls,2);
  assert.equal(sql("select reserved_calls from reality_internal.isolate_ppf_openai_trial_v1"),String(3+3*Number(durableDraft)));
  assert.equal(reviewCalls,durableDraft?2:0,'Ordinary discoveries without allowance do not call the reviewer');
  assert.equal(sql("select count(*) from reality_internal.external_universe_verified_readback_v1"),'0');
  assert.equal(sql("select (min(known_at)>max(effective_at)) from reality_internal.external_business_observation_outbox_v1 where source_provider='github-work'"),'t');
  const cardReceipt=laterDecision.decision_receipt_sha256;
  assert.ok((await read(token)).data.universe_discovery_readback.items.some(x=>x.decision_receipt_sha256===cardReceipt));
  sql('UPDATE reality_internal.isolate_github_evidence_capture_intents_v1 SET revoked_at=clock_timestamp() WHERE capture_id='+quote(laterCapture));
  assert.equal(sql("SELECT (w.revoked_at=i.revoked_at) FROM reality_internal.external_observation_source_scope_v1 w "+
   "JOIN reality_internal.isolate_github_evidence_capture_intents_v1 i USING(event_id) WHERE i.capture_id="+quote(laterCapture)),'t');
  assert.equal(sql("SELECT (receipt->>'decision_receipt_sha256'="+quote(cardReceipt)+") FROM reality_internal.external_universe_inquiry_v1 WHERE event_id="+quote(secondDelivery.event_id)),'t');
  assert.ok(!(await read(token)).data.universe_discovery_readback.items.some(x=>x.decision_receipt_sha256===cardReceipt));
  const oldSelection={nonce:id(73),receipt_sha256:cardReceipt};
  const oldRequest=discoveryQuestionRequestId({conversationId:id(12),nonce:oldSelection.nonce,receipt:cardReceipt});
  const oldReply=apiResponse();
  await chat({method:'POST',headers:{cookie:token,origin:'https://isolate.test',host:'isolate.test','content-type':'application/json'},
   query:{},body:{conversation_id:id(12),request_id:oldRequest,discovery_question:oldSelection,message:'Explain that withdrawn finding.'}},oldReply);
  assert.equal(oldReply.code,409);
  assert.equal(explanations,1);
  assert.equal((await host.callback(secondDelivery,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
  assert.equal(modelCalls,2);
  // An identical reread cannot get a new source simply by using another
  // capture ID. The canonical old receipt is still withdrawn.
  assert.equal((await host.enqueueGitHubCapture(sameWithdrawnCapture)).status,'EXACT_GITHUB_CAPTURE_ENQUEUED');
  assert.equal((await host.callback(sends.at(-1).notice,meta)).status,'EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
  assert.equal(sourceReads,9);
  assert.equal(sql("select count(*) from reality_internal.external_business_observation_outbox_v1 where source_provider='github-work'"),'2');
  version=3;
  assert.equal((await host.enqueueGitHubCapture(afterWithdrawal)).status,'EXACT_GITHUB_CAPTURE_ENQUEUED');
  assert.equal((await host.callback(sends.at(-1).notice,meta)).status,'GITHUB_CAPTURE_PUBLISHED');
  const newDecision=await host.callback(sends.at(-1).notice,meta);
  assert.equal(newDecision.status,'UNIVERSE_WAKE_DECISION_RECORDED',JSON.stringify(newDecision));
  assert.equal(modelCalls,3); assert.equal(sourceReads,12);
  assert.equal(sql("select reserved_calls from reality_internal.isolate_ppf_openai_trial_v1"),String(4+3*Number(durableDraft)));
  assert.equal((await host.enqueueGitHubCapture(midReadCapture)).status,'EXACT_GITHUB_CAPTURE_ENQUEUED');
  const midway=sends.at(-1).notice;
  revokeDuringRead=true;
  await assert.rejects(host.callback(midway,meta),/BOUNDED_GITHUB_DISCOVERY_SOURCE_UNAVAILABLE/);
  assert.equal(sourceReads,13);
  assert.equal(sql('SELECT (event_id IS NULL) FROM reality_internal.isolate_github_evidence_capture_intents_v1 WHERE capture_id='+quote(midReadCapture)),'t');
  assert.equal((await consent('revoke',review.scope_fingerprint)).state,'REVOKED');
  assert.deepEqual((await read(token)).data.universe_discovery_readback.items,[]);
  assert.equal((await host.callback(later,meta)).status,'EXACT_GITHUB_CAPTURE_NOT_ADMITTED');
  assert.equal(sourceReads,13);
 }finally{
  globalThis.fetch=fetchBefore;
  for(const [k,v]of old){if(v===undefined)delete process.env[k];else process.env[k]=v;}
 }
});

async function assertDiscoveryVisibleInExistingChat(payload){
 const ids=new Map(),events=new Map(),mutations=[];
 const node=()=>({children:[],style:{},hidden:false,open:false,textContent:'',
  append(...xs){for(const x of xs){x.parentNode=this;this.children.push(x);}},
  replaceChildren(...xs){this.children=[];this.append(...xs);},
  prepend(...xs){this.append(...xs);},
  set id(v){ids.set(v,this);},
  setAttribute(){},addEventListener(){},
  insertBefore(x){this.append(x);}});
 const shell=node(),ready=node(),thread=node();ready.id='privateReady';thread.id='privateTranscript';
 shell.append(thread);ready.style.display='block';
 let failed=false;
 const existing=readFileSync(new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
 runInNewContext(existing,{
  window:{location:{pathname:'/chat'},realityActiveConversationId:()=>id(12),addEventListener:(k,f)=>events.set(k,f)},
  document:{getElementById:k=>ids.get(k),createElement:node,body:{dataset:{realityRoute:'chat'}},
   visibilityState:'visible',addEventListener(){}},
  MutationObserver:class { constructor(f){mutations.push(f);} observe(){} },
  AbortSignal, fetch:async u=>u.includes('incident_readback')?
   (failed?Response.json({}, {status:503}):Response.json(payload)):Response.json({}, {status:503})
 });
 const wait=()=>new Promise(resolve=>setImmediate(resolve));
 await wait();
 const card=ids.get('realityOwnerUniverseDiscovery');
 const all=n=>[n.textContent,...n.children.flatMap(all)].join(' ');
 assert.equal(card.parentNode,thread);assert.equal(card.hidden,false);assert.equal(card.open,true);
 assert.match(all(card),/Unverified suggestion/);
 assert.match(all(card),/Could packing/);
 assert.match(all(card),/may change how staff reach the printer/);
 failed=true;events.get('reality:saved-chat-readback')();await wait();
 assert.equal(card.hidden,true);assert.doesNotMatch(all(card),/Could packing/);
 ready.style.display='none';mutations.forEach(fn=>fn());assert.equal(card.hidden,true);
}

