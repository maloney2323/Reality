import {configureIsolatedIndependentOutcomeVerifier,checkIsolatedPublicPpfGitHubTransport} from '../../src/reality-isolated-external-outcome-verifier-host-v1.js';

export default async function handler(req,res) {
 if(req.method==='GET'&&req.query?.preflight==='PPF-RELEASE-01'&&Object.keys(req.query).length===1){
  res.setHeader('Cache-Control','no-store');
  const result=await checkIsolatedPublicPpfGitHubTransport();
  return result?res.status(200).json(result):res.status(404).end();
 }
 if(req.method!=='POST')return res.status(405).end();
 let host;
 try{host=await configureIsolatedIndependentOutcomeVerifier();}catch{return res.status(404).end();}
 return host.callback(req,res);
}
