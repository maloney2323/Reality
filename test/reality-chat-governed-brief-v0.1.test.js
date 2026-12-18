import assert from 'node:assert/strict';
import {buildRealityBrief} from '../src/reality-chat-governed-brief-v0.1.js';
import handler from '../api/reality/chat-brief.js';

function assertUnscoped(brief, statement) {
  assert.equal(brief.brief_version,'0.1.0');
  assert.equal(brief.status,'pending');
  assert.equal(brief.understood.statement,statement);
  assert.equal(brief.workflow.objective,statement);
  assert.deepEqual(brief.workflow.required_connectors,[]);
  assert.deepEqual(brief.workflow.work_items,[]);
  assert.deepEqual(brief.authority_map,[]);
  assert.equal(brief.preflight.status,'CLARIFICATION_REQUIRED');
  assert.equal(brief.preflight.execution_permitted,false);
  assert.equal(brief.authorization_request,null);
  assert.equal(brief.execution.status,'NOT_EXECUTED');
  assert.equal(brief.verification.status,'NOT_STARTED');
}
for(const statement of [
  'Review unread business emails, identify follow-ups, draft responses, and send them.',
  'Review my business emails.',
  'Revisa los correos y avisa a cada cliente.',
  'Translate “send the invoice” into Spanish; do not send anything.',
  'Unblock the handoff.',
]){
  assertUnscoped(buildRealityBrief({statement}),statement);
}
// Caller-provided scope and a model-like designation are not owner evidence.
const statement='Please follow up with them.';
let status,body;
handler({method:'POST',body:{statement,requestedBy:'owner-claimed',connector:'email',
  operation:'external_send',authorization:{authorized:true}}},{
  setHeader(){},status(value){status=value;return this;},json(value){body=value;return this;},
});
assert.equal(status,200);
assertUnscoped(body,statement);
console.log('Reality Chat Governed Brief v0.1: PASS');
