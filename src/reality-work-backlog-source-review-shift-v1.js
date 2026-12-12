// Select internal Work findings for the *existing* signed source-review shift.
import {buildRealityWorkdayOpportunityBrief} from './reality-workday-opportunity-brief-v1.js';
import {buildRealityNamedEmployeeRoster} from './reality-employee-identity-roster-v1.js';
import {buildRealityEightHourShiftDraft} from './reality-eight-hour-shift-plan-v1.js';

const ISSUE=/^https:\/\/github\.com\/maloney2323\/Reality\/issues\/[1-9]\d{0,5}$/;
const roleIds=['software_engineering','infrastructure_operations'];
const cap=12;
export const BACKLOG_SOURCE_REVIEW='work_backlog_source_review';
export const BACKLOG_SOURCE_REVIEW_ACTION='AUTHORIZE_EXACT_BACKLOG_SOURCE_REVIEW_SHIFT';

export function selectBacklogSourceReviewCandidates(catalog,settledSourceRefs){
 if(!Array.isArray(settledSourceRefs))throw Error('SHIFT_BACKLOG_SETTLED_SCOPE_UNVERIFIED');
 const brief=buildRealityWorkdayOpportunityBrief(catalog,{maxItems:1200});
 const settled=new Set(settledSourceRefs);
 const {proposed_employees:employees}=buildRealityNamedEmployeeRoster(brief);
 const available=new Map(brief.items.filter(x=>x.finding_type==='OPEN_ISSUE')
  .map(x=>[x.finding_id,x]));
 const lanes=roleIds.map(id=>employees.find(e=>e.function_id===id)?.candidate_jobs.filter(j=>
  ISSUE.test(j.source_url)&&available.has(j.finding_id)&&!settled.has(j.source_url))??[]);
 const shortlist=[],seen=new Set();
 for(let i=0;i<Math.max(...lanes.map(l=>l.length))&&shortlist.length<cap;i++){
  for(const lane of lanes){
   const job=lane[i];
   if(!job||seen.has(job.source_url)||shortlist.length===cap)continue;
   seen.add(job.source_url);shortlist.push(available.get(job.finding_id));
  }
 }
 return {brief,shortlist,catalog_records_considered:catalog.items.length};
}

// The independent owner readback must positively identify a source as
// having no existing original. Missing receipts never count as permission.
export function buildBacklogSourceReviewShift(source,{verifiedFreshIssueRefs,hours=8}={}){
 if(!Array.isArray(source?.shortlist)||!source.brief||
    !Array.isArray(verifiedFreshIssueRefs)||verifiedFreshIssueRefs.some(x=>!ISSUE.test(x)))
  throw Error('SHIFT_BACKLOG_PRIOR_ORIGINAL_READBACK_UNVERIFIED');
 const refs=new Set(verifiedFreshIssueRefs);
 const scoped=source.shortlist.filter(x=>refs.has(x.evidence_refs[0])).slice(0,4);
 const plan=buildRealityEightHourShiftDraft({...source.brief,items:scoped},{
  durationHours:hours,prioritySourceRefs:scoped.map(x=>x.evidence_refs[0])
 });
 return {plan,source_review_only:true,catalog_records_considered:source.catalog_records_considered,
  independently_reconciled_sources:scoped.length};
}
