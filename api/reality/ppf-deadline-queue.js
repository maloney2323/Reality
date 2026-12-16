import { configureHostedDeadline } from '../../src/reality-ppf-isolate-hosted-deadline-v1.js';

export default async function handler(req,res){
 if(req.method!=='POST')return res.status(405).end();
 let binding;
 try{binding=configureHostedDeadline();}catch{return res.status(503).end();}
 return binding.callback(req,res);
}
