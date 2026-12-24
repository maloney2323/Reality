const f=document.getElementById('auth'), s=document.getElementById('status'), logout=document.getElementById('logout');
const endpoint='/api/reality/personal-session';
async function request(options={}) {
 const r=await fetch(endpoint,{credentials:'same-origin',cache:'no-store',redirect:'error',...options});
 if(!r.ok)throw Error(String(r.status)); return r.json();
}
function show(yes) {
 f.hidden=yes;logout.hidden=!yes;
 s.textContent=yes?'Reality sign-in verified. OSC is not installed; there are no approvals or findings on this Preview.':'Sign in with your existing Reality credentials.';
}
try{const x=await request();show(x.authenticated===true);}catch{s.textContent='Reality sign-in is not available on this Preview.';}
f.addEventListener('submit',async e=>{
 e.preventDefault();
 const btn=f.querySelector('button');buttonState(true);
 function buttonState(v){btn.disabled=v;}
 try{
 const credentials=new FormData(f);
 const x=await request({method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email:credentials.get('email'),password:credentials.get('password')})});
 f.reset();
 if(x.authenticated!==true)throw Error('SIGN_IN_UNCONFIRMED');
 const checked=await request();if(checked.authenticated!==true)throw Error('SIGN_IN_UNCONFIRMED');show(true);
 }catch(e2){f.reset();s.textContent=e2.message==='401'?'Reality didn’t accept those credentials.':'Reality sign-in could not be verified.';}
 finally{buttonState(false);}
});
logout.addEventListener('click',async()=>{try{await request({method:'DELETE'});show(false);}catch{s.textContent='Sign-out could not be verified.';}});
