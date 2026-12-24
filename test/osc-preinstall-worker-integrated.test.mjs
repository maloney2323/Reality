import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,sign,verify,randomUUID} from 'node:crypto';
import {DatabaseSync} from 'node:sqlite';
import {mkdtempSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createRealityGovernedOpenAIGateway} from '../src/reality-governed-openai-gateway-v1.js';
import {bindOscSignedWorker,oscDigest,oscIdentity} from '../src/bind-osc-signed-worker.mjs';
import {bindOscRealityChatApproval} from '../src/bind-osc-reality-chat-approval.mjs';
import {bindOscApprovalObservation} from '../src/bind-osc-approval-observation.mjs';
import {bindOscNativeLedger} from '../src/bind-osc-native-ledger.mjs';

const hash=x=>'sha256:'+x.repeat(64);
const model='gpt-5.4-2026-03-05';
const when='2026-12-21T20:00:00.000Z';
const staged='OSC_EXACT_REASONING_REQUEST_CURRENT';
const approved='EXACT_OWNER_CAPPED_OSC_REASONING_PERMIT_CURRENT';
const noAuthority={execution_authorized:false,installation_authorized:false,new_source_access_authorized:false};
const effects='READ_ONLY_OPERATIONAL_ADVISORY';
const env={VERCEL_ENV:'preview',VERCEL_DEPLOYMENT_ID:'dpl_Rehearsal12345',REALITY_UNIVERSE_OSC_ADVISORY_READY:'true'};
const parse=c=>c?JSON.parse(c):null;
const equal=(a,b)=>oscDigest(a)===oscDigest(b);
function harness(t,{system=false,connected=false,conversation=false}={}){
 const dir=mkdtempSync(join(tmpdir(),'osc-signed-qual-')); const file=join(dir,'fixture.db');
 let queued=null,quote=null;const posted=new Map();
 let db=new DatabaseSync(file); let lose=false,loseProvider=false,calls=0,raw=null,drift=null;
 t.after(()=>{db.close();rmSync(dir,{recursive:true,force:true})});
 db.exec(`PRAGMA journal_mode=WAL;
  CREATE TABLE state (id INT PRIMARY KEY, signed TEXT, projection TEXT, revoked INT NOT NULL DEFAULT 0);
  CREATE TABLE draft (key TEXT PRIMARY KEY, card TEXT NOT NULL, b TEXT NOT NULL, permit TEXT);
  CREATE TABLE invocation (id TEXT PRIMARY KEY, key TEXT UNIQUE, permit TEXT UNIQUE, b TEXT, response TEXT);
  CREATE TABLE advisory (key TEXT PRIMARY KEY, b TEXT, body TEXT);`);
 const tx=f=>{db.exec('BEGIN IMMEDIATE');try{const a=f();db.exec('COMMIT');return a}catch(e){db.exec('ROLLBACK');throw e}};
 const pair=generateKeyPairSync('ed25519');
 const loc={eventId:randomUUID(),deliveryNonce:randomUUID()};
 const original={owner:randomUUID(),root:randomUUID(),worldline:randomUUID(),obligation:'work:'+('a'.repeat(32)),
  wake:loc.eventId,head:hash('a'),revision:2,authorityDoc:hash('b'),ledgerScope:hash('c'),observedAt:when};
 if(system)original.obligation='system:'+original.root;
 const scope={...original,...loc,deployment:env.VERCEL_DEPLOYMENT_ID,expiresAt:new Date(Date.now()+300000).toISOString(),
  channelId:randomUUID(),status:'CURRENT_SIGNED_OPERATIONAL_ADVISORY_SCOPE',current:true,scope_verified:true,
  effect:effects,subjectKind:system?'SYSTEM_SCOPE':'OPEN_OBLIGATION',obligationOpen:!system,read_only:true,verified_signed_delivery:true,...noAuthority};
 const projection={owner:scope.owner,root:scope.root,worldline:scope.worldline,obligation:scope.obligation,
  head:scope.head,revision:scope.revision,ledgerScope:scope.ledgerScope,canonical:true,
  intent:{invariantPurpose:system?'Maintain awareness of authorized operational conditions.':'Resolve the original continuity obligation.',
   unfinished:system?'No outstanding work or assigned objective.':'An external determination remains outstanding.',receipt:hash('d')},
  expectations:[],principles:[],priorDecisions:[],authorizedReadRefs:[],evidence:[
     {id:'unfamiliar-1',sourceRef:'telemetry:instrument-9',statement:'A new scheduling and environmental relationship was observed.',
      standing:'SELF_REPORTED',knownAt:when,recordedAt:when,readAuthorized:true,scopedTo:scope.ledgerScope,receipt:hash('e')}]};
 function ingest(p=projection,s=scope){
  const b={...s,projectionDigest:oscDigest(p)};
  const signature=sign(null,Buffer.from(JSON.stringify(b)),pair.privateKey).toString('base64url');
  db.prepare('INSERT OR REPLACE INTO state(id,signed,projection) VALUES(1,?,?)')
    .run(JSON.stringify({b,signature}),JSON.stringify(p));
 }
 ingest();
 function signed(q){
  const row=db.prepare('SELECT * FROM state WHERE id=1').get();
  const {b,signature}=parse(row.signed);
  if(row.revoked||!verify(null,Buffer.from(JSON.stringify(b)),pair.publicKey,Buffer.from(signature,'base64url'))||
     q.eventId!==b.eventId||q.deliveryNonce!==b.deliveryNonce||q.deployment!==b.deployment)return null;
  return {...b,deliveryReceipt:oscDigest(signature)};
 }
 const binding=x=>Object.fromEntries(['loc','scope','projectionDigest','deliveryReceipt'].map(k=>[k,x[k]]));
 function valid(x){
  const b=signed(x?.loc??{});
  return b&&equal(x.scope,oscIdentity(b))&&b.projectionDigest===x.projectionDigest&&b.deliveryReceipt===x.deliveryReceipt?b:null;
 }
 const readPermit=x=>{
  const r=db.prepare('SELECT * FROM draft WHERE key=?').get(x.key);
  if(!valid(x)||!r?.permit||r.b!==oscDigest(binding(x)))return null;
  const p=parse(r.permit);return p.requestDigest===x.requestDigest?p:null;
 };
 const native={
  readSignedWake:signed,
  readProjection:x=>valid(x)?parse(db.prepare('SELECT projection FROM state WHERE id=1').get().projection):null,
  readAdvisory:x=>valid(x)?parse(db.prepare('SELECT body FROM advisory WHERE key=? AND b=?').get(x.key,oscDigest(binding(x)))?.body):null,
  appendAdvisoryIfCurrent(x){
   const r=tx(()=>{
    if(!valid(x)||!db.prepare('SELECT 1 FROM invocation WHERE key=? AND response IS NOT NULL').get(x.key))return null;
    const out={key:x.key,head:x.scope.head,obligation:x.scope.obligation,projectionDigest:x.projectionDigest,
      input:x.input,output:x.output,advisory:x.advisory,durable:true,first:x.first,final:x.final,original_job_completed:false,independently_verified:false,execution_authorized:false};
    out.receipt=oscDigest(out);
    db.prepare('INSERT OR IGNORE INTO advisory VALUES (?,?,?)').run(x.key,oscDigest(binding(x)),JSON.stringify(out));return out;
   });if(lose){const revoke=lose==='revoke';lose=false;if(revoke)db.exec('UPDATE state SET revoked=1');throw Error('simulated process interruption after advisory commit')}return r;
  },
  stageReasoningRequestIfCurrent(x){return tx(()=>{
    if(!valid(x))return null;
    const card={...x,...noAuthority,owner:x.scope.owner,head:x.scope.head,authorityDoc:x.scope.authorityDoc,
     requestId:randomUUID(),maximumCalls:1,ownerPolicyMaxCents:100,status:staged,
     expiresAt:scope.expiresAt,fingerprint:oscDigest(x)};
    db.prepare('INSERT OR IGNORE INTO draft VALUES(?,?,?,NULL)').run(x.key,JSON.stringify(card),oscDigest(binding(x)));
    return {...parse(db.prepare('SELECT card FROM draft WHERE key=?').get(x.key).card),
      status:'OSC_EXACT_REQUEST_STAGED_NOT_APPROVED'};
  })},
  readPermit,
  reserveIfCurrent(x){return tx(()=>{
   const permit=readPermit(x);
   if(!permit||x.permitReceipt!==permit.permitReceipt||permit.expiresAt<=Date.now()||x.requestBytes>14000||x.maxOutputTokens>1200)return null;
   const match=db.prepare('SELECT * FROM invocation WHERE key=? OR permit=?').get(x.key,x.permitReceipt);
   const out={key:x.key,requestDigest:x.requestDigest,permitReceipt:x.permitReceipt,binding:binding(x)};
   if(match)return match.response?{...out,status:'OSC_NATIVE_RESPONSE_RECOVERED',response:parse(match.response)}:null;
   out.invocationId=randomUUID();
   db.prepare('INSERT INTO invocation VALUES(?,?,?,?,NULL)').run(out.invocationId,x.key,x.permitReceipt,JSON.stringify(x));
   return {...out,status:'EXACT_NATIVE_METER_INVOKE_ONCE'};
  })},
  recordResponseIfCurrent(x){
   const ready=tx(()=>{
    if(!readPermit(x))return null;
    const r=db.prepare('UPDATE invocation SET response=? WHERE id=? AND key=? AND permit=? AND response IS NULL')
     .run(JSON.stringify(x.response),x.invocationId,x.key,x.permitReceipt);
    return r.changes===1?{status:'OSC_NATIVE_RESPONSE_RECORDED',invocationId:x.invocationId}:null;
   });if(loseProvider){loseProvider=false;throw Error('simulated interruption after provider result commit')}return ready;
  }
 };
 const response={attention:[],gaps:[{condition:'An unfamiliar cross-domain relationship may warrant inquiry.',
   possible_explanations:['A weather-dependent transfer constraint'],disconfirming_check:'Compare authorized dispatch records.',
   evidence:['unfamiliar-1']}],temporal_relations:[],possible_futures:[],questions:[],
  next_judgment:{disposition:'WAIT',reasons:'The external witness is not yet due.',conditions_to_revisit:[],
    evidence:['unfamiliar-1']},owner_request:null,learning_candidates:[]};
 const gateway=createRealityGovernedOpenAIGateway({model,apiKey:'synthetic-never-egress',
  readCurrentOscInvocation:async a=>{
   const row=db.prepare('SELECT * FROM invocation WHERE id=? AND key=? AND permit=? AND response IS NULL')
    .get(a.invocationId,a.key,a.permitReceipt);
   const x=parse(row?.b);
   return x&&readPermit(x)&&x.requestDigest===a.requestDigest?
    {status:'OSC_NATIVE_INVOCATION_CURRENT',invocationId:a.invocationId,key:a.key,permitReceipt:a.permitReceipt,
     requestDigest:a.requestDigest,model,provider:'OPENAI',approval_surface:'REALITY_CHAT',read_only:true,...noAuthority}:null;
  },
  fetchImpl:async(url,options)=>{
   assert.equal(url,'https://api.openai.com/v1/responses');calls++;raw=JSON.parse(options.body);
   if(drift)await drift();
   return {ok:true,json:async()=>({id:'resp_osc_rehearsal',model,status:'completed',
    output:[{type:'message',content:[{type:'output_text',text:JSON.stringify(response)}]}]})};
  }});
 const publishPendingApproval=connected?async p=>{
  if(!posted.has(p.requestId))posted.set(p.requestId,{...p,...noAuthority,
   status:'OSC_EXACT_CHAT_APPROVAL_POSTED_OR_RECOVERED',receipt:oscDigest(p)});
  return posted.get(p.requestId);
 }:undefined;
 const run=(l=loc)=>bindOscSignedWorker({native,openAIGateway:gateway,env:{...env,...(conversation?{REALITY_UNIVERSE_OSC_CHAT_CONVERSATION_READY:'true'}:{})},model,publishPendingApproval})(l);
 const observation=connected?bindOscApprovalObservation({queue:{send:async (topic,p)=>{
  queued={topic,p};return {messageId:'fixture-existing-trigger'};}},
  owner:scope.owner,deployment:env.VERCEL_DEPLOYMENT_ID,runWorker:run,readExactOutcome:async p=>{
   const entry=db.prepare('SELECT * FROM draft').all().find(r=>parse(r.card).requestId===p.requestId);
   const card=parse(entry?.card);const permit=parse(entry?.permit);
   if(!card||!valid(card)||card.fingerprint!==p.fingerprint||card.requestDigest!==p.requestDigest)return null;
   if(!permit||!quote)return {status:'OSC_APPROVAL_OR_QUOTE_PENDING'};
   if(permit.capCents!==p.capCents||quote!==permit.permitReceipt)return null;
   return {...p,...loc,...noAuthority,effect:effects,approvalSurface:'REALITY_CHAT',expiresAt:card.expiresAt,
    permitReceipt:permit.permitReceipt,quoteReceipt:hash('9'),status:'OSC_EXACT_APPROVAL_AND_QUOTE_CURRENT'};
  }
 }):null;
 const chat=bindOscRealityChatApproval({armApprovalObservation:observation?.arm,readExactPending:async ({owner,channelId,requestId})=>{
  const r=db.prepare('SELECT * FROM draft').all().map(x=>parse(x.card)).find(c=>c.requestId===requestId&&c.owner===owner&&c.channelId===channelId);
  return r&&valid(r)?r:null;
 },approveWithExistingIssuer:async x=>tx(()=>{
  const rows=db.prepare('SELECT * FROM draft').all();
  const r=rows.find(y=>{const c=parse(y.card);return c.requestId===x.requestId&&c.owner===x.owner&&c.channelId===x.channelId&&c.fingerprint===x.fingerprint});
  const c=parse(r?.card);if(!c||!valid(c)||r.permit)return null;
  const permit={...c.scope,...noAuthority,status:approved,read_only:true,approved:true,approval_surface:'REALITY_CHAT',
   deployment:env.VERCEL_DEPLOYMENT_ID,channelId:c.channelId,key:c.key,model,provider:'OPENAI',
   projectionDigest:c.projectionDigest,deliveryReceipt:c.deliveryReceipt,requestDigest:c.requestDigest,
   permitReceipt:hash('f'),capCents:x.capCents,expiresAt:Date.now()+60000};
  db.prepare('UPDATE draft SET permit=? WHERE key=?').run(JSON.stringify(permit),c.key);
  return {...c,...x,...noAuthority,status:'OSC_OWNER_REASONING_APPROVED',approval_surface:'REALITY_CHAT',receipt:permit.permitReceipt};
 })});
 const currentCard=()=>parse(db.prepare('SELECT card FROM draft').get()?.card);
 const session={authenticated:true,sameOrigin:true,explicitOwnerAction:true,userId:scope.owner,channelId:scope.channelId};
 return {loc,projection,scope,response,session,chat,currentCard,
  run,ingest,get posted(){return posted.size},
  commitQuote(){quote=parse(db.prepare('SELECT permit FROM draft').get()?.permit)?.permitReceipt},
  deliver(){return observation.deliverAuthenticated(queued.p,{topicName:queued.topic})},
  approve:()=>{const r=currentCard();return chat({ownerSession:session,requestId:r.requestId,action:'approve',fingerprint:r.fingerprint,capCents:10})},
  reopen(){db.close();db=new DatabaseSync(file)},interrupt(){lose=true},interruptAndRevoke(){lose="revoke"},interruptProvider(){loseProvider=true},
  revoke(){db.exec('UPDATE state SET revoked=1')},duringProvider(f){drift=f},
  forge(){db.exec("UPDATE state SET signed=json_set(signed,'$.b.effect','FULL_ACCESS')")},
  alterProjection(){db.exec("UPDATE state SET projection=json_set(projection,'$.intent.unfinished','different')")},
  get calls(){return calls},get raw(){return raw},get count(){return db.prepare('SELECT count(*) n FROM advisory').get().n}};
}
test('verified local wake stages the exact Chat basis and cannot use a provider without owner approval',async t=>{
 const h=harness(t);
 assert.equal((await h.run()).status,'OSC_OPENAI_REASONING_APPROVAL_REQUIRED');
 assert.equal(h.calls,0);
 const r=h.currentCard();
 const card=await h.chat({ownerSession:h.session,requestId:r.requestId});
 assert.equal(card.selectedCapCents,null);assert.equal(card.approved,false);
 assert.equal(await h.chat({ownerSession:{...h.session,userId:randomUUID()},requestId:r.requestId}),null);
 assert.equal(await h.chat({ownerSession:h.session,requestId:r.requestId,action:'approve',fingerprint:hash('1'),capCents:1}),null);
 assert.equal((await h.approve()).approved,true);
 assert.equal((await h.run()).status,'OSC_ADVISORY_RECORDED');assert.equal(h.count,1);assert.equal(h.calls,1);
});
test('replayed signed delivery after process restart returns original advisory without another provider call',async t=>{
 const h=harness(t);await h.run();await h.approve();h.interrupt();
 assert.equal((await h.run()).status,'OSC_ADVISORY_RECORDED');
 h.reopen();assert.equal((await h.run()).status,'OSC_ADVISORY_RECOVERED_NO_REPLAY');
 assert.equal(h.count,1);assert.equal(h.calls,1);
});
test('provider result saved before interruption is recovered before advisory write',async t=>{
 const h=harness(t);await h.run();await h.approve();h.interruptProvider();
 assert.equal((await h.run()).status,'OSC_ADVISORY_HELD_NO_NEW_AUTHORITY');
 h.reopen();assert.equal((await h.run()).status,'OSC_ADVISORY_RECORDED');assert.equal(h.calls,1);
});
test('concurrent duplicate wakes cannot dispatch a second provider call or duplicate the advisory',async t=>{
 const h=harness(t);await h.run();await h.approve();
 await Promise.all([h.run(),h.run(),h.run()]);assert.equal(h.calls,1);assert.equal(h.count,1);
});
test('lost outbound result with subsequent revocation is held; no replay after process restart',async t=>{
 const h=harness(t);await h.run();await h.approve();h.duringProvider(()=>h.revoke());
 assert.equal((await h.run()).status,'OSC_ADVISORY_HELD_NO_NEW_AUTHORITY');
 h.reopen();assert.equal((await h.run()).status,'OSC_CURRENT_READ_SCOPE_REQUIRED');
 assert.equal(h.calls,1);assert.equal(h.count,0);
});
test('wrong nonce, edited signed scope and caller-supplied authority are rejected',async t=>{
 const h=harness(t);
 assert.equal((await h.run({...h.loc,authority:'anything'})).status,'OSC_EXACT_DELIVERY_LOCATOR_REQUIRED');
 assert.equal((await h.run({...h.loc,deliveryNonce:randomUUID()})).status,'OSC_CURRENT_READ_SCOPE_REQUIRED');
 h.forge();assert.equal((await h.run()).status,'OSC_CURRENT_READ_SCOPE_REQUIRED');assert.equal(h.calls,0);
});
test('materialized projection bytes cannot cross First Cleaner on a signed snapshot mismatch',async t=>{
 const h=harness(t);h.alterProjection();
 assert.equal((await h.run()).status,'OSC_CONTINUITY_UNVERIFIED');assert.equal(h.calls,0);
});
test('unfamiliar case can propose a novel relationship without a preselected dimension or finding',async t=>{
 const h=harness(t);await h.run();await h.approve();
 const a=await h.run();assert.equal(a.status,'OSC_ADVISORY_RECORDED');
 assert.match(a.advisory.gaps[0].possible_explanations[0],/weather-dependent/);
 assert.match(h.raw.input[0].content,/examples, not a list/);
 assert.doesNotMatch(JSON.stringify(h.raw),/#503/);
 assert.equal(h.raw.store,false);assert.equal(h.raw.tool_choice,'none');
 assert.equal(a.independently_verified,false);assert.equal(a.learning_promoted,false);
});
test('exact native RPC bridge sends only the private Ledger route and flattens reserved scope for gateway recheck',async()=>{
 const n=bindOscNativeLedger({callPrivateLedger:async(name,args)=>({name,...args})});
 const out=await n.readCurrentInvocation({invocationId:'slot',binding:{loc:'event',scope:'scope'}});
 assert.equal(out.name,'reality_osc_exact_advisory_ledger_v1');
 assert.equal(out.p_phase,'check_invocation');assert.equal(out.p.scope,'scope');
});

test('standing system awareness has no job or shift and can surface an opportunity',async t=>{
 const h=harness(t,{system:true});
 h.response.next_judgment={disposition:'CONTINUE_INQUIRY',reasons:'A condition may create an opportunity.',conditions_to_revisit:[],evidence:['unfamiliar-1']};
 assert.equal(h.scope.obligationOpen,false);
 assert.equal((await h.run()).status,'OSC_OPENAI_REASONING_APPROVAL_REQUIRED');
 assert.equal(h.calls,0);await h.approve();
 const x=await h.run();assert.equal(x.status,'OSC_ADVISORY_RECORDED');
 const payload=JSON.parse(h.raw.input[1].content);
 assert.equal(payload.intent.unfinished,'No outstanding work or assigned objective.');
 assert.equal(Object.hasOwn(payload,'shift_id'),false);
 assert.equal(x.original_job_completed,false);assert.equal(x.execution_authorized,false);
});

test('standing observation reaches the inline-card publisher and the same Trigger resumes the original worker',async t=>{
 const h=harness(t,{system:true,connected:true});
 assert.equal((await h.run()).status,'OSC_OPENAI_REASONING_APPROVAL_REQUIRED');
 assert.equal((await h.run()).status,'OSC_OPENAI_REASONING_APPROVAL_REQUIRED');
 assert.equal(h.posted,1);
 assert.equal(h.calls,0);
 assert.equal((await h.approve()).approved,true);
 await assert.rejects(h.deliver(),/OSC_APPROVAL_OR_QUOTE_NOT_COMMITTED/);
 h.commitQuote();
 assert.equal((await h.deliver()).status,'OSC_ADVISORY_RECORDED');
 h.reopen();
 assert.equal((await h.deliver()).status,'OSC_ADVISORY_RECOVERED_NO_REPLAY');
 assert.equal(h.count,1);
 assert.equal(h.calls,1);
});

test('Reality can initiate a sourced conversation or keep quiet; no scripted fallback',async t=>{
 const h=harness(t,{system:true,conversation:true});
 const m={message:'The transfer seems to hinge on how routes are assigned. I would check whether the same pattern persists.',
  why_contact_now:'The observed relationship could affect the next transfer.',evidence:['unfamiliar-1']};
 h.response.owner_conversation=m;
 assert.equal((await h.run()).status,'OSC_OPENAI_REASONING_APPROVAL_REQUIRED');
 await h.approve();
 const a=await h.run();assert.equal(a.status,'OSC_ADVISORY_RECORDED');
 assert.deepEqual(a.advisory.owner_conversation,m);
 assert.match(h.raw.input[0].content,/if and only if/i);
 assert.equal(h.calls,1);
 h.reopen();assert.deepEqual((await h.run()).advisory.owner_conversation,m);assert.equal(h.calls,1);
 const quiet=harness(t,{system:true,conversation:true});quiet.response.owner_conversation=null;
 await quiet.run();await quiet.approve();assert.equal((await quiet.run()).advisory.owner_conversation,null);
 const outOfScope=harness(t,{system:true,conversation:true});outOfScope.response.owner_conversation={...m,evidence:['not-present']};
 await outOfScope.run();await outOfScope.approve();
 assert.equal((await outOfScope.run()).status,'OSC_SEMANTIC_ADVISORY_UNAVAILABLE_OR_UNSUPPORTED');assert.equal(outOfScope.count,0);
});

test('lost advisory write response followed by revocation cannot attest or replay the record',async t=>{
 const h=harness(t);await h.run();await h.approve();h.interruptAndRevoke();
 assert.equal((await h.run()).status,'OSC_ADVISORY_RETURN_UNCONFIRMED');
 h.reopen();assert.equal((await h.run()).status,'OSC_CURRENT_READ_SCOPE_REQUIRED');
 assert.equal(h.calls,1);assert.equal(h.count,1);
});
