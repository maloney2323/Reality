// Mount inside Reality Chat's existing authenticated thread refresh.
export async function syncOscInlineChatCards({conversation,stillCurrent,requestJson,bubble,api}={}){
 const route=api+'?'+new URLSearchParams({osc_reasoning:'1',conversation_id:conversation});
 const data=await requestJson(route,{signal:AbortSignal.timeout(8000)}).catch(()=>null);
 if(!stillCurrent()||data?.ok!==true||!Array.isArray(data.cards)||data.cards.length>8)return;
 // These are the owner's actual OSC messages, not placeholder findings.
 for(const m of Array.isArray(data.conversations)?data.conversations:[]){
  if(m?.kind!=='OSC_GOVERNED_ADVISORY'||m.channel_id!==conversation||
     m.independently_verified!==false||m.execution_authorized!==false||m.installation_authorized!==false||
     typeof m.message!=='string'||!/^sha256:[a-f0-9]{64}$/.test(m.receipt??''))continue;
  const node=bubble('assistant',m.message);
  const detail=document.createElement('details'),title=document.createElement('summary');
  title.textContent='Why Reality brought this up · advisory, not independently verified';
  const timing=document.createElement('p');timing.textContent=m.why_contact_now;
  detail.append(title,timing);
  const refs=document.createElement('p');refs.textContent='Evidence: '+m.evidence.join(', ');detail.append(refs);
  node.append(detail);
 }
 for(const c of data.cards){
  if(c.maximum_calls!==1||!Number.isInteger(c.maximum_spend_cents)||c.maximum_spend_cents<1||c.maximum_spend_cents>100||
     c.execution_authorized!==false||c.installation_authorized!==false||c.new_source_access_authorized!==false||
     !/^sha256:[a-f0-9]{64}$/.test(c.fingerprint??'')||Date.parse(c.expiresAt)<=Date.now())continue;
  const node=bubble('assistant','Reality requests one read-only reasoning call. Maximum spend: $'+(c.maximum_spend_cents/100).toFixed(2)+'. No work or installation is authorized.');
  const button=document.createElement('button');button.type='button';button.textContent='Approve';
  const state=document.createElement('span');state.setAttribute('aria-live','polite');
  button.addEventListener('click',async()=>{
   if(button.disabled||!stillCurrent()||!node.isConnected||Date.parse(c.expiresAt)<=Date.now())return;
   button.disabled=true;
   try{
    const result=await requestJson(route,{method:'POST',headers:{'content-type':'application/json'},
     body:JSON.stringify({action:'approve',request_id:c.requestId,fingerprint:c.fingerprint,cap_cents:c.maximum_spend_cents}),
     signal:AbortSignal.timeout(10000)});
    if(result?.ok!==true||result.decision?.approved!==true||result.decision.requestId!==c.requestId||
       result.decision.capCents!==c.maximum_spend_cents||result.decision.execution_authorized!==false)
     throw Error('Unconfirmed');
    state.textContent='Approval recorded. Reality will check the quote before reasoning.';
    button.remove();
   }catch{state.textContent='Approval wasn’t confirmed. Refresh Reality Chat before trying again.';}
  });
  node.append(button,state);
 }
}
