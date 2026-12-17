import {directIsolatedRehearsalScope} from './reality-isolated-rehearsal-review-v1.js';

const READY='RLT01_EXACT_SCOPE_READY_TO_REGISTER';
const REGISTERED='RLT01_CANDIDATE_REGISTERED_AWAITING_QUALIFICATION';
const GATE='QUALIFY_EXISTING_SIGNED_WORKER_AND_INDEPENDENT_VERIFIER_BEFORE_APPROVAL';
const HASH=/^sha256:[a-f0-9]{64}$/;
const RPC='reality_read_stage_rlt01_qualification_intake_v1';
const noAuthority=['owner_approval_ready','new_original_admitted','shift_started',
 'execution_authorized','installation_authorized','production_changed'];

function validated(v,owner,expected){
 if(![READY,REGISTERED].includes(v?.status)||v.owner_id!==owner||v.job_id!=='RLT-01'||
    v.gate!==GATE||!HASH.test(v.scope_fingerprint||'')||
    (expected&&v.scope_fingerprint!==expected)||noAuthority.some(key=>v[key]!==false))
  throw new Error('RLT01_INTAKE_READBACK_UNVERIFIED');
 return Object.freeze({status:v.status,job_id:v.job_id,scope_fingerprint:v.scope_fingerprint,
  gate:GATE,...Object.fromEntries(noAuthority.map(key=>[key,false]))});
}

export async function requestRlt01Intake({session,db,call,env=process.env,mode='read',fingerprint=null}){
 if(!directIsolatedRehearsalScope({session,env})||
    db?.strictSecrets!==true||!db.secretKey||db.url!==session.config.url||
    db.project!==env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  throw new Error('RLT01_INTAKE_SCOPE_UNVERIFIED');
 if(!['read','register'].includes(mode)||(mode==='read'?fingerprint!==null:!HASH.test(fingerprint||'')))
  throw new Error('RLT01_INTAKE_EXACT_SCOPE_REQUIRED');
 const owner=session.user_id;
 const read=async expected=>validated(await call(db,RPC,{
  p_owner_id:owner,p_expected_scope:expected
 },{timeoutMs:4000}),owner,expected);
 if(mode==='read')return read(null);
 const staged=await read(fingerprint);
 if(staged.status!==REGISTERED)throw new Error('RLT01_INTAKE_REGISTRATION_UNVERIFIED');
 // A fresh transaction must see the same immutable candidate. Do not retry a
 // write after a lost reply; Chat offers the read-only status action instead.
 const confirmed=await read(null);
 if(confirmed.status!==REGISTERED||confirmed.scope_fingerprint!==staged.scope_fingerprint)
  throw new Error('RLT01_INTAKE_READBACK_UNVERIFIED');
 return confirmed;
}
