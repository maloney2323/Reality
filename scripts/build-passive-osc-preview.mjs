import {createHash} from 'node:crypto';
import {mkdir,readFile,readdir,writeFile} from 'node:fs/promises';
const qualified='397abc821acdd37259f3f4e7a4a30f97120979e9';
const input=await Promise.all(['src','sql','patches'].map(async dir=>(await readdir(dir)).sort().map(file=>dir+'/'+file)));
const artifact={};
for(const f of input.flat()){
 const bytes=await readFile(f);artifact[f]=createHash('sha256').update(bytes).digest('hex');
}
if(!artifact['src/bind-existing-reality-osc-host.mjs']||!artifact['sql/reality-osc-current-conversation-v1.sql']||
 !artifact['patches/osc-existing-chat-entrypoints.patch'])throw Error('exact OSC candidate inputs missing');
const out='osc-preview-public';
await mkdir(out,{recursive:true});
const proof={kind:'OSC_PROTECTED_PASSIVE_PREVIEW',qualified_candidate:qualified,package_parent:'8d18b08c51adee306ee3997fbc4cb503341639a6',status:'STAGED_NOT_INSTALLED',
 artifact_digest:createHash('sha256').update(JSON.stringify(artifact)).digest('hex'),
 fixture_run:'51520925258',execution_authorized:false,model_spend_authorized:false,
 hosted_reasoning_enabled:false,installation_approval_ready:false};
await writeFile(out+'/osc-preview-readiness.json',JSON.stringify(proof,null,2)+'\n');
await writeFile(out+'/index.html','<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Reality | Protected OSC staging</title><main><h1>Reality · OSC staging</h1><p>This is a protected installation preflight. OSC is not installed; no provider calls or approvals are enabled here.</p><p><a href="/osc-preview-readiness.json">Read the exact candidate and readiness record</a></p></main></html>');
