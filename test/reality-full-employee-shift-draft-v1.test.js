import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {buildFullEmployeeShiftDraft} from '../src/reality-full-employee-shift-draft-v1.js';
import {buildRealityWorkdayOpportunityBrief} from '../src/reality-workday-opportunity-brief-v1.js';
const repo='https://github.com/maloney2323/Reality/';
const roles={bugs:'software_engineering',operations:'infrastructure_operations',security:'quality_security_reliability'};
const issue=(id,category='bugs',score=85)=>({
 title:'Provider issue '+id,category,source_category_ids:[category],
 source_label_ids:[roles[category]],finding_id:'catalog:'+id.toString(16).padStart(32,'0'),
 finding_type:'OPEN_ISSUE',source:'github_issues',state:'TRACKED_NEEDS_REVIEW',
 evidence_refs:[repo+'issues/'+id],value_assessment:{triage_score:score}
});
const catalog=items=>({version:'reality-work-catalog-v0.1',status:'OBSERVED',authority:'NONE_GRANTED',
 execution_enabled:false,source_coverage:{issues:'checked',pull_requests:'checked',actions:'checked'},items});
test('reviews work below the normal 25-item highlight and staffs it using existing roles',()=>{
 const items=Array.from({length:26},(_,i)=>issue(i+1)).concat(issue(42,'operations',20),issue(43,'security',10));
 const c=catalog(items);
 assert.equal(buildRealityWorkdayOpportunityBrief(c).items.length,25);
 const d=buildFullEmployeeShiftDraft(c,{settledSourceRefs:[]});
 assert.equal(d.catalog_records_reviewed,28);
 assert.ok(d.assignments.some(a=>a.employee==='Taylor'&&a.source_url===repo+'issues/42'));
 assert.ok(d.assignments.some(a=>a.employee==='Quinn'&&a.source_url===repo+'issues/43'));
 assert.equal(d.preflight_minutes+d.close_minutes+d.unassigned_minutes+
  d.assignments.reduce((n,a)=>n+a.planning_minutes,0),480);
 assert.equal(d.qualified_executable_jobs,0);
 assert.equal(d.shift_authorized,false);
 assert.equal(d.shift_started,false);
});
test('does not fill review slots with settled, repeated, or old failed work',()=>{
 const duplicate={...issue(2),finding_id:issue(7).finding_id,category:'operations'};
 const historical={...issue(3),finding_type:'RECENT_CHANGE_TO_VERIFY'};
 const previousFailure={...issue(4),finding_type:'RECURRING_FAILURE',source:'github_actions',
  state:'DISCOVERED_REQUIRES_REVIEW',evidence_refs:[repo+'actions/runs/4']};
 const d=buildFullEmployeeShiftDraft(catalog([issue(1),issue(2),duplicate,historical,previousFailure]),{
  settledSourceRefs:[repo+'issues/1']
 });
 assert.deepEqual(d.assignments.map(a=>a.source_url),[repo+'issues/2']);
 assert.equal(d.known_settled_excluded,1);
 assert.equal(d.duplicate_sources_excluded,1);
 assert.equal(d.historical_changes_excluded,1);
 assert.equal(d.historical_failures_needing_fresh_proof,1);
 assert.ok(d.unassigned_minutes>0);
});
test('empty or partially available catalog does not invent jobs or hide gaps',()=>{
 const d=buildFullEmployeeShiftDraft({...catalog([]),status:'PARTIAL',total_findings:5},{settledSourceRefs:[]});
 assert.equal(d.assignments.length,0);
 assert.equal(d.source_catalog_truncated,true);
 assert.equal(d.source_coverage,'SOURCE_BACKED_DISCOVERY_PARTIAL');
 assert.throws(()=>buildFullEmployeeShiftDraft(catalog([])),/SCOPE_UNVERIFIED/);
});
test('the view is confined to GET and does not change the authorization request',()=>{
 const api=readFileSync(new URL('../api/reality/personal-governed-employee-shift.js',import.meta.url),'utf8');
 assert.match(api,/req\.method==='POST'&&queryKeys\.length\)/);
 assert.match(api,/if\(req\.method==='GET'\)\{[\s\S]*if\(fullReview\)\{[\s\S]*full_employee_shift_draft:draft/);
 assert.match(api,/NO_COMBINED_RILEY_TAYLOR_SOURCE_WORK_IN_APPROVED_PLAN/);
});

test('does not staff a record with missing or conflicting provider role evidence',()=>{
 const missing={...issue(44),source_label_ids:[]};
 const conflicting={...issue(45),source_label_ids:['software_engineering','infrastructure_operations']};
 const ambiguous={...issue(46),source_category_ids:['bugs','operations']};
 const d=buildFullEmployeeShiftDraft(catalog([missing,conflicting,ambiguous,issue(47)]),{settledSourceRefs:[]});
 assert.equal(d.catalog_records_reviewed,4);
 assert.deepEqual(d.assignments.map(a=>a.source_url),[repo+'issues/47']);
 assert.equal(d.awaiting_classification,3);
 assert.equal(d.qualified_executable_jobs,0);
 assert.equal(d.shift_authorized,false);
});
