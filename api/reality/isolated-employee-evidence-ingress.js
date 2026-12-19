import {EMPLOYEE_SAVE_KIND} from '../../src/reality-isolated-employee-save-continuation-v1.js';
import {configureIsolatedExternalUniverse} from '../../src/reality-isolated-external-universe-host-v1.js';

// This exact isolate-only ingress acknowledges a durable queue parent, not
// completion and not a grant. The database broker revalidates the receipt.
export default async function isolatedEmployeeEvidenceIngress(req,res){
 if(req.method!=='POST')return res.status(405).json({status:'METHOD_NOT_ALLOWED'});
 res.setHeader('Cache-Control','no-store');
 const notice=req.body;
 const authorization=req.headers?.authorization;
 if(!notice||typeof notice!=='object'||Array.isArray(notice)||
    typeof authorization!=='string'||!/^Bearer [a-f0-9]{64}$/.test(authorization))
  return res.status(403).json({status:'EMPLOYEE_EVIDENCE_INGRESS_NOT_ADMITTED'});
 try{
  const host=await configureIsolatedExternalUniverse();
  const accepted=notice.kind===EMPLOYEE_SAVE_KIND?
   await host.enqueueEmployeeSave?.(notice,authorization.slice(7)):
   await host.enqueueEmployeeEvidence?.(notice,authorization.slice(7));
  if(['EMPLOYEE_EVIDENCE_PARENT_ACCEPTED','EMPLOYEE_SAVE_QUEUED_NOT_YET_CONFIRMED'].includes(accepted?.status))
   return res.status(202).json(accepted);
  return res.status(403).json({status:'EMPLOYEE_EVIDENCE_INGRESS_NOT_ADMITTED'});
 }catch{
  return res.status(503).json({status:'EMPLOYEE_EVIDENCE_INGRESS_UNCONFIRMED'});
 }
}
