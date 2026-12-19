import test from 'node:test';
import assert from 'node:assert/strict';
import {hasCurrentCausalDecisionBasis as grounded} from '../src/reality-universe-cognition-v0.1.js';
const h={anchor_id:'now',past:{independently_checked_outcomes:[{id:'prior'}]},
 checked_causal_premises:{known_by_anchor:[{evidence_id:'affirm'},{evidence_id:'deny'}],known_after_anchor:[{evidence_id:'later'}],
 opposing_checks:[{temporal_standing:'KNOWN_BY_ANCHOR',affirmed:[{evidence_id:'affirm'}],denied:[{evidence_id:'deny'}]}]}};
test('historical evidence does not satisfy current-case grounding',()=>{
 assert.equal(grounded({evidence_ids:['prior']},h),false);
 assert.equal(grounded({evidence_ids:['now','prior']},h),true);
 assert.equal(grounded({evidence_ids:['prior','current-read']},h,['now','current-read']),true);
});
test('known opposing checks are preserved at the decision and finding levels',()=>{
 assert.equal(grounded({evidence_ids:['now','affirm']},h),false);
 assert.equal(grounded({evidence_ids:['now','affirm','deny'],findings:[{evidence_ids:['now','affirm']}]},h),false);
 assert.equal(grounded({evidence_ids:['now','affirm','deny']},h),true);
});
test('a historical-only temporal link fails, even in a grounded decision',()=>{
 const finding={evidence_ids:['now','prior'],temporal_links:[{evidence_ids:['prior']}]};
 assert.equal(grounded({evidence_ids:['now','prior'],findings:[finding]},h),false);
 assert.equal(grounded({evidence_ids:['now','prior'],findings:[{...finding,temporal_links:[{evidence_ids:['now','prior']}]}]},h),true);
});
test('a disagreement only revealed later does not rewrite the earlier citation requirement',()=>{
 const later={...h,checked_causal_premises:{...h.checked_causal_premises,
  opposing_checks:[{temporal_standing:'BECAME_VISIBLE_AFTER_ANCHOR',affirmed:[{evidence_id:'affirm'}],denied:[{evidence_id:'later'}]}]}};
 assert.equal(grounded({evidence_ids:['now','affirm']},later),true);
});
