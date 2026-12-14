import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {projectMaintenanceChatProgress,readMaintenanceChatProgress} from '../src/reality-maintenance-chat-progress-v1.js';

const owner='85eeae0b-2988-43c4-b20c-590fb51da70d';
const shift='ee80b4d8-0546-4269-9cfc-7bf6cb2b97ce';
const incident='aaa97f05-6aa2-470b-b5ee-1e6b9bc69ef7';
const observed='2026-12-05T20:40:28Z';
const base={owner_id:owner,read_only:true,production_changed:false};
const maintenance={...base,status:'OWNER_VERIFIED_INTERNAL_MAINTENANCE_READ_ONLY',
 shift_started_by_read:false,owner_authority_granted_by_read:false,
 active_maintenance_warrant:{status:'VERIFIED_ACTIVE_OWNER_MAINTENANCE_WARRANT_SCOPE',
 shift_id:shift,state:'ACTIVE',mode:'UNTIL_ALL_INDEPENDENT_INTERNAL_MAINTENANCE_RECEIPTS'}};
const health={...base,status:'SIGNED_OWNER_SHIFT_HANDOFF_HEALTH_READ_ONLY',shift_id:shift,
 shift_status:'AWAITING_EXACT_ORIGINAL_WORK', installation_authorized:false,new_shift_started:false,
 last_worker_completed_at:'2026-12-05T13:40:12Z',
 worker_safe_result:'INDEPENDENT_INVESTIGATION_REVIEW_RECORDED_ORIGINAL_OPEN'};
const issue={shift_id:shift,incident_id:incident,phase:'DETECTED',investigation_attempts:0,
 investigation_receipt_sha256:null,kind:'ELIGIBLE_WORK_NO_DISPATCH',last_observed_at:observed,
 activation_outcome_posture:'CLAIMED_EFFECT_UNVERIFIED',
 error_summary:'Pas de résultat vérifié pour la demande liée à ce service.',
 repair_executed:false,installation_authorized:false,production_changed:false};
const incidents=items=>({...base,status:'OWNER_SHIFT_CONTINUITY_INCIDENTS_READ_ONLY',
 owner_scope_verified:true,execution_authorized:false,installation_authorized:false,items,count:items.length});
const project=(opts={})=>projectMaintenanceChatProgress({owner,maintenance,health,incidents:incidents([issue]),...opts});

test('active shift update shows last verified progress, exact stopper, no investigation and next step',()=>{
 const p=project();
 assert.deepEqual(p.steps.map(s=>s.label),['Shift authorized','Last verified progress','Where I stopped','What I’m doing about it','Next step']);
 assert.match(p.steps[1].detail,/independent review.*still open/);
 assert.match(p.steps[2].detail,/receipt is missing.*cannot tell/);
 assert.match(p.steps[3].detail,/No investigation has picked it up/);
 assert.match(p.steps[4].detail,/that exact request.*same shift/);
 assert.equal(p.recovery_decision,'RECONCILE_PREVIOUS_REQUEST_FIRST');
 assert.equal(p.shift_started,false);
 assert.equal(p.installation_authorized,false);
});
test('typed activation evidence survives translation; a legacy summary alone cannot select recovery',()=>{
 for(const error_summary of ['Estado de la ejecución sin confirmar.','No conclusive readback for this handoff.']){
  assert.equal(project({incidents:incidents([{...issue,error_summary}])}).recovery_decision,
   'RECONCILE_PREVIOUS_REQUEST_FIRST');
 }
 const legacy=project({incidents:incidents([{...issue,activation_outcome_posture:null,
  error_summary:'Claimed activation lost its terminal observation.'}])});
 assert.equal(legacy.recovery_decision,'RECOVERY_EVIDENCE_UNAVAILABLE');
 assert.match(legacy.steps[2].detail,/do not establish whether a request was claimed or ran/);
 assert.equal(legacy.installation_authorized,false);
});
test('claimed investigation is not described as successful repair',()=>{
 const p=project({incidents:incidents([{...issue,phase:'INVESTIGATION_CLAIMED',investigation_attempts:1}])});
 assert.match(p.steps[3].detail,/was claimed.*no.*verified result|was claimed.*do not have a verified result/);
});
test('another shift, historical recovery, or unavailable readbacks do not create a current blocker',()=>{
 const p=project({health:null,incidents:incidents([{...issue,shift_id:owner},{...issue,phase:'RECOVERED_AFTER_OBSERVATION'}])});
 assert.equal(p.incident_id,null);
 assert.doesNotMatch(JSON.stringify(p),/picked it up|receipt is missing/);
 assert.match(p.steps[1].detail,/cannot verify/);
 assert.equal(project({maintenance:{...maintenance,active_maintenance_warrant:null}}),null);
 assert.throws(()=>project({maintenance:{...maintenance,owner_id:shift}}),/WARRANT_READ_UNVERIFIED/);
});
test('uses three existing owner-scoped read-only calls; no write even when blocked',async()=>{
 const previous=process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF;
 process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF='benchmark';
 try{
  const url='https://benchmark.example';
  const values=[maintenance,health,incidents([issue])];
  const names=[];
  const report=await readMaintenanceChatProgress({session:{user_id:owner,config:{url}},
   db:{url,project:'benchmark',strictSecrets:true},call:async(_db,name,args)=>{
    assert.equal(args.p_owner_id,owner);names.push(name);return values[names.length-1];}});
  assert.deepEqual(names,['reality_read_owner_internal_maintenance_v1','reality_read_owner_shift_handoff_health_v1','reality_read_owner_shift_continuity_incidents_v1']);
  assert.equal(report.incident_id,incident);
 }finally{
  if(previous===undefined)delete process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF;
  else process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF=previous;
 }
});
test('Reality Chat reads the status automatically and renders it inside the conversation, not Work',()=>{
 const ui=readFileSync(new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
 const api=readFileSync(new URL('../api/reality/personal-chat.js',import.meta.url),'utf8');
 assert.match(ui,/thread\.append\(progressCard\)/);
 assert.match(ui,/reality:private-session-ready.+updateMaintenanceProgress/);
 assert.match(ui,/maintenance_update=1[\s\S]+?method:'GET'/);
 assert.match(api,/req\.method==='GET'&&String\(req\.query\?\.maintenance_update/);
 assert.doesNotMatch(ui,/setInterval\(/);
});

test('a same-shift recovery decision can be checked only after verified readback',()=>{
 const noProof=project({health:null,incidents:null});
 assert.equal(noProof.recovery_decision,'RECOVERY_EVIDENCE_UNAVAILABLE');
 const checked=project({incidents:incidents([])});
 assert.equal(checked.recovery_decision,'CHECK_EXACT_RECOVERY_DECISION');
 assert.equal(checked.installation_authorized,false);
});
test('maintenance action rechecks evidence and uses the existing exact approval only if eligible',()=>{
 const ui=readFileSync(new URL('../reality-chat-operational-incident-briefing-v1.js',import.meta.url),'utf8');
 const release=readFileSync(new URL('../reality-chat-governed-release-v1.js',import.meta.url),'utf8');
 assert.match(ui,/updateMaintenanceProgress\(\{checkDecision:true\}\)/);
 assert.match(ui,/RECONCILE_PREVIOUS_REQUEST_FIRST'\)\{[\s\S]+?There’s no approval for you yet/);
 assert.match(ui,/reality:chat-maintenance-release-requested[\s\S]+?shift_id:p.shift_id/);
 assert.match(release,/prepareRelease\(\{expectedShift:id\}\)/);
 assert.match(release,/expectedShift&&\(p.shift_id!==expectedShift[\s\S]+?diagnostic_only!==true/);
 assert.match(release,/packet.shift_id===blockedMaintenanceShift/);
 assert.match(release,/request\(\{intent:'OWNER_PREPARE_EXACT_RELEASE'\}\)/);
});
