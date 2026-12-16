import {configureIsolatedCeoReview} from '../../src/reality-ceo-isolated-host-v1.js';
export default async function handler(req,res){
 if(req.method!=='POST')return res.status(405).end();
 let host;
 try{host=await configureIsolatedCeoReview();}catch{return res.status(404).end();}
 return host.callback(req,res);
}
