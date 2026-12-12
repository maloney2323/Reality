// Authenticated Reality Chat: identify a saved unanswered turn for readback.
// No browser listener, automatic regeneration, or cognition retry.
const UUID=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const REF=/^supabase:reality_chat_messages:[a-f0-9-]{36}$/i;
const MAX_AGE_MS=24*60*60*1000;
export function selectSavedReplyForRecovery({
 conversationId,messages,unansweredRequests,now=Date.now()
}={}){
 if(!UUID.test(conversationId||'')||!Array.isArray(messages)||
    !Array.isArray(unansweredRequests)||messages.length>241||
    unansweredRequests.length>32||!Number.isFinite(now))
  return null;
 const last=messages.at(-1);
 if(last?.role!=='user'||!UUID.test(last.request_id||'')||
    !REF.test(last.source_ref||''))return null;
 const age=now-Date.parse(last.created_at||'');
 if(!Number.isFinite(age)||age<0||age>MAX_AGE_MS)return null;
 const pending=unansweredRequests.find(x=>
  x?.status==='USER_MESSAGE_SAVED_REPLY_NOT_VERIFIED'&&
  x.request_id===last.request_id&&
  x.user_source_ref===last.source_ref);
 if(!pending)return null;
 // Only the latest authenticated saved user turn, not an old turn after
 // subsequent messages, may be identified for read-only lookup.
 return Object.freeze({conversation_id:conversationId,request_id:last.request_id,
  source_ref:last.source_ref,age_ms:age,creates_user_message:false,regeneration_authorized:false,
  execution_authorized:false,installation_authorized:false});
}
