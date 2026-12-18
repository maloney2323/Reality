import assert from 'node:assert/strict';
import test from 'node:test';
import {createAuthorityPolicy,scopeMatches,autoAuthorize,fingerprintApprovedWorkItem}
 from '../src/reality-authority-v1.0.js';

const approved=Object.freeze({connector:'github',operation:'create_issue',resource:'maloney2323/Reality',
 work_item_id:'work:test',workflow_id:'workflow:test',inputs:Object.freeze({title:'Approved finding'})});
const config={principalId:'session:test',mode:'auto'};
const policy=()=>createAuthorityPolicy({...config,scopes:[{...approved,
 work_item_fingerprint:fingerprintApprovedWorkItem(approved)}]});

test('one-click found-work authorization creates scoped auto authority',()=>{
 const exact=policy();
 assert.equal(scopeMatches(exact,approved),true);
 assert.equal(autoAuthorize({policy:exact,workItem:approved})?.principal,'session:test');
});
test('one-click authority stays bounded to the exact approved work item and payload',()=>{
 const exact=policy();
 for(const item of [{...approved,work_item_id:'work:other'},{...approved,workflow_id:'workflow:other'},
  {...approved,inputs:{title:'Changed finding'}}]){
  assert.equal(scopeMatches(exact,item),false);
  assert.equal(autoAuthorize({policy:exact,workItem:item}),null);
 }
});
test('a malformed exact item is denied and a missing fingerprint cannot create authority',()=>{
 assert.throws(()=>createAuthorityPolicy({...config,scopes:[approved]}),/EXACT_WORK_ITEM_AND_FINGERPRINT_REQUIRED/);
 const exact=policy();
 for(const item of [null,{...approved,workflow_id:undefined}]){
  assert.equal(scopeMatches(exact,item),false);
  assert.equal(autoAuthorize({policy:exact,workItem:item}),null);
 }
});
