import test from 'node:test';
import assert from 'node:assert/strict';
import {shiftRpc, isShiftDatabaseTransportUnreachable} from '../src/reality-governed-shift-boundary-v1.js';

const db = {url: 'https://benchmark.invalid', secretKey: 'fixture'};
const claim = 'reality_claim_signed_maintenance_frozen_test_draft_v1';
const reply = (status, body) => new Response(JSON.stringify(body), {status});

test('a database-rejected local draft claim reaches worker failure bookkeeping', async () => {
 let calls = 0;
 await assert.rejects(shiftRpc(db, claim, {}, {fetchImpl: async () => {
  calls++;
  return reply(500, {code: '55000', message: 'private database detail'});
 }}), err => {
  assert.equal(isShiftDatabaseTransportUnreachable(err), false);
  assert.equal(err.message, 'SHIFT_DATABASE_RPC_' + claim + '_REJECTED');
  return true;
 });
 assert.equal(calls, 1);
});

test('uncertain responses still suppress follow-up writes', async () => {
 for (const [rpc, fetchImpl] of [
  [claim, async () => {throw new Error('connection lost')}],
  [claim, async () => {throw new DOMException('timed out', 'TimeoutError')}],
  [claim, async () => reply(502, {code: '55000'})],
  [claim, async () => reply(500, {code: '08007'})],
  [claim, async () => new Response('', {status: 500})],
  ['reality_claim_canonical_governed_wake_v1', async () => reply(500, {code: '55000'})]
 ]) {
  await assert.rejects(shiftRpc(db, rpc, {}, {fetchImpl}), err => isShiftDatabaseTransportUnreachable(err));
 }
});
