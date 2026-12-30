import {previewAllowed} from '../../src/preview-guard.mjs';
import {authenticatedChatSession,assertSameOrigin} from '../../src/owner/src/reality-private-chat-auth-v0.1.js';
export const maxDuration=45;
export default historyPermit;
import {historyAction} from '../../src/history-action.mjs';
async function historyPermit(req,res){
 res.setHeader('Cache-Control','private, no-store');
 res.setHeader('X-Content-Type-Options','nosniff');
 try{
  assertSameOrigin(req);
  if(req.method!=='POST'||!previewAllowed(req))return res.status(403).end();
  const session=await authenticatedChatSession(req,res);
  if(!session)return res.status(401).end();
  const out=await historyAction({req,session});
  return res.status(out.http).json(out.body);
 }catch{return res.status(403).json({ok:false})}
}
