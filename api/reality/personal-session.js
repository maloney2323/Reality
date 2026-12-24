import {privateChatConfig,authenticatedChatSession,loginChat,logoutChat,assertSameOrigin} from '../../src/reality-private-chat-auth-v0.1.js';
export const maxDuration=45;
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 try{
  // Separate Preview on its generated URL only; never accept a shared alias.
  if(process.env.VERCEL_ENV!=='preview'||process.env.VERCEL_GIT_COMMIT_REF!=='dot/osc-auth-preview-20261224'||
   process.env.REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF!=='txqgqqievsttobujcsli'||
   !process.env.VERCEL_URL||req.headers?.host!==process.env.VERCEL_URL)
   return res.status(404).json({error:'OSC_PREVIEW_AUTH_UNAVAILABLE'});
  privateChatConfig();
  if(req.method==='OPTIONS')return res.status(204).end();
  if(req.method==='GET'){
   const session=await authenticatedChatSession(req,res);
   return res.status(200).json({authenticated:Boolean(session)});
  }
  if(req.method==='POST'){
   if(!String(req.headers?.['content-type']||'').includes('application/json'))
    return res.status(415).json({error:'JSON_REQUIRED'});
   const result=await loginChat(req,res);
   return res.status(200).json(result);
  }
  if(req.method==='DELETE'){
   assertSameOrigin(req);
   const result=await logoutChat(req,res);
   return res.status(200).json(result);
  }
  return res.status(405).setHeader('Allow','GET, POST, DELETE, OPTIONS').json({error:'METHOD_NOT_ALLOWED'});
 }catch(e){
  // Log only the safe failure classification. Never log passwords, email,
  // tokens, provider response bodies, or the sealed session cookie.
  if(req.method==='POST'||req.method==='GET'){
   const code=String(e?.message||'');
   const safe=/^(?:CHAT_|PRIVATE_CHAT_)[A-Z0-9_]{3,90}$/.test(code)?
    code:'CHAT_SESSION_UNAVAILABLE';
   // Log only an error category, never owner email, password, cookies,
   // tokens, or provider response bodies. Distinguish a service outage
   // from a configuration mismatch without changing authentication rules.
   console.warn(req.method==='POST'?
    'REALITY_PREVIEW_SIGN_IN_RESULT':
    'REALITY_PREVIEW_SESSION_READBACK_FAILED',safe);
  }
  return res.status(e.status||503).json({error:e.message||'CHAT_SESSION_UNAVAILABLE'});
 }
}
