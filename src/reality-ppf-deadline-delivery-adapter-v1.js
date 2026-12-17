import { createHash } from 'node:crypto';

// Draft qualification only. Bind the SDK and the exact, evidence-only Ledger
// operation from the isolated consumer, not from a public HTTP route.
export const DEADLINE_TOPIC = 'reality-ppf-deadline-qualification-v1';
const DAY = 86_400;
const MAX_DELAY = 7 * DAY - DAY;
const SCHEMA = 'reality-ppf-deadline-wake-v1';
const UUID = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const SHA = /^sha256:[0-9a-f]{64}$/;
const acknowledged = new Set(['OBSERVATION_RECORDED', 'OBSERVATION_ALREADY_RECORDED', 'EXPECTATION_SUPERSEDED']);

function timestamp(value) {
 const ms = typeof value === 'string' ? Date.parse(value) : NaN;
 return Number.isFinite(ms) && new Date(ms).toISOString() === value ? ms : NaN;
}

// Shared with the owner's Universe view. A due time is not itself an
// observation. Historical observations remain available after a source edit,
// but cannot reopen the superseded expectation.
export function projectUniverseTimeObservation(row, now) {
 if(!row||!UUID.test(row.source_id??'')||!UUID.test(row.expectation_id??'')||
    !SHA.test(row.source_head_sha256??'')||!SHA.test(row.expectation_receipt_sha256??'')||
    typeof row.source_current!=='boolean'||!Number.isFinite(now))return null;
 const due=timestamp(row.due_at),observed=timestamp(row.known_at);
 if(!Number.isFinite(due))return null;
 const recorded=row.observation_receipt_sha256!==null||row.known_at!==null;
 if(recorded&&(!SHA.test(row.observation_receipt_sha256??'')||
    !Number.isFinite(observed)||observed<due||observed>now))return null;
 return Object.freeze({
  kind:recorded?'EXPECTED_OBSERVATION_WINDOW_ELAPSED':'EXPECTED_OBSERVATION_NOT_RECORDED',
  source_id:row.source_id,expectation_id:row.expectation_id,
  source_head_sha256:row.source_head_sha256,
  expectation_receipt_sha256:row.expectation_receipt_sha256,
  observation_receipt_sha256:row.observation_receipt_sha256,
  due_at:row.due_at,known_at:row.known_at,actual_event_at:null,
  source_current:row.source_current,
  standing:!row.source_current?'HISTORICAL_SOURCE_SUPERSEDED':
   recorded?'DUE_OBSERVED_OUTCOME_UNKNOWN':due<=now?'DUE_OBSERVATION_MISSING':'NOT_YET_DUE',
  outcome_status:'UNKNOWN',non_occurrence_verified:false,
  reconsider_source_dependent_conclusions:recorded&&row.source_current,
  execution_authorized:false
 });
}

export function projectOwnerUniverseTimeObservations(value,{ownerId,now}={}){
 if(!UUID.test(ownerId??'')||!Number.isFinite(now)||
    value?.status!=='OWNER_UNIVERSE_TIME_OBSERVATIONS_READ_ONLY'||
    value.owner_id!==ownerId||value.execution_authorized!==false||
    value.model_inquiry_authorized!==false||
    !Array.isArray(value.observations)||value.observations.length>16)return null;
 const result=[],ids=new Set();
 for(const row of value.observations){
  if(row?.owner_id!==ownerId||ids.has(row?.expectation_id))return null;
  const projection=projectUniverseTimeObservation(row,now);
  if(!projection)return null;
  ids.add(row.expectation_id);
  result.push(projection);
 }
 return Object.freeze({status:value.status,owner_id:ownerId,observations:Object.freeze(result),
  execution_authorized:false,model_inquiry_authorized:false});
}

function exactPayload(value) {
 return value !== null && typeof value === 'object' && !Array.isArray(value) &&
  Object.keys(value).length === 3 && value.schema === SCHEMA &&
  typeof value.expectationId === 'string' && UUID.test(value.expectationId) &&
  typeof value.binding === 'string' && SHA.test(value.binding);
}

function envelope(e, id) {
 if (!e || e.expectationId !== id || !UUID.test(id) || !UUID.test(e.ownerId ?? '') ||
     !SHA.test(e.continuityHead ?? '') ||
     !SHA.test(e.expectationReceipt ?? '') || !Number.isFinite(timestamp(e.dueAt))) return null;
 const saved=e.kind==='OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE';
 if (saved ? !UUID.test(e.sourceId??'') :
     e.kind!=='OWNER_CONFIRMED_BUSINESS_DEADLINE'||!UUID.test(e.continuityRootId??'')||
     !Number.isSafeInteger(e.revision)||e.revision<1) return null;
 const binding = 'sha256:' + createHash('sha256').update(JSON.stringify([
  SCHEMA, e.expectationId, e.ownerId, saved?e.sourceId:e.continuityRootId, e.continuityHead,
  saved?null:e.revision, e.expectationReceipt, e.kind, e.dueAt
 ])).digest('hex');
 return { schema: SCHEMA, expectationId: id, binding };
}

export function createDeadlineQualificationAdapter({
 environment, enabled, send, readExactExpectation, reconsiderExactExpectation, now = Date.now
}) {
 if (environment !== 'preview' || enabled !== true) throw new Error('DEADLINE_QUALIFICATION_DISABLED');
 for (const fn of [send, readExactExpectation, reconsiderExactExpectation, now]) {
  if (typeof fn !== 'function') throw new TypeError('DEADLINE_ADAPTER_BINDINGS_REQUIRED');
 }

 return {
  // The caller must publish from a previously committed expectation and retain
  // its pending delivery obligation durably until provider acceptance is known.
  async schedule(expectationId) {
   if (typeof expectationId !== 'string' || !UUID.test(expectationId)) return { status:'UNESTABLISHED_EXPECTATION' };
   const entry = await readExactExpectation(expectationId);
   if (entry?.status === 'NOT_FOUND' || entry?.status === 'SUPERSEDED') return { status:'UNESTABLISHED_EXPECTATION' };
   if (entry?.status !== 'CURRENT') throw new Error('DEADLINE_LEDGER_UNAVAILABLE');
   const e = entry.expectation;
   const payload = envelope(e, expectationId);
   if (!payload) return { status:'UNESTABLISHED_EXPECTATION' };
   const clock = now();
   if (!Number.isFinite(clock)) throw new Error('DEADLINE_CLOCK_UNAVAILABLE');
   const delaySeconds = Math.max(0, Math.ceil((timestamp(e.dueAt) - clock) / 1000));
   if (delaySeconds > MAX_DELAY) return { status:'DEADLINE_BEYOND_DELIVERY_WINDOW' };
   // Retain a full extra day for interrupted delivery. Deduplication here is
   // only an optimization, never a substitute for the immutable Ledger receipt.
   const result = await send(DEADLINE_TOPIC, payload, {
    delaySeconds, retentionSeconds: delaySeconds + DAY,
    idempotencyKey: payload.binding.slice(7)
   });
   if (typeof result?.messageId !== 'string' || !result.messageId) throw new Error('DEADLINE_PUBLISH_UNCONFIRMED');
   return { status:'DELIVERY_ACCEPTED_NOT_OBSERVED', messageId:result.messageId };
  },

  // Use only inside the authenticated QueueClient callback. A thrown error
  // leaves delivery unacknowledged for retry. The queue never supplies identity,
  // deadline, or authority; the current expectation must be reread from Ledger.
  async deliver(payload, metadata) {
   if (!exactPayload(payload) || metadata?.topicName !== DEADLINE_TOPIC) return { status:'DELIVERY_REJECTED' };
   const entry = await readExactExpectation(payload.expectationId);
   if (entry?.status === 'SUPERSEDED' || entry?.status === 'NOT_FOUND') return { status:'EXPECTATION_NO_LONGER_CURRENT' };
   if (entry?.status !== 'CURRENT') throw new Error('DEADLINE_LEDGER_UNAVAILABLE');
   const e = entry.expectation;
   const current = envelope(e, payload.expectationId);
   if (!current || current.binding !== payload.binding) return { status:'EXPECTATION_NO_LONGER_CURRENT' };
   const clock = now();
   if (!Number.isFinite(clock) || clock < timestamp(e.dueAt)) throw new Error('DEADLINE_NOT_YET_DUE');
   // The existing governed recorder must re-check this exact binding and the
   // authoritative clock under its write lock, and return the existing receipt
   // on replay. This function cannot call a worker, grant, retry, or business effect.
   const result = await reconsiderExactExpectation({
    expectationId: payload.expectationId, binding: payload.binding,
    expectationReceipt: e.expectationReceipt, ownerId:e.ownerId, shiftId:e.shiftId
   });
   if (!acknowledged.has(result?.status) || result?.executionAuthorized !== false ||
       (result.status !== 'EXPECTATION_SUPERSEDED' && !SHA.test(result.receipt ?? ''))) {
    throw new Error('DEADLINE_RECONSIDERATION_UNCONFIRMED');
   }
   if(e.kind==='OWNER_CONFIRMED_SAVED_REQUEST_DEADLINE'&&result.status!=='EXPECTATION_SUPERSEDED'){
    const temporal=projectUniverseTimeObservation({
     source_id:e.sourceId,expectation_id:payload.expectationId,source_head_sha256:e.continuityHead,
     expectation_receipt_sha256:e.expectationReceipt,observation_receipt_sha256:result.receipt,
     due_at:e.dueAt,known_at:result.observedAt,source_current:result.sourceCurrent
    },now());
    if(temporal)return {status:result.status,temporal_evidence:temporal};
   }
   return { status: result.status };
  }
 };
}
