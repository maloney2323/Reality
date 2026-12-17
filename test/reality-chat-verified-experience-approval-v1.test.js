import assert from 'node:assert/strict';
import test from 'node:test';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {setChatVerifiedExperienceScope} from '../src/reality-chat-verified-experience-approval-v1.js';

const id=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
function fixture(action='approve'){
 const owner=id(1),conversationId=id(2),requestId=id(3),sourceId=id(4);
 const body={action,source_head_sha256:sha('a'),target_event_id:id(5),
  target_receipt_sha256:sha('b'),verifier_receipt_sha256:sha('c'),approval_id:id(6)};
 const db={url:'https://txqgqqievsttobujcsli.supabase.co',project:'txqgqqievsttobujcsli',
  strictSecrets:true,secretKey:'synthetic'};
 const args={body,session:{user_id:owner,config:{url:db.url}},db,conversationId,requestId,
  env:{VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
   REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:db.project},
  source:{role:'user',source_ref:'supabase:reality_chat_messages:'+sourceId}};
 const result={status:action==='approve'?'EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED':'EXACT_CHAT_VERIFIED_EXPERIENCE_REVOKED',
  owner_id:owner,chat_source_id:sourceId,chat_source_head:sha('a'),target_event_id:id(5),
  target_receipt_sha256:sha('b'),approval_id:id(6),provider_read_authorized:false,execution_authorized:false,
  installation_authorized:false,production_changed:false};
 return {args,result};
}
test('explicit Chat consent writes only the exact role-bound verified receipt and returns no execution authority',async()=>{
 for(const action of ['approve','revoke']){
  const {args,result}=fixture(action);
  const answer=await setChatVerifiedExperienceScope({...args,fetchImpl:async(url,opt)=>{
   assert.match(url,/\/rest\/v1\/rpc\/reality_set_saved_chat_verified_experience_scope_v1$/);
   assert.equal(opt.redirect,'error');
   assert.deepEqual(JSON.parse(opt.body),{p_owner:id(1),p_conversation:id(2),p_request:id(3),
    p_source:id(4),p_head:sha('a'),p_target:id(5),p_target_receipt:sha('b'),
    p_verifier_receipt:sha('c'),p_approval:id(6),p_action:action});
   return {ok:true,json:async()=>result};
  }});
  assert.equal(answer.status,result.status);
  assert.equal(answer.execution_authorized,false);
  assert.equal(answer.provider_read_authorized,false);
  assert.equal('owner_id' in answer,false);
 }
});
test('no write for model-authored text, wider data, or another host',async()=>{
 const {args}=fixture();
 const fetchImpl=()=>assert.fail('unexpected Ledger write');
 for(const override of [{source:{...args.source,role:'assistant'}},
  {body:{...args.body,owner_id:id(8)}},{db:{...args.db,url:'https://wrong.invalid'}},
  {env:{...args.env,VERCEL_ENV:'production'}}]){
  assert.equal(await setChatVerifiedExperienceScope({...args,...override,fetchImpl}),null);
 }
});
test('a mismatched or authorizing Ledger response is not a link',async()=>{
 const {args,result}=fixture();
 for(const change of [{provider_read_authorized:true},{chat_source_head:sha('d')},{approval_id:id(8)}]){
  assert.equal(await setChatVerifiedExperienceScope({...args,
   fetchImpl:async()=>({ok:true,json:async()=>({...result,...change})})}),null);
 }
 assert.equal(await setChatVerifiedExperienceScope({...args,fetchImpl:async()=>({ok:true,json:async()=>null})}),null);
});
test('the existing authenticated Chat route only accepts an explicit action on an exact saved user turn',()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const start=api.indexOf("Object.hasOwn(req.body??{},'universe_verified_experience_approval')");
 const end=api.indexOf('// Exact saved Chat request',start);
 assert.ok(api.indexOf('assertSameOrigin(req)')<start&&api.indexOf('authenticatedChatSession(req,res)')<start);
 assert.ok(start>0&&end>start);
 const handler=api.slice(start,end);
 assert.match(handler,/readPrivateChatRequest\(session,\{conversationId,requestId\}\)/);
 assert.match(handler,/users\.length===1\?await setChatVerifiedExperienceScope/);
 assert.doesNotMatch(handler,/message\s*\)|reviewSavedWorkInquiry|startShift/);
});

test('the saved Chat picker waits for an explicit click and approves only the presented receipt',async()=>{
 const page=readFileSync(new URL('../reality-chat-simple.html',import.meta.url),'utf8');
 const start=page.indexOf('function attachUniverseReadback(');
 const end=page.indexOf('async function refreshHistory(',start);
 assert.ok(start>0&&end>start);
 function el(tag,textContent=''){
  return {tag,textContent,children:[],events:{},append(...items){this.children.push(...items);},
   replaceChildren(...items){this.children=items;},
   setAttribute(){},addEventListener(event,fn){this.events[event]=fn;}};
 }
 const node=el('saved'),calls=[];
 const conversationId=id(2),requestId=id(3);
 const choice={target_event_id:id(5),target_receipt_sha256:sha('b'),verifier_receipt_sha256:sha('c'),
  approval_id:null,disposition:'DISPROVEN',observation_preview:'The receiving log contradicted the expected status.',
  source_system:'receiving-log'};
 const ctx=vm.createContext({node,conversationId,requestId,textNode:el,document:{createElement:el},
  API:'/api/reality/personal-chat',URLSearchParams,AbortSignal,crypto:{randomUUID:()=>id(6)},uuid:v=>/^[-a-f0-9]{36}$/.test(v),
  json:async(url,opt)=>{
   calls.push([url,opt]);
   if(opt.method==='POST')return {conversation_id:conversationId,request_id:requestId,approval_id:id(6),
    target_event_id:choice.target_event_id,status:'EXACT_CHAT_VERIFIED_EXPERIENCE_APPROVED',
    provider_read_authorized:false,execution_authorized:false};
   if(url.includes('universe_verified_experience_choices'))return {conversation_id:conversationId,request_id:requestId,
    status:'EXACT_CHAT_VERIFIED_EXPERIENCE_CHOICES',source_head_sha256:sha('a'),choices:[choice],
    provider_read_authorized:false,execution_authorized:false};
   return {conversation_id:conversationId,request_id:requestId,verified_experience_approval_available:true,
    universe_readback:{status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
     installation_authorized:false,past:'History',present:'Current'}};
  }});
 vm.runInContext(page.slice(start,end)+'\nattachUniverseReadback(node,conversationId,requestId);',ctx);
 assert.equal(calls.length,0);
 const [evidence,,picker,,panel]=node.children;
 assert.equal(picker.hidden,true);
 await evidence.events.click();
 assert.equal(picker.hidden,false);
 await picker.events.click();
 assert.equal(calls.length,2);
 assert.ok(calls.every(([,opt])=>opt.method!=='POST'));
 const share=panel.children[1].children[2];
 await share.events.click();
 assert.equal(calls.length,3);
 const sent=JSON.parse(calls[2][1].body);
 assert.equal(sent.request_id,requestId);
 assert.equal(sent.universe_verified_experience_approval.verifier_receipt_sha256,choice.verifier_receipt_sha256);
 assert.equal(share.textContent,'Revoke sharing');
});
