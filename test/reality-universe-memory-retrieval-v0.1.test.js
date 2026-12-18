import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createBitemporalLedgerEntry, createLedgerCorrection,
} from '../src/reality-universe-bitemporal-ledger-v0.1.js';
import {
  retrieveUniverseMemory,
} from '../src/reality-universe-memory-retrieval-v0.1.js';

const root='cr:test-root';
const worldline='wl:test';

function entry(id, effective, assertion, payload, extra={}) {
  return createBitemporalLedgerEntry({
    entryId:id,
    eventKind:extra.eventKind || 'OBSERVATION',
    effectiveTime:effective,
    assertionTime:assertion,
    continuityRootId:root,
    worldlineId:worldline,
    payload,
    evidenceReferences:extra.evidenceReferences || [],
    sourceRef:extra.sourceRef || null,
    metadata:extra.metadata || {},
  });
}

test('retrieves durable memory without rewriting or promoting it', () => {
  const entries=[
    entry('e1','2026-10-01T10:00:00Z','2026-10-01T10:00:01Z',{message:'deploy started'},{sourceRef:'github:abc'}),
    entry('e2','2026-10-01T11:00:00Z','2026-10-01T11:00:01Z',{message:'deploy verified'},{sourceRef:'vercel:def'}),
  ];
  const result=retrieveUniverseMemory(entries,{continuityRootId:root,worldlineId:worldline,terms:['deploy']});
  assert.equal(result.matched_count,2);
  assert.equal(result.returned_count,2);
  assert.equal(result.entries[0].entry_id,'e2');
  assert.equal(result.entries[0].memory_retrieved,true);
  assert.equal(result.entries[0].ledger_entry_hash,entries[1].ledger_entry_hash);
});

test('assertion cutoff preserves what Reality could have known', () => {
  const entries=[
    entry('e1','2026-10-01T10:00:00Z','2026-10-01T12:00:00Z',{message:'late assertion'}),
    entry('e2','2026-10-01T09:00:00Z','2026-10-01T09:00:00Z',{message:'known earlier'}),
  ];
  const result=retrieveUniverseMemory(entries,{assertionTime:'2026-10-01T10:00:00Z'});
  assert.deepEqual(result.entries.map((x)=>x.entry_id),['e2']);
});

test('worldline and source filters remain exact', () => {
  const entries=[
    entry('e1','2026-10-01T10:00:00Z','2026-10-01T10:00:00Z',{x:1},{sourceRef:'github:a'}),
    entry('e2','2026-10-01T11:00:00Z','2026-10-01T11:00:00Z',{x:2},{sourceRef:'github:b'}),
  ];
  const result=retrieveUniverseMemory(entries,{worldlineId:worldline,sourceRefs:['github:b']});
  assert.deepEqual(result.entries.map((x)=>x.entry_id),['e2']);
});

test('retrieval preserves contradictions instead of selecting truth', () => {
  const entries=[
    entry('e1','2026-10-01T10:00:00Z','2026-10-01T10:00:01Z',{claim:'deployment ready'},{eventKind:'OBSERVATION'}),
    entry('e2','2026-10-01T10:00:01Z','2026-10-01T10:00:02Z',{claim:'deployment not ready'},{eventKind:'CONTRADICTION'}),
  ];
  const result=retrieveUniverseMemory(entries,{});
  assert.equal(result.returned_count,2);
  assert.deepEqual(result.entries.map((x)=>x.event_kind).sort(),['CONTRADICTION','OBSERVATION']);
});

test('current decision excludes an explicitly corrected claim and its dependents, without rewriting history',()=>{
  const old=entry('old','2026-10-01T09:00:00Z','2026-10-01T09:01:00Z',{message:'deploy ready'});
  const dependent=createBitemporalLedgerEntry({entryId:'dependent',eventKind:'OBSERVATION',payload:{message:'deploy downstream'},
    effectiveTime:'2026-10-01T09:03:00Z',assertionTime:'2026-10-01T09:03:00Z',continuityRootId:root,worldlineId:worldline,
    parentEntryId:old.entry_id,priorLedgerHash:old.ledger_entry_hash});
  const current=entry('current','2026-10-01T09:00:00Z','2026-10-01T09:01:00Z',{message:'deploy independent evidence'});
  const correction=createLedgerCorrection({correctionEntryId:'correction',originalEntry:old,correctionPayload:{message:'re-evaluate'},
    effectiveTime:'2026-10-01T09:00:00Z',assertionTime:'2026-10-01T10:00:00Z',evidenceReferences:['observation:actual']});
  const rows=[old,dependent,current,correction];
  const options={continuityRootId:root,worldlineId:worldline,terms:['deploy'],
    effectiveAt:'2026-10-01T11:00:00Z',assertionTime:'2026-10-01T11:00:00Z'};
  const before=structuredClone(rows);
  const history=retrieveUniverseMemory(rows,options);
  const decision=retrieveUniverseMemory(rows,{...options,view:'CURRENT_DECISION'});
  assert.equal(history.returned_count,3);
  assert.deepEqual(decision.entries.map(x=>x.entry_id),['current']);
  assert.deepEqual(decision.reconsider_entry_ids,['dependent','old']);
  assert.equal(decision.correction_lineage[0].correction_ledger_hash,correction.ledger_entry_hash);
  assert.equal(decision.execution_authorized,false);
  assert.deepEqual(rows,before);
  assert.equal(retrieveUniverseMemory(rows,{...options,view:'CURRENT_DECISION',
    assertionTime:'2026-10-01T09:59:00Z'}).returned_count,3);
  const tampered={...correction,evidence_references:['unbound']};
  assert.equal(retrieveUniverseMemory([old,dependent,current,tampered],{...options,view:'CURRENT_DECISION'}).returned_count,3);
});

const scopedAt=(at,asKnownAt=at)=>({
  continuityRootId:root,worldlineId:worldline,view:'CURRENT_DECISION',
  assertionTime:`2026-10-01T${asKnownAt}Z`,effectiveAt:`2026-10-01T${at}Z`,
});
const at=(time)=>`2026-10-01T${time}Z`;
const pointer=e=>({entry_id:e.entry_id,ledger_entry_hash:e.ledger_entry_hash});
const verdict=(original,id,effect,effective,known)=>createLedgerCorrection({
  correctionEntryId:id,originalEntry:original,correctionPayload:{observation:'separate scoped readback'},
  effectiveTime:at(effective),assertionTime:at(known),
  evidenceReferences:[`readback:${id}`],metadata:{decision_effect:effect}
});

test('a source correction reconsiders only conclusions whose required support no longer stands',()=>{
  const a=entry('feed-a',at('08:00:00'),at('08:00:01'),{reading:'one'});
  const b=entry('feed-b',at('08:01:00'),at('08:01:01'),{reading:'independent'});
  const claim=(id,groups)=>entry(id,at('08:02:00'),at('08:02:02'),{statement:id},{
    metadata:{decision_support:groups}
  });
  const supported=claim('still-supported',[[pointer(a)],[pointer(b)]]);
  const bothRequired=claim('joint-support-required',[[pointer(a),pointer(b)]]);
  const affected=claim('only-a',[[pointer(a)]]);
  const descendant=entry('dependent',at('08:03:00'),at('08:03:01'),{statement:'dependent'},{
    metadata:{decision_support:[[pointer(affected)]]}
  });
  const incorrectDigest=claim('mismatched-alternative',[[pointer(a)],[{
    entry_id:b.entry_id,ledger_entry_hash:'not-the-attestation'
  }]]);
  const correction=verdict(a,'correction','RETROACTIVE_CORRECTION','08:00:00','08:04:00');
  const data=[descendant,b,incorrectDigest,correction,affected,supported,bothRequired,a];
  const earlier=retrieveUniverseMemory(data,scopedAt('08:05:00','08:03:30'));
  const now=retrieveUniverseMemory(data,scopedAt('08:05:00'));
  assert.deepEqual(now.entries.map(x=>x.entry_id),['still-supported','feed-b']);
  assert.ok(earlier.entries.some(x=>x.entry_id===affected.entry_id));
  assert.deepEqual(now.reconsider_entry_ids,[
    'dependent','feed-a','joint-support-required','mismatched-alternative','only-a'
  ]);
  assert.ok(now.decision_reassessment.some(x=>x.entry_id==='only-a'&&x.reason==='SUPPORT_REASSESSMENT_REQUIRED'));
  assert.equal(now.entries[0].ledger_entry_hash,supported.ledger_entry_hash);
  assert.equal(now.correction_lineage[0].replacement_independently_verified,false);
  assert.equal(now.execution_authorized,false);
});

test('supersession preserves past validity; an unresolved contradiction remains contested',()=>{
  const original=entry('old-window',at('08:00:00'),at('08:01:00'),{limit:3});
  const update=verdict(original,'new-window','SUPERSEDED_FROM_EFFECTIVE_TIME','09:00:00','09:05:00');
  const challenger=entry('arrival-report',at('08:00:00'),at('08:02:00'),{reported:true});
  const disputed=verdict(challenger,'contradictory-read','CONTESTED','08:00:00','09:06:00');
  const rows=[original,update,challenger,disputed];
  const query=(when,known)=>retrieveUniverseMemory(rows,scopedAt(when,known));
  assert.ok(query('08:30:00','09:10:00').entries.some(x=>x.entry_id==='old-window'));
  assert.ok(query('09:04:00','09:04:00').entries.some(x=>x.entry_id==='old-window'));
  const view=query('09:10:00','09:10:00');
  assert.ok(!view.entries.some(x=>x.entry_id==='old-window'||x.entry_id==='arrival-report'));
  assert.deepEqual(Object.fromEntries(view.decision_reassessment.map(r=>[r.entry_id,r.reason])),{
    'arrival-report':'CONTESTED','old-window':'SUPERSEDED_FROM_EFFECTIVE_TIME'
  });
  assert.deepEqual(view.correction_lineage.find(x=>x.decision_effect==='CONTESTED').evidence_refs,['readback:contradictory-read']);
  assert.equal(view.correction_lineage.find(x=>x.decision_effect==='CONTESTED').replacement_independently_verified,false);
  assert.equal(retrieveUniverseMemory(rows).returned_count,4);
});
