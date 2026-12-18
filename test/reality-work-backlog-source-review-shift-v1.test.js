import assert from 'node:assert/strict';
import test from 'node:test';
import {readFileSync} from 'node:fs';
import {selectBacklogSourceReviewCandidates,buildBacklogSourceReviewShift}
 from '../src/reality-work-backlog-source-review-shift-v1.js';
import {buildRileyTaylorCombinedWorkOrders} from '../src/reality-riley-taylor-combined-work-orders-v1.js';
const url=id=>'https://github.com/maloney2323/Reality/issues/'+id;
const item=(id,category='bugs',score=95)=>({
 title:'Internal finding '+id,category,
 source_category_ids:[category],source_label_ids:[{
  bugs:'software_engineering',operations:'infrastructure_operations',
  customer:'sales_customer_success',security:'quality_security_reliability'
 }[category]],finding_id:'catalog:'+id.toString(16).padStart(32,'0'),
 finding_type:'OPEN_ISSUE',source:'github_issues',state:'TRACKED_NEEDS_REVIEW',
 evidence_refs:[url(id)],value_assessment:{triage_score:score}
});
const catalog=items=>({version:'reality-work-catalog-v0.1',status:'OBSERVED',authority:'NONE_GRANTED',
 execution_enabled:false,source_coverage:{issues:'checked',pull_requests:'checked',actions:'checked'},items});
test('existing signed work order contains only reconciled Work sources and covers operations outside the first 25',()=>{
 const items=Array.from({length:30},(_,i)=>item(i+1)).concat(
  item(35,'operations',15),item(36,'customer',18),item(37,'security',12),item(38,'bugs',90));
 const review=selectBacklogSourceReviewCandidates(catalog(items),[url(1),url(38)]);
 assert.equal(review.catalog_records_considered,34);
 assert.ok(review.shortlist.some(x=>x.evidence_refs[0]===url(35)));
 assert.ok(review.shortlist.every(x=>![1,36,37,38].some(id=>x.evidence_refs[0]===url(id))));
 const result=buildBacklogSourceReviewShift(review,{verifiedFreshIssueRefs:[url(2),url(35),url(36)]});
 const combined=buildRileyTaylorCombinedWorkOrders({plan:result.plan,fingerprint:'sha256:'+'4'.repeat(64)});
 assert.deepEqual(combined.tasks.map(t=>t.source_ref),[url(2),url(35)]);
 assert.ok(combined.tasks.every(x=>x.current_source_review_done===false&&x.installation_authorized===false));
 assert.equal(combined.execution_started,false);
});
test('an unclassified or conflicting source cannot be promoted by its title or score',()=>{
 const review=selectBacklogSourceReviewCandidates(catalog([
  {...item(40,'operations'),source_category_ids:[],source_label_ids:[]},
  {...item(41,'operations'),source_category_ids:['operations','bugs']},item(42,'operations')
 ]),[]);
 assert.deepEqual(review.shortlist.map(x=>x.evidence_refs[0]),[url(42)]);
});
test('no independently reconciled issue means no startable work batch',()=>{
 const review=selectBacklogSourceReviewCandidates(catalog([item(1)]),[]);
 assert.throws(()=>buildBacklogSourceReviewShift(review),/READBACK_UNVERIFIED/);
 const empty=buildBacklogSourceReviewShift(review,{verifiedFreshIssueRefs:[]});
 assert.equal(empty.independently_reconciled_sources,0);
 assert.ok(empty.plan.slots.every(s=>s.candidate===null));
});
test('same server selection runs at review and authorization, without widening its existing worker',()=>{
 const code=readFileSync(new URL('../api/reality/personal-governed-employee-shift.js',import.meta.url),'utf8');
 assert.match(code,/if\(backlogReview\)[\s\S]*?await prepareBacklogSourceReview/);
 assert.match(code,/if\(isBacklogStart\)[\s\S]*?current.shifts.some\(activeOwnerShift\)/);
 assert.match(code,/isBacklogStart\?\s*await prepareBacklogSourceReview/);
 assert.match(code,/if\(fingerprint!==b.expected_fingerprint\)[\s\S]*?'reality_authorize_employee_completion_shift_v1'/);
});
