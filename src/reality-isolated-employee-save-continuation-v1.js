// Queue-first orchestration for an already authenticated, exactly scoped
// employee writer. A prepared intent is not an employee save or source grant.
// The durable SDK parent precedes the save, as with deadline confirmations.
export const EMPLOYEE_SAVE_TOPIC = 'reality-universe-external-evidence-v1';
export const EMPLOYEE_SAVE_KIND = 'GOVERNED_EMPLOYEE_SAVE_CONTINUATION';
const DAY = 86400;
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const sha = /^sha256:[0-9a-f]{64}$/;
const employeeSource = /^provider:reality-employee-work:[0-9a-f]{64}$/;
const fields = ['kind','owner_id','intent_id','source_ref','intent_receipt_sha256'];
const valid = notice => notice?.kind === EMPLOYEE_SAVE_KIND &&
  uuid.test(notice.owner_id ?? '') && uuid.test(notice.intent_id ?? '') &&
  employeeSource.test(notice.source_ref ?? '') &&
  sha.test(notice.intent_receipt_sha256 ?? '') &&
  Object.keys(notice).length === fields.length && fields.every(k=>Object.hasOwn(notice,k));
const same = (receipt,notice) => receipt?.execution_authorized === false &&
  fields.slice(1).every(k=>receipt[k] === notice[k]);
const sameDelivery = (delivery,notice) => delivery?.kind === 'EXTERNAL_BUSINESS_OBSERVATION' &&
  uuid.test(delivery.event_id ?? '') && delivery.owner_id === notice.owner_id &&
  delivery.source_ref === notice.source_ref && sha.test(delivery.evidence_receipt_sha256 ?? '') &&
  Object.keys(delivery).length === 5;
const result = status => ({status,execution_authorized:false});
const terminal = new Set(['EMPLOYEE_SAVE_REVOKED','EMPLOYEE_SAVE_EXPIRED',
 'EMPLOYEE_SAVE_NO_MATERIAL_CHANGE','EMPLOYEE_SAVE_SUPERSEDED']);
const assertExact = (receipt,notice) => {
  if(!same(receipt,notice)) throw Error('EXACT_EMPLOYEE_SAVE_READBACK_UNCONFIRMED');
};

// The private ledger ports MUST enforce live owner, scope epoch and immutable
// intent digest on every phase. The commit transaction saves the original
// write receipt and exact outbox together. Replaying the delivery recovers that
// receipt, never recomputes a revision or applies the source write twice.
export function bindIsolatedEmployeeSaveContinuation({queue,invokeIntent,publishExisting}={}){
  if(typeof queue?.send !== 'function' || typeof invokeIntent !== 'function' ||
    typeof publishExisting !== 'function') throw Error('EMPLOYEE_SAVE_CONTINUATION_NOT_CONFIGURED');

  async function enqueuePrepared(notice){
    if(!valid(notice)) return result('EMPLOYEE_SAVE_NOT_ADMITTED');
    const ready = await invokeIntent('ready',notice);
    assertExact(ready,notice);
    if(terminal.has(ready.status))
      return result(ready.status);
    if(ready.status!=='EMPLOYEE_SAVE_PREPARED' && ready.status!=='EMPLOYEE_SAVE_COMMITTED')
      throw Error('EXACT_EMPLOYEE_SAVE_NOT_PREPARED');
    // An unconfirmed send is not a save. Repeated requests for this exact
    // intent share the key even after a reply is lost.
    const queued = await queue.send(EMPLOYEE_SAVE_TOPIC,notice,{
      idempotencyKey:'employee-save-continuation:'+notice.owner_id+':'+notice.intent_id,
      retentionSeconds:DAY
    });
    if(typeof queued?.messageId!=='string' || !queued.messageId)
      throw Error('EXACT_EMPLOYEE_SAVE_PARENT_UNCONFIRMED');
    return result('EMPLOYEE_SAVE_QUEUED_NOT_YET_CONFIRMED');
  }

  // Only the existing SDK-authenticated callback may call this method.
  async function deliverAuthenticated(notice, metadata){
    if(metadata?.topicName!==EMPLOYEE_SAVE_TOPIC || !valid(notice))
      return result('EMPLOYEE_SAVE_NOT_ADMITTED');
    const committed = await invokeIntent('commit',notice);
    assertExact(committed,notice);
    if(terminal.has(committed.status))
      return result(committed.status);
    if(committed.status!=='EMPLOYEE_SAVE_COMMITTED' || !sameDelivery(committed.delivery,notice))
      throw Error('EXACT_EMPLOYEE_SAVE_COMMIT_UNCONFIRMED');
    // The existing private publication broker independently checks current
    // scope and sends/reuses the same exact child. No pg_net wake is required.
    const published = await publishExisting(committed.delivery);
    if(published==null){
      const current=await invokeIntent('ready',notice);
      assertExact(current,notice);
      if(terminal.has(current.status)) return result(current.status);
    }
    if(published?.status!=='EXACT_EMPLOYEE_EVENT_PUBLISHED' ||
      published.execution_authorized!==false ||
      !sameDelivery(published.delivery,notice) ||
      published.delivery.event_id!==committed.delivery.event_id ||
      published.delivery.evidence_receipt_sha256!==committed.delivery.evidence_receipt_sha256)
      throw Error('EXACT_EMPLOYEE_SAVE_PUBLICATION_UNCONFIRMED');
    return result('EMPLOYEE_SAVE_PUBLISHED');
  }
  return Object.freeze({enqueuePrepared,deliverAuthenticated});
}
