const panel=document.getElementById('realityCeoQualificationApproval');
if(panel){
 const note=panel.querySelector('[data-ceo-review-note]'),button=panel.querySelector('button');
 const url='/api/reality/ceo-deadline-review-approval';
 let proof=null;
 const describe=async()=>{
  try{
   const response=await fetch(url,{credentials:'same-origin',cache:'no-store'});
   if(!response.ok)return;
   const result=await response.json();
   if(result.execution_authorized!==false)return;
   if(result.status==='DECISION_RECORDED'||result.status==='APPROVAL_RECORDED'){
    note.textContent=result.status==='DECISION_RECORDED'?'One advisory CEO decision is recorded. No work was executed.':
     'Approval is recorded. The deadline event will trigger the review without this page.';
    proof=null;button.hidden=true;panel.hidden=false;return;
   }
   const due=new Date(result.due_at);
   if(result.status!=='ONE_REVIEW_READY'||result.approval_scope!=='ONE_ADVISORY_DEADLINE_REVIEW'||
      !/^[a-f0-9]{64}$/.test(result.proof??'')||!/^work:[a-f0-9]{32}$/.test(result.original_work_id??'')||
      !Number.isFinite(due.getTime()))return;
   proof=result.proof;
   note.textContent='Allow one advisory CEO review for work '+result.original_work_id+' at '+due.toLocaleString()+
    '. This cannot start a shift, assign work, or execute anything.';
   button.disabled=false;button.hidden=false;panel.hidden=false;
  }catch{/* unavailable is not permission */}
 };
 button.addEventListener('click',async()=>{
  if(!proof||button.disabled)return;
  button.disabled=true;
  try{
   const response=await fetch(url,{method:'POST',credentials:'same-origin',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({choice:'ONE_ADVISORY_DEADLINE_REVIEW',proof})});
   if(!response.ok)throw Error();
   const result=await response.json();
   if(result.status!=='CEO_APPROVAL_QUEUED_NOT_YET_RECORDED'||result.execution_authorized!==false)throw Error();
   proof=null;
   note.textContent='Your approval was queued. No CEO decision or execution is confirmed yet.';
   button.hidden=true;
  }catch{
   proof=null;button.hidden=true;
   note.textContent='Approval was not confirmed. Reload Reality Chat to check before trying again.';
  }
 });
 void describe();
}
