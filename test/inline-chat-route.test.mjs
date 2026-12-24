import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {bindOscRealityChatRoute} from '../qualification/pinned/bind-osc-reality-chat-route.mjs';
const H='sha256:'+'a'.repeat(64);
test('only the published exact inline card can use one same-origin owner click',async()=>{
 const o=randomUUID(),channel=randomUUID(),requestId=randomUUID(),origin='https://reality.example';
 let approved=0;
 const route=bindOscRealityChatRoute({origin,listExactPending:async s=>s.owner===o&&s.channelId===channel?[requestId]:[],
  onOwnerChatAction:async x=>{
   if(x.requestId!==requestId||x.ownerSession.userId!==o||x.ownerSession.channelId!==channel)return null;
   if(x.action==='read')return {requestId,fingerprint:H,maximumCalls:1,ownerPolicyMaxCents:100,approval_surface:'REALITY_CHAT',approved:false};
   assert.equal(x.ownerSession.explicitOwnerAction,true);approved++;
   return {approved:true,requestId,capCents:100,execution_authorized:false,installation_authorized:false};
  }});
 const query={osc_reasoning:'1',conversation_id:channel};
 const body={action:'approve',request_id:requestId,cap_cents:100,fingerprint:H};
 const req={method:'POST',query,headers:{origin,'content-type':'application/json'},body};
 const read=await route({request:{method:'GET',query},authenticatedOwner:o});
 assert.equal(read.body.cards[0].maximum_spend_cents,100);assert.equal(approved,0);
 assert.equal((await route({request:{...req,headers:{...req.headers,origin:'https://else.example'}},authenticatedOwner:o})).http,404);
 assert.equal((await route({request:{...req,body:{...body,cap_cents:99}},authenticatedOwner:o})).http,409);
 assert.equal((await route({request:req,authenticatedOwner:randomUUID()})).http,409);assert.equal(approved,0);
 assert.equal((await route({request:req,authenticatedOwner:o})).body.ok,true);assert.equal(approved,1);
});

test('owner conversation survives unavailable card lookup and withholds cross-scope or self-certified findings',async()=>{
 const owner=randomUUID(),channel=randomUUID(),origin='https://reality.example';
 const message={kind:'OSC_GOVERNED_ADVISORY',owner_id:owner,channel_id:channel,receipt:H,message:'Fixture message',
  why_contact_now:'Fixture rationale',evidence:['fixture-observation'],independently_verified:false,execution_authorized:false,installation_authorized:false};
 let acted=0;
 const route=bindOscRealityChatRoute({origin,listExactPending:async()=>{throw Error('fixture approval outage');},
  onOwnerChatAction:async()=>{acted++;throw Error('GET may not approve');},
  listExactConversations:async r=>{assert.deepEqual(r,{owner,channelId:channel});
   return [message,{...message,owner_id:randomUUID()},{...message,independently_verified:true}];}});
 const x=await route({request:{method:'GET',query:{osc_reasoning:'1',conversation_id:channel}},authenticatedOwner:owner});
 assert.equal(x.http,200);assert.deepEqual(x.body.cards,[]);assert.equal(x.body.conversations.length,1);
 assert.equal(x.body.conversations[0].message,message.message);assert.equal(acted,0);
 assert.equal(Object.hasOwn(x.body.conversations[0],'owner_id'),false);
});
