import test from 'node:test';
import assert from 'node:assert/strict';
import {readOwnerExternalUniverseAdvisories} from '../src/reality-owner-external-universe-chat-v1.js';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';

const uuid=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const at='2026-03-02T00:00:00.000Z';
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:uuid(1),owner_id:uuid(2),
 source_ref:'provider:google-calendar:'+'a'.repeat(64),evidence_receipt_sha256:sha('b')};
const common={...delivery,read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false,claim_id:uuid(3)};

test('a verified correction wakes a new advisory, never replays the old decision or renews spend',async()=>{
 const wake={...delivery,kind:'VERIFIED_VERDICT_CORRECTION',event_id:uuid(19),affected_event_id:uuid(1),evidence_receipt_sha256:sha('a')};
 const base={...common,...wake};
 const prior={owner_id:wake.owner_id,source_ref:wake.source_ref,read_only:true,execution_authorized:false,
  independently_verified:false,anchor_receipt_sha256:sha('b'),decision_receipt_sha256:sha('e'),
  known_at:'2026-03-01T00:00:00Z',findings:[{kind:'MATERIAL_UNCERTAINTY',finding:'Check expected.',
   reconsider_if:'Separate result arrives.',evidence_ids:['evidence_1']}]};
 const verdict={kind:'INDEPENDENT_VERDICT_CORRECTION',correction_receipt_sha256:wake.evidence_receipt_sha256,
  superseded_receipt_sha256:sha('d'),affected_decision_receipt_sha256:prior.decision_receipt_sha256,
  known_at:at,verified_at:at,exact_claim:'The independently observed supplier delivery occurred.',disposition:'DISPROVEN'};
 const lease={...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
  model_inquiry_authorized:true,follow_up_model_reserved:false};
 const snapshot={...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
  prior_findings:prior,observations:[{owner_id:wake.owner_id,source_ref:wake.source_ref,source_read_authorized:true,
   observation_receipt_sha256:wake.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),known_at:at,verdict_correction:verdict}]};
 let reviews=0,receipt,denied=false,dropped=true,writes=0;
 const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f},now:()=>Date.parse(at),
  invokeLedger:async(phase,request)=>{
   assert.equal(request.event_id,wake.event_id);
   assert.equal(request.affected_event_id,wake.affected_event_id);
   if(phase==='claim')return denied?null:(receipt??lease);
   if(phase==='read')return snapshot;
   writes++;
   assert.equal(request.prior_advisory_receipt_sha256,prior.decision_receipt_sha256);
   assert.match(request.advisory_signal?.intake_packet??'',/^rsp:[a-f0-9]{32}$/);
   assert.match(request.advisory_signal?.output_transformation??'',/^tr:[a-f0-9]{32}$/);
   receipt={...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('f'),
    prior_advisory_receipt_sha256:prior.decision_receipt_sha256,decision:JSON.parse(request.decision_text),
    advisory_signal:request.advisory_signal};
   if(dropped){dropped=false;throw Error('simulated lost receipt reply');}
   return receipt;
  },review:async input=>{
   reviews++;
   assert.equal(input.universePPF.evidence_horizons.independent_verdict_correction.correction_evidence_id,'evidence_1');
   assert.equal(JSON.parse(JSON.parse(input.evidence[0].observation).untrusted_observation).disposition,'DISPROVEN');
   return {mode:'defer',reason:'The exact outcome was disproven; leave proposed work unapproved.',
    next_step:'',evidence_ids:['evidence_1','evidence_2'],findings:[{
     kind:'MATERIAL_UNCERTAINTY',finding:'The prior advisory is superseded; no completion is established.',
     reconsider_if:'A current and independent business result is received.',evidence_ids:['evidence_1','evidence_2']}]};
  }});
 const md={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 denied=true;assert.equal((await handler(wake,md)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 denied=false;verdict.affected_decision_receipt_sha256=sha('f');
 assert.equal((await handler(wake,md)).status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 verdict.affected_decision_receipt_sha256=prior.decision_receipt_sha256;
 await assert.rejects(handler(wake,md),/lost receipt reply/);
 assert.equal((await handler(wake,md)).recovered,true);
 assert.equal(reviews,1);
 assert.equal(writes,1);
 const session={user_id:wake.owner_id},project='txqgqqievsttobujcsli';
 const db={strictSecrets:true,project,url:'https://'+project+'.supabase.co',secretKey:'fixture-only'};
 const scoped={source_ref:wake.source_ref,known_at:at,evidence_receipt_sha256:wake.evidence_receipt_sha256,
  decision_receipt_sha256:receipt.decision_receipt_sha256,decision:receipt.decision,advisory_signal:receipt.advisory_signal};
 const read= row=>readOwnerExternalUniverseAdvisories({session,db,call:async(_,rpc,args)=>{
  assert.equal(rpc,'reality_read_owner_external_universe_advisories_v1');
  assert.deepEqual(args,{p_owner_id:wake.owner_id});
  return {owner_id:wake.owner_id,coverage:'CURRENT_AUTHORIZED_RECORDED_ADVISORIES_ONLY',items:row?[row]:[]};
 }});
 const rendered=(await read(scoped)).items[0];
 assert.equal(rendered.decision_receipt_sha256,receipt.decision_receipt_sha256);
 assert.match(rendered.findings[0].finding,/prior advisory is superseded/);
 assert.equal(rendered.independently_verified,false);
 assert.equal(rendered.execution_authorized,false);
 assert.equal(await read({...scoped,decision:{...scoped.decision,reason:'Unsealed altered conclusion'}}),null);
 assert.deepEqual((await read(null)).items,[]);
});

