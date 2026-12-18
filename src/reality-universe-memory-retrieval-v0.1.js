import crypto from 'node:crypto';
import {hasIntactBitemporalLedgerEntry} from './reality-universe-bitemporal-ledger-v0.1.js';

export const UNIVERSE_MEMORY_RETRIEVAL_VERSION = '0.1.0';

function text(value) {
  return typeof value === 'string' ? value.trim() : '';
}

function list(value) {
  return Array.isArray(value) ? value.filter(Boolean) : [];
}

function stable(value) {
  if (value === null || typeof value !== 'object') return value;
  if (Array.isArray(value)) return value.map(stable);
  return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]));
}

function digest(value) {
  return crypto.createHash('sha256').update(JSON.stringify(stable(value))).digest('hex');
}

function timestamp(value, code) {
  const valueText = text(value);
  if (!valueText || !Number.isFinite(Date.parse(valueText))) throw new Error(code);
  return Date.parse(valueText);
}

/**
 * Retrieval is a memory interface, not a second memory store.
 *
 * The caller supplies durable Universe/bitemporal records. This module only
 * selects and orders evidence for cognition. It never promotes epistemic
 * status, rewrites history, or decides truth.
 */
export const UNIVERSE_MEMORY_RETRIEVAL_INVARIANTS = Object.freeze({
  durableStorageOwnedByCaller: true,
  retrievalDoesNotRewriteHistory: true,
  retrievalDoesNotPromoteEpistemics: true,
  provenancePreserved: true,
  contradictionsPreserved: true,
  deterministicOrdering: true,
});

// Work only in the exact root/worldline and at an explicit time. A durable
// correction can require reassessment; it never grants verified standing to
// its replacement. Corrections are inspected before query term/source filters.
function currentDecisionEntries(entries,root,line,assertionCutoff,effectiveCutoff) {
  const byId = new Map(), ambiguous = new Set();
  for (const entry of entries) {
    if (entry?.continuity_root_id !== root || entry.worldline_id !== line ||
      !hasIntactBitemporalLedgerEntry(entry) ||
      Date.parse(entry.assertion_time) > assertionCutoff || Date.parse(entry.effective_time) > effectiveCutoff) continue;
    const old = byId.get(entry.entry_id);
    if (old && old.ledger_entry_hash !== entry.ledger_entry_hash) ambiguous.add(entry.entry_id);
    else byId.set(entry.entry_id,entry);
  }
  const affected = new Map([...ambiguous].map(id=>[id,'AMBIGUOUS_ENTRY_ID']));
  const corrections = [];
  const validParent = (entry,parent) => parent && parent.entry_id !== entry.entry_id &&
    entry.prior_ledger_hash === parent.ledger_entry_hash &&
    (Date.parse(entry.assertion_time) > Date.parse(parent.assertion_time) ||
      // An exact correction link supplies the order within the same clock
      // tick. This does not infer order for unrelated claims or support edges.
      (entry.event_kind==='EPISTEMIC_CORRECTION'&&parent.event_kind!=='EPISTEMIC_CORRECTION'&&
        Date.parse(entry.assertion_time)===Date.parse(parent.assertion_time)));
  for (const entry of byId.values()) {
    const parent = byId.get(entry.parent_entry_id);
    const effect = entry.metadata?.decision_effect ?? 'RETROACTIVE_CORRECTION';
    if (entry.event_kind !== 'EPISTEMIC_CORRECTION' || ambiguous.has(entry.entry_id) ||
      !['RETROACTIVE_CORRECTION','SUPERSEDED_FROM_EFFECTIVE_TIME','CONTESTED'].includes(effect) ||
      !Array.isArray(entry.evidence_references) || !entry.evidence_references.some(r=>text(r)) ||
      !validParent(entry,parent) || ambiguous.has(parent.entry_id) ||
      entry.correction_of_entry_id !== parent.entry_id ||
      (entry.supersedes_entry_id && entry.supersedes_entry_id !== parent.entry_id)) continue;
    // An inconclusive contradiction neither verifies the challenger nor undoes
    // an already established correction. Historical reads are never rewritten.
    const priorEffect = affected.get(parent.entry_id);
    if (!priorEffect || priorEffect === 'CONTESTED' || effect === 'RETROACTIVE_CORRECTION')
      affected.set(parent.entry_id,effect);
    corrections.push({correction_entry_id:entry.entry_id, prior_entry_id:parent.entry_id,
      correction_ledger_hash:entry.ledger_entry_hash, decision_effect:effect,
      effective_from:entry.effective_time, known_at:entry.assertion_time,
      evidence_refs:Object.freeze(entry.evidence_references.filter(r=>typeof r==='string'&&r).slice(0,12)),
      replacement_independently_verified:false});
  }
  // Only explicit, complete support alternatives can preserve standing after
  // a source is lost. A hash link protects provenance, not truth; availability
  // of an alternative never upgrades the claim's original epistemic status.
  // Each group is sufficient on its own only if declared by the scoped source.
  // Multiple observations by themselves do not establish independence.
  const usable = new Set();
  const ordered = [...byId.values()].sort((a,b)=>Date.parse(a.assertion_time)-Date.parse(b.assertion_time)
    || a.entry_id.localeCompare(b.entry_id));
  for (const entry of ordered) {
    if (entry.event_kind==='EPISTEMIC_CORRECTION'||affected.has(entry.entry_id)) continue;
    const support = entry.metadata?.decision_support;
    if (support !== undefined) {
      const goodRef = ref => {
        const evidence = byId.get(ref?.entry_id);
        return evidence && evidence.ledger_entry_hash === ref?.ledger_entry_hash &&
          Date.parse(evidence.assertion_time) < Date.parse(entry.assertion_time) &&
          usable.has(evidence.entry_id);
      };
      if (!Array.isArray(support)||!support.length||support.length>12||
        !support.some(group=>Array.isArray(group)&&group.length>0&&group.length<=12&&
          new Set(group.map(ref=>ref?.entry_id)).size===group.length&&group.every(goodRef)))
        affected.set(entry.entry_id,'SUPPORT_REASSESSMENT_REQUIRED');
    } else {
      // Preserve the legacy parent-linked dependency contract. Explicit
      // support can separate chronology from what a claim actually relies on.
      const parent = byId.get(entry.parent_entry_id);
      if (validParent(entry,parent)&&affected.has(parent.entry_id))
        affected.set(entry.entry_id,'SUPPORT_REASSESSMENT_REQUIRED');
    }
    if (!affected.has(entry.entry_id)) usable.add(entry.entry_id);
  }
  const reconsider = [...affected].filter(([id])=>byId.get(id)?.event_kind!=='EPISTEMIC_CORRECTION')
    .sort(([a],[b])=>a.localeCompare(b));
  return {
    entries:[...byId.values()].filter(e=>usable.has(e.entry_id)),
    reconsider_entry_ids:reconsider.map(([id])=>id),
    decision_reassessment:reconsider.map(([entry_id,reason])=>Object.freeze({entry_id,reason,execution_authorized:false})),
    correction_lineage:corrections.sort((x,y)=>x.correction_entry_id.localeCompare(y.correction_entry_id)),
  };
}

export function retrieveUniverseMemory(entries = [], {
  continuityRootId = null,
  worldlineId = null,
  from = null,
  to = null,
  assertionTime = null,
  eventKinds = [],
  sourceRefs = [],
  epistemicKinds = [],
  terms = [],
  limit = 100,
  view = 'HISTORY',
  effectiveAt = null,
} = {}) {
  if (!Array.isArray(entries)) throw new Error('MEMORY_ENTRIES_REQUIRED');

  const normalizedLimit = Number.isInteger(limit) && limit > 0 ? Math.min(limit, 1000) : 100;
  const fromMs = from ? timestamp(from, 'MEMORY_FROM_INVALID') : -Infinity;
  const toMs = to ? timestamp(to, 'MEMORY_TO_INVALID') : Infinity;
  const assertionCutoff = assertionTime
    ? timestamp(assertionTime, 'MEMORY_ASSERTION_TIME_INVALID')
    : Infinity;

  if (!['HISTORY','CURRENT_DECISION'].includes(view)) throw new Error('MEMORY_VIEW_INVALID');
  if (view === 'CURRENT_DECISION' && (!continuityRootId || !worldlineId || !assertionTime || !effectiveAt))
    throw new Error('CURRENT_DECISION_REQUIRES_EXACT_SCOPE_AND_TIMES');
  const current = view === 'CURRENT_DECISION'
    ? currentDecisionEntries(entries,continuityRootId,worldlineId,assertionCutoff,timestamp(effectiveAt,'MEMORY_EFFECTIVE_AT_INVALID'))
    : null;
  const normalizedTerms = list(terms).map((term) => text(term).toLowerCase()).filter(Boolean);
  const normalizedKinds = new Set(list(eventKinds).map(String));
  const normalizedSources = new Set(list(sourceRefs).map(String));
  const normalizedEpistemics = new Set(list(epistemicKinds).map(String));

  const matches = (current?.entries ?? entries).filter((entry) => {
    if (!entry || typeof entry !== 'object') return false;
    if (continuityRootId && entry.continuity_root_id !== continuityRootId) return false;
    if (worldlineId && entry.worldline_id !== worldlineId) return false;
    if (normalizedKinds.size && !normalizedKinds.has(entry.event_kind)) return false;
    if (normalizedEpistemics.size && !normalizedEpistemics.has(entry.epistemic_kind)) return false;
    if (normalizedSources.size) {
      const refs = [
        entry.source_ref,
        ...(Array.isArray(entry.evidence_references) ? entry.evidence_references : []),
      ].filter(Boolean).map(String);
      if (!refs.some((ref) => normalizedSources.has(ref))) return false;
    }

    const effectiveMs = Date.parse(entry.effective_time || '');
    if (!Number.isFinite(effectiveMs) || effectiveMs < fromMs || effectiveMs > toMs) return false;

    const assertedMs = Date.parse(entry.assertion_time || '');
    if (!Number.isFinite(assertedMs) || assertedMs > assertionCutoff) return false;

    if (normalizedTerms.length) {
      const haystack = JSON.stringify({
        event_kind: entry.event_kind,
        source_ref: entry.source_ref,
        payload: entry.payload,
        metadata: entry.metadata,
      }).toLowerCase();
      if (!normalizedTerms.every((term) => haystack.includes(term))) return false;
    }

    return true;
  });

  matches.sort((a, b) => {
    const assertionDelta = Date.parse(b.assertion_time) - Date.parse(a.assertion_time);
    if (assertionDelta !== 0) return assertionDelta;
    const effectiveDelta = Date.parse(b.effective_time) - Date.parse(a.effective_time);
    if (effectiveDelta !== 0) return effectiveDelta;
    return String(a.ledger_entry_hash || a.entry_id || '').localeCompare(
      String(b.ledger_entry_hash || b.entry_id || ''),
    );
  });

  const selected = matches.slice(0, normalizedLimit);

  return Object.freeze({
    retrieval_version: UNIVERSE_MEMORY_RETRIEVAL_VERSION,
    query_id: `memory_query:${digest({
      continuityRootId, worldlineId, from, to, assertionTime,
      eventKinds, sourceRefs, epistemicKinds, terms, limit: normalizedLimit,
      ...(current?{view,effectiveAt}:{}),
    })}`,
    ...(current?{view, execution_authorized:false,
      reconsider_entry_ids:Object.freeze(current.reconsider_entry_ids),
      decision_reassessment:Object.freeze(current.decision_reassessment),
      correction_lineage:Object.freeze(current.correction_lineage.map(Object.freeze))}:{}),
    matched_count: matches.length,
    returned_count: selected.length,
    entries: Object.freeze(selected.map((entry) => Object.freeze({
      ...entry,
      memory_retrieved: true,
      memory_provenance: {
        entry_id: entry.entry_id,
        continuity_root_id: entry.continuity_root_id,
        worldline_id: entry.worldline_id,
        assertion_time: entry.assertion_time,
        effective_time: entry.effective_time,
        ledger_entry_hash: entry.ledger_entry_hash,
      },
    }))),
  });
}
