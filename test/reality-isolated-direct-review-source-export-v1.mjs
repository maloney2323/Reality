import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

// Run with a disposable PostgreSQL fixture containing a completed direct review.
// Pipe stdout to psql -X -v ON_ERROR_STOP=1. No raw history leaves the query.
// Only lease inputs are simulated. All joins, digest checks and pins use the real export.
const sql = readFileSync(new URL('../sql/reality-isolated-direct-review-source-export-v1.sql', import.meta.url), 'utf8');
const template = sql.trim().slice(0,-1).replace(/:'(\w+)'/g, (_,key) =>
  'pin.' + (key === 'review_receipt_sha256' ? 'receipt_sha256' : key));
const leases = 'reality_internal.governed_preview_shift_worker_leases_v1 l';
assert.ok(template.includes(leases));
const lease = `LATERAL (SELECT w.worker_lease_id claim_id,
 'preview-governed-employee-shift-worker' worker_key, u.started_at claimed_at,
 u.finished_at lease_expires_at, u.finished_at released_at) l`;
const good = template.replace(leases,lease);
const cases = [
 ['matching',good,'READ_ONLY_DIRECT_REVIEW_HISTORY'],
 ['missing',template.replace(leases,lease.replace('released_at)', 'released_at WHERE false)')),'REVIEW_LEASE_UNVERIFIED'],
 ['expired',good.replace('u.finished_at lease_expires_at',"u.finished_at - interval '1 second' lease_expires_at"),'REVIEW_LEASE_UNVERIFIED'],
 ['released',good.replace('u.finished_at released_at',"u.finished_at - interval '1 second' released_at"),'REVIEW_LEASE_UNVERIFIED'],
 ...['shift_id','owner_id','incident_id','investigation_receipt_sha256','receipt_sha256','source_ref',
     'original_work_id','continuity_head_sha256'].map(key=>[key,good.replace('pin.'+key,'NULL'),'EXACT_DIRECT_REVIEW_UNVERIFIED']),
 ['duplicate',good.replace('FROM pinned','FROM pinned CROSS JOIN generate_series(1,2) AS copies'),'EXACT_DIRECT_REVIEW_UNVERIFIED'],
 ['wrong predecessor',good.replace('e.previous_receipt_sha256=i.evidence_sha256','e.previous_receipt_sha256=i.investigation_receipt_sha256'),'EXACT_DIRECT_REVIEW_UNVERIFIED']
];
for(const [name,query,expected] of cases){
 const check=expected==='READ_ONLY_DIRECT_REVIEW_HISTORY'
  ? `history_sha256='sha256:'||encode(sha256(convert_to(history,'UTF8')),'hex')
     AND history::jsonb @> jsonb_build_object('read_only',true,'execution_authorized',false,
       'current_execution_target_qualified',false,'replay_authorized',false,
       'installation_authorized',false,'new_attempt_authorized',false,
       'investigation_receipt_sha256',pin.investigation_receipt_sha256,'review_receipt_sha256',pin.receipt_sha256)`
  : 'history IS NULL AND history_sha256 IS NULL';
 console.log(`SELECT '${name}' AS test, 1 / CASE WHEN count(*)=1 AND
  bool_and(coalesce(tested.status='${expected}' AND ${check},false)) THEN 1 ELSE 0 END AS passed
 FROM (SELECT * FROM reality_internal.shift_continuity_independent_reviews_v1
       WHERE independent_verdict->>'schema'='reality-direct-original-independent-investigation-review-v1'
       ORDER BY completed_at DESC, incident_id LIMIT 1) pin
 CROSS JOIN LATERAL (${query}) tested;`);
}
