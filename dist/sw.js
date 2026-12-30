const cacheName='artha-shell-9'
const paths=['./','./index.html','./ledger.js','./planner.js','./app.js','./features.js','./device.js','./style.css','./icon.png','./manifest.webmanifest']
self.addEventListener('install',event=>event.waitUntil(caches.open(cacheName).then(cache=>cache.addAll(paths))))
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>(k.startsWith('artha-shell-')||k.startsWith('folio-shell-'))&&k!==cacheName).map(k=>caches.delete(k))))))
self.addEventListener('fetch',event=>{
  if(!paths.some(path=>new URL(path,self.registration.scope).href===event.request.url))return
  event.respondWith(caches.match(event.request).then(hit=>hit||fetch(event.request)))
})
