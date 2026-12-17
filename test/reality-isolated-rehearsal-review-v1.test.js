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
const fixtureModule=raw.replace(/const fingerprint='[a-f0-9]{64}'/,"const fingerprint='"+digest+"'");
assert.notEqual(fixtureModule,raw);
const {isolatedRehearsalReview:review}=await import('data:text/javascript,'+encodeURIComponent(fixtureModule));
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
