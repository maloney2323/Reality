import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import test from 'node:test';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {bindIsolatedExactEmployeeDelivery} from '../src/reality-isolated-exact-employee-delivery-v1.js';
import {validateStandaloneUniverseDecision} from '../src/reality-dynamic-employee-inquiry-worker-v1.js';
const h=c=>'sha256:'+c.repeat(64);
const id=n=>'10000000-0000-4000-8000-'+String(n).padStart(12,'0');
const notice={kind:'EXTERNAL_BUSINESS_OBSERVATION',owner_id:id(1),event_id:id(2),
 source_ref:'provider:reality-employee-work:'+'c'.repeat(64),evidence_receipt_sha256:h('d')};
const evidence_ids=['evidence_1'];
const proposal={decision:'HOLD',evidence_ids,reason:'The evidence does not establish a live defect.',
 uncertainty:'Independent status unavailable.',valid_until:'2030-01-01T00:00:00Z',reconsider_when:'Readback changes.'};
const raw={mode:'defer',reason:'Unresolved real condition.',next_step:'',evidence_ids,findings:[],pre_shift_proposal:proposal};
const canonical=validateStandaloneUniverseDecision(raw,x=>x==='evidence_1');
const digest=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
const advisory={...notice,read_only:true,execution_authorized:false,installation_authorized:false,external_actions_authorized:false,production_changed:false,
 model_inquiry_authorized:false,status:'UNIVERSE_WAKE_DECISION_RECORDED',claim_id:id(3),basis_sha256:h('b'),
 decision_receipt_sha256:h('e'),decision:canonical,decision_sha256:digest(canonical)};
const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC},never=()=>assert.fail('No model, queue send or new evidence read');
test('cleaned typed proposal preserves a hold without granting authority and rejects unsupported ACT',()=>{
 assert.deepEqual(canonical.pre_shift_proposal,proposal);
 for(const p of [{...proposal,execution_authorized:true},{...proposal,evidence_ids:['evidence_2']},{...proposal,decision:'ACT'}])
  assert.equal(validateStandaloneUniverseDecision({...raw,pre_shift_proposal:p},x=>x==='evidence_1'),null);
});

test('existing queue automatically retries the exact already-saved pre-shift handoff without another model call',async()=>{
 const poked=[];
 const run=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f,send:never},review:never,selectEvidence:never,
  invokeLedger:async phase=>{assert.equal(phase,'claim');return advisory;},
  stagePreShiftTarget:async p=>{poked.push(p);if(poked.length===1)throw Error('lost stage reply');}});
 await assert.rejects(()=>run(notice,meta),/lost stage reply/);
 const replay=await run(notice,meta);
 assert.equal(replay.recovered,true);assert.equal(replay.execution_authorized,false);
 assert.deepEqual(poked,[{owner_id:id(1),event_id:id(2)},{owner_id:id(1),event_id:id(2)}]);
});

test('untrusted or non-Work receipt cannot reach the pre-shift target',async()=>{
 for(const packet of [{...notice,source_ref:'provider:github-work:maloney2323/Reality'},notice]){
  const run=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f,send:never},review:never,selectEvidence:never,
   invokeLedger:async()=>({...advisory,...packet,...(packet===notice?{decision_sha256:h('9')}:{})}),stagePreShiftTarget:never});
  await run(packet,meta);
 }
});
test('isolated signed employee adapter passes only the original identity; no source or execution grant',async()=>{
 const url='https://txqgqqievsttobujcsli.supabase.co';
 const raw={status:'EXACT_PRE_SHIFT_VERIFIER_TARGET_STAGED',event_id:id(2),target_event_id:id(7),
  target_evidence_receipt_sha256:h('a'),basis_sha256:h('b'),verification_pending:true,independently_qualified:false,
  new_source_access_authorized:false,execution_authorized:false,installation_authorized:false};
 let bad=false,calls=0;
 const worker=bindIsolatedExactEmployeeDelivery({config:{owner:id(1),scope_revision:h('a'),delivery_seed:'b'.repeat(64),
  expires_at:'2030-01-01T00:00:00Z'},auth:{url},db:{url,project:'txqgqqievsttobujcsli',strictSecrets:true,secretKey:'fixture'},
  fetchImpl:async(u,options)=>{calls++;assert.equal(u,url+'/rest/v1/rpc/reality_stage_isolate_pre_shift_verifier_target_v1');
   assert.deepEqual(JSON.parse(options.body),{p_owner:id(1),p_event:id(2)});return Response.json({...raw,execution_authorized:bad});}});
 assert.equal(await worker.stagePreShiftTarget({owner_id:id(3),event_id:id(2)}),null);
 assert.equal(await worker.stagePreShiftTarget({owner_id:id(1),event_id:id(2),proposal}),null);
 assert.equal(calls,0);
 assert.equal((await worker.stagePreShiftTarget({owner_id:id(1),event_id:id(2)})).verification_pending,true);
 bad=true;await assert.rejects(()=>worker.stagePreShiftTarget({owner_id:id(1),event_id:id(2)}),/RECEIPT_UNCONFIRMED/);
});
