import {createHash} from 'node:crypto';

// This list defines the scope shown at the single Start Job decision. It is
// not a dispatcher, a capability registration, or a grant to execute.
export const INTERNAL_MAINTENANCE_START_SCOPE=Object.freeze([
 'INVESTIGATE','BUILD_PRIVATE_CANDIDATE','STAGE_PRIVATE_CANDIDATE',
 'VERIFY_INDEPENDENTLY','REFINE_PRIVATE_CANDIDATE','RUN_FROZEN_TEST_IN_ISOLATION','RETEST_IN_ISOLATION'
]);
const uuid=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/;
const hash=/^sha256:[a-f0-9]{64}$/;
const source=/^https:\/\/github[.]com\/maloney2323\/Reality\/(issues|pull)\/[1-9][0-9]*$/;
export function internalMaintenanceStartScope({ownerId,fingerprint,items}={}){
 if(!uuid.test(ownerId||'')||!hash.test(fingerprint||'')||!Array.isArray(items)||items.length<1||items.length>4)
  return null;
 if(items.some(x=>!uuid.test(x?.maintenance_id||'')||!uuid.test(x?.origin_shift_id||'')||
  !source.test(x?.source_ref||'')||!hash.test(x?.independent_review_receipt_sha256||''))||
  new Set(items.map(x=>x.maintenance_id)).size!==items.length||
  new Set(items.map(x=>x.source_ref)).size!==items.length)return null;
 const ids=items.map(x=>[x.maintenance_id,x.origin_shift_id,x.source_ref,x.independent_review_receipt_sha256].join('|')).sort();
 const payload=['EXACT_INTERNAL_MAINTENANCE_START_V2',ownerId,fingerprint,INTERNAL_MAINTENANCE_START_SCOPE.join(','),ids.join(';')].join('|');
 return Object.freeze({scope_sha256:'sha256:'+createHash('sha256').update(payload).digest('hex'),
  actions:INTERNAL_MAINTENANCE_START_SCOPE,frozen_test_window_hours:4,
  frozen_test_window_anchor:'SCHEDULED_START_OR_AUTHORIZATION',
  private_only:true,installation_authorized:false,production_changed:false});
}
