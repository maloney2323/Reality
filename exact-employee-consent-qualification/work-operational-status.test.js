import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {projectWorkQualification} from '../reality-work-qualification-status-v1.js';
const state={status:'OWNER_WORK_QUALIFICATION_STATUS_READ_ONLY',read_only:true,job_started:false,
 installation_authorized:false,execution_authorized:false,production_changed:false,qualified_evidence_jobs:0,
 qualified_shift_proposals:null,active_shifts:0,saved_chat_review_packets:0,verified_original_completions:0,
 pending_discoveries:17,discoveries_with_current_evidence_binding:0};
test('an observed backlog never becomes a qualified job, completed job or zero verified proposals',()=>{
 const x=projectWorkQualification(state);
 assert.equal(x.counts.find(c=>c.title==='Ready evidence jobs').value,0);
 assert.equal(x.counts.find(c=>c.title==='Verified shift proposals').value,null);
 assert.equal(x.counts.find(c=>c.title==='Open discoveries').value,17);
 assert.match(x.scopeMessage,/lack a current evidence binding/);
 for(const p of [{job_started:true},{execution_authorized:true},{pending_discoveries:-1},{qualified_evidence_jobs:'7'},
  {discoveries_with_current_evidence_binding:18},{verified_original_completions:undefined}])
  assert.equal(projectWorkQualification({...state,...p}),null);
});
test('Work puts discovery behind diagnostics and routes exact shift approval through Chat',async()=>{
 const [shell,shift,api]=await Promise.all(['../reality-unified-shell-v1.js','../reality-chat-employee-shift-card-v1.js',
  '../api/reality/personal-governed-employee-shift.js'].map(p=>readFile(new URL(p,import.meta.url),'utf8')));
 assert.match(shell,/center\.prepend\(operational\)/);
 assert.match(shell,/Inspect discovery backlog \(diagnostics only\)/);
 assert.match(shell,/discovery\.append\(categories,layout\)/);
 assert.match(shift,/if\(standalone\|\|processing\|\|allEmployees/);
 assert.match(shift,/\/chat#realityBacklogSourceReview/);
 assert.match(api,/workStatus&&\(req\.method!=='GET'\|\|queryKeys\.length!==1\)/);
});
