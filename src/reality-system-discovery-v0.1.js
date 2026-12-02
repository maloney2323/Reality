import crypto from 'node:crypto';
import {posix} from 'node:path';
export const SYSTEM_DISCOVERY_VERSION='reality-system-discovery-v0.1';
const REQUIRED=['constitution','capability_gap_detector','governed_cognitive_loop','intelligence_orchestrator','ekr','system_access'];
const PATHS={constitution:'src/reality-constitution.js',capability_gap_detector:'src/reality-capability-gap-detector-v0.1.js',governed_cognitive_loop:'src/reality-governed-cognitive-loop-v0.1.js',intelligence_orchestrator:'src/reality-intelligence-orchestrator-v0.1.js',ekr:'src/reality-ekr-v0.2.js',system_access:'src/reality-governed-system-access-v0.1.js'};
const clone=v=>v==null?v:JSON.parse(JSON.stringify(v));
const stable=v=>v===null||typeof v!=='object'?JSON.stringify(v):Array.isArray(v)?'['+v.map(stable).join(',')+']':'{'+Object.keys(v).sort().map(k=>JSON.stringify(k)+':'+stable(v[k])).join(',')+'}';
const digest=v=>'sha256:'+crypto.createHash('sha256').update(stable(v)).digest('hex');
export function buildSelfModelManifest({sourceTree=[]}={}){
 const byPath=new Map(sourceTree.map(x=>[x.path,x]));
 const components=Object.fromEntries(REQUIRED.map(name=>[name,{path:PATHS[name],present:byPath.has(PATHS[name]),source_sha:byPath.get(PATHS[name])?.sha||null}]));
 return {manifest_version:'reality-self-model-manifest-v0.1',components};
}
export function compareDiscoverySnapshot({current,previous=null}={}){
 if(!current?.commit_sha)throw new Error('CURRENT_SNAPSHOT_REQUIRED');
 if(!previous)return {comparison_status:'BASELINE_REQUIRED',commit_changed:null,added_paths:[],removed_paths:[],changed_paths:[]};
 const c=new Map((current.tree?.paths||[]).map(x=>[x.path,x.sha])),p=new Map((previous.tree?.paths||[]).map(x=>[x.path,x.sha]));
 return {comparison_status:current.commit_sha===previous.commit_sha?'UNCHANGED':'CHANGED',commit_changed:current.commit_sha!==previous.commit_sha,previous_commit_sha:previous.commit_sha,current_commit_sha:current.commit_sha,added_paths:[...c.keys()].filter(x=>!p.has(x)).sort(),removed_paths:[...p.keys()].filter(x=>!c.has(x)).sort(),changed_paths:[...c.keys()].filter(x=>p.has(x)&&p.get(x)!==c.get(x)).sort()};
}
export function buildSystemDiscoveryArtifact({repositoryObservation,selfModel={},previousSnapshot=null,capabilityState={}}={}){
 if(!repositoryObservation?.source?.commit_sha)throw new Error('REPOSITORY_OBSERVATION_REQUIRED');
 const tree=repositoryObservation.tree?.paths||[],manifest=buildSelfModelManifest({sourceTree:tree});
 const comparison=compareDiscoverySnapshot({current:{commit_sha:repositoryObservation.source.commit_sha,tree:{paths:tree}},previous:previousSnapshot});
 const gaps=[];
 const missing=Object.entries(manifest.components).filter(([,v])=>!v.present).map(([k])=>k);
 if(missing.length)gaps.push({gap_id:'SELF_MODEL_COMPONENT_MISSING',severity:'HIGH',evidence:missing,status:'OBSERVED'});
 if(comparison.comparison_status==='BASELINE_REQUIRED')gaps.push({gap_id:'DISCOVERY_SNAPSHOT_BASELINE_MISSING',severity:'MEDIUM',evidence:['No prior snapshot supplied.'],status:'OBSERVED'});
 if(capabilityState?.github?.write===false)gaps.push({gap_id:'GITHUB_RUNTIME_WRITE_AUTHORITY_MISSING',severity:'MEDIUM',evidence:['github.write=false'],status:'OBSERVED'});
 if(capabilityState?.vercel?.read===false)gaps.push({gap_id:'VERCEL_READ_CAPABILITY_MISSING',severity:'MEDIUM',evidence:['vercel.read=false'],status:'OBSERVED'});
 const proposal=gaps.length?{proposal_id:'DISCOVERY-PROPOSAL-'+repositoryObservation.source.commit_sha.slice(0,12),bounded:true,authority:'DISCOVERY_ONLY',proposed_upgrades:gaps.map(g=>({gap_id:g.gap_id,action:g.gap_id==='DISCOVERY_SNAPSHOT_BASELINE_MISSING'?'Establish durable snapshot storage.':g.gap_id==='VERCEL_READ_CAPABILITY_MISSING'?'Provide narrowly scoped Vercel read access.':g.gap_id==='GITHUB_RUNTIME_WRITE_AUTHORITY_MISSING'?'Configure narrowly scoped GitHub write access only after authorization policy exists.':'Inspect the missing Self Model component before proposing implementation.'}))}:null;
 const artifact={discovery_version:SYSTEM_DISCOVERY_VERSION,observed_at:new Date().toISOString(),provenance:{provider:repositoryObservation.provider||'github',repository:repositoryObservation.repository?.full_name||'maloney2323/Reality',ref:repositoryObservation.source.ref||'main',commit_sha:repositoryObservation.source.commit_sha,commit_message:repositoryObservation.source.commit_message||null},source_observation_digest:digest(repositoryObservation),self_model_manifest:manifest,comparison,capability_state:clone(capabilityState),observed_gaps:gaps,proposal,authorization:{status:'NOT_REQUESTED',write_authorized:false,execution_authorized:false},verification:{status:'OBSERVED_NOT_INDEPENDENTLY_VERIFIED',deployment_verified:false,behavior_verified:false}};
 return {artifact,artifact_digest:digest(artifact),persistence:{status:'NOT_PERSISTED',reason:'NO_DURABLE_SNAPSHOT_STORE_CONFIGURED'},next_action:proposal?'PROPOSE':'NO_GAP_OBSERVED'};
}
// Bounded source dependency observation over the existing pinned census. Only
// bytes that hash to the tracked Git blob participate; unresolved dynamic/SQL/
// provider relationships are not inferred. Static candidates are not runtime proof.
export async function inspectPinnedSourceDependencies({sourceTree=[],roots=[],readSource,maxFiles=64}={}){
 if(!Array.isArray(sourceTree)||!Array.isArray(roots)||typeof readSource!=='function'||!Number.isInteger(maxFiles)||maxFiles<1||maxFiles>128)throw Error('DEPENDENCY_INSPECTION_INPUT_REQUIRED');
 const eligible=p=>typeof p==='string'&&/^(?:src\/|api\/reality\/)[a-zA-Z0-9_./-]+\.(?:m?js)$/.test(p)&&!p.split('/').some(x=>x==='..'||x==='.'||!x);
 const byPath=new Map(sourceTree.filter(x=>eligible(x?.path)&&/^[a-f0-9]{40}$/.test(x.sha||'')).map(x=>[x.path,x.sha]));
 const queue=[...new Set(roots.filter(p=>eligible(p)&&byPath.has(p)))],seen=new Set(),inspected=[],unavailable=[],edges=[];
 while(queue.length&&seen.size<maxFiles){
  const path=queue.shift();if(seen.has(path))continue;seen.add(path);
  let source;try{source=await readSource(path);}catch{unavailable.push(path);continue;}
  if(typeof source!=='string'||Buffer.byteLength(source)>524288||crypto.createHash('sha1').update('blob '+Buffer.byteLength(source)+'\0').update(source).digest('hex')!==byPath.get(path)){unavailable.push(path);continue;}
  inspected.push(path);
  // Deliberately limited to literal static/dynamic ESM syntax. These are
  // candidate source references, not parsed semantic dependencies.
  const pattern=/(?:\\bfrom\\s*|\\bimport\\s*(?:\\(\\s*)?)["'](\\.{1,2}\\/[^"'\\r\\n]+)["']/g;
  for(const m of source.matchAll(pattern)){
   const target=posix.normalize(posix.join(posix.dirname(path),m[1]));
   if(!eligible(target))continue;
   const tracked=byPath.has(target);
   edges.push({from:path,to:target,target_in_pinned_tree:tracked});
   if(tracked&&!seen.has(target)&&!queue.includes(target))queue.push(target);
  }
 }
 return Object.freeze({status:'BOUNDED_PINNED_SOURCE_REFERENCE_CANDIDATES',inspected_file_count:inspected.length,
  unavailable_file_count:unavailable.length,pending_file_count:queue.length,inspected_paths:inspected,
  unavailable_paths:unavailable,edges:[...new Map(edges.map(e=>[e.from+'|'+e.to,e])).values()].slice(0,256),
  complete_dependency_graph:false,runtime_connection_verified:false,execution_authorized:false});
}
