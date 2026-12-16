import {authenticatedChatSession,assertSameOrigin} from '../../src/reality-private-chat-auth-v0.1.js';
import {configureIsolatedCeoReview} from '../../src/reality-ceo-isolated-host-v1.js';

export function bindCeoApprovalRoute({configure=configureIsolatedCeoReview,authenticate=authenticatedChatSession,
 sameOrigin=assertSameOrigin}={}){
 return async function handler(req,res){
  res.setHeader('Cache-Control','private, no-store');
  res.setHeader('X-Content-Type-Options','nosniff');
  if(!['GET','POST'].includes(req.method))return res.status(405).setHeader('Allow','GET, POST').end();
  if(Object.keys(req.query??{}).length)return res.status(400).end();
  try{
   const host=await configure();
   const session=await authenticate(req,res);
   if(!session)return res.status(401).end();
   if(req.method==='GET'){
    const card=await host.card(session);
    return card?res.status(200).json(card):res.status(404).end();
   }
   if(!req.headers?.origin||!/^application\/json(?:;|$)/i.test(req.headers?.['content-type']??''))return res.status(403).end();
   sameOrigin(req);
   const reply=await host.approve(session,req.body);
   return res.status(202).json(reply);
  }catch(e){
   const status=[400,403,404,409].includes(e?.status)?e.status:503;
   return res.status(status).end();
  }
 };
}
export default bindCeoApprovalRoute();
