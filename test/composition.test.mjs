import test from 'node:test';
import assert from 'node:assert/strict';
import {bindExistingUniverseOscIsolate} from '../qualification/pinned/bind-existing-universe-osc-isolate.mjs';

test('composition is off by default and cannot turn on in production',()=>{
 assert.equal(bindExistingUniverseOscIsolate({env:{VERCEL_ENV:'preview'}}),null);
 assert.equal(bindExistingUniverseOscIsolate({env:{VERCEL_ENV:'production',REALITY_UNIVERSE_OSC_ADVISORY_READY:'true'}}),null);
});
test('opt-in does not fall back around missing production port bindings',()=>{
 assert.throws(()=>bindExistingUniverseOscIsolate({env:{VERCEL_ENV:'preview',REALITY_UNIVERSE_OSC_ADVISORY_READY:'true'}}),
  /OSC_SIGNED_CONTINUITY_AND_METER_BINDINGS_REQUIRED/);
});
