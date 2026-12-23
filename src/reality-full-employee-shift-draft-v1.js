// All staff roles are drawn from the existing Work catalog and role router.
// This builds a review agenda, not a new shift, lease, or job authorization.
import {buildRealityWorkdayOpportunityBrief} from './reality-workday-opportunity-brief-v1.js';
import {buildRealityNamedEmployeeRoster} from './reality-employee-identity-roster-v1.js';

const URL=/^https:\/\/github\.com\/maloney2323\/Reality\/(?:issues|pull|actions\/runs)\/[1-9]\d*$/;
const cap=60;
const preflight=30;
const close=30;
export function buildFullEmployeeShiftDraft(catalog,{settledSourceRefs,hours=8}={}){
 if(!Number.isSafeInteger(hours)||hours<1||hours>12||
    !Array.isArray(settledSourceRefs)||settledSourceRefs.some(ref=>!URL.test(ref)))
  throw Error('FULL_SHIFT_EXACT_SOURCE_SCOPE_UNVERIFIED');
 const brief=buildRealityWorkdayOpportunityBrief(catalog,{maxItems:1200});
 const settled=new Set(settledSourceRefs),usedSources=new Set();
 let excludedSettled=0,excludedDuplicate=0,needsFreshFailureProof=0;
 const findings=brief.items.filter(item=>{
  const url=item.evidence_refs[0];
  if(settled.has(url)){excludedSettled++;return false;}
  if(usedSources.has(url)){excludedDuplicate++;return false;}
  usedSources.add(url);
  // An old failure is evidence for investigation, not known open work.
  if(item.finding_type==='RECURRING_FAILURE'){needsFreshFailureProof++;return false;}
  return true;
 });
 const workMinutes=hours*60;
 const reservedPreflight=Math.min(preflight,Math.floor(workMinutes/4));
 const reservedClose=Math.min(close,Math.floor(workMinutes/4));
 const available=workMinutes-reservedPreflight-reservedClose;
 const perAssignment=Math.min(cap,available);
 const {proposed_employees:employees,unknown_category_count:unknown}=buildRealityNamedEmployeeRoster({
  ...brief,items:findings
 });
 const briefPriority=new Map(brief.items.map((item,index)=>[item.finding_id,index]));
 const ordered=employees.map(e=>({e,queue:e.candidate_jobs.slice()}))
  .sort((a,b)=>{
   const priority=j=>briefPriority.get(j?.finding_id)??Infinity;
   return priority(a.queue[0])-priority(b.queue[0])||a.e.display_name.localeCompare(b.e.display_name);
  });
 const assignments=[];
 // First pass spreads suitable work across roles without putting a source
 // into more than one role. Next passes fill any remaining review time.
 const capacity=Math.floor(available/perAssignment);
 for(let pass=0;assignments.length<capacity&&pass<capacity;pass++){
  for(const {e,queue} of ordered){
   if(assignments.length===capacity)break;
   const item=queue[pass];if(!item)continue;
   assignments.push({employee:e.display_name,role:e.role,title:item.title,
    source_url:item.source_url,category:item.source_category,
    planning_minutes:perAssignment, independently_qualified:false});
  }
 }
 return Object.freeze({
  status:'FULL_EMPLOYEE_SHIFT_REVIEW_DRAFT_ONLY', shift_duration_hours:hours,
  source_coverage:brief.status, source_catalog_truncated:brief.source_catalog_truncated,
  catalog_records_reviewed:catalog.items.length,
  historical_changes_excluded:brief.counts.excluded_recent_commits,
  rejected_untrusted_candidates:brief.counts.rejected_untrusted_candidates,
  known_settled_excluded:excludedSettled, duplicate_sources_excluded:excludedDuplicate+brief.counts.duplicate_finding_ids_excluded,
  historical_failures_needing_fresh_proof:needsFreshFailureProof,
  awaiting_classification:unknown, assignments:Object.freeze(assignments),
  employees:employees.map(e=>({employee:e.display_name,role:e.role,
   candidate_count:e.candidate_jobs.length,planned_count:assignments.filter(a=>a.employee===e.display_name).length})),
  candidates_left_in_backlog:employees.reduce((n,e)=>n+e.candidate_jobs.length,0)-assignments.length,
  preflight_minutes:reservedPreflight,close_minutes:reservedClose,
  unassigned_minutes:available-assignments.length*perAssignment,
  qualified_executable_jobs:0,read_only:true,shift_started:false,shift_authorized:false,
  installation_authorized:false,production_changed:false
 });
}
