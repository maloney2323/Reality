import crypto from 'node:crypto';
import { computeContinuityLineageHash } from './reality-continuity-spine-v2.0.js';

export const UNIVERSE_POSTGRES_PERSISTENCE_VERSION = '0.2.1-continuity-spine';

function required(name, value) {
  if (!value || typeof value !== 'string') throw new Error(name + '_REQUIRED');
  return value;
}
function stable(value) {
  if (value === null || typeof value !== 'object') return value;
  if (Array.isArray(value)) return value.map(stable);
  return Object.fromEntries(Object.keys(value).sort().map((k) => [k, stable(value[k])]));
}
function hash(value) {
  return crypto.createHash('sha256').update(JSON.stringify(stable(value))).digest('hex');
}

export function createUniversePostgresPersistence({
  url = process.env.SUPABASE_URL,
  secretKey = process.env.SUPABASE_SECRET_KEY || process.env.supabase_secret_key,
  fetchImpl = fetch,
  strictSecrets = false,
} = {}) {
  const baseUrl = required('SUPABASE_URL', url).replace(/\/$/, '');
  const keys = (strictSecrets ? [secretKey] : [
    secretKey,
    process.env.SUPABASE_SECRET_KEY,
    process.env.supabase_secret_key,
  ]).filter((value, index, values) => typeof value === 'string' && value.length > 0 && values.indexOf(value) === index);
  if (!keys.length) throw new Error('SUPABASE_SECRET_KEY_REQUIRED');

  async function request(path, { method = 'GET', body, headers = {} } = {}) {
    let lastFailure = null;
    for (const key of keys) {
      const response = await fetchImpl(baseUrl + '/rest/v1/' + path, {
        signal:AbortSignal.timeout(18000),
        method,
        headers: { apikey: key, Authorization: 'Bearer ' + key, 'Content-Type': 'application/json', ...headers },
        body: body === undefined ? undefined : JSON.stringify(body),
      });
      const responseText = await response.text();
      if (response.ok) return responseText ? JSON.parse(responseText) : null;
      lastFailure = new Error('UNIVERSE_POSTGRES_HTTP_' + response.status + ':' + responseText.slice(0, 500));
      if (![401, 403].includes(response.status)) throw lastFailure;
    }
    throw lastFailure || new Error('SUPABASE_SECRET_KEY_REQUIRED');
  }

  async function findEvent(eventId) {
    const id = required('EVENT_ID', eventId);
    const params = new URLSearchParams({ event_id: 'eq.' + id, limit: '1' });
    const rows = await request('universe_events?' + params.toString());
    return rows[0] || null;
  }

  // Exact single-event read. An archived proof remains data: this accessor
  // cannot reconstruct a prior authority chain or write a Universe event.
  async function readExactEvidenceEvent(eventId) {
    const id=required('EVENT_ID',eventId);
    const query=new URLSearchParams({event_id:'eq.'+id,limit:'2',
      select:'event_id,continuity_root_id,event_kind,payload,provenance,lineage_hash'});
    const rows=await request('universe_events?'+query.toString());
    return Array.isArray(rows)&&rows.length===1&&rows[0]?.event_id===id?rows[0]:null;
  }

  async function latestEvent({ continuityRootId, worldlineId }) {
    // Never infer the tail of a cryptographic lineage from timestamps.
    // A child can be written later with an EARLIER assertion_time than its
    // parent. This exact case broke original repair #188 pre-approval writes.
    // Page the scoped chain; server-side PostgREST row caps would otherwise
    // silently omit old parents and misidentify a tip after 1,000 events.
    const root=required('CONTINUITY_ROOT_ID',continuityRootId);
    const worldline=required('WORLDLINE_ID',worldlineId);
    const byId=new Map(),referenced=new Set();
    const pageSize=400;
    for(let offset=0;;offset+=pageSize){
      const params=new URLSearchParams({
        continuity_root_id:'eq.'+root,
        worldline_id:'eq.'+worldline,
        select:'event_id,parent_event_id,lineage_hash',
        order:'created_at.asc,event_id.asc',
        limit:String(pageSize),
        offset:String(offset),
      });
      const page=await request('universe_events?'+params.toString());
      if(!Array.isArray(page))throw Error('CONTINUITY_TAIL_READBACK_INVALID');
      for(const row of page){
        if(!row?.event_id||!row.lineage_hash||byId.has(row.event_id))
          throw Error('CONTINUITY_TAIL_DUPLICATE_OR_INVALID');
        byId.set(row.event_id,row);
        if(row.parent_event_id)referenced.add(row.parent_event_id);
      }
      if(page.length<pageSize)break;
    }
    if(!byId.size)return null;
    for(const parent of referenced){
      if(!byId.has(parent))throw Error('CONTINUITY_TAIL_PARENT_MISSING');
    }
    const tips=[...byId.values()].filter(row=>!referenced.has(row.event_id));
    if(tips.length!==1)throw Error('CONTINUITY_TAIL_FORKED');
    return tips[0];
  }

  async function appendEvent(event) {
    const root = required('CONTINUITY_ROOT_ID', event?.continuity_root_id);
    const worldline = required('WORLDLINE_ID', event?.worldline_id);
    const existing = await findEvent(event?.event_id);
    if (existing) {
      if (existing.lineage_hash !== event.lineage_hash) throw new Error('CONTINUITY_EVENT_ID_COLLISION');
      return Object.freeze({ ...event, status: 'DUPLICATE_IDENTICAL' });
    }

    const prior = await latestEvent({ continuityRootId: root, worldlineId: worldline });
    const requestedParent = event.parent_event_id || null;
    if (requestedParent && prior && requestedParent !== prior.event_id) throw new Error('CONTINUITY_APPEND_NOT_TAIL');

    const parent = requestedParent || prior?.event_id || null;
    const priorLineageHash = event.prior_lineage_hash || prior?.lineage_hash || null;
    if (parent && !priorLineageHash) throw new Error('CONTINUITY_PRIOR_LINEAGE_HASH_REQUIRED');
    if (parent && prior && prior.lineage_hash && priorLineageHash !== prior.lineage_hash) {
      throw new Error('CONTINUITY_PRIOR_LINEAGE_HASH_MISMATCH');
    }

    const expectedLineageHash = computeContinuityLineageHash({
      continuityRootId: root,
      worldlineId: worldline,
      parentEventId: parent,
      priorLineageHash,
      stage: event.event_kind,
      entityId: event.entity_id,
      evidenceRefs: event.evidence_refs || [],
      transformationReceiptId: event.transformation_receipt_id || event.provenance?.continuity_spine?.transformation_receipt_id || null,
      effectiveTime: event.effective_time,
      assertionTime: event.assertion_time,
      epistemicStatus: event.epistemic_status,
      payload: event.payload,
      provenance: event.provenance || {},
    });
    if (event.lineage_hash && event.lineage_hash !== expectedLineageHash) {
      throw new Error('CONTINUITY_LINEAGE_HASH_INVALID');
    }

    const contentHash = event.content_hash || hash(event.payload);
    const record = {
      event_id: event.event_id,
      event_kind: event.event_kind,
      entity_type: event.entity_type,
      entity_id: event.entity_id,
      continuity_root_id: root,
      worldline_id: worldline,
      parent_event_id: parent,
      effective_time: event.effective_time,
      assertion_time: event.assertion_time,
      epistemic_status: event.epistemic_status,
      payload: event.payload,
      evidence_refs: event.evidence_refs || [],
      provenance: {
        ...(event.provenance || {}),
        continuity_spine: {
          version: 'reality-continuity-spine-v2.1',
          prior_lineage_hash: priorLineageHash,
          transformation_receipt_id: event.transformation_receipt_id || null,
          source_event_id: event.event_id_source || null,
          source_entity_id: event.entity_id_source || null,
          source_continuity_root_id: event.continuity_root_source || null,
          source_worldline_id: event.worldline_source || null,
        },
      },
      content_hash: contentHash,
      lineage_hash: expectedLineageHash,
    };

    await request('universe_events', {
      method: 'POST',
      body: record,
      headers: { Prefer: 'return=representation' },
    });
    return Object.freeze({ ...event, ...record, prior_lineage_hash: priorLineageHash, status: 'PERSISTED' });
  }

  async function reconstruct({ continuityRootId, worldlineId, assertionTime = new Date().toISOString(), recordedByCutoff = false }) {
    // Explicit historical reads also exclude later backfills. Keep ordinary
    // continuity recovery unchanged. The caller still verifies lineage.
    if (typeof recordedByCutoff !== 'boolean') throw Error('HISTORICAL_CUTOFF_INVALID');
    if (recordedByCutoff) {
      if (typeof assertionTime !== 'string' || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z$/.test(assertionTime) ||
          !Number.isFinite(Date.parse(assertionTime))) throw Error('HISTORICAL_CUTOFF_INVALID');
      const iso = new Date(assertionTime).toISOString();
      if (iso.slice(0,19) !== assertionTime.slice(0,19)) throw Error('HISTORICAL_CUTOFF_INVALID');
      assertionTime = iso;
    }
    // Full canonical history, not the first PostgREST page. Freeze the
    // assertion-time cutoff and keep a deterministic, unique sort order
    // across pages. The runtime's existing integrity verifier checks the
    // reconstructed parent chain and hashes before using it for cognition.
    const root = required('CONTINUITY_ROOT_ID', continuityRootId);
    const worldline = required('WORLDLINE_ID', worldlineId);
    const history = [], seen = new Set();
    const pageSize = 400;
    for (let offset = 0;; offset += pageSize) {
      const params = new URLSearchParams({
        continuity_root_id: 'eq.' + root,
        worldline_id: 'eq.' + worldline,
        assertion_time: 'lte.' + assertionTime,
        ...(recordedByCutoff ? {created_at:'lte.' + assertionTime} : {}),
        order: 'assertion_time.asc,created_at.asc,event_id.asc',
        limit: String(pageSize),
        offset: String(offset),
      });
      const page = await request('universe_events?' + params.toString());
      if (!Array.isArray(page) || page.length > pageSize)
        throw Error('CONTINUITY_RECONSTRUCTION_PAGE_INVALID');
      for (const row of page) {
        if (!row?.event_id || seen.has(row.event_id))
          throw Error('CONTINUITY_RECONSTRUCTION_DUPLICATE_OR_INVALID');
        if (row.continuity_root_id !== root || row.worldline_id !== worldline)
          throw Error('CONTINUITY_RECONSTRUCTION_SCOPE_MISMATCH');
        if (recordedByCutoff && [row.created_at,row.assertion_time].some(value => {
          if (typeof value !== 'string' || !/(?:Z|[+-]\d{2}:\d{2})$/.test(value)) return true;
          const delta = Date.parse(value) - Date.parse(assertionTime);
          // Postgres can retain microseconds beyond JS millisecond precision.
          return !Number.isFinite(delta) || delta > 0 ||
            (delta === 0 && /\.\d{3}\d*[1-9]/.test(value));
        })) throw Error('HISTORICAL_CUTOFF_UNVERIFIED');
        seen.add(row.event_id);
        history.push(row);
      }
      if (page.length < pageSize) break;
    }
    return history;
  }

  async function getCapability(capabilityId, version) {
    const params = new URLSearchParams({
      capability_id: 'eq.' + required('CAPABILITY_ID', capabilityId),
      capability_version: 'eq.' + required('CAPABILITY_VERSION', version),
      limit: '1',
    });
    const rows = await request('universe_capabilities?' + params.toString());
    return rows[0] || null;
  }

  return Object.freeze({ version: UNIVERSE_POSTGRES_PERSISTENCE_VERSION, appendEvent, reconstruct, getCapability, readExactEvidenceEvent });
}
