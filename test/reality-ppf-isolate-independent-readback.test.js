import {test} from 'node:test';
import assert from 'node:assert/strict';
import {bindIndependentExternalOutcomeReadback,bindLedgerIndependentExternalOutcomeReadback} from '../src/reality-independent-external-outcome-readback-v1.js';

const uuid=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const sha=x=>'sha256:'+x.repeat(64);
const scope={owner_id:uuid(1),target_observation_id:uuid(2),target_receipt_sha256:sha('a')};
const exact={...scope,target_claim_sha256:sha('b'),source_system:'receiving-register',
 source_ref:'provider:receiving-register:receipt-2',source_grant_id:uuid(3)};
const confined={read_only:true,execution_authorized:false};
const now=()=>Date.parse('2026-12-16T18:03:00.000Z');
const checked='2026-12-16T18:02:00.000Z';

function createFixture(){
 const calls=[];
 const target={...scope,...confined,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
  target_source_system:'google-calendar',target_source_ref:'provider:google-calendar:example',
  target_known_at:'2026-12-16T18:00:00.000Z',target_claim_sha256:sha('b')};
 const allowance={...exact,...confined,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
  source_read_authorized:true,expires_at:'2026-12-16T18:05:00.000Z'};
 const proof={...exact,...confined,schema:'reality-independent-outcome-source-readback-v1',
  verified_at:checked,source_read_authorized:true,source_receipt_sha256:sha('c'),outcome_check:'MATCH'};
 const params={now,ledger:{async query(sql,args){
  assert.match(sql,/read_external_outcome_verification_target_v1/);
  assert.deepEqual(args,Object.values(scope));
  calls.push('target');return {rows:[{value:target}]};
 }},readCurrentAllowance:async input=>{
  assert.deepEqual(input,scope);calls.push('allowance');return allowance;
 },sourceReaders:new Map([['receiving-register',async input=>{
  assert.deepEqual(input,exact);calls.push('source');return proof;
 }]]),withLockedAllowance:async(input,visit)=>{
  assert.deepEqual(input,exact);calls.push('lock');
  return visit({lockedAllowance:allowance,async query(sql,args){
   assert.match(sql,/record_independent_external_outcome_v1/);
   assert.deepEqual(args.slice(0,2),Object.values(scope).slice(0,2));
   calls.push('write');
   const saved=JSON.parse(args[2]);
   assert.equal(saved.source_grant_id,undefined);
   assert.equal(saved.target_receipt_sha256,scope.target_receipt_sha256);
   assert.equal(saved.target_claim_sha256,exact.target_claim_sha256);
   assert.equal(saved.source_receipt_sha256,proof.source_receipt_sha256);
   assert.equal(saved.execution_authorized,false);
   return {rows:[{value:{...saved,schema:'reality-independent-external-outcome-readback-v1',
    standing:'CURRENT_VERIFIED',disposition:saved.outcome_check==='MATCH'?'CONFIRMED':'DISPROVEN',
    verification_id:uuid(4),receipt_sha256:sha('d')}}]};
  }});
 }};
 return {calls,allowance,proof,params};
}

test('the independent reader records an exact positive or negative check only with a fresh locked source allowance',async()=>{
 for(const outcome of ['MATCH','CONTRADICTS']){
  const f=createFixture();f.proof.outcome_check=outcome;
  const result=await bindIndependentExternalOutcomeReadback(f.params)(scope);
  assert.equal(result.status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
  assert.equal(result.execution_authorized,false);
  assert.deepEqual(f.calls,['target','allowance','source','lock','write']);
 }
});
test('an incoming notification cannot select a source or provide an outcome',async()=>{
 const f=createFixture();const run=bindIndependentExternalOutcomeReadback(f.params);
 assert.equal((await run({...scope,source_ref:exact.source_ref})).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.equal((await run({...scope,outcome_check:'MATCH'})).status,'EXTERNAL_OUTCOME_TARGET_UNVERIFIED');
 assert.deepEqual(f.calls,[]);
});
test('missing scope, expiry, wrong owner, circular source and unknown result never create learning',async()=>{
 for(const [field,value] of [['owner_id',uuid(99)],['expires_at',checked],['source_system','google-calendar'],
  ['source_read_authorized',false]]){
  const f=createFixture();f.allowance[field]=value;
  assert.equal((await bindIndependentExternalOutcomeReadback(f.params)(scope)).status,'EXTERNAL_OUTCOME_SOURCE_NOT_AUTHORIZED');
  assert.deepEqual(f.calls,['target','allowance']);
 }
 for(const [field,value] of [['target_claim_sha256',sha('f')],['outcome_check','UNKNOWN'],
  ['source_receipt_sha256',scope.target_receipt_sha256],['verified_at','2026-12-16T18:04:00.000Z']]){
  const f=createFixture();f.proof[field]=value;
  assert.equal((await bindIndependentExternalOutcomeReadback(f.params)(scope)).status,'EXTERNAL_OUTCOME_NOT_ESTABLISHED');
  assert.deepEqual(f.calls,['target','allowance','source']);
 }
});
test('a grant revoked or changed after the read cannot write the independent receipt',async()=>{
 for(const updated of [{source_read_authorized:false},{source_grant_id:uuid(100)}]){
  const f=createFixture();
  f.params.withLockedAllowance=(_input,visit)=>visit({
   lockedAllowance:{...f.allowance,...updated},query:async()=>assert.fail('stale approval wrote a receipt')});
  assert.equal((await bindIndependentExternalOutcomeReadback(f.params)(scope)).status,'EXTERNAL_OUTCOME_READ_BASIS_CHANGED');
 }
});


test('the native verifier binding sends the exact read allowance back to the atomic recorder',async()=>{
 for(const revoked of [false,true]){
  const f=createFixture();const target=f.params.ledger;
  const ledger={async query(sql,args){
   if(sql.includes('read_external_outcome_verification_target_v1'))return target.query(sql,args);
   if(sql.includes('read_exact_external_outcome_allowance_v1')){
    assert.deepEqual(args,Object.values(scope));f.calls.push('allowance');
    return {rows:[{value:f.allowance}]};
   }
   if(sql.includes('read_external_outcome_verifier_replay_v1')){
    assert.deepEqual(args.slice(0,3),Object.values(scope));
    assert.deepEqual(JSON.parse(args[3]),f.allowance);f.calls.push('replay lookup');
    return {rows:[{value:{...f.allowance,status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'}}]};
   }
   assert.match(sql,/record_external_outcome_under_allowance_v1/);
   assert.deepEqual(JSON.parse(args[3]),f.allowance);
   f.calls.push('atomic write');
   const proof=JSON.parse(args[2]);
   assert.equal(proof.target_claim_sha256,f.allowance.target_claim_sha256);
   return {rows:[{value:revoked?null:{...proof,schema:'reality-independent-external-outcome-readback-v1',
    standing:'CURRENT_VERIFIED',disposition:'CONFIRMED',verification_id:uuid(4),receipt_sha256:sha('d')}}]};
  }};
  const run=bindLedgerIndependentExternalOutcomeReadback({ledger,now,sourceReaders:f.params.sourceReaders});
  assert.equal((await run(scope)).status,revoked?'EXTERNAL_OUTCOME_READ_BASIS_CHANGED':'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
  assert.deepEqual(f.calls,['target','allowance','replay lookup','source','atomic write']);
 }
});

test('handled or withdrawn native outcomes do not repeat the provider read',async()=>{
 for(const recovered of [true,false]){
  const f=createFixture();
  const prior={...exact,...confined,status:'EXTERNAL_OUTCOME_PREVIOUSLY_VERIFIED',
   verification_id:uuid(4),receipt_sha256:sha('d')};
  const ledger={async query(sql,args){
   if(sql.includes('read_external_outcome_verification_target_v1'))return f.params.ledger.query(sql,args);
   if(sql.includes('read_exact_external_outcome_allowance_v1'))return {rows:[{value:f.allowance}]};
   if(sql.includes('read_external_outcome_verifier_replay_v1'))return {rows:[{value:recovered?prior:null}]};
   assert.fail('terminal target must not write a new outcome');
  }};
  const run=bindLedgerIndependentExternalOutcomeReadback({ledger,now,sourceReaders:f.params.sourceReaders});
  const result=await run(scope);
  assert.equal(result.status,recovered?'EXTERNAL_OUTCOME_VERIFICATION_RECORDED':'EXTERNAL_OUTCOME_NOT_OPEN_FOR_VERIFICATION');
  assert.equal(result.recovered,recovered?true:undefined);
  assert.deepEqual(f.calls,['target']);
 }
});

