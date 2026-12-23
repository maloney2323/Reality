import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const js=readFileSync(new URL('./reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
const from=js.indexOf(" const batchReview=node");
const to=js.indexOf(" window.addEventListener('reality:private-session-ready',()=>void showBacklogBatchReview()",from);
const script=js.slice(from,to);
const h=x=>'sha256:'+x;
const inventory=h('cf2db7d394363ac3e52ba3e7391b04f00bd7f1c3b26e869dee73e60ff81abd9e');
const manifest=h('87e9f674fa5ece514e8f7acdd11529d7e4860fd5c5ba87d7d628eb5a5edc32c2');
const at=Date.now(), Until=new Date(at+60000).toISOString();
async function fixture(patch={},onPrepare=()=>{}){
 const actions=[], doc={visibilityState:'visible'};
 const node=(tag,cls,label)=>({tag,label,kids:[],events:{},setAttribute(){},remove(){},
  append(...xs){for(const x of xs)x.parentNode=this;this.kids.push(...xs);},
  replaceChildren(...xs){this.kids=xs;},addEventListener(k,fn){this.events[k]=fn;}});
 const thread=node('thread');
 const b={read_only:true,independent_verification_in_scope:true,model_spend_authorized:false,
  job_started:false,shift_authorized:false,installation_authorized:false,external_writes_authorized:false,finding_count:128,
  source_count:93,max_read_intents:256,scope_fingerprint:h('a'.repeat(64)),inventory_sha256:inventory,
  status:'BACKLOG_READ_ONLY_REVIEW_READY',binding_expires_at:Until};
 const prepare={status:'WORK_BATCH_FUNDED_REVIEW_READY',cap_cents:100,finding_count:128,inventory_sha256:inventory,
  manifest_sha256:manifest,currency:'USD',model_spend_authorized:false,execution_authorized:false,
  approval_fingerprint:h('b'.repeat(64)),expires_at:Until,...patch};
 await runInNewContext(script+'\nshowBacklogBatchReview();',{node,thread,signed:{},MutationObserver:class{observe(){}},
  isChat:()=>true,isSigned:()=>true,window:{realityActiveConversationId:()=>1},location:{href:'https://example.invalid/chat'},
  document:doc,URL,AbortSignal,fetch:async(_url,req)=>{
   if(req.method==='GET')return {ok:true,json:async()=>({batch:b,funded_connected:true})};
   const val=JSON.parse(req.body);actions.push(val);
   if(val.action==='prepare'){onPrepare(doc);return {ok:true,json:async()=>({funded:prepare})}}
   return {ok:true,json:async()=>({funded:{status:'WORK_BATCH_FUNDED_CONSENT_RECORDED',cap_cents:100,
    model_spend_authorized:true,execution_authorized:false,expires_at:Until}})};
  }});
 return {actions,card:thread.kids[0],approve:thread.kids[0].kids.find(k=>k.tag==='button')};
}
test('one explicit approval button, visible cap, no input and no approval on display',async()=>{
 const f=await fixture();assert.deepEqual(f.actions,[]);assert.equal(f.approve.label,'Approve');
 assert.ok(f.card.kids.some(k=>k.label?.includes('Maximum total cost: $1')));assert.ok(!f.card.kids.some(k=>k.tag==='input'));
 await f.approve.events.click({isTrusted:false});assert.deepEqual(f.actions,[]);
 await f.approve.events.click({isTrusted:true});assert.deepEqual(f.actions.map(x=>x.action),['prepare','approve']);
 assert.equal(f.actions[1].cap_cents,100);
});
test('changed cap, manifest, inventory, expiry or hidden Chat cannot approve',async()=>{
 for(const patch of [{cap_cents:101},{manifest_sha256:h('f'.repeat(64))},{inventory_sha256:h('e'.repeat(64))},{expires_at:'2025-01-01T00:00:00Z'}]){
  const f=await fixture(patch);await f.approve.events.click({isTrusted:true});assert.deepEqual(f.actions.map(x=>x.action),['prepare']);
 }
 const f=await fixture({},doc=>{doc.visibilityState='hidden';});await f.approve.events.click({isTrusted:true});
 assert.deepEqual(f.actions.map(x=>x.action),['prepare']);
});
