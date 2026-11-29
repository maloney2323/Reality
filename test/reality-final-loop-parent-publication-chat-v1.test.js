import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {ownerFinalLoopParentDelivery} from '../api/reality/owner-final-loop-parent-delivery.js';
const owner='00000001-1111-4111-8111-111111111111';
const shift='00000002-1111-4111-8111-111111111111';
const delivery='00000003-1111-4111-8111-111111111111';
const hash='sha256:'+'a'.repeat(64), head='b'.repeat(40), project='benchmark';
const env={VERCEL_ENV:'preview',REALITY_RELEASE_CONTROL_RUNTIME_TOPOLOGY:'CANONICAL_BENCHMARK_PREVIEW',
 REALITY_FINAL_LOOP_ENGINE_SHADOW_ENABLED:'true',REALITY_FINAL_LOOP_SHARED_CONTINUITY_GUARD_ENABLED:'true',
 REALITY_FINAL_LOOP_CHILD_EXECUTION_ENABLED:'false',REALITY_FINAL_LOOP_PARENT_DELIVERY_ENABLED:'false',
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_PROJECT_REF:project,REALITY_RELEASE_CONTROL_DB_PROJECT_REF:project,
 REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,REALITY_FINAL_LOOP_SHARED_BENCHMARK_OWNER_ID:owner,
 REALITY_FINAL_LOOP_SHARED_BENCHMARK_SHIFT_ID:shift,REALITY_FINAL_LOOP_PARENT_PUBLICATION_ENABLED:'true'};
const db={project,strictSecrets:true,url:'https://benchmark.supabase.co'};
const packet={delivery_id:delivery,status:'AWAITING_EXACT_PUBLICATION_APPROVAL',publication_approved:false,
 source_head_sha:head,delivery_body_sha256:hash,proposal_fingerprint:hash,source_ref:'https://github.com/maloney2323/Reality/pull/307'};
async function run({method='GET',query={},body,headers={},sessionOwner=owner,environment=env,proof=true}={}){
 const calls=[];
 const res={code:0,payload:null,setHeader(){return this},status(n){this.code=n;return this},json(v){this.payload=v;return this}};
 await ownerFinalLoopParentDelivery({method,query,body,headers},res,{
 env:environment,config(){},authenticate:async()=>({user_id:sessionOwner,config:{url:db.url}}),database:()=>db,
 originCheck(){if(headers.origin!=='https://preview.example')throw Error('origin')},
 call:async(_db,name,args)=>{calls.push({name,args});if(name!=='reality_read_owner_final_loop_parent_deliveries_v1')throw Error('unexpected write');return {status:'FINAL_LOOP_OWNER_PARENT_DELIVERY_PACKET_READ_ONLY',owner_id:owner,shift_id:shift,read_only:true,publication_authorized:false,deliveries:[packet]}},
 broker:async args=>{calls.push({name:args.action,args});return {status:'FINAL_LOOP_PARENT_BROKER_CURRENT_PACKET_READBACK_VERIFIED',publication_ready:proof,source_head_sha:head,delivery_body_sha256:hash}}
 });
 return {res,calls};
}
test('canonical Chat GET reads the pinned existing shift and exact broker packet, without selecting or changing authority',async()=>{
 const {res,calls}=await run();assert.equal(res.code,200);assert.equal(res.payload.shift_id,shift);
 assert.equal(res.payload.publication_ready,true);assert.equal(res.payload.publication_authorized,false);
 assert.equal(calls.length,2);assert.equal(calls[0].args.p_owner_id,owner);assert.equal(calls[0].args.p_shift_id,shift);assert.equal(calls[1].name,'PREFLIGHT');
});
test('foreign owner, wrong shift, and production are rejected before reading or calling broker',async()=>{
 for(const options of [{sessionOwner:delivery},{query:{shift_id:delivery}},{environment:{...env,VERCEL_ENV:'production'}}]){
 const {res,calls}=await run(options);assert.equal(res.code,403);assert.equal(calls.length,0);}
});
test('unverified broker never enables publication and missing origin never calls approval',async()=>{
 const a=await run({proof:false});assert.equal(a.res.payload.publication_ready,false);
 const b=await run({method:'POST',body:{shift_id:shift}});assert.equal(b.res.code,403);assert.equal(b.calls.length,0);
});
test('publication control belongs in Chat rather than hidden Work panel; only explicit clicks POST',()=>{
 const src=readFileSync(new URL('../reality-chat-final-loop-parent-delivery-v1.js',import.meta.url),'utf8');
 assert.match(src,/composer.parentNode.insertBefore\(card,composer\)/);assert.doesNotMatch(src,/realityChatPanelWork/);
 assert.match(src,/let read=await readPackets\(null\)/);assert.match(src,/publication_ready:x.publication_ready===true/);
 assert.match(src,/approve.addEventListener\('click',async/);assert.equal((src.match(/method:'POST'/g)||[]).length,1);
});
