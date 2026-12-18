// Saving an authenticated user row also feeds the existing work inbox.
// Both Chat entry points must establish the same capability BEFORE saving.
import {resolveReliabilityBenchmarkDb} from './reality-reliability-db-boundary-v0.1.js';
import {shiftRpc} from './reality-governed-shift-boundary-v1.js';

function unavailable(code){
 const error=Error(code);error.status=503;throw error;
}

export function requireChatWorkDatabase(session){
 if(process.env.REALITY_ATOMIC_GOAL_PUBLICATION_ENABLED!=='true')
  unavailable('CHAT_ATOMIC_GOAL_PUBLICATION_REQUIRED');
 if(process.env.REALITY_UNIVERSE_PERSISTENCE_ENABLED!=='true'||
    process.env.REALITY_CONTINUOUS_RELIABILITY_ENABLED!=='true'||
    process.env.REALITY_SEMANTIC_REVIEW_ENABLED!=='true')
  unavailable('CHAT_UNIFIED_RELIABILITY_REQUIRED');
 const db=resolveReliabilityBenchmarkDb();
 if(!db||db.url!==session?.config?.url||
    db.project!==process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF)
  unavailable('CHAT_PRIVATE_LEDGER_SCOPE_MISMATCH');
 return db;
}

// A configured key is not proof that the inbox is reachable. Check the
// existing owner-scoped reader before accepting a new message for work.
// This is a read-only RPC, including when the conversation has no work yet.
export async function verifyChatWorkIntake(session,conversationId){
 const db=requireChatWorkDatabase(session);
 const read=await shiftRpc(db,'reality_read_chat_work_for_owner_v1',{
  p_owner_id:session.user_id,p_conversation_id:conversationId
 },{timeoutMs:3000});
 if(read?.status!=='OWNER_CHAT_WORK_INTAKE_READBACK'||
    read.owner_id!==session.user_id||read.conversation_id!==conversationId||
    !Array.isArray(read.items)||read.items.length>50||
    read.new_shift_started!==false||read.installation_authorized!==false||
    read.production_changed!==false)
  unavailable('CHAT_WORK_INTAKE_READBACK_UNVERIFIED');
 return db;
}
