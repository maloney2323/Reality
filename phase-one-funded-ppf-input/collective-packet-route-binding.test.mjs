import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {buildCollectiveWorkInquiryPacket} from '../phase-one-recovery-lineage/build-collective-work-inquiry.mjs';
import {projectCollectivePacketRouteSidecar as project,resolveRecordedCollectiveRoute as resolve} from './collective-packet-route-binding.mjs';

const digest=x=>'sha256:'+createHash('sha256').update(x).digest('hex');
const time='2026-12-23T16:00:00Z';
const owner_id='2e2e2e2e-a3d0-a087-b7f1-0202a5529bff',trial_id='031e5163-4ae2-a045-8daf-ff712eabfe61';
const synthetic=Array.from({length:128},(_,i)=>({member_sha256:digest('member:'+i),evidence_sha256:digest('revision:'+i),
 disposition:i<20||(i>=22&&i<112&&i%2===0)?'NEEDS_CURRENT_VALIDATION':i%2?'SETTLED_NO_REPLAY':'SOURCE_NO_LONGER_CURRENT',
 title:'Inventory count review candidate '+i,source_family:'INVENTORY',
 first_discovered_at:'2026-12-03T16:00:00Z',historical_receipt_sha256:null}));
const inspect=({message})=>({raw_content_digest:digest(message),execution_authorized:false,semantic_accuracy_verified:false,
  packet_id:'rsp:'+digest(message).slice(7,39),transformation_receipt_id:'tr:'+digest('signal:'+message).slice(7,39)});
const body=evidence=>JSON.stringify({model:'gpt-5.4-2026-03-05',store:false,max_output_tokens:1750,
 text:{format:{name:'reality_standalone_universe_inquiry',strict:true}},
 input:[{role:'system',content:'Synthetic provider-free request'},{role:'user',content:JSON.stringify({evidence})}]});
const fixture=(members=synthetic,label='one')=>{
 const snapshot={status:'EXACT_AUTHORIZED_WORK_BATCH_SNAPSHOT',execution_authorized:false,job_readiness_verified:false,
  archive_receipt_sha256:digest('archive:'+label),manifest_sha256:digest('manifest:'+label),
  approval_receipt_sha256:digest('approval:'+label),snapshot_sha256:digest('snapshot:'+label),members};
 const scope={...snapshot,owner_id,trial_id,deployment_id:'dpl_syntheticPreview'};
 const packet=buildCollectiveWorkInquiryPacket({snapshot,inspect,observedAt:time});
 assert.ok(packet,'fixture should pass actual input packet builder');
 return {snapshot,scope,packet,requestBody:body(packet.evidence)};
};
const stored=x=>Object.fromEntries(Object.entries(x).filter(([k])=>k!=='routes'));
test('all 65 actionable members are bound to exact sent request without adding stable IDs to provider evidence',()=>{
 const f=fixture();const x=project(f);assert.equal(x.routes.length,65);assert.equal(x.request_sha256,digest(f.requestBody));
 for(const m of f.snapshot.members){
  const r=resolve({binding:x,recorded:stored(x),member:m});
  assert.equal(Boolean(r),m.disposition==='NEEDS_CURRENT_VALIDATION');
  assert.equal(f.requestBody.includes(m.member_sha256),false);
  if(r)assert.equal(r.member_sha256,m.member_sha256);
 }
});
test('a later reordered packet cannot move an old delivery or alias to a different finding',()=>{
 const f=fixture(),g=fixture([...synthetic].reverse(),'another');
 const a=project(f),b=project(g),member=synthetic[0];
 const original=resolve({binding:a,recorded:stored(a),member});
 assert.equal(original.page_id,'evidence_1');
 assert.equal(resolve({binding:b,recorded:stored(b),member}).page_id,'evidence_8');
 assert.equal(resolve({binding:b,recorded:stored(a),member}),null);
 assert.equal(resolve({binding:a,recorded:stored(a),member:{...member,evidence_sha256:digest('changed-revision')}}),null);
});
test('refuses broken request, changed archive identity/citation, or changed sidecar',()=>{
 const f=fixture(),a=project(f);
 const evidence=[...f.packet.evidence].reverse();
 assert.equal(project({...f,requestBody:body(evidence)}),null);
 assert.equal(project({...f,scope:{...f.scope,approval_receipt_sha256:digest('wrong')}}),null);
 assert.equal(project({...f,packet:{...f.packet,citations:[...f.packet.citations].reverse()}}),null);
 assert.equal(resolve({binding:{...a,routes:[[...a.routes[0].slice(0,1),digest('unexpected-member'),a.routes[0][2]],...a.routes.slice(1)]},
  recorded:stored(a),member:synthetic[0]}),null);
});

test('actual collective transport and save packet share the meter request/sidecar on a recovered response without network',async()=>{
 const {bindCollectiveWorkPpf}=await import('./run-routed-collective-work-ppf.draft.mjs');
 const f=fixture(),calls=[];
 const run=bindCollectiveWorkPpf({
  readNativeSnapshot:async()=>({...f.snapshot,observed_at:time}),inspect,
  validateDecision:x=>x,apiKey:'synthetic-only',
  invokeRoutedPermit:async p=>{
   calls.push(p);
   return {status:'WORK_BATCH_MODEL_RESPONSE_RECOVERED',model_call_allowed:false,
    response:{id:'resp_fixture',status:'completed',model:'gpt-5.4-2026-03-05',output:[],usage:{input_tokens:50,output_tokens:1}}};
  },
  existingPpfReview:async ({evidence,fetchImpl})=>{
   const r=await fetchImpl('https://api.openai.com/v1/responses',{method:'POST',redirect:'error',body:body(evidence)});
   assert.equal(r.status,200);
   await r.json();
   return {mode:'defer',findings:[]};
  },
  fetchImpl:()=>assert.fail('retry must use saved result without provider egress')
 });
 const out=await run({...f.scope,capability:'a'.repeat(64)});
 assert.equal(out.status,'COLLECTIVE_INDEX_ADVISORY_UNVERIFIED');
 assert.equal(calls.length,1);
 assert.equal(calls[0].p_phase,'preflight');
 assert.equal(calls[0].p_request,out.request_sha256);
 assert.equal(calls[0].p_sidecar.route_sha256,out.route_sha256);
 assert.equal(calls[0].p_sidecar.packet_sha256,out.packet_sha256);
 assert.equal(out.execution_authorized,false);
});

test('host splice sends only the collective lane to the new RPC and preserves funded_output member changes',async()=>{
 const {spliceRoutedCollectiveHost,spliceRoutedCollectiveTransport}=await import('./prepare-routed-collective-splices.mjs');
 const fs=await import('node:fs/promises');
 const host=await fs.readFile(new URL('../phase-one-funded-output/reality-isolated-external-universe-host-v1.js',import.meta.url),'utf8');
 const meter=await fs.readFile(new URL('../phase-one-funded-output/work-metered-responses-transport.mjs',import.meta.url),'utf8');
 const h=spliceRoutedCollectiveHost(host),m=spliceRoutedCollectiveTransport(meter);
 assert.equal(h.split('reality_exact_routed_work_collective_permit_v1').length,2);
 assert.equal(h.replace("invokeRoutedPermit:p=>fundedRpc('reality_exact_routed_work_collective_permit_v1',p)",
  "invokePermit:p=>fundedRpc('reality_exact_work_batch_model_permit_v1',p)"),host);
 for(const line of meter.split('\n').filter(x=>/pre_shift_proposal|workFormation|preShiftWorkFormation/.test(x)))assert.ok(m.includes(line),line);
 assert.throws(()=>spliceRoutedCollectiveHost(h),/SOURCE_DRIFT/);
 assert.throws(()=>spliceRoutedCollectiveTransport(m),/SOURCE_DRIFT/);
});
