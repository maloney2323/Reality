import {configureIsolatedExternalUniverse} from '../../src/reality-isolated-external-universe-host-v1.js';

export async function handleCalendarEvidenceNotification(req,res,{configure=configureIsolatedExternalUniverse}={}){
 res.setHeader('Cache-Control','no-store');
 if(req.method!=='POST')return res.status(405).end();
 let host;
 try{host=await configure({mode:'calendar'});}catch{return res.status(404).end();}
 try{
  const result=await host.notify(req.headers);
  return res.status(result.status==='CALENDAR_NOTIFICATION_UNVERIFIED'?404:204).end();
 }catch{return res.status(503).end();}
}

export default function handler(req,res){return handleCalendarEvidenceNotification(req,res);}
