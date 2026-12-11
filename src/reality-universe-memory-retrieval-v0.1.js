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
  const children = new Map(), affected = new Set(ambiguous), corrections = [];
  const validParent = (entry,parent) => parent && parent.entry_id !== entry.entry_id &&
    entry.prior_ledger_hash === parent.ledger_entry_hash &&
    Date.parse(entry.assertion_time) > Date.parse(parent.assertion_time);
  for (const entry of byId.values()) {
    const parent = byId.get(entry.parent_entry_id);
    if (validParent(entry,parent)) {
      const group = children.get(parent.entry_id) || [];
      group.push(entry.entry_id); children.set(parent.entry_id,group);
    }
    if (entry.event_kind !== 'EPISTEMIC_CORRECTION' || ambiguous.has(entry.entry_id) ||
      !Array.isArray(entry.evidence_references) || !entry.evidence_references.some(r=>text(r)) ||
      !validParent(entry,parent) || entry.correction_of_entry_id !== parent.entry_id ||
      (entry.supersedes_entry_id && entry.supersedes_entry_id !== parent.entry_id)) continue;
    affected.add(parent.entry_id);
    corrections.push({correction_entry_id:entry.entry_id, prior_entry_id:parent.entry_id,
      correction_ledger_hash:entry.ledger_entry_hash});
  }
  // Reconsider dependent claims instead of silently returning them as current.
  const queue = [...affected];
  for (let i=0;i<queue.length;i++) {
    for (const child of children.get(queue[i]) || []) {
      if (affected.has(child)) continue;
      affected.add(child); queue.push(child);
    }
  }
  return {
    entries:[...byId.values()].filter(e=>!affected.has(e.entry_id)&&e.event_kind!=='EPISTEMIC_CORRECTION'),
    reconsider_entry_ids:[...affected].filter(id=>byId.get(id)?.event_kind!=='EPISTEMIC_CORRECTION').sort(),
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
