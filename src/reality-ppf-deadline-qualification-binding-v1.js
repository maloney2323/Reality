import { createDeadlineQualificationAdapter } from './reality-ppf-deadline-delivery-adapter-v1.js';

const shiftSql = {
 confirm: 'select reality_internal.confirm_ppf_business_deadline_v1($1,$2,$3,$4,$5,$6) as value',
 read: 'select reality_internal.read_exact_ppf_business_deadline_v1($1) as value',
 pending: 'select reality_internal.read_ppf_business_deadline_publication_v1($1,$2,$3) as value',
 ack: 'select reality_internal.record_ppf_business_deadline_publication_v1($1,$2,$3,$4,$5) as value',
 observe: 'select reality_internal.observe_ppf_business_deadline_v1($1,$2) as value'
};

const savedRequestSql = {
 confirm: 'select reality_internal.confirm_ppf_saved_request_deadline_v1($1,$2,$3,$4,$5,$6) as value',
 read: 'select reality_internal.read_exact_ppf_saved_request_deadline_v1($1) as value',
 pending: 'select reality_internal.read_ppf_saved_request_deadline_publication_v1($1,$2,$3) as value',
 ack: 'select reality_internal.record_ppf_saved_request_deadline_publication_v1($1,$2,$3,$4,$5) as value',
 observe: 'select reality_internal.observe_ppf_saved_request_deadline_v1($1,$2) as value'
};

// For the isolated deployment entry points only. The caller binds the already
// authenticated owner session (not req.body), an isolated exact Ledger
// connection, and the official QueueClient. No production route is registered.
export function bindDeadlineQualification({ environment, enabled, ledger, queue, now, scope = 'shift' }) {
 if (!['shift','saved-request'].includes(scope)) throw new Error('UNKNOWN_DEADLINE_SCOPE');
 const standalone = scope === 'saved-request';
 const sql = standalone ? savedRequestSql : shiftSql;
 const call = async (key, args) => (await ledger.query(sql[key], args))?.rows?.[0]?.value;
 const read = id => call('read',[id]);
 const adapter = createDeadlineQualificationAdapter({
  environment, enabled, now, send:queue.send.bind(queue), readExactExpectation:read,
  reconsiderExactExpectation:({expectationId,expectationReceipt}) =>
   call('observe',[expectationId,expectationReceipt])
 });
 async function publishSaved({ownerId,shiftId,sourceId,expectationId}) {
  const scopeId=standalone?sourceId:shiftId;
  const pending=await call('pending',[ownerId,scopeId,expectationId]);
  if (!pending || pending.execution_authorized!==false || pending.expectation_id!==expectationId)
   throw new Error('EXACT_DEADLINE_PUBLICATION_SCOPE_UNVERIFIED');
  if (pending.status==='DELIVERY_ACCEPTED_NOT_OBSERVED' || pending.status==='DEADLINE_BEYOND_DELIVERY_WINDOW')
   return pending;
  if (pending.status!=='PUBLICATION_PENDING') throw new Error('DEADLINE_PUBLICATION_STATUS_UNVERIFIED');
  const sent=await adapter.schedule(expectationId);
  if (sent.status!=='DELIVERY_ACCEPTED_NOT_OBSERVED') return sent;
  const ack=await call('ack',[ownerId,scopeId,expectationId,pending.expectation_receipt_sha256,sent.messageId]);
  if (ack?.expectation_id!==expectationId || ack.expectation_receipt_sha256!==pending.expectation_receipt_sha256 ||
      ack.execution_authorized!==false || typeof ack.message_id!=='string')
   throw new Error('DEADLINE_PUBLICATION_ACK_UNCONFIRMED');
  return {status:'DELIVERY_ACCEPTED_NOT_OBSERVED',expectation_id:expectationId,execution_authorized:false};
 }
 return {
  // The owner confirmation transaction completes before touching the queue.
  // Existing authenticated callers must supply this session from server auth.
  async confirmAndPublish({ session, packetId, sourceId, confirmationId, dueAt, expectedContinuityHead, confirmedAt = null }) {
   const ownerId=session?.user_id;
   if (typeof ownerId!=='string') throw new Error('DEADLINE_OWNER_SESSION_REQUIRED');
   const confirmed=await call('confirm',[ownerId,standalone?sourceId:packetId,confirmationId,dueAt,expectedContinuityHead,confirmedAt]);
   if (!confirmed || confirmed.execution_authorized!==false || confirmed.expectation_id!==confirmationId)
    throw new Error('EXACT_DEADLINE_CONFIRMATION_UNVERIFIED');
   const fresh=await read(confirmationId);
   if (fresh?.status!=='CURRENT' || fresh.expectation.ownerId!==ownerId ||
       (standalone && fresh.expectation.sourceId!==sourceId) ||
       fresh.expectation.expectationReceipt!==confirmed.expectation_receipt_sha256)
    throw new Error('EXACT_DEADLINE_CONFIRMATION_READBACK_UNVERIFIED');
   return publishSaved({ownerId,shiftId:fresh.expectation.shiftId,sourceId:fresh.expectation.sourceId,expectationId:confirmationId});
  },
  // For a trusted existing, exact-record recovery event (no scan or new poller).
  publishSaved,
  // Never call deliver directly on an HTTP body; the SDK authenticates delivery.
  deliverAuthenticated:adapter.deliver,
  queueCallback: queue.handleNodeCallback((message, metadata) => adapter.deliver(message,metadata))
 };
}
