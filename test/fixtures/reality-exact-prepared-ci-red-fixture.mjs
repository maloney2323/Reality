// Inert source used only by the disposable PostgreSQL/CI acceptance run.
import test from 'node:test';
import assert from 'node:assert/strict';
import {realityFixtureState} from './candidate.mjs';
test('exact prepared CI isolated fixture',()=>{
 assert.equal(realityFixtureState,'refined','EXACT_PREPARED_CI_INTENTIONAL_RED');
});
