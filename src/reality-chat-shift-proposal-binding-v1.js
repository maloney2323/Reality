// A server attestation of interpretation, not an approval or execution grant.
// The database separately compares the captured epoch when the owner clicks.
import {createHmac,timingSafeEqual} from 'node:crypto';
import {readPrivateChatGoalPublicationEpoch,validUuid} from './reality-private-chat-store-v0.1.js';

const sourcePrefix='supabase:reality_chat_messages:';
const ordered=p=>[p.owner_id,p.conversation_id,p.request_id,p.message_id,
 p.user_message_revision,p.goal_revision,p.goal_event_id,p.duration_hours];
const mac=(scope,p,key)=>createHmac('sha256',key)
 .update(JSON.stringify(['reality-chat-shift-proposal-v1',scope,...ordered(p)]))
 .digest('hex');

export async function bindChatShiftProposal({session,db,conversationId,requestId,result},
 {readEpoch=readPrivateChatGoalPublicationEpoch}={}){
 const proposal=result?.shift_proposal;
 if(result?.status!=='CHAT_WORK_SHIFT_PROPOSAL_READY'||proposal?.all_employees!==false)return null;
 const messageId=typeof result.source_ref==='string'?result.source_ref.slice(sourcePrefix.length):'';
 if(!db?.strictSecrets||!db.secretKey||db.url!==session?.config?.url||
  result.request_id!==requestId||!validUuid(messageId)||result.source_ref!==sourcePrefix+messageId||
  !Number.isSafeInteger(proposal.duration_hours)||proposal.duration_hours<1||proposal.duration_hours>12)
  throw Error('CHAT_WORK_SHIFT_PROPOSAL_SCOPE_UNVERIFIED');
 const epoch=await readEpoch(session,{conversationId,requestId,isolatedDb:db});
 const p={owner_id:session.user_id,conversation_id:conversationId,request_id:requestId,message_id:messageId,
  user_message_revision:epoch.user_message_revision,goal_revision:epoch.expected_revision,
  goal_event_id:epoch.expected_last_goal_event_id,duration_hours:proposal.duration_hours};
 return Object.freeze({...p,signature:mac(db.url,p,db.secretKey)});
}

export function verifyChatShiftProposalBinding({binding:p,session,db,hours}){
 if(!p||typeof p!=='object'||Array.isArray(p)||Object.keys(p).sort().join(',')!==
 'conversation_id,duration_hours,goal_event_id,goal_revision,message_id,owner_id,request_id,signature,user_message_revision'||
 !db?.strictSecrets||db.url!==session?.config?.url||!db.secretKey||p.owner_id!==session?.user_id||
 ![p.owner_id,p.conversation_id,p.request_id,p.message_id].every(validUuid)||
 !Number.isSafeInteger(p.user_message_revision)||p.user_message_revision<1||
 !Number.isSafeInteger(p.goal_revision)||p.goal_revision<0||
 (p.goal_event_id!==null&&!validUuid(p.goal_event_id))||
 !Number.isSafeInteger(p.duration_hours)||p.duration_hours!==hours||hours<1||hours>12||
 !/^[a-f0-9]{64}$/.test(p.signature||''))return null;
 return timingSafeEqual(Buffer.from(p.signature,'hex'),Buffer.from(mac(db.url,p,db.secretKey),'hex'))?p:null;
}
