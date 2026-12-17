import {createHash} from 'node:crypto';
// This one rehearsal binds a verified saved row, not wording or approval.
const fingerprint='b0dd359e90079c7d8fae3874f18f56e61ee0f42ec3415f6ad5603e9703060076';
// Bound to the previously verified owner account; not a secret or a grant.
const scopeOwnerBinding='5e49fa57af8e123c0e5609ee51651eec0f98980574d05d3199711e5279353421';
const project='txqgqqievsttobujcsli';
const uuid=/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
function rehearsalEnvironment({session,env}){
 return env.VERCEL_ENV==='preview'&&env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF===project&&
   session?.config?.url==='https://'+project+'.supabase.co'&&uuid.test(session?.user_id||'');
}
export function isolatedRehearsalReview({session,conversationId,messages,env=process.env}){
 if(!rehearsalEnvironment({session,env})||
    !uuid.test(conversationId||'')||!Array.isArray(messages))return null;
 const prefix='supabase:reality_chat_messages:';
 const matched=messages.filter(m=>m?.role==='user'&&uuid.test(m.request_id||'')&&
   m.source_ref?.startsWith(prefix)&&uuid.test(m.source_ref.slice(prefix.length))&&
   typeof m.text==='string'&&m.text.length<=6000&&createHash('sha256').update(
    [session.user_id,conversationId,m.request_id,m.source_ref,m.text].join('|')).digest('hex')===fingerprint);
 if(matched.length!==1)return null;
 return Object.freeze({...pinnedScope(),request_id:matched[0].request_id,source_ref:matched[0].source_ref});
}
export function directIsolatedRehearsalScope({session,env=process.env}){
 if(!rehearsalEnvironment({session,env})||createHash('sha256')
    .update('reality:rlt-01:scope-owner:v1|'+session.user_id).digest('hex')!==scopeOwnerBinding)return null;
 return pinnedScope();
}
function pinnedScope(){
 return Object.freeze({status:'ISOLATED_REHEARSAL_SCOPE_REVIEW_ONLY',job_id:'RLT-01',
   plan_url:'https://github.com/maloney2323/Reality/blob/31507c66c3593638b75aeddc0d93cefcda064b50/docs/reality-isolated-same-shift-rehearsal-v1.md',
   scope:'One test-only original in the existing isolate. Simulate a lost acknowledgement in the disposable test adapter. Reality must recover the saved receipt without replay and finish the original job on the same shift.',
   finish:'Require an independent final Ledger receipt and outcome returned to Universe. Duplicate delivery must not add a claim, dispatch or receipt. No live #308, production change or release promotion.',
   shift_started:false,execution_authorized:false,installation_authorized:false,signed_approval_ready:false});
}
