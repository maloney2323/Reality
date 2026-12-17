import {test} from 'node:test';
import assert from 'node:assert/strict';
import {reasonAboutSavedWork} from '../src/reality-chat-universe-cognitive-projection-v1.js';
import {readExactUniverseInquiryEvidence} from '../src/reality-governed-auto-trigger-v1.0.js';

const owner='11111111-1111-4111-8111-111111111111';
const requestId='22222222-2222-4222-8222-222222222222';
const claim='33333333-3333-4333-8333-333333333333';
const sourceRef='supabase:reality_chat_messages:44444444-4444-4444-8444-444444444444';
const sha=c=>'sha256:'+c.repeat(64);
const safe={read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false};

function fixture({choice='read_1',revoked=false,wrongReceipt=false,wrongOwner=false,claimApproved=true}={}){
 let scope,reads=0,decisions=0,picks=0,consulted=false;
 const observation={source_ref:'provider:business:exact-item',owner_id:owner,
  source_read_authorized:true,observation_receipt_sha256:sha('a'),evidence_basis_sha256:sha('b'),
  known_at:'2026-12-17T12:00:00Z',effective_at:'2026-12-16T12:00:00Z',observation:'Independent stock count confirmed.'};
 const option={id:'read_1',owner_id:owner,read_only:true,exact_read_authorized:true,
  source_ref:observation.source_ref,basis_sha256:sha('d'),description:'Read the scoped receiving record.',max_cost_units:1};
 const make=()=>({...scope,...safe,claim_id:claim});
 const input={ownerId:owner,requestId,now:()=>Date.parse('2026-12-17T13:00:00Z'),
  source:{role:'user',request_id:requestId,source_ref:sourceRef,text:'Review the receiving records.'},
  readback:{status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
   evidence_refs:[sourceRef],evidence_window:[{id:'handoff',observation:'Current intake'},{id:'registry',observation:'Receiving context'}]},
  async review({evidence}){
   decisions++;
   consulted=evidence.some(x=>x.id==='fresh_observation'&&x.detail.receipt_sha256===sha('a'));
   return {mode:'defer',reason:'No further read is useful.',next_step:'',
    evidence_ids:[consulted?'fresh_observation':'handoff']};
  }};
 input.freshEvidenceBinding={
  async claimExact(s){scope=s;return !claimApproved?null:{...make(),status:'SAVED_WORK_FRESH_INQUIRY_RESERVED',follow_up_model_reserved:true};},
  async readExact(r){
   if(revoked&&decisions)return null;
   if(r.evidence_option_id&&!reads)return {...make(),status:'UNIVERSE_FRESH_READ_REQUIRED',
    owner_id:wrongOwner?claim:owner};
   return {...make(),status:'SAVED_WORK_FRESH_INQUIRY_CURRENT',snapshot_sha256:sha('e'),
    authorized_read_options:[option],...(r.evidence_option_id?{selected_observation:observation,
     selected_option_id:option.id,selected_option_sha256:option.basis_sha256}:{})};
  },
  async readFreshEvidence(r){
   assert.equal(r.source_ref,sourceRef);
   assert.equal(r.evidence_option_sha256,option.basis_sha256);
   reads++;
   return wrongReceipt?sha('f'):sha('a');
  },
  async selectEvidence({options}){
   picks++;
   assert.deepEqual(options,[{id:'read_1',description:option.description,max_cost_units:1}]);
   return {choice};
  }
 };
 return {input,counts:()=>({reads,decisions,picks,consulted})};
}
test('manual inquiry takes one separately reserved read and validates its durable receipt before returning',async()=>{
 const {input,counts}=fixture();
 const decision=await reasonAboutSavedWork(input);
 assert.deepEqual(decision?.evidence_ids,['fresh_observation']);
 assert.equal(decision.execution_authorized,false);
 assert.deepEqual(counts(),{reads:1,decisions:1,picks:1,consulted:true});
});
test('manual inquiry can abstain and a saved request alone never reserves an external read',async()=>{
 const abstain=fixture({choice:'none'}),ungranted=fixture({claimApproved:false});
 for(const f of [abstain,ungranted]){
  assert.deepEqual((await reasonAboutSavedWork(f.input))?.evidence_ids,['handoff']);
  assert.equal(f.counts().reads,0);
 }
 assert.equal(ungranted.counts().picks,0);
});
test('manual inquiry rejects wrong owner, unlisted option and mismatched proof before reasoning',async()=>{
 for(const config of [{wrongOwner:true},{choice:'read_2'},{wrongReceipt:true}]){
  const f=fixture(config);
  assert.equal(await reasonAboutSavedWork(f.input),null);
  assert.equal(f.counts().decisions,0);
  assert.equal(f.counts().reads,config.wrongReceipt?1:0);
 }
});
test('lost permission during reasoning withholds advice without starting another acquisition',async()=>{
 const f=fixture({revoked:true});
 assert.equal(await reasonAboutSavedWork(f.input),null);
 assert.deepEqual(f.counts(),{reads:1,decisions:1,picks:1,consulted:true});
});
test('shared read helper only acquires once and cannot acquire while checking the publication fence',async()=>{
 let fetches=0;
 const f={
  request:{evidence_option_id:'read_1'},
  async readExact(){return fetches?{selected_observation:{observation_receipt_sha256:sha('a')}}:
   {status:'UNIVERSE_FRESH_READ_REQUIRED'};},
  async readFreshEvidence(){fetches++;return sha('a');},
  current:()=>true
 };
 assert.equal(await readExactUniverseInquiryEvidence(f),null);
 assert.equal(fetches,0);
 assert.equal((await readExactUniverseInquiryEvidence({...f,acquire:true})).selected_observation.observation_receipt_sha256,sha('a'));
 await readExactUniverseInquiryEvidence({...f,acquire:true});
 assert.equal(fetches,1);
});

test('saved Chat and deadline scopes translate into the same exact authenticated provider reader',async()=>{
 const {bindSavedWorkCalendarFreshEvidence}=await import('../src/reality-calendar-evidence-queue-binding-v1.js');
 const {createHash}=await import('node:crypto');
 const connection='55555555-5555-4555-8555-555555555555';
 const channel='66666666-6666-4666-8666-666666666666';
 const read_id='77777777-7777-4777-8777-777777777777';
 const object='provider-event-a';
 const provider='provider:google-calendar:'+createHash('sha256').update(JSON.stringify([owner,connection,object])).digest('hex');
 const now=()=>Date.parse('2026-12-17T13:00:00Z');
 const access={owner_id:owner,connection_id:connection,channel_id:channel,channel_revision:sha('b'),
  access_token:'fixture-only',calendar_id:'isolated-calendar',expires_at:'2026-12-17T14:00:00Z',
  scope:'https://www.googleapis.com/auth/calendar.events.readonly'};
 for(const kind of ['SAVED_CHAT_INQUIRY','TEMPORAL_OBSERVATION']){
  const calls=[];
  const r={kind,owner_id:owner,claim_id:claim,source_ref:sourceRef,
   ...(kind==='SAVED_CHAT_INQUIRY'?{request_id:requestId}:{event_id:requestId,evidence_receipt_sha256:sha('2')}),
   evidence_option_id:'read_1',evidence_option_sha256:sha('c')};
  const echo={...safe,owner_id:owner,claim_id:claim,event_id:requestId,source_ref:provider,
   evidence_receipt_sha256:sha('1'),evidence_option_id:'read_1',evidence_option_sha256:sha('c'),
   connection_id:connection,channel_id:channel,channel_revision:sha('b'),read_id};
  const binding=bindSavedWorkCalendarFreshEvidence({owner,now,access,
   async invokeLedger(phase,request){
    calls.push(phase);
    assert.equal(request.source_ref,sourceRef);
    assert.equal(request.kind,kind);
    if(phase==='fresh_reserve')return {...echo,status:'CALENDAR_EXACT_READ_RESERVED'};
    assert.equal(request.read_id,read_id);
    if(phase==='fresh_current')return {...echo,status:'CALENDAR_EXACT_READ_CURRENT'};
    if(phase==='fresh_access')return {...echo,status:'CALENDAR_EXACT_PRIVATE_LOCATOR',provider_event_id:object};
    assert.equal(phase,'fresh_commit');
    return {...echo,status:'CALENDAR_EXACT_READ_RECORDED',observation_receipt_sha256:sha('a'),
     provider_revision_sha256:request.observation.provider_revision_sha256};
   },
   async fetchImpl(url,options){
    calls.push('provider');
    assert.match(url,/^https:\/\/www\.googleapis\.com\/calendar\/v3\/calendars\/isolated-calendar\/events\/provider-event-a\?/);
    assert.equal(options.method,'GET');
    return {ok:true,async json(){return {id:object,etag:'proof',status:'confirmed',summary:'Scheduled observation',
     start:{date:'2026-12-17'},end:{date:'2026-12-18'},updated:'2026-12-17T12:00:00Z'};}};
   }
  });
  assert.equal(await binding.readFreshEvidence(r),sha('a'));
  assert.deepEqual(calls,['fresh_reserve','fresh_current','fresh_access','fresh_current','provider','fresh_current','fresh_commit']);
 }
});

test('a verified learning share is not accepted as the explicit fresh-read approval action',async()=>{
 const {setChatFreshEvidenceScope}=await import('../src/reality-chat-verified-experience-approval-v1.js');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project};
 const body={action:'approve',entry_kind:'SAVED_CHAT_INQUIRY',entry_id:requestId,
  approval_id:claim,source_head_sha256:sha('a'),target_event_id:claim,target_receipt_sha256:sha('b')};
 let requests=0;
 const binding={env,session:{user_id:owner,config:{url}},db:{url,project,strictSecrets:true,secretKey:'fixture-only'},
  conversationId:claim,requestId,source:{role:'user',source_ref:sourceRef},
  async fetchImpl(url,options){
   requests++;
   assert.match(url,/\/reality_set_saved_work_fresh_approval_v1$/);
   const args=JSON.parse(options.body);
   assert.equal(args.p_owner,owner);
   assert.equal(args.p_entry,requestId);
   assert.equal(args.p_target_receipt,body.target_receipt_sha256);
   return {ok:true,async json(){return {status:'EXACT_SAVED_WORK_FRESH_APPROVED',owner_id:owner,
    source_id:args.p_source,source_head:args.p_head,entry_kind:args.p_kind,entry_id:args.p_entry,
    approval_id:args.p_approval,target_event_id:args.p_target,target_receipt_sha256:args.p_target_receipt,
    execution_authorized:false};}};
  }
 };
 assert.equal(await setChatFreshEvidenceScope({...binding,body:{...body,verifier_receipt_sha256:sha('c')}}),null);
 assert.equal(await setChatFreshEvidenceScope({...binding,body:{...body,entry_id:claim}}),null);
 assert.equal(await setChatFreshEvidenceScope({...binding,env:{...env,VERCEL_ENV:'production'},body}),null);
 assert.equal(requests,0);
 assert.equal((await setChatFreshEvidenceScope({...binding,body})).status,'EXACT_SAVED_WORK_FRESH_APPROVED');
 assert.equal(requests,1);
});

test('Chat offers exact saved and deadline read choices without authorizing or exposing provider data',async()=>{
 const {readChatFreshEvidenceChoices}=await import('../src/reality-chat-verified-experience-approval-v1.js');
 const project='txqgqqievsttobujcsli',url='https://'+project+'.supabase.co';
 const env={VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
  REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_ISOLATE_CALENDAR_EXACT_ACCESS:'fixture-only'};
 const sourceId=sourceRef.split(':').at(-1);
 const target={target_event_id:claim,target_receipt_sha256:sha('c'),
  observed_at:'2026-12-17T12:00:00Z',observation_preview:'Fixture event'};
 const row={approval_id:null,target_event_id:null,target_receipt_sha256:null,state:'AVAILABLE'};
 const input={env,session:{user_id:owner,config:{url}},db:{url,project,strictSecrets:true,secretKey:'fixture-only'},
  conversationId:claim,requestId,source:{role:'user',source_ref:sourceRef}};
 const result={status:'EXACT_SAVED_WORK_FRESH_CHOICES',owner_id:owner,source_id:sourceId,source_head_sha256:sha('a'),
  entries:[{...row,entry_kind:'SAVED_CHAT_INQUIRY',entry_id:requestId,due_at:null},
   {...row,entry_kind:'TEMPORAL_OBSERVATION',entry_id:claim,due_at:'2026-12-18T12:00:00Z'}],
  targets:[{...target,provider_event_id:'should never be disclosed'}],provider_read_authorized:false,execution_authorized:false};
 let calls=0;
 input.fetchImpl=async(path,opts)=>{
  calls++;
  assert.equal(path,url+'/rest/v1/rpc/reality_read_saved_work_fresh_choices_v1');
  assert.deepEqual(JSON.parse(opts.body),{p_owner:owner,p_conversation:claim,p_request:requestId,p_source:sourceId});
  return {ok:true,json:async()=>result};
 };
 const choices=await readChatFreshEvidenceChoices(input);
 assert.deepEqual(choices.targets,[target]);
 assert.deepEqual(choices.entries,result.entries);
 assert.equal(choices.provider_read_authorized,false);
 assert.equal(await readChatFreshEvidenceChoices({...input,env:{...env,VERCEL_ENV:'production'}}),null);
 assert.equal(calls,1);
 result.owner_id=claim;
 assert.equal(await readChatFreshEvidenceChoices(input),null);
});
