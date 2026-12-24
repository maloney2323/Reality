import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {bindOscExactOpenAIQuote} from '../qualification/pinned/bind-osc-exact-openai-quote.mjs';
import {oscDigest} from '../qualification/pinned/bind-osc-signed-worker.mjs';
const h=c=>'sha256:'+c.repeat(64);
function fixture({cents=100,tokens=6000}={}){
 const request={model:'gpt-5.4-2026-03-05',store:false,tool_choice:'none',max_output_tokens:1200,
  input:[{role:'system',content:'test'},{role:'user',content:'intercepted fixture'}],
  text:{format:{name:'osc_advisory',strict:true,type:'json_schema',schema:{type:'object'}}}};
 const permit={model:request.model,requestDigest:oscDigest(request),permitReceipt:h('a'),fingerprint:h('b'),key:h('c'),
  status:'EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT',requestId:randomUUID(),approved:true,
  approval_surface:'REALITY_CHAT',capCents:cents,expiresAt:Date.now()+60000,execution_authorized:false,installation_authorized:false};
 const base={requestDigest:permit.requestDigest,key:permit.key,permitReceipt:permit.permitReceipt};
 let current=permit,n=0,saved=null;
 const bind=bindOscExactOpenAIQuote({apiKey:'fixture',readCurrentPermit:async()=>current,
  bindIssuerQuote:async q=>{saved=q;current={...current,verified_quote:q};return true},
  fetchImpl:async(url,o)=>{++n;assert.equal(url,'https://api.openai.com/v1/responses/input_tokens');
   assert.deepEqual(JSON.parse(o.body),{model:request.model,input:request.input,text:request.text,tool_choice:'none'});
   return Response.json({object:'response.input_tokens',input_tokens:tokens});
  }});
 return {run:over=>bind({request,permit,base,...over}),get calls(){return n},get saved(){return saved},
  changed:x=>{current=x;},permit,request};
}
test('exact approved request gets a rounded-up fully reserved quote and recovers it without another count',async()=>{
 const f=fixture();assert.equal(await f.run(),true);
 assert.equal(f.saved.reserved_microusd,36300);assert.equal(f.saved.inputTokens,6000);
 assert.equal(f.saved.requestDigest,oscDigest(f.request));assert.equal(await f.run(),true);assert.equal(f.calls,1);
});
test('no token-count egress for an absent, revoked or changed consent and no quote over cap',async()=>{
 const f=fixture();f.changed(null);
 assert.equal(await f.run(),false);assert.equal(f.calls,0);
 f.changed(f.permit);
 assert.equal(await f.run({request:{...f.request,max_output_tokens:1199}}),false);assert.equal(f.calls,0);
 const cheap=fixture({cents:1});assert.equal(await cheap.run(),false);assert.equal(cheap.calls,1);assert.equal(cheap.saved,null);
 const long=fixture({tokens:250001});assert.equal(await long.run(),false);assert.equal(long.saved,null);
});
