// Device preferences and screen lock are intentionally excluded from ledger backups.
const storage=localStorage
const lockKey=storagePrefix+'.screenLock'
const syncKey=storagePrefix+'.pair'
let locked=false,authenticating=false
const bytes=n=>crypto.getRandomValues(new Uint8Array(n))
const base64=data=>{
  let result=''
  const view=new Uint8Array(data)
  for(let i=0;i<view.length;i+=8192)result+=String.fromCharCode(...view.subarray(i,i+8192))
  return btoa(result)
}
const decode=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0))
const encode=s=>new TextEncoder().encode(s)
async function pinHash(pin,salt){
  const key=await crypto.subtle.importKey('raw',encode(pin),'PBKDF2',false,['deriveBits'])
  return base64(await crypto.subtle.deriveBits({name:'PBKDF2',salt:decode(salt),iterations:600000,hash:'SHA-256'},key,256))
}
function privacy(){
  if(!crypto.subtle)return modal('App lock','<p>Open Artha over HTTPS or on localhost to set a PIN.</p>')
  const current=JSON.parse(storage.getItem(lockKey))
  const pin=field(current?'Current PIN':'Choose a PIN','pin','','type="password" inputmode="numeric" pattern="[0-9]{6,12}" minlength="6" maxlength="12" placeholder="6–12 digits" required')
  const form=modal('App lock','<p>Locks the screen on this device when you leave Artha. This is a privacy screen, not encryption. Keep a backup and remember your PIN.</p>'+pin+
    (current?btn('lock','Lock now','border'):field('Confirm PIN','repeat','','type="password" inputmode="numeric" required')+
      (window.PublicKeyCredential?'<label class="check"><input name="bio" type="checkbox">Also use a passkey (Face ID where available)</label>':'')),current?'Disable lock':'Enable lock')
  bind(form,async v=>{
    try{
      if(current){
        if(await pinHash(v.pin,current.salt)!==current.hash)return error('Incorrect PIN.')
        storage.removeItem(lockKey)
      }else{
        if(v.pin!==v.repeat)return error('PINs do not match.')
        const config={salt:base64(bytes(16))}
        if(v.bio){
          authenticating=true
          const credential=await navigator.credentials.create({publicKey:{rp:{name:'Artha'},user:{id:bytes(32),name:'Artha screen lock',displayName:'Artha'},challenge:bytes(32),pubKeyCredParams:[{type:'public-key',alg:-7}],authenticatorSelection:{authenticatorAttachment:'platform',userVerification:'required'}}})
          config.credential=base64(credential.rawId)
        }
        config.hash=await pinHash(v.pin,config.salt)
        if(!form.isConnected)return
        storage.setItem(lockKey,JSON.stringify(config))
      }
      dialog.close();notify(current?'Lock disabled':'Lock enabled')
    }catch{error('Could not set up the lock. Try PIN only.')}
    finally{authenticating=false}
  })
}
function lock(){
  const config=JSON.parse(storage.getItem(lockKey))
  if(!config||locked||authenticating)return
  locked=true
  document.body.classList.add('locked')
  dialog.innerHTML='<form><h2>Artha is locked</h2><label>PIN<input name="pin" type="password" inputmode="numeric" required></label><button class="primary">Unlock</button>'+(config.credential?'<button type="button" class="border" id="bio">Use passkey</button>':'')+'<div role="alert"></div></form>'
  dialog.oncancel=e=>e.preventDefault()
  if(!dialog.open)dialog.showModal()
  function unlock(){
    locked=false;dialog.oncancel=null;dialog.close()
    document.body.classList.remove('locked')
    db=load();render();refresh()
  }
  bind($('form'),async v=>{
    if(await pinHash(v.pin,config.salt)===config.hash)unlock()
    else error('Incorrect PIN.')
  })
  if($('#bio'))$('#bio').onclick=async()=>{
    authenticating=true
    try{
      const cred=await navigator.credentials.get({publicKey:{challenge:bytes(32),allowCredentials:[{type:'public-key',id:decode(config.credential)}],userVerification:'required'}})
      if(base64(cred.rawId)===config.credential)unlock()
    }catch{error('Passkey unavailable. Use your PIN.')}
    finally{authenticating=false}
  }
}

// SQLite is authoritative. IndexedDB holds an offline copy and a persistent
// outbox. Commit the body, base version and dirty flag together, even for photos.
const onMac=['localhost','127.0.0.1','[::1]'].includes(location.hostname)
const cacheReady=new Promise((resolve,reject)=>{
  const request=indexedDB.open(storagePrefix+'-offline',1)
  request.onupgradeneeded=()=>request.result.createObjectStore('ledger')
  request.onsuccess=()=>resolve(request.result)
  request.onerror=()=>reject(request.error)
})
let state, syncing=false, saving=false, retry=false, status='Opening SQLite…'
const updates=typeof BroadcastChannel==='function'?new BroadcastChannel(storagePrefix+'-personal'):null
async function cached(){
  const cache=await cacheReady
  return new Promise((resolve,reject)=>{
    const req=cache.transaction('ledger').objectStore('ledger').get('personal')
    req.onsuccess=()=>resolve(req.result)
    req.onerror=()=>reject(req.error)
  })
}
async function commit(base,changes){
  const cache=await cacheReady
  const next={...base,...changes,revision:uid()}
  await new Promise((resolve,reject)=>{
    const tx=cache.transaction('ledger','readwrite')
    const store=tx.objectStore('ledger')
    const req=store.get('personal')
    req.onsuccess=()=>{
      if(req.result?.revision!==base?.revision){tx.abort();return}
      store.put(next,'personal')
    }
    tx.oncomplete=resolve
    tx.onabort=()=>reject(Error('Storage changed or full. Reload before editing.'))
  })
  state=next
  updates?.postMessage(next.revision)
}
function showStatus(text){
  status=text
  if($('#dbStatus'))$('#dbStatus').textContent=text
}
function stateLabel(){
  if(!state?.code)return onMac?'Waiting for SQLite':crypto.subtle?'Local only · Pair with Mac':'Preview · Local only'
  if(state.conflict)return 'Sync paused · Review changes'
  return state.dirty?'Waiting for SQLite':'SQLite · Saved'
}
async function reloadCache(){
  if(mode!=='personal'||locked||saving||syncing||dialog.open)return
  const latest=await cached()
  if(!latest||latest.revision===state?.revision||dialog.open||mode!=='personal'||saving||syncing)return
  state=latest;db=load();filters={};showStatus(stateLabel());render()
}
if(updates)updates.onmessage=reloadCache
async function openPersonal(){
  state=await cached()
  if(!state){
    const old=storage.getItem(storagePrefix+'.personal')
    const pair=JSON.parse(storage.getItem(syncKey))
    const ledger=old?validate(JSON.parse(old)):Planner.upgrade(blank())
    await commit(undefined,{body:JSON.stringify(ledger),code:pair?.code||'',version:pair?.version||0,
      dirty:pair?!!pair.dirty:!!old,conflict:!!pair?.conflict})
    // Do not delete an old browser record before SQLite acknowledges it.
  }
  db=load()
  showStatus(stateLabel())
}
async function savePersonal(message){
  if(saving)return
  saving=true
  showStatus('Saving…')
  const base=state,body=JSON.stringify(db)
  document.body.inert=true
  try{
    await commit(base,{body,dirty:true})
    snapshot=body
    dialog.close();showStatus(stateLabel());render();notify(message)
  }catch(e){
    state=await cached()||base
    db=load();dialog.close();showStatus(stateLabel());render()
    alert('Edit not saved. '+e.message)
  }finally{
    saving=false;document.body.inert=false
  }
  synchronize()
}
function syncPanel(){
  const connected=state?.code&&mode==='personal'
  modal('Sync & backups',`<p>Export a private, unencrypted JSON copy to Files or iCloud Drive.</p>
    ${btn('backup','Export backup','border')}
    ${navigator.share?'<button class="border" type="button" id="share">Share backup</button>':''}
    <h3>SQLite on Mac</h3>
    ${mode!=='personal'?'<p>Switch to personal to use SQLite. Demo records stay in this browser.</p>':
      !crypto.subtle?'<p>Local preview only. Open the HTTPS server to pair this phone with SQLite.</p>':
      `<p id="syncState">${esc(status)}</p>
      ${connected||onMac?'<button class="primary" id="now" type="button">Sync now</button>':''}
      ${connected?'<p>Keep your pairing code secret. Use it on your other device over HTTPS.</p><button class="border" id="showCode" type="button">Show pairing code</button>':
      !onMac?'<label>Pairing code from Mac<input id="join" autocomplete="off" spellcheck="false"></label><button type="button" class="border" id="connect">Connect</button>':''}
      ${connected&&!onMac?'<button class="danger" type="button" id="stop">Disconnect this device</button>':''}`}`)
  if($('#share'))$('#share').onclick=async()=>{
    const file=new File([JSON.stringify(db)],'artha-'+today()+'.json',{type:'application/json'})
    try{await navigator.share({files:[file]})}catch(e){if(e.name!=='AbortError')error('Use Export backup instead.')}
  }
  if($('#connect'))$('#connect').onclick=()=>synchronize('join',$('#join').value.trim())
  if($('#now'))$('#now').onclick=()=>synchronize('manual')
  if($('#showCode'))$('#showCode').onclick=()=>prompt('Keep this code private. Anyone with it can access your ledger.',state.code)
  if($('#stop'))$('#stop').onclick=async()=>{
    if(!syncing&&confirm('Stop syncing and keep the local copy?')){
      await commit(state,{code:'',version:0,dirty:true,conflict:false})
      showStatus(stateLabel());syncPanel()
    }
  }
}
async function synchronize(action='auto',code=''){
  if(mode!=='personal'||!state||locked||saving||!crypto.subtle)return
  if(syncing){retry=true;return}
  if(action==='auto'&&(state.conflict||dialog.open))return
  const base=state
  const changed=()=>locked||mode!=='personal'||state!==base||saving||(action==='auto'&&dialog.open)
  syncing=true
  try{
    code=code||base.code
    if(!code){
      if(!onMac)return
      const res=await fetch('./local-key',{headers:{'X-Artha-Local':'1'},signal:AbortSignal.timeout(5000)})
      if(!res.ok)throw Error('Cannot open Mac database.')
      code=await res.text()
    }
    const raw=decode(code)
    if(raw.length!==32)throw Error('Check your pairing code.')
    const key=await crypto.subtle.importKey('raw',raw,'AES-GCM',false,['encrypt','decrypt'])
    const headers={'X-Artha-Vault':base64(await crypto.subtle.digest('SHA-256',raw))}
    if(base.version)headers['X-Artha-Version']=String(base.version)
    const response=await fetch('./vault',{headers,cache:'no-store',signal:AbortSignal.timeout(15000)})
    if(changed())return
    if(![200,204,304].includes(response.status))throw Error('SQLite unavailable.')
    let version=base.version,body=base.body
    if(response.status===204&&(action==='join'||base.version))throw Error('Ledger not found. Check the server and pairing code.')
    if(response.status===200){
      const remote=await response.json()
      const plain=await crypto.subtle.decrypt({name:'AES-GCM',iv:decode(remote.iv)},key,decode(remote.data))
      body=JSON.stringify(validate(JSON.parse(new TextDecoder().decode(plain))))
      if(changed())return
      if(body!==base.body&&base.dirty){
        if(action==='auto'){
          await commit(base,{code,conflict:true})
          showStatus(stateLabel());notify('Two different ledgers. Review Sync & backups.')
          return
        }
        if(!confirm('This browser and SQLite have different records. Export the browser copy first. Replace it with the SQLite copy? Cancel keeps both.'))return
      }
      version=remote.version
    }else if(base.dirty||response.status===204){
      const iv=bytes(12)
      const data=await crypto.subtle.encrypt({name:'AES-GCM',iv},key,encode(body))
      if(changed())return
      const result=await fetch('./vault',{method:'PUT',headers,body:JSON.stringify({version,iv:base64(iv),data:base64(data)}),signal:AbortSignal.timeout(30000)})
      if(result.status===409){retry=true;return}
      if(!result.ok)throw Error(result.status===413?'Ledger too large. Export a backup.':'Could not write SQLite.')
      version++
      if(result.headers.get('X-Artha-Backup')==='failed')notify('Saved to SQLite, but backup failed.')
      // A new edit can arrive during an upload. Preserve it against the new version.
      if(state!==base&&state?.dirty&&state.version===base.version&&state.code===base.code){
        await commit(state,{code,version});retry=true;return
      }
    }else{
      showStatus(stateLabel())
      if(action==='manual')syncPanel()
      return
    }
    if(state!==base||saving)return
    const legacy=storage.getItem(storagePrefix+'.personal')
    await commit(base,{code,version,body,dirty:false,conflict:false})
    // Never discard edits made in an older tab while this version was open.
    if(legacy&&legacy===storage.getItem(storagePrefix+'.personal')&&
       JSON.stringify(Planner.upgrade(JSON.parse(legacy)))===body){
      storage.removeItem(storagePrefix+'.personal')
    }
    if(storage.getItem(syncKey)&&JSON.parse(storage.getItem(syncKey)).code===code)storage.removeItem(syncKey)
    if(mode!=='personal'||locked)return
    if(body!==snapshot){db=load();filters={};render()}
    showStatus(stateLabel())
    if(action!=='auto'&&dialog.open)syncPanel()
  }catch(e){
    showStatus(base.dirty?'SQLite pending · Saved in browser':'SQLite offline · Browser copy')
    if(action!=='auto'&&dialog.open&&!locked)error(e.message||'Unable to sync.')
  }finally{
    syncing=false
    if(retry){retry=false;setTimeout(()=>synchronize(),250)}
  }
}
async function startWorkspace(){
  document.body.inert=true
  try{
    if(mode==='personal')await openPersonal()
    else db=load()
    render()
    if(!locked&&!storage.getItem(lockKey))await synchronize()
  }catch{
    main.innerHTML='<section>Cannot open the ledger. Existing data has not been replaced. Check browser storage and reload.</section>'
    return
  }finally{document.body.inert=false}
  lock();post()
}
async function refresh(){
  if(locked||document.hidden||dialog.open||saving)return
  await reloadCache()
  await synchronize()
  post()
}
document.documentElement.classList.toggle('dark',storage.getItem(storagePrefix+'.theme')==='dark')
document.addEventListener('visibilitychange',()=>document.hidden?lock():refresh())
window.addEventListener('pagehide',lock)
window.addEventListener('online',refresh)
setInterval(refresh,30000)
if(location.protocol==='https:'&&'serviceWorker' in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>notify('Offline setup unavailable'))
startWorkspace()
