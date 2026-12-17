import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import vm from 'node:vm';

const fixture={
 session:{user_id:'10000000-0000-4000-8000-000000000001',
   config:{url:'https://txqgqqievsttobujcsli.supabase.co'}},
 conversationId:'20000000-0000-4000-8000-000000000001',
 messages:[{role:'user',request_id:'30000000-0000-4000-8000-000000000001',
   source_ref:'supabase:reality_chat_messages:40000000-0000-4000-8000-000000000001',text:'Synthetic saved request'}],
 env:{VERCEL_ENV:'preview',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'txqgqqievsttobujcsli'}
};
const row=fixture.messages[0];
const digest=createHash('sha256').update([
 fixture.session.user_id,fixture.conversationId,row.request_id,row.source_ref,row.text].join('|')).digest('hex');
const raw=readFileSync(new URL('../src/reality-isolated-rehearsal-review-v1.js',import.meta.url),'utf8');
const ownerDigest=createHash('sha256').update('reality:rlt-01:scope-owner:v1|'+fixture.session.user_id).digest('hex');
const fixtureModule=raw.replace(/const scopeOwnerBinding='[a-f0-9]{64}'/,"const scopeOwnerBinding='"+ownerDigest+"'")
 .replace(/const fingerprint='[a-f0-9]{64}'/,"const fingerprint='"+digest+"'");
assert.notEqual(fixtureModule,raw);
const {isolatedRehearsalReview:review,directIsolatedRehearsalScope:direct}=await import('data:text/javascript,'+encodeURIComponent(fixtureModule));
test('exact saved row yields one scope card without authority',()=>{
 const c=review(fixture);
 assert.equal(c.job_id,'RLT-01');
 for(const k of ['shift_started','execution_authorized','installation_authorized','signed_approval_ready'])
  assert.equal(c[k],false,k);
 assert.match(c.finish,/Ledger receipt.*Universe/);
});
test('production and other project bindings have no card',()=>{
 for(const env of [{...fixture.env,VERCEL_ENV:'production'},{...fixture.env,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'other'}])
  assert.equal(review({...fixture,env}),null);
 assert.equal(review({...fixture,session:{...fixture.session,config:{url:'https://other.supabase.co'}}}),null);
});
test('same wording from another owner or conversation has no card',()=>{
 assert.equal(review({...fixture,session:{...fixture.session,user_id:'10000000-0000-4000-8000-000000000002'}}),null);
 assert.equal(review({...fixture,conversationId:'20000000-0000-4000-8000-000000000002'}),null);
});
test('changed request, text, or assistant source is not the saved request',()=>{
 for(const message of [{...row,role:'assistant'},{...row,text:row.text+'!'},{...row,request_id:'30000000-0000-4000-8000-000000000002'},{...row,source_ref:'supabase:reality_chat_messages:40000000-0000-4000-8000-000000000002'}])
  assert.equal(review({...fixture,messages:[message]}),null);
 assert.equal(review({...fixture,messages:[row,row]}),null);
});
test('existing authenticated GET readbacks carry the scope and no mutation route',()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(api,/if\(req.method==='GET'[^\n]*reply_readback[\s\S]{0,700}isolated_rehearsal_review:isolatedRehearsalReview/);
 assert.match(api,/messages:history.messages,\s*reply_readback:[^\n]*\n\s*isolated_rehearsal_review:isolatedRehearsalReview/);
 assert.equal((api.match(/isolated_rehearsal_review:/g)||[]).length,2);
});
test('UI renders only an exact scope card with no button or mutation and dedupes',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const snippet=html.slice(html.indexOf('function appendIsolatedRehearsalReview('),html.indexOf('  // Only show missing replies'));
 const node=()=>({append(x){this.children.push(x)},children:[],classList:{add(){}},querySelector(){return this.label??=({})},setAttribute(){}});
 const host=node(); host.querySelector=()=>host.children[0]??null;
 const sandbox={bubble:()=>node(),document:{createElement(tag){assert.equal(tag,'a');return node()}}};
 vm.runInNewContext(snippet,sandbox);
 const render=sandbox.appendIsolatedRehearsalReview;
 assert.equal(render(host,row,{...review(fixture),signed_approval_ready:true}),false);
 assert.equal(render(host,row,{...review(fixture),source_ref:'other'}),false);
 assert.equal(render(host,row,review(fixture)),true);
 assert.equal(render(host,row,review(fixture)),true);
 assert.equal(host.children.length,1);
 assert.match(host.children[0].label.textContent,/RLT-01 scope review/);
 assert.match(html,/appendIsolatedRehearsalReview\(notice,message,data\.isolated_rehearsal_review\)/);
 assert.match(html,/appendIsolatedRehearsalReview\(notice,message,outcome\.isolated_rehearsal_review\)/);
});

test('direct scope matches the pinned plan without conversation identifiers or authority',()=>{
 const {request_id,source_ref,...pinned}=review(fixture);
 const scope=direct({session:fixture.session,env:fixture.env});
 assert.deepEqual(scope,pinned);
 assert.equal(Object.isFrozen(scope),true);
 assert.equal(scope.request_id,undefined);
 assert.equal(scope.source_ref,undefined);
});
test('direct scope rejects another owner, missing session, production and wrong project',()=>{
 assert.equal(direct({session:null,env:fixture.env}),null);
 assert.equal(direct({session:{...fixture.session,user_id:'10000000-0000-4000-8000-000000000009'},env:fixture.env}),null);
 assert.equal(direct({session:fixture.session,env:{...fixture.env,VERCEL_ENV:'production'}}),null);
 assert.equal(direct({session:fixture.session,env:{...fixture.env,REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:'other'}}),null);
 assert.equal(direct({session:{...fixture.session,config:{url:'https://other.supabase.co'}},env:fixture.env}),null);
});
test('direct route is GET-only, authenticated, and returns before conversation or work handling',()=>{
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 const start=api.indexOf("if(req.method==='GET'&&req.query?.scope_review==='RLT-01')");
 const end=api.indexOf("if(req.method==='GET'&&String(req.query?.list",start);
 assert.ok(api.indexOf("if(!session)fail('CHAT_SIGN_IN_REQUIRED',401)")<start && start>0);
 assert.ok(end>start&&end<api.indexOf("const conversationId=",end));
 const block=api.slice(start,api.indexOf("if(req.query?.qualification_intake",start));
 assert.match(block,/directIsolatedRehearsalScope\(\{session\}\)/);
 assert.match(block,/CHAT_SCOPE_REVIEW_UNAVAILABLE/);
 assert.doesNotMatch(block,/await|request_id|execute|assertSameOrigin|body/);
});
test('mobile deep link has its own read-only render, and never renders an approval',async()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const script=html.slice(html.indexOf(' let pinnedRehearsalRead=0;'),html.indexOf(' function showSignedIn(yes){'));
 const els=new Map(),calls=[];
 const sandbox={el:id=>{if(!els.has(id))els.set(id,{removeAttribute(attr){delete this[attr]}});return els.get(id)},
  AbortSignal,URLSearchParams,location:{search:'?review=RLT-01'},realityCurrentRoute:()=>'chat',
  fetch:async(...args)=>{calls.push(args);return {ok:true,json:async()=>args[0].includes('qualification_intake')?
   {ok:true,qualification_intake:{job_id:'RLT-01',status:'RLT01_EXACT_SCOPE_READY_TO_REGISTER',
    scope_fingerprint:'sha256:'+'a'.repeat(64),owner_approval_ready:false,new_original_admitted:false,
    shift_started:false,execution_authorized:false,installation_authorized:false,production_changed:false}}:out}}};
 let out={ok:true,scope:direct(fixture)};
 vm.runInNewContext(script,sandbox);
 await sandbox.loadPinnedRehearsal(false);
 assert.equal(calls.length,0);
 await sandbox.loadPinnedRehearsal(true);
 assert.equal(calls.length,2);
 assert.equal(calls[0][0],'/api/reality/personal-chat?scope_review=RLT-01');
 assert.equal(calls[0][1].method,undefined);
 assert.equal(calls[0][1].body,undefined);
 assert.equal(calls[1][0],'/api/reality/personal-chat?qualification_intake=RLT-01');
 assert.equal(calls[1][1].method,undefined);
 assert.equal(els.get('privatePinnedRehearsalRegister').hidden,false);
 assert.equal(els.get('privatePinnedRehearsalTitle').textContent,'RLT-01 scope review');
 assert.match(els.get('privatePinnedRehearsalBody').textContent,/Nothing was approved or started/);
 out={...out,scope:{...out.scope,signed_approval_ready:true}};
 await sandbox.loadPinnedRehearsal(true);
 assert.equal(els.get('privatePinnedRehearsalPlan').hidden,true);
 assert.equal(els.get('privatePinnedRehearsalPlan').href,undefined);
 assert.match(els.get('privatePinnedRehearsalBody').textContent,/could not verify/);
});
