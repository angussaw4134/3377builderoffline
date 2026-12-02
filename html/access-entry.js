(()=>{
  const admin=new URLSearchParams(location.search).get('migrationAdmin')==='1';
  const form=document.getElementById('entry-form'),key=document.getElementById('entry-key');
  const status=document.getElementById('entry-status'),button=document.getElementById('entry-submit');
  let busy=false;
  if(admin){
    document.getElementById('entry-heading').textContent='Administrator.';
    document.getElementById('entry-description').textContent='Sign in to manage access to this website.';
    document.getElementById('entry-label').textContent='Admin password';
    key.type='password';key.autocomplete='current-password';
    const link=document.getElementById('entry-switch');link.href='/';link.textContent='Back to customer sign in';
  }
  async function post(path,body){
    const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(15000)});
    const result=await r.json();
    if(!r.ok)throw new Error(result.error||'Could not sign in. Try again.');
    return result;
  }
  async function continueSession(token, showWelcome = false){
    await window.OfflineAccess.session(token);
    if (showWelcome) {
      document.documentElement.classList.add('entry-accepted');
      document.getElementById('accepted-title').focus({ preventScroll: true });
      if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
        await new Promise(resolve => setTimeout(resolve, 950));
      }
    }
    location.replace('index.html');
  }
  form.addEventListener('submit',async e=>{
    e.preventDefault();if(busy)return;busy=true;button.disabled=true;status.textContent='Checking accessâ€¦';
    try{
      if(admin){
        const result=await post('/api/admin/login',{pin:key.value});
        sessionStorage.setItem('serverAdminHandoff',result.token);
        const check=await fetch('/admin-ui.js',{method:'HEAD',cache:'no-store'});
        if(!check.ok)throw new Error('Open this website directly in your browser. Cookies are required.');
        location.replace('/?migrationAdmin=1');
      }else{
        const result=await window.OfflineAccess.activate(key.value);
        localStorage.setItem('demoActivationToken',result.token);
        await continueSession(result.token, true);
      }
    }catch(error){status.textContent=error.message;busy=false;button.disabled=false;}
  });
  if(!admin){
    let token='';try{token=localStorage.getItem('demoActivationToken')||'';}catch{}
    if(token){
      busy=true;button.disabled=true;status.textContent='Restoring your accessâ€¦';
      continueSession(token).catch(error=>{status.textContent=error.message;busy=false;button.disabled=false;document.documentElement.classList.remove('entry-restoring');});
    }else{
      document.documentElement.classList.remove('entry-restoring');
    }

  }
})();
