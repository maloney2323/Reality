import {
  createIntentRecord, structureIntent, createWorkItem, buildPreflightPackage,
  buildAuthorizationRequest, authorize, canExecute, createExecutionReceipt,
  createWorkflowRun, transitionWorkflow, assertNoImplicitExecution,
} from '../src/reality-governed-work-runtime-v0.1.js';

const intent = createIntentRecord({
  requestedBy:'ryan', statement:'Open one issue titled Product Planning',
  desiredOutcome:'One issue exists with the requested title.',
  constraints:['Do not assign or notify anyone.'], materialAssumptions:['Confirm the repository before execution.']
});

const workflow = structureIntent(intent, {
  requiredConnectors:['github'], successConditions:['The repository contains exactly one matching issue.'],
  workItems:[]
});

const workItem = createWorkItem({
  workflowId:workflow.workflow_id, action:'Open one issue',
  connector:'github', operation:'create_issue', consequential:true,
  authorityRequired:['github.issue.write'], expectedEffect:'A new issue is created.',
  verificationMethod:'Re-read the issue and compare title and repository.',
  reversibility:'reversible'
});

const workflowWithItem = Object.freeze({...workflow, work_items:[workItem]});
const preflight = buildPreflightPackage({
  intent, workflow:workflowWithItem,
  verificationPlan:['Independent GitHub issue readback.']
});

const authRequest = buildAuthorizationRequest({
  workflow:workflowWithItem, preflight, principal:'ryan',
  scope:[{connector:'github',operation:'create_issue',work_item_id:workItem.work_item_id}]
});

const blocked = createExecutionReceipt({
  workItem, authorization:null, requestSummary:'create Product Planning issue',
  requestFingerprint:'sha256:test-request'
});

const activeAuth = authorize({
  request:authRequest, approvedBy:'ryan',
  scope:authRequest.allowed_operations
});

// Provider classification outranks a false non-consequential label. This
// generic runtime does not dispatch Calendar despite separately approved paths.
const disguised = canExecute({workItem:{...workItem,consequential:false},authorization:null});
if (disguised.allowed || disguised.reason!=='SERVER_VERIFIED_ACTION_AUTHORIZATION_REQUIRED')
  throw new Error('PROVIDER_WRITE_ESCAPED_AUTHORIZATION');
const calendar = canExecute({workItem:{...workItem,connector:'calendar',operation:'create_event'},
  authorization:activeAuth});
if (calendar.allowed || calendar.reason!=='CONNECTOR_OPERATION_UNRECOGNIZED')
  throw new Error('UNSUPPORTED_CONNECTOR_OPERATION_ALLOWED');
const wrongItem = canExecute({workItem:{...workItem,work_item_id:'work_item:different'},authorization:activeAuth});
if (wrongItem.allowed || wrongItem.reason!=='AUTHORIZATION_SCOPE_MISMATCH')
  throw new Error('APPROVAL_LEAKED_TO_DIFFERENT_WORK_ITEM');
const allowed = canExecute({workItem, authorization:activeAuth});
const receipt = createExecutionReceipt({
  workItem, authorization:activeAuth, requestSummary:'create Product Planning issue',
  requestFingerprint:'sha256:test-request'
});

if (intent.status !== 'captured') throw new Error('INTENT_CAPTURE_FAILED');
if (workflowWithItem.status !== 'STRUCTURED') throw new Error('WORKFLOW_STRUCTURE_FAILED');
if (preflight.execution_permitted !== false) throw new Error('PREFLIGHT_GRANTED_EXECUTION');
if (blocked.execution_state !== 'BLOCKED') throw new Error('UNAUTHORIZED_EXECUTION_NOT_BLOCKED');
if (blocked.blocked_reason !== 'SERVER_VERIFIED_ACTION_AUTHORIZATION_REQUIRED') throw new Error('WRONG_BLOCK_REASON');
if (!allowed.allowed) throw new Error('AUTHORIZED_WORK_NOT_ALLOWED');
if (receipt.execution_state !== 'AUTHORIZED') throw new Error('AUTHORIZED_RECEIPT_FAILED');
if (receipt.authorization_id !== activeAuth.authorization_id) throw new Error('RECEIPT_AUTH_LINK_FAILED');

let run = createWorkflowRun({workflow:workflowWithItem,intent});
run = transitionWorkflow(run,'STRUCTURED');
run = transitionWorkflow(run,'PLANNED');
run = transitionWorkflow(run,'PREFLIGHTED');
run = transitionWorkflow(run,'AWAITING_AUTHORIZATION');
run = transitionWorkflow(run,'AUTHORIZED');
if (run.state !== 'AUTHORIZED' || run.events.length !== 5) throw new Error('STATE_MACHINE_FAILED');

let rejected = false;
try { transitionWorkflow(run,'COMPLETED'); } catch { rejected = true; }
if (!rejected) throw new Error('ILLEGAL_STATE_JUMP_ACCEPTED');

if (!assertNoImplicitExecution({preflight, authorization:null, executionReceipt:blocked}))
  throw new Error('IMPLICIT_EXECUTION_ASSERTION_FAILED');

console.log('Governed Work Runtime v0.1: PASS');
