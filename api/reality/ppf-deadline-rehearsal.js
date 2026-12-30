import { authenticatedChatSession, assertSameOrigin } from '../../src/reality-private-chat-auth-v0.1.js';
import { configureHostedDeadline } from '../../src/reality-ppf-isolate-hosted-deadline-v1.js';

export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 res.setHeader('Content-Security-Policy',"default-src 'none'; form-action 'self'; frame-ancestors 'none'");
 res.setHeader('X-Content-Type-Options','nosniff');
 if(req.method!=='GET'&&req.method!=='POST')return res.status(405).end();
 let route;
 try { route=configureHostedDeadline(); } catch {return res.status(503).send('Isolated deadline rehearsal is not configured.');}
 try {
  const session=await authenticatedChatSession(req,res);
  if(!session)return res.status(401).send('Sign in to Reality on this preview first, using /chat-simple.');
  if(req.method==='POST'){
   if(!req.headers?.origin)return res.status(403).send('A same-origin confirmation is required.');
   assertSameOrigin(req);
   await route.start(session);
   res.setHeader('Location','/api/reality/ppf-deadline-rehearsal');
   return res.status(303).end();
  }
  const status=(await route.status(session))?.status;
  const content=status==='NOT_RECORDED'?
   '<form method="post"><button type="submit">Run one evidence-only deadline test</button></form>':
   status==='OBSERVED'?'<p>One deadline observation is recorded. No work was executed.</p>':
   '<p>The deadline is recorded. The queue test is underway.</p>';
  return res.status(200).setHeader('Content-Type','text/html; charset=utf-8').end(
   '<!doctype html><html lang="en"><meta name="viewport" content="width=device-width"><title>Isolated deadline rehearsal</title><h1>Isolated deadline rehearsal</h1><p>This test only records whether the deadline was observed. It cannot start work or a shift.</p>'+content+'</html>');
 } catch (err){
  if(err?.message==='REHEARSAL_OWNER_SESSION_REQUIRED'||err?.status===403)return res.status(403).end();
  return res.status(503).send('The deadline rehearsal is unavailable. No execution was authorized.');
 }
}
