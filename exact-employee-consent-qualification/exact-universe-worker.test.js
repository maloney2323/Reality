import {inspectSignalIntegrity} from '../src/reality-governed-fragmented-signal-cleaner-v0.1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';
const event={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:'fbc8733c-1234-4777-8888-333333333333',event_id:'07bf903c-4567-4444-8888-333333333333',source_ref:'provider:reality-employee-work:'+'b'.repeat(64),evidence_receipt_sha256:'sha256:'+'c'.repeat(64)};
const claim_id='aeb9033c-1234-4444-8888-333333333333',checkpoint_id='09eb5d91-5678-4444-8888-333333333333',snapshot_sha256='sha256:'+'a'.repeat(64);
const common={...event,checkpoint_id,read_only:true,model_inquiry_authorized:false,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false};
const observation='Evidence remains unverified';
const known_at='2026-12-22T17:40:00.000Z';
const intake=inspectSignalIntegrity({message:observation,source:'PROVIDER_OBSERVATION',sourceRef:event.source_ref,observedAt:known_at});
const intake_signal={packet_id:intake.packet_id,transformation_receipt_id:intake.transformation_receipt_id,
 raw_content_digest:intake.raw_content_digest};
const checkpoint={...common,intake_signal,status:'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CHECKPOINTED',snapshot_sha256,reason:'EXACT_REASONING_AUTHORITY_MISSING'};
const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
const never=()=>assert.fail('no provider or standing action should be called');
test('native checkpoint stays evidence-only and redelivery does not repeat read or record',async()=>{
 const calls=[];
 let recorded=false;
 const fn=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f,send:never},review:never,selectEvidence:never,
  exactEmployeeCheckpointOnly:true,invokeLedger:async(phase,p)=>{
   calls.push(phase);
   for(const k of Object.keys(event))assert.equal(event[k],p[k]);
   if(phase==='claim')return recorded?checkpoint:{...common,status:'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_LEASED',claim_id};
   assert.equal(p.claim_id,claim_id);
   if(phase==='read')return {...common,status:'UNIVERSE_EXACT_EMPLOYEE_EVIDENCE_CURRENT',claim_id,snapshot_sha256,observation,known_at};
   assert.equal(phase,'record');
   assert.deepEqual(p,{...event,claim_id,snapshot_sha256,intake_signal});
   recorded=true;
   return checkpoint;
  }});
 assert.deepEqual(await fn(event,meta),checkpoint);
 assert.deepEqual(await fn(event,meta),checkpoint);
 assert.deepEqual(calls,['claim','read','record','claim']);
});
test('evidence-only mode refuses a regular model-authorized lease',async()=>{
 const fn=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f,send:never},review:never,selectEvidence:never,
  exactEmployeeCheckpointOnly:true,invokeLedger:async(phase)=>{
   assert.equal(phase,'claim');
   return {...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',claim_id,model_inquiry_authorized:true};
  }});
 assert.equal((await fn(event,meta)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
});
