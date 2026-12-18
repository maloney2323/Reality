import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const moduleUrl=new URL('../src/reality-ppf-deadline-recoverable-ingress-v1.js',import.meta.url);
const child=`
import {readFileSync,writeFileSync,renameSync} from 'node:fs';
import {bindRecoverableDeadlineIngress,DEADLINE_CONFIRMATION_TOPIC} from '${moduleUrl.href}';
const [path,mode]=process.argv.slice(1);
const state=JSON.parse(readFileSync(path));
const persist=()=>{writeFileSync(path+'.tmp',JSON.stringify(state));renameSync(path+'.tmp',path);};
const id='47f16d45-61ae-4146-bbda-194f594a7e04',ownerId='c182a803-9093-4ad8-be0a-0fec0ab1dcb5';
const shiftId='82c53623-d207-4f8a-8251-a2ff1b8798f0',sha='sha256:'+'a'.repeat(64);
const stamp=Date.parse('2026-12-16T01:00:00.000Z');
const dueAt=new Date(stamp+3000).toISOString();
const queue={handleNodeCallback:fn=>fn,async send(topic,payload,options){
 if(mode==='killed') process.kill(process.pid,'SIGKILL');
 const prior=state.queue.find(m=>m.key===options.idempotencyKey);
 if(prior)return {messageId:prior.id};
 const id='msg-'+(state.queue.length+1);
 state.queue.push({id,topic,payload,key:options.idempotencyKey});persist();return {messageId:id};
}};
const ledger={async query(sql,args){
 const name=sql.match(/reality_internal\\.(\\w+)/)[1];let value;
 switch(name){
 case 'confirm_ppf_business_deadline_v1':
  if(args[0]!==ownerId||args[2]!==id||args[5]!==new Date(stamp).toISOString())throw Error('invalid confirmation');
  if(!state.expectation){state.expectation={expectationId:id,ownerId,shiftId,dueAt,continuityRootId:shiftId,
   continuityHead:sha,revision:1,expectationReceipt:sha,kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE'};state.confirmed++;persist();}
  value={expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false};break;
 case 'read_exact_ppf_business_deadline_v1': value={status:'CURRENT',expectation:state.expectation};break;
 case 'read_ppf_business_deadline_publication_v1':
  value={status:state.ack?'DELIVERY_ACCEPTED_NOT_OBSERVED':'PUBLICATION_PENDING',execution_authorized:false,
   expectation_id:id,expectation_receipt_sha256:sha};break;
 case 'record_ppf_business_deadline_publication_v1':
  state.ack??={expectation_id:id,expectation_receipt_sha256:sha,message_id:args[4],execution_authorized:false};
  persist();value=state.ack;break;
 case 'observe_ppf_business_deadline_v1':
  if(args[1]!==sha)throw Error('wrong receipt');
  value={status:state.observations?'OBSERVATION_ALREADY_RECORDED':'OBSERVATION_RECORDED',receipt:sha,executionAuthorized:false};
  if(!state.observations){state.observations++;persist();}break;
 default:throw Error(name);
 }
 return {rows:[{value}]};
}};
const app=bindRecoverableDeadlineIngress({environment:'preview',enabled:true,deploymentId:'isolate-unit-123',
 attestationKey:Buffer.alloc(32,4),ledger,queue,now:()=>stamp+(mode==='due'||mode==='restart-late'?5000:10)});
if(mode==='submit'){
 // Stable original clock is the actual time the user confirmed.
 const submit=bindRecoverableDeadlineIngress({environment:'preview',enabled:true,deploymentId:'isolate-unit-123',
  attestationKey:Buffer.alloc(32,4),ledger,queue,now:()=>stamp});
 await submit.acceptOwnerConfirmation({session:{user_id:ownerId},packetId:shiftId,confirmationId:id,dueAt,expectedContinuityHead:sha});
}else if(mode==='tampered'){
 const m=state.queue[0];
 const result=await app.queueCallback({...m.payload,ownerId:shiftId},{topicName:m.topic});
 if(result.status!=='DEADLINE_INGRESS_REJECTED')throw Error('tampering accepted');
}else{
 const m=mode==='due'?state.queue[1]:state.queue[0];
 await app.queueCallback(m.payload,{topicName:m.topic});
}
`;

test('redelivery of the original accepted owner event recovers process death after Ledger commit but before publish',()=>{
 const dir=mkdtempSync(join(tmpdir(),'reality-deadline-crash-'));
 try{
  const file=join(dir,'durable-fixture.json');
  writeFileSync(file,JSON.stringify({queue:[],confirmed:0,observations:0}));
  const run=mode=>spawnSync(process.execPath,['--input-type=module','-e',child,file,mode],{encoding:'utf8'});
  const read=()=>JSON.parse(readFileSync(file));
  for(const mode of ['submit','tampered']){
   const r=run(mode); assert.equal(r.status,0,r.stderr);
  }
  assert.equal(read().queue.length,1);assert.equal(read().confirmed,0);
  const killed=run('killed');assert.equal(killed.signal,'SIGKILL',killed.stderr);
  assert.equal(read().confirmed,1);assert.equal(read().queue.length,1);assert.equal(read().ack,undefined);
  for(const mode of ['restart-late','restart-late','due','due']){
   const r=run(mode);assert.equal(r.status,0,r.stderr);
  }
  const final=read();assert.equal(final.confirmed,1);assert.equal(final.queue.length,2);
  assert.equal(final.ack.message_id,'msg-2');assert.equal(final.observations,1);
 }finally{rmSync(dir,{recursive:true,force:true});}
});

test('only explicit signed owner choice approves a CEO review and replay reuses its attestation',async()=>{
 const {bindRecoverableDeadlineIngress,DEADLINE_CONFIRMATION_TOPIC}=await import(moduleUrl);
 const stamp=Date.parse('2026-12-16T01:00:00.000Z');
 const id='47f16d45-61ae-4146-bbda-194f594a7e04',ownerId='c182a803-9093-4ad8-be0a-0fec0ab1dcb5';
 const shiftId='82c53623-d207-4f8a-8251-a2ff1b8798f0',sha='sha256:'+'a'.repeat(64);
 const dueAt=new Date(stamp+3000).toISOString();
 let token, calls=[], approval, losePublish=true;
 const queue={handleNodeCallback:fn=>fn,async send(topic,payload){
  if(topic===DEADLINE_CONFIRMATION_TOPIC){token=payload;return {messageId:'confirmation'};}
  if(losePublish){losePublish=false;throw Error('lost publish');}
  return {messageId:'wake'};
 }};
 const ledger={async query(sql,args){
  const name=sql.match(/reality_internal\.(\w+)/)[1];calls.push(name);
  let value={expectation_id:id,expectation_receipt_sha256:sha,execution_authorized:false};
  if(name==='confirm_deadline_with_exact_ceo_review_v1'){
   assert.deepEqual(args.slice(0,6),[ownerId,shiftId,id,dueAt,sha,new Date(stamp).toISOString()]);
   assert.match(args[6],/^sha256:[a-f0-9]{64}$/);
   approval??=args[6];assert.equal(args[6],approval);
   value={...value,ceo_review_scope:'ONE_ADVISORY_DEADLINE_REVIEW',ceo_approval_receipt_sha256:approval,model_inquiry_authorized:false};
  }else if(name==='read_exact_ppf_business_deadline_v1')value={status:'CURRENT',expectation:{expectationId:id,ownerId,shiftId,dueAt,
   continuityRootId:shiftId,continuityHead:sha,revision:1,expectationReceipt:sha,kind:'OWNER_CONFIRMED_BUSINESS_DEADLINE'}};
  else if(name==='read_ppf_business_deadline_publication_v1')value={...value,status:'PUBLICATION_PENDING'};
  else if(name==='record_ppf_business_deadline_publication_v1')value={...value,message_id:'wake'};
  else throw Error(name);
  return {rows:[{value}]};
 }};
 const bind=()=>bindRecoverableDeadlineIngress({ledger,queue,environment:'preview',enabled:true,
  deploymentId:'draft-review-123',attestationKey:Buffer.alloc(32,4),now:()=>stamp,onExecutiveReviewEvidence:async()=>{}});
 const input={session:{user_id:ownerId},packetId:shiftId,confirmationId:id,dueAt,expectedContinuityHead:sha};
 const meta={topicName:DEADLINE_CONFIRMATION_TOPIC};
 await assert.rejects(bind().acceptOwnerConfirmationWithCeoReview(input),/EXPLICIT_OWNER/);
 await bind().acceptOwnerConfirmation(input);
 const ordinary=token;
 await bind().acceptOwnerConfirmationWithCeoReview({...input,confirmedCeoReview:'ONE_ADVISORY_DEADLINE_REVIEW'});
 assert.equal((await bind().queueCallback({...token,mac:ordinary.mac},meta)).status,'DEADLINE_INGRESS_REJECTED');
 assert.equal((await bind().queueCallback({...token,ownerId:shiftId},meta)).status,'DEADLINE_INGRESS_REJECTED');
 assert.equal(calls.length,0);
 await assert.rejects(bind().queueCallback(token,meta),/lost publish/);
 assert.ok(approval);
 assert.equal((await bind().queueCallback(token,meta)).status,'DELIVERY_ACCEPTED_NOT_OBSERVED');
 assert.equal(calls.filter(x=>x==='confirm_deadline_with_exact_ceo_review_v1').length,2);
});
