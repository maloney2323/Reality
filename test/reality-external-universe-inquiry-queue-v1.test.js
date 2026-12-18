import {bindIsolatedExactOperationLedger} from '../src/reality-isolated-exact-operation-ledger-v1.js';
import {configureIsolatedIndependentOutcomeVerifier,EXTERNAL_OUTCOME_TOPIC} from '../src/reality-isolated-external-outcome-verifier-host-v1.js';
import {bindCalendarUniverseInquiry} from '../src/reality-calendar-evidence-queue-binding-v1.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {bindExternalUniverseEvidenceQueue} from '../src/reality-external-universe-inquiry-queue-v1.js';
import {EXTERNAL_UNIVERSE_EVIDENCE_TOPIC} from '../src/reality-calendar-evidence-queue-binding-v1.js';

const uuid=n=>'00000000-0000-0000-0000-'+String(n).padStart(12,'0');
const sha=c=>'sha256:'+c.repeat(64);
const at='2026-03-02T00:00:00.000Z';
const delivery={kind:'EXTERNAL_BUSINESS_OBSERVATION',event_id:uuid(1),owner_id:uuid(2),
 source_ref:'provider:google-calendar:'+'a'.repeat(64),evidence_receipt_sha256:sha('b')};
const common={...delivery,read_only:true,execution_authorized:false,installation_authorized:false,
 external_actions_authorized:false,production_changed:false,claim_id:uuid(3)};

test('queue binds an external observation to existing reasoning and recovers its exact saved advisory',async()=>{
 const calls=[];
 let receipt;
 const queue={handleNodeCallback:fn=>fn};
 const review=async input=>{
  assert.equal(input.standalone,true);
  assert.equal(input.evidence.length,1);
  assert.match(input.evidence[0].observation,/Installation moved/);
  assert.equal('objective' in input,false);
  calls.push('review');
  return {mode:'defer',reason:'The move is recorded, and the evidence does not establish further work.',
   next_step:'',evidence_ids:['evidence_1']};
 };
 const invokeLedger=async(phase,request)=>{
  calls.push(phase);
  assert.equal(request.owner_id,delivery.owner_id);
  assert.equal(request.evidence_receipt_sha256,delivery.evidence_receipt_sha256);
  if(phase==='claim')return receipt??{...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
   scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
  assert.equal(request.claim_id,common.claim_id);
  if(phase==='read')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
   observations:[{owner_id:delivery.owner_id,source_ref:delivery.source_ref,
    source_read_authorized:true,observation_receipt_sha256:delivery.evidence_receipt_sha256,
    evidence_basis_sha256:sha('c'),known_at:at,effective_at:'2026-03-03T14:00:00.000Z',observation:'Installation moved to Tuesday.'}]};
  const expected='sha256:'+createHash('sha256').update(request.decision_text).digest('hex');
  assert.equal(request.decision_sha256,expected);
  receipt={...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
   basis_sha256:request.basis_sha256,decision_sha256:expected,decision_receipt_sha256:sha('d'),
   decision:JSON.parse(request.decision_text)};
  return receipt;
 };
 const handler=bindExternalUniverseEvidenceQueue({queue,invokeLedger,review,now:()=>Date.parse(at)});
 assert.equal((await handler(delivery,{topicName:'wrong'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 const result=await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
 assert.equal(result.status,'UNIVERSE_WAKE_DECISION_RECORDED');
 assert.equal(result.execution_authorized,false);
 assert.equal(result.recovered,false);
 assert.equal((await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).recovered,true);
 assert.deepEqual(calls,['claim','read','review','read','record','claim']);
});

test('external queue uses scoped follow-up or abstains without a prompt, objective, or shift',async()=>{
 const option={id:'read_1',owner_id:delivery.owner_id,source_ref:delivery.source_ref,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('e'),description:'Earlier version',max_cost_units:1};
 const makeRow=(observation,ref)=>({owner_id:delivery.owner_id,source_ref:delivery.source_ref,
  source_read_authorized:true,observation_receipt_sha256:ref,evidence_basis_sha256:sha('c'),known_at:at,observation});
 for(const take of [true,false]){
  const selectedRequests=[];
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   async invokeLedger(phase,request){
    assert.equal('shift_id' in request,false);
    if(phase==='claim')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:true};
    if(phase==='read'){
     const basis={...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[makeRow('Updated installation window',delivery.evidence_receipt_sha256)],authorized_read_options:[option]};
     if(!request.evidence_option_id)return basis;
     selectedRequests.push(request.evidence_option_id);
     assert.equal(request.evidence_option_sha256,option.basis_sha256);
     return {...basis,selected_option_id:option.id,selected_option_sha256:option.basis_sha256,
      selected_observation:makeRow('Original availability',sha('f'))};
    }
    assert.equal(request.evidence_option_id,take?'read_1':undefined);
    return {...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('a'),
     decision:JSON.parse(request.decision_text)};
   },async selectEvidence({evidence,options}){
    assert.equal(evidence.length,1);
    assert.deepEqual(options,[{id:'read_1',description:'Earlier version',max_cost_units:1}]);
    return {choice:take?'read_1':'none'};
   },async review({evidence,objective}){
    assert.equal(objective,undefined);
    assert.equal(evidence.length,take?2:1);
    if(take)assert.match(evidence[1].observation,/Original availability/);
    return {mode:'defer',reason:'No immediate action is supported.',next_step:'',evidence_ids:['evidence_1']};
   }});
  assert.equal((await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC})).status,'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.deepEqual(selectedRequests,take?['read_1','read_1']:[]);
 }
});

test('an authenticated outcome callback returns independent learning to all three entry points',async()=>{
 const hash=x=>'sha256:'+createHash('sha256').update(JSON.stringify(x)).digest('hex');
 const connection_id=uuid(8),channel_id=uuid(9),channel_revision=sha('0'),read_id=uuid(10);
 const event='work-event-1';
 const scope={...delivery,source_ref:'provider:google-calendar:'+hash([delivery.owner_id,connection_id,event]).slice(7)};
 const base={...common,...scope};
 const option={id:'read_1',owner_id:scope.owner_id,source_ref:scope.source_ref,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('e'),description:'Get current status',max_cost_units:1};
 const original={owner_id:scope.owner_id,source_ref:scope.source_ref,known_at:at,
  source_read_authorized:true,observation_receipt_sha256:scope.evidence_receipt_sha256,
  evidence_basis_sha256:sha('c'),observation:'The upcoming handover is scheduled.'};
 const claim='The old handover was completed.';
 const independentObservation={owner_id:scope.owner_id,source_ref:'provider:google-calendar:prior-event',
  observation_id:uuid(11),receipt_sha256:sha('4'),claim,known_at:'2026-03-01T00:00:00Z',source_read_authorized:true};
 const notice={owner_id:scope.owner_id,target_observation_id:independentObservation.observation_id,
  target_receipt_sha256:independentObservation.receipt_sha256};
 const safe={read_only:true,execution_authorized:false};
 const target={...notice,...safe,status:'EXACT_EXTERNAL_VERIFICATION_TARGET_CURRENT',
  target_claim_sha256:hash(claim),target_source_system:'google-calendar',
  target_source_ref:independentObservation.source_ref,target_known_at:independentObservation.known_at};
 const allowance={...notice,...safe,status:'CURRENT_EXACT_INDEPENDENT_OUTCOME_SOURCE_ALLOWANCE',
  source_grant_id:uuid(15),source_system:'receipt-register',source_ref:'provider:receipt-register:receiving-record',
  source_read_authorized:true,target_claim_sha256:target.target_claim_sha256,expires_at:'2026-03-03T00:00:00Z'};
 const external_experiences=[];
 const proofUrl='https://receiving.example.test/records/handover-11';
 const project='txqgqqievsttobujcsli',dbUrl='https://'+project+'.supabase.co';
 const phases=[];
 const {callback:verify}=await configureIsolatedIndependentOutcomeVerifier({
  now:()=>Date.parse(at),makeQueue:()=>({handleNodeCallback:fn=>fn}),
  env:{VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
   VERCEL_DEPLOYMENT_ID:'test-deployment',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
   REALITY_PERSONAL_CHAT_SUPABASE_URL:dbUrl,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
   REALITY_CHAT_RECEIPT_HMAC_KEY:'test-receipt-composition-only',
   REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify({
    owner:notice.owner_id,target:notice.target_observation_id,receipt:notice.target_receipt_sha256,
    allowance:allowance.source_grant_id,source_system:allowance.source_system,source_ref:allowance.source_ref,
    proof_url:proofUrl,attestation:'8'.repeat(64),access_token:'scoped-outcome-fixture',
    expires_at:allowance.expires_at
   })},
  readDatabase:()=>({strictSecrets:true,project,url:dbUrl,secretKey:'db-fixture'}),
  async fetchImpl(url,opts){
   if(url===proofUrl){
    phases.push('separate outcome source');
    assert.equal(opts.headers.authorization,'Bearer scoped-outcome-fixture');
    return Response.json({...allowance,...safe,
     source_read_authorized:true,source_receipt_sha256:sha('7'),outcome_check:'CONTRADICTS',
     schema:'reality-independent-outcome-source-readback-v1',verified_at:'2026-03-01T00:00:01Z'});
   }
   assert.equal(url,dbUrl+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1');
   assert.equal(opts.headers.authorization,'Bearer db-fixture');
   const {p_phase,p_owner,p_target,p_receipt,p_payload}=JSON.parse(opts.body);
   assert.equal(p_owner,notice.owner_id);assert.equal(p_target,notice.target_observation_id);
   assert.equal(p_receipt,notice.target_receipt_sha256);phases.push(p_phase);
   if(p_phase==='target')return Response.json(target);
   if(p_phase==='allowance')return Response.json(allowance);
   if(p_phase==='replay'){
    assert.deepEqual(p_payload,allowance);
    return Response.json({...allowance,status:'EXTERNAL_OUTCOME_NO_RECORDED_VERIFICATION'});
   }
   assert.equal(p_phase,'record');assert.deepEqual(p_payload.allowance,allowance);
   const {proof}=p_payload;
   assert.equal(proof.source_receipt_sha256,sha('7'));
   const verification={...proof,schema:'reality-independent-external-outcome-readback-v1',
    standing:'CURRENT_VERIFIED',disposition:'DISPROVEN',verification_id:uuid(12),receipt_sha256:sha('5')};
   external_experiences.push({observation:independentObservation,verification});
   return Response.json(verification);
  }
 });
 assert.equal((await verify(notice,{topicName:EXTERNAL_OUTCOME_TOPIC})).status,'EXTERNAL_OUTCOME_VERIFICATION_RECORDED');
 assert.deepEqual(phases,['target','allowance','replay','separate outcome source','record']);
 // Carry the same verifier-produced receipt into the other real reasoning
 // entry points. Only the private Ledger and model I/O are substituted.
 const {reasonAboutSavedWork}=await import('../src/reality-chat-universe-cognitive-projection-v1.js');
 const {reviewSavedWorkInquiry}=await import('../src/reality-model-gateway-v0.1.js');
 const {stimulateStandaloneUniverse}=await import('../src/reality-governed-auto-trigger-v1.0.js');
 const ownerId=scope.owner_id,sourceId=uuid(30),requestId=uuid(31),expectationId=uuid(32);
 const source_ref='supabase:reality_chat_messages:'+sourceId;
 const now=()=>Date.parse(at)+1000;
 const packet={status:'EXACT_SAVED_REQUEST_UNIVERSE_ADVISORIES',owner_id:ownerId,
  source_id:sourceId,advisories:[],...safe,external_experiences};
 for(const withdrawn of [false,true]){
  const result=await reasonAboutSavedWork({source:{source_ref,role:'user',request_id:requestId,text:'Does the new shift plan need a separate handover check?'},
   requestId,ownerId,now,readback:{status:'UNIVERSE_SAVED_REQUEST_EVIDENCE_READ_ONLY',execution_authorized:false,
    evidence_refs:[source_ref],evidence_window:[{id:'handoff',observation:'Revised plan'},{id:'registry',observation:'Partial authority records'}]},
   deadlineAdvisories:packet,rereadDeadlineAdvisories:async()=>({...packet,external_experiences:withdrawn?[]:external_experiences}),
   review:context=>reviewSavedWorkInquiry({...context,now,apiKey:'fixture',fetchImpl:async(_url,opts)=>{
    const sent=JSON.parse(JSON.parse(opts.body).input[1].content);
    const lesson=JSON.parse(sent.evidence[2].source.untrusted_observation);
    assert.equal(lesson.verification_id,uuid(12));
    assert.equal(lesson.current_applicability_verified,false);
    const answer={reason:'The earlier report was disproven.',evidence_ids:['evidence_1','evidence_3'],
     materiality:{significance:'NO_SUPPORTED_OPERATIONAL_IMPLICATION',findings:[]},
     check_basis:{mode:'defer',value:'NO_MATERIAL_CHANGE',next_step:'',if_confirmed:'',
      if_not_confirmed:'',evidence_ids:['evidence_1','evidence_3']}};
    return {ok:true,json:async()=>({status:'completed',output_text:JSON.stringify(answer)})};
   }})});
  assert.equal(Boolean(result),!withdrawn);
  const temporalScope={...common,kind:'TEMPORAL_OBSERVATION',owner_id:ownerId,event_id:expectationId,
   source_ref,evidence_receipt_sha256:sha('b')};
  const temporal={expectation_id:expectationId,source_id:sourceId,source_current:true,
   source_head_sha256:sha('3'),expectation_receipt_sha256:sha('9'),observation_receipt_sha256:sha('b'),
   due_at:'2026-03-01T23:59:00.000Z',known_at:at};
  let checked=0,records=0;
  const wake=await stimulateStandaloneUniverse({delivery:{kind:temporalScope.kind,event_id:expectationId,owner_id:ownerId,source_ref,evidence_receipt_sha256:sha('b')},now,
   claimExact:async()=>({...temporalScope,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true}),
   readExact:async()=>{const active=++checked===1||!withdrawn;
    return {...temporalScope,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[{owner_id:ownerId,source_read_authorized:true,source_ref,
      observation_receipt_sha256:sha('b'),evidence_basis_sha256:sha('3'),known_at:at,temporal}],
     external_experiences:active?external_experiences:[],experience_basis_sha256:active?sha('f'):null};
   },
   review:async({evidence})=>{
    assert.equal(JSON.parse(evidence[1].observation).verification_id,uuid(12));
    return {mode:'defer',reason:'The elapsed deadline and earlier contradiction do not prove this outcome.',
     next_step:'',evidence_ids:['evidence_1','evidence_2']};
   },
   recordExact:async request=>{
    records++;
    assert.equal(request.experience_basis_sha256,sha('f'));
    return {...temporalScope,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,
     decision_receipt_sha256:sha('d'),decision:request.decision};
   }});
  assert.equal(wake.status,withdrawn?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal(records,withdrawn?0:1);
 }
 for(const [take,withdraw] of [[true,false],[false,false],[true,true]]){
  let saved=null,fetches=0,recorded=0,reads=0;
  const calendar=bindCalendarUniverseInquiry({now:()=>Date.parse(at)+500,
   async invokeLedger(phase,request){
    if(phase==='claim'){
     assert.equal(request.fresh_calendar_available,true);
     return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
      model_inquiry_authorized:true,follow_up_model_reserved:true};
    }
    if(phase==='read'){
     reads++;
     const snapshot={...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[original],authorized_read_options:[option],external_experiences:withdraw&&reads>=4?[]:external_experiences};
     if(!request.evidence_option_id)return snapshot;
     if(!saved)return {...base,status:'UNIVERSE_FRESH_READ_REQUIRED'};
     return {...snapshot,selected_option_id:'read_1',selected_option_sha256:option.basis_sha256,selected_observation:saved};
    }
    const op={...request,...base,connection_id,channel_id,channel_revision,read_id};
    if(phase==='fresh_reserve')return {...op,status:'CALENDAR_EXACT_READ_RESERVED'};
    if(phase==='fresh_current')return {...op,status:'CALENDAR_EXACT_READ_CURRENT'};
    if(phase==='fresh_access')return {...op,status:'CALENDAR_EXACT_PRIVATE_LOCATOR',provider_event_id:event};
    if(phase==='fresh_commit'){
     saved={...request.observation,source_read_authorized:true,observation_receipt_sha256:sha('6'),
      evidence_basis_sha256:request.observation.provider_revision_sha256};
     return {...op,status:'CALENDAR_EXACT_READ_RECORDED',observation_receipt_sha256:sha('6'),
      provider_revision_sha256:saved.evidence_basis_sha256};
    }
    assert.equal(phase,'record');recorded++;
    assert.equal(request.evidence_option_id,take?'read_1':undefined);
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),
     decision:JSON.parse(request.decision_text)};
   },async readScopedProviderAccess(op,locator){
    assert.equal(locator,event);
    return {...op,read_only:true,execution_authorized:false,external_actions_authorized:false,
     installation_authorized:false,production_changed:false,status:'CURRENT_OWNER_CALENDAR_EXACT_READ_ACCESS',
     provider_event_id:locator,calendar_id:'test@example.test',access_token:'fixture-only',
     scope:'https://www.googleapis.com/auth/calendar.events.readonly'};
   },async fetchImpl(url){
    fetches++;assert.match(url,/work-event-1/);
    return {ok:true,json:async()=>({id:event,etag:'rev-1',status:'confirmed',summary:'Handover moved to Thursday'})};
   }});
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},...calendar,now:()=>Date.parse(at)+500,
   async selectEvidence({options,evidence}){
    assert.equal(options[0].id,'read_1');assert.equal(evidence.length,2);
    return {choice:take?'read_1':'none'};
   },async review({evidence,objective}){
    assert.equal(objective,undefined);
    assert.match(evidence.at(-1).observation,/DISPROVEN/);
    assert.doesNotMatch(JSON.stringify(evidence),/fixture-only|work-event-1/);
    if(take)assert.match(evidence[1].observation,/Handover moved to Thursday/);
    return {mode:'defer',reason:'The schedule is not independent proof of completion.',next_step:'',
     evidence_ids:evidence.map(x=>x.id)};
   }});
   const result=await handler(scope,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
   assert.equal(result.status,withdraw?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_RECORDED');
   assert.equal(fetches,take?1:0);assert.equal(recorded,withdraw?0:1);
 }
});

test('provider-neutral delivery reads only the exact receipt persisted by Ledger',async()=>{
 const scope={...delivery,source_ref:'provider:operations-ledger:arrival-8'};
 const base={...common,...scope};
 const option={id:'read_1',owner_id:scope.owner_id,source_ref:scope.source_ref,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('e'),description:'Read the separate arrival record',max_cost_units:1};
 const item=(observation,receipt)=>({owner_id:scope.owner_id,source_ref:scope.source_ref,
  known_at:at,source_read_authorized:true,observation_receipt_sha256:receipt,evidence_basis_sha256:sha('a'),observation});
 for(const [wrongOwner,wrongReceipt] of [[false,false],[true,false],[false,true]]){
  let read=false,reviews=0,records=0;
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   async invokeLedger(phase,request){
    assert.ok(!Object.hasOwn(request,'fresh_calendar_available'));
    if(phase==='claim')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:true};
    if(phase==='read'){
     if(request.evidence_option_id&&!read)return {...base,status:'UNIVERSE_FRESH_READ_REQUIRED',
      owner_id:wrongOwner?uuid(99):scope.owner_id};
     return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[item('Arrival scheduled',scope.evidence_receipt_sha256)],authorized_read_options:[option],
      ...(read?{selected_option_id:option.id,selected_option_sha256:option.basis_sha256,
       selected_observation:item('Dock recorded arrival',sha('f'))}:{})};
    }
    assert.equal(phase,'record'); records++;
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('d'),
     decision:JSON.parse(request.decision_text)};
   },async readFreshEvidence(request){
    assert.equal(request.evidence_option_sha256,option.basis_sha256);
    read=true;return sha(wrongReceipt?'e':'f');
   },async selectEvidence(){return {choice:'read_1'};},
   async review({evidence}){
    reviews++;
    assert.match(evidence[1].observation,/Dock recorded arrival/);
    return {mode:'defer',reason:'No additional check is needed.',next_step:'',evidence_ids:['evidence_1','evidence_2']};
   }});
  const result=await handler(scope,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  const admitted=!wrongOwner&&!wrongReceipt;
  assert.equal(result.status,admitted?'UNIVERSE_WAKE_DECISION_RECORDED':'UNIVERSE_WAKE_BASIS_CHANGED');
  assert.equal(read,!wrongOwner);
  assert.equal(reviews,admitted?1:0);
  assert.equal(records,admitted?1:0);
 }
});


test('a deadline can retain its prior advice while safely selecting, declining or losing a scoped fresh read',async()=>{
 const {stimulateStandaloneUniverse}=await import('../src/reality-governed-auto-trigger-v1.0.js');
 const sourceId=uuid(34),event_id=uuid(35),source_ref='supabase:reality_chat_messages:'+sourceId;
 const deliveryScope={kind:'TEMPORAL_OBSERVATION',event_id,source_ref,
  owner_id:delivery.owner_id,evidence_receipt_sha256:sha('b')};
 const fences={...common,...deliveryScope};
 const providerSource='provider:receipts:delivery-completion';
 const candidate={id:'read_1',owner_id:delivery.owner_id,source_ref:providerSource,read_only:true,
  exact_read_authorized:true,basis_sha256:sha('c'),description:'Independently check the recorded delivery',max_cost_units:1};
 const temporal={expectation_id:event_id,source_id:sourceId,source_current:true,
  source_head_sha256:sha('3'),expectation_receipt_sha256:sha('9'),observation_receipt_sha256:sha('b'),
  due_at:'2026-03-01T23:59:00.000Z',known_at:at};
 const anchor={owner_id:delivery.owner_id,source_ref,source_read_authorized:true,
  observation_receipt_sha256:sha('b'),evidence_basis_sha256:sha('3'),known_at:at,temporal};
 const prior={source_ref,decision_receipt_sha256:sha('d'),known_at:'2026-03-01T23:00:00Z',
  findings:[{kind:'MATERIAL_UNCERTAINTY',finding:'Delivery was not yet confirmed.',
   reconsider_if:'An independent receipt becomes available.',evidence_ids:['evidence_1']}]};
 for(const mode of ['select','abstain','revoke','unbudgeted']){
  let choices=0,reads=0,records=0,acquisitions=0;
  const result=await stimulateStandaloneUniverse({delivery:deliveryScope,now:()=>Date.parse(at)+1000,
   claimExact:async()=>({...fences,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
    scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true,follow_up_model_reserved:mode!=='unbudgeted'}),
   async readExact(req){
    const selected=Boolean(req.evidence_option_id);
    if(selected){assert.equal(req.evidence_option_sha256,candidate.basis_sha256);reads++;}
    if(selected&&(!acquisitions||mode==='revoke'&&reads>2))
     return {...fences,status:'UNIVERSE_FRESH_READ_REQUIRED'};
    return {...fences,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[anchor],prior_findings:prior,authorized_read_options:[candidate],
     ...(selected?{selected_option_id:candidate.id,selected_option_sha256:candidate.basis_sha256,
      selected_observation:{owner_id:delivery.owner_id,source_ref:providerSource,source_read_authorized:true,
       known_at:at,evidence_basis_sha256:sha('4'),observation_receipt_sha256:sha('a'),
       observation:'Receipt register recorded the delivery.'}}:{})};
   },
   async readFreshEvidence(req){
    acquisitions++;assert.equal(req.claim_id,fences.claim_id);return sha('a');
   },
   async selectEvidence({evidence,options}){
    choices++;assert.match(evidence[1].observation,/not yet confirmed/);
    assert.deepEqual(options,[{id:'read_1',description:candidate.description,max_cost_units:1}]);
    return {choice:mode==='abstain'?'none':'read_1'};
   },
   async review({evidence}){
    if(['select','revoke'].includes(mode)){
     assert.match(evidence[1].observation,/Receipt register/);
     assert.match(evidence[2].observation,/not yet confirmed/);
    }else assert.equal(evidence.length,2);
    return {mode:'defer',reason:'Retain the timing observation and the evidence available to this inquiry.',
     next_step:'',evidence_ids:['evidence_1']};
   },
   async recordExact(req){
    records++;assert.equal(req.prior_advisory_receipt_sha256,prior.decision_receipt_sha256);
    assert.equal(req.evidence_option_sha256,mode==='select'?candidate.basis_sha256:undefined);
    return {...fences,status:'UNIVERSE_WAKE_DECISION_RECORDED',
     model_inquiry_authorized:false,basis_sha256:req.basis_sha256,decision_sha256:req.decision_sha256,
     decision_receipt_sha256:sha('5'),decision:req.decision,prior_advisory_receipt_sha256:prior.decision_receipt_sha256};
   }});
  assert.equal(result.status,mode==='revoke'?'UNIVERSE_WAKE_BASIS_CHANGED':'UNIVERSE_WAKE_DECISION_RECORDED');
  assert.equal(choices,mode==='unbudgeted'?0:1);
  assert.equal(reads,['select','revoke'].includes(mode)?3:0);
  assert.equal(acquisitions,['select','revoke'].includes(mode)?1:0);
  assert.equal(records,mode==='revoke'?0:1);
 }
});

test('a later verifier receipt cannot enter an earlier release inquiry even on delayed delivery',async()=>{
 const release={...delivery,source_ref:'provider:reality-release:readiness'};
 const anchorAt='2026-03-02T00:00:00.000Z';
 const olderAt='2026-03-01T00:00:00.000Z';
 const checkedAt='2026-03-01T20:00:00.000Z';
 const laterAt='2026-03-02T00:05:00.000Z';
 const claim='The previous release passed independent verification.';
 const old={owner_id:release.owner_id,source_ref:release.source_ref,
  observation_id:uuid(50),receipt_sha256:sha('6'),claim,known_at:olderAt,source_read_authorized:true};
 const proof={owner_id:release.owner_id,source_ref:'provider:github-actions:qualification',
  target_observation_id:old.observation_id,target_receipt_sha256:old.receipt_sha256,
  target_claim_sha256:'sha256:'+createHash('sha256').update(JSON.stringify(claim)).digest('hex'),
  verification_id:uuid(51),receipt_sha256:sha('7'),verified_at:checkedAt,
  read_only:true,execution_authorized:false,source_read_authorized:true,
  schema:'reality-independent-external-outcome-readback-v1',standing:'CURRENT_VERIFIED',disposition:'CONFIRMED'};
 const actual='2026-03-01T19:00:00.000Z';
 const comparison={verification_ref:proof.receipt_sha256,expected_from:'2026-03-01T20:00:00.000Z',
  expected_by:'2026-03-01T21:00:00.000Z',actual_event_at:actual,outcome_known_at:checkedAt,
  success_probability:.2,actual_success:true,timing:'EARLY',causal_assumptions_verified:false,
  current_applicability_verified:false,learning_established:false,execution_authorized:false};
 const causal={hypothesis_sha256:sha('1'),verdict_ref:sha('2'),
  claim:'The version-locked dependency caused the delay.',claim_disposition:'DISPROVEN',
  source_receipt_sha256:sha('3'),known_at:Date.parse('2026-03-01T22:00:00.000Z'),scope:'EXACT_CHECKED_PREMISE_ONLY',
  evidence_origin_relationship:'ORIGIN_RELATION_UNKNOWN',origin_independence_established:false};
 const compared={...comparison,causal_conclusion_established:false,independently_checked_causal_premises:[causal]};
 for(const {verified,recorded,visible,feedback,advice} of [
  {verified:checkedAt,recorded:checkedAt,visible:true},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:comparison},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:{...compared,independently_checked_causal_premises:[{...causal,original_forecast_assumption_match:'EXACT_STATEMENT_ONLY'}]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,independently_checked_causal_premises:[{...causal,original_forecast_assumption_match:'CAUSAL_EXPLANATION_VERIFIED'}]}},
  {verified:checkedAt,recorded:checkedAt,visible:true,advice:'history_only'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:comparison,advice:'unsupported_finding'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:comparison,advice:'current_condition'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared,advice:'history_only'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared,advice:'unsupported_finding'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared,advice:'unsupported_temporal_link'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared,advice:'grounded_temporal_link'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:compared,advice:'current_condition'},
  {verified:checkedAt,recorded:checkedAt,visible:true,feedback:{...compared,independently_checked_causal_premises:[{...causal,evidence_origin_relationship:'COMMON_RECORDED_ORIGIN'}]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,independently_checked_causal_premises:[{...causal,origin_independence_established:true}]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,causal_conclusion_established:true}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,independently_checked_causal_premises:[{...causal,known_at:Date.parse(laterAt)}]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,independently_checked_causal_premises:[{...causal,source_receipt_sha256:old.receipt_sha256}]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...compared,independently_checked_causal_premises:[causal,causal]}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...comparison,learning_established:true}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...comparison,verification_ref:sha('9')}},
  {verified:checkedAt,recorded:checkedAt,visible:false,feedback:{...comparison,outcome_known_at:laterAt}},
  {verified:checkedAt,recorded:laterAt,visible:false},
  {verified:laterAt,recorded:laterAt,visible:false}
 ]){
  let reviewed=0,writes=0;
  const base={...common,...release};
  const callback=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},
   now:()=>Date.parse('2026-03-02T00:10:00.000Z'),
   review:async input=>{
    reviewed++;
    assert.match(input.evidence[1].observation,/INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME/);
    assert.deepEqual(JSON.parse(input.evidence[1].observation).forecast_comparison,feedback);
    const index=input.universePPF.evidence_horizons.checked_causal_premises;
    if(feedback?.independently_checked_causal_premises?.length){
     assert.deepEqual(index,{known_by_anchor:[{
      evidence_id:'evidence_2',verdict_ref:causal.verdict_ref,knowledge_time:'2026-03-01T22:00:00.000Z',
      exact_premise_disposition:'DISPROVEN',
      evidence_origin_relationship:feedback.independently_checked_causal_premises[0].evidence_origin_relationship,
      ...(feedback.independently_checked_causal_premises[0].original_forecast_assumption_match?
       {original_forecast_assumption_match:'EXACT_STATEMENT_ONLY'}:{}),
      current_applicability_established:false}],known_after_anchor:[],transferable_lesson_established:false});
     assert.equal(input.universePPF.evidence_horizons.past.independently_checked_outcomes[0].verification_known_at,checkedAt);
    }else assert.equal(index,undefined);
    if(!advice)return null;
    return {mode:'defer',reason:'The old dependency result does not establish the cause in this release.',
     next_step:'',evidence_ids:advice==='history_only'?['evidence_2']:['evidence_1','evidence_2'],
     findings:advice==='history_only'?[]:[{kind:'MATERIAL_UNCERTAINTY',
      finding:'The old dependency result does not resolve the new readiness review.',
      reconsider_if:'The current release provides evidence about use of that dependency.',
      evidence_ids:advice==='unsupported_finding'?['evidence_2']:['evidence_1','evidence_2'],
      ...(['unsupported_temporal_link','grounded_temporal_link'].includes(advice)?{temporal_links:[{
       from:'PAST',to:'PRESENT',assessment:'The old dependency matters only if independently present in this release.',
       evidence_ids:advice==='unsupported_temporal_link'?['evidence_2']:['evidence_1','evidence_2']
      }]}:{})}]};
   },
   invokeLedger:async (phase,req)=>{
    if(phase==='claim')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
    if(phase==='read')return {...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
     observations:[{owner_id:release.owner_id,source_ref:release.source_ref,source_read_authorized:true,
      known_at:anchorAt,observation_receipt_sha256:release.evidence_receipt_sha256,
      evidence_basis_sha256:sha('8'),observation:'A different release entered readiness review.'}],
     external_experiences:[{observation:old,verification:{...proof,verified_at:verified,known_at:recorded,actual_event_at:actual},
      ...(feedback?{forecastComparison:feedback}:{})}]};
    assert.ok(['current_condition','grounded_temporal_link'].includes(advice));writes++;
    const decision=JSON.parse(req.decision_text);
    assert.deepEqual(decision.findings[0].evidence_ids,['evidence_1','evidence_2']);
    return {...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     basis_sha256:req.basis_sha256,decision_sha256:req.decision_sha256,decision_receipt_sha256:sha('d'),decision};
   }});
  const result=await callback(release,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  assert.equal(reviewed,visible?1:0);
  const shouldRecord=['current_condition','grounded_temporal_link'].includes(advice);
  assert.equal(writes,shouldRecord?1:0);
  assert.equal(result.status,shouldRecord?'UNIVERSE_WAKE_DECISION_RECORDED':
   visible?'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND':'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 }
});


test('the inquiry retains opposing exact premise checks without backdating or inferring causes',async()=>{
 const {projectStandaloneInquiryHorizons}=await import('../src/reality-universe-cognition-v0.1.js');
 const anchor='2026-03-02T00:00:00.000Z';
 const originalAt='2026-03-01T20:00:00.000Z';
 const prior='2026-03-01T22:00:00.000Z';
 const after='2026-03-02T00:05:00.000Z';
 const base={scope:'EXACT_CHECKED_PREMISE_ONLY',claim:'The estimate used a shared baseline.',
  evidence_origin_relationship:'ORIGIN_RELATION_UNKNOWN',origin_independence_established:false};
 const pair=(same,late,distinct)=>[
  {...base,verdict_ref:sha('1'),known_at:Date.parse(prior),claim_disposition:'CONFIRMED'},
  {...base,claim:same?base.claim:'The estimate was sent before the cutoff.',
   verdict_ref:sha(distinct?'2':'1'),known_at:Date.parse(late?after:prior),claim_disposition:'DISPROVEN'}
 ];
 const window=premises=>projectStandaloneInquiryHorizons([
  {id:'evidence_1',observation:JSON.stringify({known_at:anchor})},
  {id:'evidence_2',observation:JSON.stringify({kind:'INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME',
   known_at:originalAt,verified_at:originalAt,checked_causal_premises:premises})}
 ]).checked_causal_premises;
 assert.equal(window(pair(false,false,true)).opposing_checks,undefined);
 assert.equal(window(pair(true,false,false)).opposing_checks,undefined);
 for(const late of [false,true]){
  const x=window(pair(true,late,true));
  assert.deepEqual(x.opposing_checks,[{
   temporal_standing:late?'BECAME_VISIBLE_AFTER_ANCHOR':'KNOWN_BY_ANCHOR',
   standing:'OPPOSING_EXACT_STATEMENT_CHECKS_UNRESOLVED',
   affirmed:[{evidence_id:'evidence_2',verdict_ref:sha('1'),knowledge_time:prior}],
   denied:[{evidence_id:'evidence_2',verdict_ref:sha('2'),knowledge_time:late?after:prior}],
   same_conditions_established:false,independence_established:false
  }]);
  assert.equal(x.transferable_lesson_established,false);
 }
});

test('current advice cannot selectively cite one side of an already known causal dispute',async()=>{
 const {projectStandaloneInquiryHorizons,hasCurrentCausalDecisionBasis}=await import('../src/reality-universe-cognition-v0.1.js');
 const anchor='2026-03-02T00:00:00.000Z', old='2026-03-01T20:00:00.000Z';
 const premise={scope:'EXACT_CHECKED_PREMISE_ONLY',claim:'The repeated count used the same input.',
  evidence_origin_relationship:'ORIGIN_RELATION_UNKNOWN',origin_independence_established:false};
 const read=(id,known_at,claim_disposition,verdict_ref)=>({id,observation:JSON.stringify({
  kind:'INDEPENDENTLY_CHECKED_EXTERNAL_OUTCOME',known_at:old,verified_at:old,
  checked_causal_premises:[{...premise,known_at:Date.parse(known_at),verdict_ref,claim_disposition}]
 })});
 const horizon=late=>projectStandaloneInquiryHorizons([
  {id:'evidence_1',observation:JSON.stringify({known_at:anchor})},
  read('evidence_2',old,'CONFIRMED',sha('1')),
  read('evidence_3',late?'2026-03-02T00:05:00.000Z':old,'DISPROVEN',sha('2'))
 ]);
 const both={evidence_ids:['evidence_1','evidence_2','evidence_3']};
 const onlyOne={evidence_ids:['evidence_1','evidence_2']};
 assert.equal(hasCurrentCausalDecisionBasis(both,horizon(false)),true);
 assert.equal(hasCurrentCausalDecisionBasis(onlyOne,horizon(false)),false);
 assert.equal(hasCurrentCausalDecisionBasis({...both,findings:[onlyOne]},horizon(false)),false);
 assert.equal(hasCurrentCausalDecisionBasis({...both,findings:[{...both,temporal_links:[onlyOne]}]},horizon(false)),false);
 assert.equal(hasCurrentCausalDecisionBasis({...both,findings:[{...both,temporal_links:[both]}]},horizon(false)),true);
 assert.equal(hasCurrentCausalDecisionBasis(onlyOne,horizon(true)),true);
 assert.equal(hasCurrentCausalDecisionBasis({evidence_ids:['evidence_1']},horizon(false)),true);
});

test('a verified correction wakes a new advisory, never replays the old decision or renews spend',async()=>{
 const wake={...delivery,kind:'VERIFIED_VERDICT_CORRECTION',event_id:uuid(19),evidence_receipt_sha256:sha('a')};
 const base={...common,...wake};
 const prior={owner_id:wake.owner_id,source_ref:wake.source_ref,read_only:true,execution_authorized:false,
  independently_verified:false,anchor_receipt_sha256:sha('b'),decision_receipt_sha256:sha('e'),
  known_at:'2026-03-01T00:00:00Z',findings:[{kind:'MATERIAL_UNCERTAINTY',finding:'Check expected.',
   reconsider_if:'Separate result arrives.',evidence_ids:['evidence_1']}]};
 const verdict={kind:'INDEPENDENT_VERDICT_CORRECTION',correction_receipt_sha256:wake.evidence_receipt_sha256,
  superseded_receipt_sha256:sha('d'),affected_decision_receipt_sha256:prior.decision_receipt_sha256,
  known_at:at,verified_at:at,exact_claim:'The independently observed supplier delivery occurred.',disposition:'DISPROVEN'};
 const lease={...base,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',
  model_inquiry_authorized:true,follow_up_model_reserved:false};
 const snapshot={...base,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
  prior_findings:prior,observations:[{owner_id:wake.owner_id,source_ref:wake.source_ref,source_read_authorized:true,
   observation_receipt_sha256:wake.evidence_receipt_sha256,evidence_basis_sha256:sha('c'),known_at:at,verdict_correction:verdict}]};
 let reviews=0,receipt,denied=false,dropped=true,writes=0;
 const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:f=>f},now:()=>Date.parse(at),
  invokeLedger:async(phase,request)=>{
   assert.equal(request.event_id,wake.event_id);
   if(phase==='claim')return denied?null:(receipt??lease);
   if(phase==='read')return snapshot;
   writes++;
   assert.equal(request.prior_advisory_receipt_sha256,prior.decision_receipt_sha256);
   receipt={...base,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
    basis_sha256:request.basis_sha256,decision_sha256:request.decision_sha256,decision_receipt_sha256:sha('f'),
    prior_advisory_receipt_sha256:prior.decision_receipt_sha256,decision:JSON.parse(request.decision_text)};
   if(dropped){dropped=false;throw Error('simulated lost receipt reply');}
   return receipt;
  },review:async input=>{
   reviews++;
   assert.equal(input.universePPF.evidence_horizons.independent_verdict_correction.correction_evidence_id,'evidence_1');
   assert.equal(JSON.parse(JSON.parse(input.evidence[0].observation).untrusted_observation).disposition,'DISPROVEN');
   return {mode:'defer',reason:'The exact outcome was disproven; leave proposed work unapproved.',
    next_step:'',evidence_ids:['evidence_1','evidence_2']};
  }});
 const md={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 denied=true;assert.equal((await handler(wake,md)).status,'UNIVERSE_EVIDENCE_WAKE_NOT_ADMITTED');
 denied=false;verdict.affected_decision_receipt_sha256=sha('f');
 assert.equal((await handler(wake,md)).status,'UNIVERSE_WAKE_EVIDENCE_UNVERIFIED');
 verdict.affected_decision_receipt_sha256=prior.decision_receipt_sha256;
 await assert.rejects(handler(wake,md),/lost receipt reply/);
 assert.equal((await handler(wake,md)).recovered,true);
 assert.equal(reviews,1);
 assert.equal(writes,1);
});

test('existing governed evidence callback publishes one stable verifier wake and never reruns the judge on replay',async()=>{
 const origin={...delivery,source_ref:'provider:inventory-receiving:dock-4'};
 const prior=sha('d'),scope=sha('e'),check=sha('f'),lease=uuid(4);
 const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 let saved=null,leased=false,judgments=0,lostAcknowledgment=true,notice;
 const keys=[];
 const queue={handleNodeCallback:fn=>fn,send:async(topic,body,options)=>{
  assert.equal(topic,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
  keys.push(options.idempotencyKey);
  notice=body;
  if(lostAcknowledgment){lostAcknowledgment=false;return {};}
  return {messageId:'recorded'};
 }};
 const handler=bindExternalUniverseEvidenceQueue({queue,now:()=>200,
  async invokeLedger(phase,payload){
   if(phase==='claim')return null;
   assert.equal(payload.owner_id,origin.owner_id);
   assert.equal(payload.event_id,origin.event_id);
   if(phase==='recheck_ready')return {status:'VERIFIER_RECHECK_DELIVERIES_READY',
    verdict_receipts:leased?[]:[prior],execution_authorized:false};
   assert.equal(payload.verdict_receipt_sha256,prior);
   if(phase==='recheck_claim'){
    if(saved)return saved;
    if(leased)return null;
    leased=true;return {status:'JUDGMENT_LEASED',lease_id:lease};
   }
   assert.equal(payload.lease_id,lease);
   if(phase==='recheck_read')return {admission_ref:sha('1'),scope_ref:scope,expires_at:500,read_budget_units:10,
    verdict:{ref:prior,claim:'Prior acceptance',known_at:120,withdrawn:false},
    signals:[{scope_ref:scope,ref:origin.evidence_receipt_sha256,known_at:150,description:'New check result'}],
    dependencies:[],
    checks:[{scope_ref:scope,verdict_ref:prior,ref:check,description:'Exact independent comparison',
     cost_units:1,duration_ms:10,useful_until:480,offer_expires_at:480}]};
   assert.equal(phase,'recheck_record');
   assert.equal(payload.result.execution_authorized,false);
   assert.equal(payload.result.external_read_authorized,false);
   saved={status:'JUDGMENT_RECORDED',receipt:payload.result};return saved;
  },
  async judgeVerifierRecheck(packet){
   judgments++;assert.equal(packet.verdict.ref,prior);
   return {decision:'WAIT',why_now:'The new evidence does not warrant the read.'};
  }});
 await assert.rejects(handler(origin,meta),/VERIFIER_RECHECK_DELIVERY_NOT_ACKNOWLEDGED/);
 await handler(origin,meta);
 assert.equal(keys.length,2);
 assert.equal(keys[0],keys[1]);
 assert.equal(judgments,0);
 assert.equal((await handler({...notice,check_url:'bad'},meta)).status,'VERIFIER_RECHECK_WAKE_NOT_ADMITTED');
 assert.equal((await handler(notice,{topicName:'other'})).status,'UNIVERSE_EXTERNAL_EVIDENCE_TOPIC_REJECTED');
 const admitted=await handler(notice,meta);
 assert.deepEqual(admitted,{status:'JUDGMENT_RECORDED',execution_authorized:false});
 assert.deepEqual(await handler(notice,meta),admitted);
 assert.equal(judgments,1);
});

test('recommended reread reaches the existing Independent Verifier topic using only exact Ledger identity',async()=>{
 const prior=sha('d'),scope=sha('e'),check=sha('f'),lease=uuid(4);
 const wake={...delivery,kind:'VERIFIER_RECHECK_CANDIDATE',source_ref:'provider:reality-release:acceptance',verdict_receipt_sha256:prior};
 const notification={kind:'VERIFIER_ADAPTIVE_EXACT_CHECK',owner_id:wake.owner_id,
  target_observation_id:uuid(9),target_receipt_sha256:sha('9'),trigger_event_id:wake.event_id,verdict_receipt_sha256:prior};
 const keys=[];let saved;let calls=0;
 const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn,
  async send(topic,body,options){
   assert.equal(topic,EXTERNAL_OUTCOME_TOPIC);assert.deepEqual(body,notification);keys.push(options.idempotencyKey);
   return keys.length===1?{}:{messageId:'ack'};
  }},now:()=>200,
  async invokeLedger(phase,payload){
   if(phase==='recheck_claim')return saved??{status:'JUDGMENT_LEASED',lease_id:lease};
   if(phase==='recheck_check_ready')return {status:'VERIFIER_ADAPTIVE_CHECK_READY',execution_authorized:false,notice:notification};
   assert.equal(payload.lease_id,lease);
   if(phase==='recheck_read')return {admission_ref:sha('1'),scope_ref:scope,expires_at:500,read_budget_units:10,
    verdict:{ref:prior,claim:'Prior acceptance',known_at:120,withdrawn:false},
    signals:[{scope_ref:scope,ref:wake.evidence_receipt_sha256,known_at:150,description:'New check result'}],
    dependencies:[],
    checks:[{scope_ref:scope,verdict_ref:prior,ref:check,description:'Exact independent comparison',
     cost_units:1,duration_ms:10,useful_until:480,offer_expires_at:480}]};
   assert.equal(payload.result.external_read_authorized,false);
   return saved={status:'JUDGMENT_RECORDED',receipt:payload.result};
  },async judgeVerifierRecheck(){
   calls++;
   return {decision:'RECOMMEND_CHECK',verdict_ref:prior,check_ref:check,signal_refs:[wake.evidence_receipt_sha256],
    dependency_refs:[],why_now:'The new evidence matters.',resolving_evidence:'Independent comparison.'};
  }});
 const meta={topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC};
 await assert.rejects(handler(wake,meta),/VERIFIER_ADAPTIVE_CHECK_DELIVERY_NOT_ACKNOWLEDGED/);
 assert.equal((await handler(wake,meta)).status,'JUDGMENT_RECORDED');
 assert.equal(calls,1);assert.equal(keys.length,2);assert.equal(keys[0],keys[1]);
});

test('exact business binding uses the existing delivery boundary and rejects substituted provenance',async()=>{
 const source_ref='provider:inventory-receiving:dock-4';
 const auth={url:'https://txqgqqievsttobujcsli.supabase.co'};
 const db={url:auth.url,project:'txqgqqievsttobujcsli',strictSecrets:true,secretKey:'fixture'};
 const config={source_system:'inventory-receiving',source_ref,owner:delivery.owner_id,event:delivery.event_id,
  receipt:delivery.evidence_receipt_sha256,scope_revision:sha('1'),attestation:'a'.repeat(64),
  expires_at:'2030-01-01T00:00:00Z',publish_verifier_rechecks:true};
 const request={...delivery,source_ref,kind:'EXTERNAL_BUSINESS_OBSERVATION'};
 let calls=0;
 const args={auth,db,now:()=>200,async fetchImpl(url,options){
  calls++;
  assert.ok(url.endsWith('/reality_isolate_exact_release_observation_v1'));
  const body=JSON.parse(options.body);
  assert.equal(body.p_phase,'recheck_ready');assert.deepEqual(body.p_payload,request);
  assert.equal(body.p_scope_revision,config.scope_revision);
  return {ok:true,json:async()=>({status:'VERIFIER_RECHECK_DELIVERIES_READY',verdict_receipts:[],execution_authorized:false})};
 }};
 const run=bindIsolatedExactOperationLedger({...args,config});
 assert.equal(bindIsolatedExactOperationLedger({...args,config:{...config,source_system:'google-calendar'}}),null);
 assert.equal(await run('recheck_ready',{...request,source_ref:'provider:reality-release:dock-4'}),null);
 assert.equal(await run('recheck_ready',{...request,owner_id:uuid(9)}),null);
 assert.equal(await run('recheck_ready',{...request,evidence_receipt_sha256:sha('7')}),null);
 assert.equal(await bindIsolatedExactOperationLedger({...args,config:{...config,publish_verifier_rechecks:false}})('recheck_ready',request),null);
 assert.equal((await run('recheck_ready',request)).status,'VERIFIER_RECHECK_DELIVERIES_READY');
 assert.equal(calls,1);
});

test('the hosted adapter replays a saved result into the existing business Verifier queue without another source read',async()=>{
 const project='txqgqqievsttobujcsli',dbUrl='https://'+project+'.supabase.co';
 const prior={kind:'VERIFIER_ADAPTIVE_EXACT_CHECK',owner_id:uuid(2),target_observation_id:uuid(6),
  target_receipt_sha256:sha('c'),trigger_event_id:uuid(7),verdict_receipt_sha256:sha('d')};
 const next={kind:'VERIFIER_RECHECK_CANDIDATE',owner_id:prior.owner_id,event_id:uuid(8),
  source_ref:'provider:inventory-receiving:dock-4',evidence_receipt_sha256:sha('e'),
  verdict_receipt_sha256:prior.verdict_receipt_sha256};
 const a={owner:prior.owner_id,target:prior.target_observation_id,receipt:prior.target_receipt_sha256,
  source_system:'receipt-register',source_ref:'provider:receipt-register:exact-original',allowance:uuid(11),
  proof_url:'https://receiving.example.test/records/first',attestation:'8'.repeat(64),access_token:'one',
  expires_at:'2026-03-04T00:00:00Z',adaptive_rechecks:true,publish_adaptive_followup:true,
  trigger_event_id:prior.trigger_event_id,verdict_receipt_sha256:prior.verdict_receipt_sha256};
 const b={...a,trigger_event_id:next.event_id,source_ref:'provider:receipt-register:exact-next',
  allowance:uuid(12),attestation:'9'.repeat(64),publish_adaptive_followup:false};
 const keys=[];const seen=[];
 const {callback:verify}=await configureIsolatedIndependentOutcomeVerifier({
  now:()=>Date.parse(at),makeQueue:()=>({handleNodeCallback:fn=>fn,async send(topic,value,options){
   assert.equal(topic,EXTERNAL_UNIVERSE_EVIDENCE_TOPIC);
   assert.deepEqual(value,next);keys.push(options.idempotencyKey);
   return keys.length===1?{}:{messageId:'ack'};
  }}),
  env:{VERCEL_ENV:'preview',VERCEL_GIT_COMMIT_REF:'reality/isolated-openai-governance-gateway-20261108',
   VERCEL_DEPLOYMENT_ID:'test-deployment',REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF:project,
   REALITY_PERSONAL_CHAT_SUPABASE_URL:dbUrl,REALITY_PERSONAL_CHAT_PUBLISHABLE_KEY:'sb_publishable_test',
   REALITY_CHAT_RECEIPT_HMAC_KEY:'test-receipt-composition-only',
   REALITY_ISOLATE_INDEPENDENT_OUTCOME_VERIFIER:JSON.stringify([a,b])},
  readDatabase:()=>({strictSecrets:true,project,url:dbUrl,secretKey:'db-fixture'}),
  async fetchImpl(url,opts){
   assert.equal(url,dbUrl+'/rest/v1/rpc/reality_isolate_external_outcome_verifier_v1');
   const r=JSON.parse(opts.body);seen.push([r.p_capability,r.p_phase]);
   if(r.p_phase==='adaptive_followup'){
    assert.equal(r.p_payload.trigger_event_id,a.trigger_event_id);
    return Response.json({status:'VERIFIER_FOLLOWUP_READY',execution_authorized:false,notice:next});
   }
   assert.equal(r.p_phase,'adaptive_admit');
   return Response.json({status:'ADAPTIVE_CHECK_RECOVERED',
    result:{status:'ADAPTIVE_CHECK_UNRESOLVED',execution_authorized:false}});
  }
 });
 const meta={topicName:EXTERNAL_OUTCOME_TOPIC};
 assert.equal((await verify({...prior,trigger_event_id:uuid(9)},meta)).status,'EXTERNAL_OUTCOME_NOTICE_NOT_ADMITTED');
 await assert.rejects(verify(prior,meta),/VERIFIER_FOLLOWUP_DELIVERY_NOT_ACKNOWLEDGED/);
 assert.equal((await verify(prior,meta)).recovered,true);
 assert.equal((await verify({...prior,trigger_event_id:b.trigger_event_id},meta)).status,'ADAPTIVE_CHECK_UNRESOLVED');
 assert.deepEqual(seen,[[a.attestation,'adaptive_admit'],[a.attestation,'adaptive_followup'],
  [a.attestation,'adaptive_admit'],[a.attestation,'adaptive_followup'],[b.attestation,'adaptive_admit']]);
 assert.equal(keys.length,2);assert.equal(keys[0],keys[1]);
});

test('an unprompted Universe wake can submit a forecast before the useful decision window closes',async()=>{
 const observation='The exact release acceptance job is expected to pass.';
 const offer={evidence_id:'evidence_1',offer_ref:sha('1'),outcome_claim:observation,
  available_until:'2026-03-02T08:00:00.000Z',execution_authorized:false};
 const forecast={success_probability:.7,expected_from:'2026-03-02T04:00:00.000Z',
  expected_by:'2026-03-02T05:00:00.000Z',decision_before:'2026-03-02T02:00:00.000Z',
  decision_value:'An earlier check would leave time to resolve a dependency before the release window closes.',
  rationale:'The release window is confirmed; the dependency is still open.',
  causal_assumptions:['The pinned dependency remains available.'],reconsider_when:['A failure is independently reported.']};
 for(const mode of ['submit','abstain','authority','changed']){
  let reads=0,writes=0;
  const handler=bindExternalUniverseEvidenceQueue({queue:{handleNodeCallback:fn=>fn},now:()=>Date.parse(at),
   review:async context=>{
    assert.deepEqual(context.forecastOffer,offer);
    assert.equal(context.standalone,true);
    assert.equal(Object.hasOwn(context,'objective'),false);
    return {mode:'defer',reason:'The current evidence supports a forecast but does not authorize an intervention.',
     next_step:'',evidence_ids:['evidence_1'],forecast:mode==='abstain'?null:
       mode==='authority'?{...forecast,execution_authorized:true}:forecast};
   },
   async invokeLedger(phase,request){
    if(phase==='claim')return {...common,status:'UNIVERSE_EVIDENCE_WAKE_LEASED',
     scope:'EVIDENCE_ONLY_EMPLOYEE_DISCOVERY_V1',model_inquiry_authorized:true};
    if(phase==='read'){
     reads++;
     return {...common,status:'UNIVERSE_EVIDENCE_WAKE_CURRENT',model_inquiry_authorized:true,
      observations:[{owner_id:delivery.owner_id,source_ref:delivery.source_ref,source_read_authorized:true,
       observation_receipt_sha256:delivery.evidence_receipt_sha256,evidence_basis_sha256:sha('b'),known_at:at,observation}],
      forecast_offer:reads>1&&mode==='changed'?undefined:offer};
    }
    writes++;
    assert.deepEqual(request.forecast_proposal,mode==='submit'?{...forecast,offer_ref:offer.offer_ref}:undefined);
    assert.equal(JSON.parse(request.decision_text).forecast,undefined);
    return {...common,status:'UNIVERSE_WAKE_DECISION_RECORDED',model_inquiry_authorized:false,
     decision_sha256:request.decision_sha256,basis_sha256:request.basis_sha256,decision_receipt_sha256:sha('a'),
     ...(mode==='submit'?{forecast_id:common.claim_id}:{}),decision:JSON.parse(request.decision_text)};
   }});
  const output=await handler(delivery,{topicName:EXTERNAL_UNIVERSE_EVIDENCE_TOPIC});
  assert.equal(output.status,{submit:'UNIVERSE_WAKE_DECISION_RECORDED',abstain:'UNIVERSE_WAKE_DECISION_RECORDED',
   authority:'UNIVERSE_WAKE_DECISION_NOT_EVIDENCE_BOUND',changed:'UNIVERSE_WAKE_BASIS_CHANGED'}[mode]);
  assert.equal(writes,['submit','abstain'].includes(mode)?1:0);
 }
});
