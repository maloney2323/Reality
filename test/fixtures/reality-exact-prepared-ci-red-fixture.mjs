// Inert source used only by the disposable PostgreSQL/CI acceptance run.
import test from 'node:test';
import assert from 'node:assert/strict';
test('exact prepared CI isolated fixture',()=>{
 assert.equal('unrefined','refined','EXACT_PREPARED_CI_INTENTIONAL_RED');
});
