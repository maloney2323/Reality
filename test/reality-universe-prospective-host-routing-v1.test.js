import test from 'node:test';
import chat from '../api/reality/personal-chat.js';
import {establishVerifiedPasskeySession} from '../src/reality-private-chat-auth-v0.1.js';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {configureIsolatedExternalUniverse} from '../src/reality-isolated-external-universe-host-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const id=n=>'a0000000-0000-4000-8000-'+String(n).padStart(12,'0');
const h=c=>'sha256:'+c.repeat(64);
const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
const at=Date.parse('2026-12-19T03:00:00.000Z'),time=n=>new Date(at+n).toISOString();
const now=()=>at;
const calendar={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:id(1),event_id:id(2),
 source_ref:'provider:google-calendar:'+'e'.repeat(64),evidence_receipt_sha256:h('a')};
const business={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:id(3),event_id:id(4),
 source_ref:'provider:fixture-business:planned-check',evidence_receipt_sha256:h('b')};
const expectedClaim='A scheduled fixture check is expected to pass during the authorized window.';
const calendarClaim='The handover was moved to a later Calendar window; attendance and completion are unknown.';
const gapClaim='A new workspace plan puts the label printer beside packing; this record does not describe whether inbound staff can still reach it.';
const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};

function fixture({gap=false}={}){
 const clock={owner:calendar.owner_id,channel:id(5),attestation:'1'.repeat(64)};
 const exact={owner:business.owner_id,event:business.event_id,source_system:'fixture-business',
  source_ref:business.source_ref,receipt:business.evidence_receipt_sha256,scope_revision:h('2'),
  attestation:'3'.repeat(64),expires_at:time(3600000)};
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  VERCEL_DEPLOYMENT_ID:'dpl_ProspectiveHostedFixture',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
  REALITY_PERSONAL_CHAT_SUPABASE_URL:url,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_fixture',
  REALITY_CHAT_RECEIPT_HMAC_KEY:'fixture-secret-used-only-for-tests',REALITY_STANDALONE_OPENAI_API_KEY:'test-only',
  REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY:JSON.stringify(clock),
  REALITY_ISOLATE_EXACT_BUSINESS_OBSERVATION:JSON.stringify(exact),
  REALITY_ISOLATE_CALENDAR_EXACT_ACCESS:JSON.stringify({owner_id:clock.owner,channel_id:clock.channel,
   connection_id:id(6),channel_revision:h('6'),calendar_id:'fixture-calendar',scope:'https://www.googleapis.com/auth/calendar.events.readonly',
   access_token:'fixture-calendar-exact-read',expires_at:time(3600000)})
 };
 const counts=new Map(),saved=new Map(),modelCalls=[];
 const routes=[];
 let invalidateCalendarAfterReview=false,calendarUnavailable=false;
 const confine={read_only:true,execution_authorized:false,installation_authorized:false,
  external_actions_authorized:false,production_changed:false};
 const args={env,now,makeQueue:()=>({handleNodeCallback:f=>f,send:()=>assert.fail('no synthetic wake publication expected')}),
  readDatabase:()=>({strictSecrets:true,project,url,secretKey:'synthetic-isolate-credential'}),
  fetchImpl:async(u,o)=>{
   if(u==='https://api.openai.com/v1/responses'){
    const r=JSON.parse(o.body),data=JSON.parse(r.input[1].content);
    assert.equal(r.store,false);
    assert.equal(r.text.format.name,'reality_standalone_universe_inquiry');
    assert.equal('objective' in data,false);
    assert.equal('shift_id' in data,false);
    const expected=!!data.forecast_offer;
    assert.match(JSON.stringify(data),expected?/scheduled fixture check/:gap?/label printer/:/handover was moved/);
    assert.doesNotMatch(JSON.stringify(data),/verified-success|external result or proof|fixture-calendar-exact-read/);
    modelCalls.push(expected?'business':'calendar');
    if(!expected&&invalidateCalendarAfterReview)calendarUnavailable=true;
    return Response.json({status:'completed',output_text:JSON.stringify({
     ...(gap?{reason:'The workspace change might reduce walking during packing; the supplied plan does not establish inbound access.',
      evidence_ids:['evidence_1'],materiality:{significance:'SUPPORTED_OPERATIONAL_IMPLICATION',findings:[{
       kind:'MATERIAL_UNCERTAINTY',finding:'Could packing use the nearer printer without making it harder for inbound staff to print?',
       reconsider_if:'A floor plan or an independent walk-through clarifies inbound access.',evidence_ids:['evidence_1'],temporal_links:[{from:'PRESENT',to:'FUTURE',
        assessment:'The proposed location may change how staff reach the printer.',evidence_ids:['evidence_1']}]}]}}:{
     reason:expected?'The planned check can inform when the handover begins.':'A Calendar move does not establish the outcome.',
     evidence_ids:['evidence_1'],materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]}}),
     check_basis:{value:'NO_MATERIAL_CHANGE',mode:'defer',next_step:'',if_confirmed:'',if_not_confirmed:'',evidence_ids:[]},
     ...(expected?{forecast:{success_probability:0.7,expected_from:time(40000),expected_by:time(70000),
      decision_before:time(20000),decision_value:'Leave time to review the acceptance result.',
      rationale:'The exact fixture test is planned during the approved window.',
      causal_assumptions:[],reconsider_when:['The test does not start in its window.']}}:{})
    })});
   }
   const input=JSON.parse(o.body),calendarRoute=u===url+'/rest/v1/rpc/reality_isolate_external_universe_delivery_v1';
   if(calendarRoute){
    assert.equal(input.p_capability,clock.attestation);
    assert.equal(input.p_owner,clock.owner);assert.equal(input.p_channel,clock.channel);
    assert.equal(input.p_path,'universe');assert.equal(input.p_payload.owner_id,clock.owner);
   }else{
    assert.equal(u,url+'/rest/v1/rpc/reality_isolate_exact_release_observation_v1');
    assert.equal(input.p_capability,exact.attestation);
    assert.equal(input.p_scope_revision,exact.scope_revision);
    assert.equal(input.p_payload.owner_id,exact.owner);
   }
   const a=calendarRoute?calendar:business,phase=input.p_phase,w=input.p_payload;
   routes.push([calendarRoute?'calendar':'business',phase,w.kind]);
   counts.set(a.event_id,(counts.get(a.event_id)??0)+1);
   assert.equal(w.source_ref,a.source_ref);
   if(w.kind==='VERIFIED_VERDICT_CORRECTION'){
    assert.equal(calendarRoute,true);
    assert.equal(w.affected_event_id,a.event_id);
    assert.equal(Object.hasOwn(w,'fresh_calendar_available'),false);
    return Response.json(null);
   }
   assert.equal(w.event_id,a.event_id);
   if(phase==='claim'&&calendarRoute){
    const access=JSON.parse(env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS||'null');
    assert.equal(w.fresh_calendar_available,access?.channel_revision?true:undefined);
   }
   if(!calendarRoute)assert.equal(Object.hasOwn(w,'fresh_calendar_available'),false);
   if(calendarRoute&&calendarUnavailable)return Response.json(null);
   const scope={...a,...confine,claim_id:calendarRoute?id(7):id(8)};
   if(phase==='claim')return Response.json(saved.get(a.event_id)??{...scope,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:false});
   assert.equal(w.claim_id,scope.claim_id);
   if(phase==='read')return Response.json({...scope,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
    observations:[{owner_id:a.owner_id,source_ref:a.source_ref,source_read_authorized:true,
     observation_receipt_sha256:a.evidence_receipt_sha256,evidence_basis_sha256:h('f'),known_at:time(-1000),
     observation:calendarRoute?(gap?gapClaim:calendarClaim):expectedClaim}],
    ...(calendarRoute?{}:{forecast_offer:{offer_ref:h('c'),evidence_id:'evidence_1',
     outcome_claim:expectedClaim,available_until:time(360000),execution_authorized:false}})});
   assert.equal(phase,'record');
   if(calendarRoute)assert.equal(w.forecast_proposal,undefined);
   else assert.equal(w.forecast_proposal.offer_ref,h('c'));
   const receipt={...scope,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:w.basis_sha256,decision_sha256:w.decision_sha256,decision:JSON.parse(w.decision_text),
    advisory_signal:w.advisory_signal,decision_receipt_sha256:calendarRoute?h('d'):h('e'),...(calendarRoute?{}:{forecast_id:scope.claim_id})};
   saved.set(a.event_id,receipt);
   return Response.json(receipt);
  }};
 return {args,env,routes,modelCalls,saved,invalidate:()=>{invalidateCalendarAfterReview=true;}};
}

test('actual shared Universe host routes Calendar and exact business work under their own scopes and recovers original receipts',async()=>{
 const f=fixture(),host=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await host.callback(calendar,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal((await host.callback(business,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal((await host.callback(calendar,meta)).recovered,true);
 assert.equal((await host.callback(business,meta)).recovered,true);
 assert.deepEqual(f.modelCalls,['calendar','business']);
 const before=f.routes.length;
 assert.equal((await host.callback({...calendar,owner_id:business.owner_id,event_id:business.event_id},meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal((await host.callback({...business,owner_id:calendar.owner_id,event_id:calendar.event_id},meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(f.routes.length,before);
});
test('actual Calendar branch revalidates its own scope after reasoning and cannot fall through to an exact business grant',async()=>{
 const f=fixture();f.invalidate();
 const host=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await host.callback(calendar,meta)).status,'UNIVERSE_WAKE_BASIS_CHANGED');
 assert.deepEqual(f.modelCalls,['calendar']);assert.equal(f.saved.size,0);
 assert.ok(f.routes.every(([route])=>route==='calendar'));
});
test('exact Calendar correction cannot request a fresh provider read, and a missing Calendar configuration cannot borrow the other scope',async()=>{
 const f=fixture(),host=await configureIsolatedExternalUniverse(f.args);
 const correction={...calendar,kind:'VERIFIED_VERDICT_CORRECTION',event_id:id(9),
  affected_event_id:calendar.event_id,evidence_receipt_sha256:h('7')};
 assert.equal((await host.callback(correction,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.deepEqual(f.routes,[['calendar','claim','VERIFIED_VERDICT_CORRECTION']]);
 assert.deepEqual(f.modelCalls,[]);
 delete f.env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY;
 const onlyBusiness=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await onlyBusiness.callback(calendar,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(f.routes.length,1);
});

test('a malformed optional Calendar binding cannot widen or block disjoint exact business evidence',async()=>{
 const f=fixture();f.env.REALITY_ISOLATE_EXTERNAL_UNIVERSE_DELIVERY='not-a-watch';
 const host=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await host.callback(calendar,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 assert.equal(f.routes.length,0);
 assert.equal((await host.callback(business,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(f.modelCalls,['business']);
 assert.ok(f.routes.every(([route])=>route==='business'));
});

test('a missing exact Calendar revision cannot advertise a fresh read under the existing watch',async()=>{
 const f=fixture();
 const access=JSON.parse(f.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS);
 delete access.channel_revision;
 f.env.REALITY_ISOLATE_CALENDAR_EXACT_ACCESS=JSON.stringify(access);
 const host=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await host.callback(calendar,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.deepEqual(f.modelCalls,['calendar']);
});

test('objective-free intake saves a conditional present-evidence gap and authenticated Chat surfaces it without a second model read',async()=>{
 const f=fixture({gap:true}),host=await configureIsolatedExternalUniverse(f.args);
 assert.equal((await host.callback(calendar,meta)).status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal((await host.callback(calendar,meta)).recovered,true);
 const row=f.saved.get(calendar.event_id);
 assert.equal(row.decision.mode,'defer');
 assert.equal(row.forecast_id,undefined);
 assert.match(row.advisory_signal.intake_transformation,/^tr:/);
 assert.match(row.advisory_signal.output_transformation,/^tr:/);
 const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;return this;},status(s){this.code=s;return this;},json(x){this.data=x;return this;}});
 const keys={...f.env,REALITY_RELIABILITY_ALLOWED_BENCHMARK_REF:project,
  REALITY_RELIABILITY_BENCHMARK_PROJECT_REF:project,REALITY_RELIABILITY_BENCHMARK_SUPABASE_URL:url,
  REALITY_UNIVERSE_PERSISTENCE_KEY:'synthetic-isolate-credential'};
 const old=new Map(Object.keys(keys).map(k=>[k,process.env[k]])),fetchBefore=globalThis.fetch;
 Object.assign(process.env,keys);
 const reads=[];
 let current=true;
 globalThis.fetch=async(u,o)=>{
  if(u===url+'/auth/v1/user')return Response.json({id:o.headers.authorization.endsWith('foreign')?business.owner_id:calendar.owner_id});
  if(u===url+'/rest/v1/rpc/reality_read_owner_external_universe_advisories_v1'){
   assert.equal(o.method,'POST'); // PostgREST RPC transport: function itself is read-only.
   const {p_owner_id}=JSON.parse(o.body);
   reads.push(p_owner_id);
   return Response.json({owner_id:p_owner_id,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',
    items:current&&p_owner_id===calendar.owner_id?[{...row,known_at:time(-1000)}]:[]});
  }
  // The preexisting incident card can be unavailable independently. No
  // provider model, outcome read, dispatch, or mutation may be requested.
  if(u.startsWith(url+'/rest/v1/rpc/')&&u.includes('/reality_read_'))return Response.json(null);
  assert.fail('unexpected effect '+u);
 };
 try{
  const cookie=async tag=>{
   const r=response();
   await establishVerifiedPasskeySession(r,{access_token:'fixture-session-access-'+tag,
    refresh_token:'fixture-session-refresh-'+tag,expires_in:3600});
   return r.headers['Set-Cookie'].split(';')[0];
  };
  const request=async(c,extra={},headers={})=>{
   const r=response();
   await chat({method:'GET',headers:{...(c?{cookie:c}:{}),...headers},
    query:{conversation_id:id(12),incident_readback:'1',...extra}},r);
   return r;
  };
  const owner=await cookie('owner'),other=await cookie('foreign');
  const denied=await request(null);assert.equal(denied.code,401);
  const ownerRead=await request(owner);
  assert.equal(ownerRead.code,200,JSON.stringify({error:ownerRead.data?.error,read_count:reads.length}));
  const payload=ownerRead.data;
  const result=payload.universe_discovery_readback;
  assert.equal(result.items.length,1);assert.equal(result.independently_verified,false);
  assert.equal(result.absence_established,false);assert.equal(result.execution_authorized,false);
  assert.match(result.items[0].findings[0].finding,/Could packing/);
  assert.equal(result.items[0].evidence_receipt_sha256,calendar.evidence_receipt_sha256);
  assert.equal(result.items[0].question_or_suggestion,null);
  await assertDiscoveryVisibleInExistingChat(payload);
  assert.equal((await request(other)).data.universe_discovery_readback.items.length,0);
  assert.equal((await request(other,{owner_id:calendar.owner_id})).data.universe_discovery_readback??null,null);
  assert.equal((await request(owner,{}, {'sec-fetch-site':'cross-site'})).data.universe_discovery_readback??null,null);
  current=false;
  const superseded=(await request(owner)).data.universe_discovery_readback;
  assert.deepEqual(superseded.items,[]);assert.equal(superseded.absence_established,false);
  assert.deepEqual(reads,[calendar.owner_id,business.owner_id,calendar.owner_id]);
  assert.deepEqual(f.modelCalls,['calendar']);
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
