// Describe named bindings in the pinned worker. These are hints only.
// The broker alone supplies the eligible set. No parsed text can add a path.
export function describeWorkerImports(workerText,eligible){
 const names=new Map(eligible.map(file=>[file.path,new Set()]));
 for(const match of workerText.matchAll(/^\s*import\s*\{([^{};]+)\}\s*from\s*['"]\.\.\/\.\.\/(src\/[A-Za-z0-9_./-]+\.js)['"]/gm)){
  const target=names.get(match[2]);
  if(!target)continue;
  for(const binding of match[1].split(',')){
   const parsed=/^([A-Za-z_$][\w$]{0,127})(?:\s+as\s+[A-Za-z_$][\w$]*)?$/.exec(binding.trim());
   if(parsed)target.add(parsed[1]);
  }
 }
 return eligible.map(file=>({...file,worker_imports:[...names.get(file.path)].sort()}));
}
