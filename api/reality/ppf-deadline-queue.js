import {configureHostedDeadline} from '../../src/reality-ppf-isolate-hosted-deadline-v1.js';
import {configureIsolatedUniverseDeadline} from '../../src/reality-ppf-isolated-deadline-host-v1.js';
export default async function handler(req,res){
 if(req.method!=='POST')return res.status(405).end();
 let binding;
 try{binding=process.env.REALITY_ISOLATE_UNIVERSE_DEADLINE_DELIVERY?
  await configureIsolatedUniverseDeadline():configureHostedDeadline();}
 catch{return res.status(503).end();}
 return binding.callback(req,res);
}
