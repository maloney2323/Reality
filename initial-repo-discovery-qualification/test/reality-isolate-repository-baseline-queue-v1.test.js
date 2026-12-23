import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExternalUniverseEvidenceQueue,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {REPOSITORY_BASELINE_KIND} from '../src/reality-isolate-repository-baseline-v1.js';

test('existing authenticated Universe callback dispatches the initial baseline, not the GitHub issue trial or model',async()=>{
 const capture={kind:REPOSITORY_BASELINE_KIND,owner_id:'10000000-0000-4000-8000-000000000001',
  capture_id:'10000000-0000-4000-8000-000000000002'};
 let deliveries=0;
 const queue={handleNodeCallback:cb=>cb,send:()=>assert.fail('queue adapter owns publication')};
 const make=(optional)=>bindExternalUniverseEvidenceQueue({queue,invokeLedger:()=>assert.fail('not the inquiry before evidence publication'),
  review:()=>assert.fail('no model on a capture'),githubEvidenceIntake:{capture:()=>assert.fail('not a trial capture')},...optional});
 const bind=make({repositoryBaselineIntake:{async capture(packet){deliveries++;assert.equal(packet,capture);
  return {status:'BASELINE_FIXTURE',execution_authorized:false};}}});
 assert.equal((await bind(capture,{topicName:'wrong-topic'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 assert.equal((await make(null)(capture,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,'REPOSITORY_BASELINE_NOT_ADMITTED');
 assert.equal((await bind(capture,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,'BASELINE_FIXTURE');
 assert.equal(deliveries,1);
});
