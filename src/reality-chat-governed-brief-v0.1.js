// This legacy brief endpoint has no authenticated owner evidence. Its
// output is a captured request, never a mailbox plan or an authority packet.
import {
  createIntentRecord,
  structureIntent,
  buildPreflightPackage,
  createWorkflowRun,
} from './reality-governed-work-runtime-v0.1.js';

export const REALITY_CHAT_BRIEF_VERSION = '0.1.0';

export function buildRealityBrief({ statement, requestedBy = 'chat_user' } = {}) {
  const ask = typeof statement === 'string' ? statement.trim() : '';
  if (!ask) throw new Error('ASK_REQUIRED');

  const ambiguities = ['The connector, target, and operation are not verified on this surface.'];
  const intent = createIntentRecord({
    requestedBy,
    statement: ask,
    desiredOutcome: 'Establish the requested outcome from authenticated, scoped evidence.',
    ambiguities,
  });
  const workflow = structureIntent(intent, {
    objective: ask,
    requiredInformation: ['Owner-scoped connector, target, and operation'],
    successConditions: ['Any material effect requires explicit authority and independent verification.'],
    clarificationQuestions: ambiguities,
  });
  const preflight = buildPreflightPackage({ intent, workflow });
  const run = createWorkflowRun({ workflow, intent });

  return Object.freeze({
    brief_version: REALITY_CHAT_BRIEF_VERSION,
    status: 'pending',
    understood: {statement:ask,scope:'Request captured; no operational scope verified.',ambiguities},
    intended_plan: ['Confirm the scope in signed-in Reality Chat.'],
    authority_map: [],
    expected_effect: 'No external effect is authorized by this brief.',
    proof_plan: [],
    workflow,
    preflight,
    authorization_request: null,
    run,
    execution: {status:'NOT_EXECUTED',reason:'CHAT_BRIEF_SCOPE_UNVERIFIED'},
    verification: {status:'NOT_STARTED'},
    change_history: [],
  });
}
