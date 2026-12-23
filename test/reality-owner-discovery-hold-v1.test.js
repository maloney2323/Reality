import test from 'node:test';
import assert from 'node:assert/strict';
import {readOwnerDiscoveryHolds} from '../src/reality-owner-discovery-hold-v1.js';
const owner='10000000-0000-4000-8000-000000000001',repo='provider:github-work:maloney2323/Reality';
const db={project:'txqgqqievsttobujcsli',url:'https://txqgqqievsttobujcsli.supabase.co',strictSecrets:true,secretKey:'fixture'};
const h={source_ref:repo,disposition:'NO_SUPPORTED_FINDING',review_status:'UNCERTAIN',evidence_receipt_sha256:'sha256:'+'a'.repeat(64),
 reviewed_at:'2026-12-22T16:19:16Z',additional_evidence:'NO_AUTHORIZED_READ_OPTION',execution_authorized:false,
 independently_verified:false,learning_recorded:false};
const now=()=>Date.parse('2026-12-22T17:00:00Z');
test('uses signed owner and exact isolate and strips any stored model prose before Chat',async()=>{
 const read=await readOwnerDiscoveryHolds({session:{user_id:owner},db,now,call:async(conn,rpc,body)=>{
  assert.equal(conn,db);assert.equal(rpc,'reality_read_owner_github_discovery_holds_v1');assert.deepEqual(body,{p_owner_id:owner});
  return {owner_id:owner,holds:[{...h,primary_reason_private:'must never appear in the owner response'}]};
 }});
 assert.deepEqual(read,[h]);
});
test('rejects another owner, wrong project and anything that asserts execution or learning',async()=>{
 const session={user_id:owner},opts={session,db,now};
 assert.equal(await readOwnerDiscoveryHolds({...opts,db:{...db,project:'not-isolate'},call:()=>assert.fail()}),null);
 assert.equal(await readOwnerDiscoveryHolds({...opts,call:async()=>({owner_id:'someone else',holds:[h]})}),null);
 assert.deepEqual(await readOwnerDiscoveryHolds({...opts,call:async()=>({owner_id:owner,holds:[{...h,execution_authorized:true},{...h,learning_recorded:true}]})}),[]);
});
