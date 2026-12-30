import {createServer as http} from 'node:http'
import {createServer as https} from 'node:https'
import {existsSync} from 'node:fs'
import {readFile} from 'node:fs/promises'
import {allowHTTP,authenticatePhone,privateIPv4} from './phone.mjs'
import {openStore} from './sqlite.mjs'
import {networkInterfaces} from 'node:os'
import {fileURLToPath} from 'node:url'

const types={'index.html':'text/html','style.css':'text/css','manifest.webmanifest':'application/manifest+json','icon.png':'image/png'}
for(const js of ['app','ledger','planner','features','device','sw'])types[js+'.js']='text/javascript'
const port=Number(process.env.PORT||4173)
const host=process.env.HOST||'127.0.0.1'
// Keep previously configured installations and cached phone clients working.
const config=name=>process.env['ARTHA_'+name]||process.env['FOLIO_'+name]
const header=(req,name)=>req.headers['x-artha-'+name]??req.headers['x-folio-'+name]
const currentDir=fileURLToPath(new URL('./.artha-data/',import.meta.url))
const legacyDir=fileURLToPath(new URL('./.folio-data/',import.meta.url))
const dir=config('VAULT_DIR')||(!existsSync(currentDir)&&existsSync(legacyDir)?legacyDir:currentDir)
const store=await openStore(dir)
const localOnly=['127.0.0.1','::1']
const tls=config('CERT')&&config('KEY')
let backups=Promise.resolve()
const phoneHTTP=process.env.ARTHA_PHONE_HTTP==='1'
async function vault(req,res,phone){
  const local=localOnly.includes(req.socket.remoteAddress)
  if(!tls&&!allowHTTP(req.socket,phone,phoneHTTP))return res.writeHead(403).end()
  if(phone&&!req.headers['x-artha-signature'])return res.writeHead(403).end()
  if(!phone&&!header(req,'vault'))return res.writeHead(404).end()
  if(req.headers['sec-fetch-site']&&req.headers['sec-fetch-site']!=='same-origin')return res.writeHead(403).end()
  if(!['GET','PUT'].includes(req.method))return res.writeHead(405).end()
  let body=Buffer.alloc(0)
  if(req.method==='PUT'){
    const chunks=[]
    let size=0
    for await(const chunk of req){
      size+=chunk.length
      if(size>48*1024*1024)return res.writeHead(413).end()
      chunks.push(chunk)
    }
    body=Buffer.concat(chunks)
  }
  const auth=phone?authenticatePhone(req,body,await store.localKey()):null
  if(phone&&!auth)return res.writeHead(403).end()
  const id=auth?.id??header(req,'vault')
  const end=(status,data='')=>{
    if(auth)res.setHeader('X-Artha-Signature',auth.sign(status,res.getHeader('X-Artha-Backup')??'',data))
    if(data)res.setHeader('Content-Type','application/json')
    res.writeHead(status).end(data)
  }
  if(!id||!(/^[A-Za-z0-9+/]{43}=$/).test(id))return end(404)
  const previous=await store.read(id)
  if(req.method==='GET'){
    if(!previous)return end(204)
    if(header(req,'version')===String(previous.version))return end(304)
    return end(200,JSON.stringify(previous))
  }
  if(!previous&&!local&&!auth?.seed)return end(403)
  let payload
  try{payload=JSON.parse(body)}catch{return end(400)}
  const {iv,data,version}=payload||{}
  if(typeof iv!=='string'||iv.length!==16||typeof data!=='string'||!data||!Number.isSafeInteger(version)||version<0)return end(400)
  if(auth&&String(version)!==req.headers['x-artha-version'])return end(400)
  if(auth?.seed){
    if((previous?.version??0)!==version)return end(409)
    // Preserve a separate snapshot, not the rotating post-write backup.
    try{await store.backupBeforePairing()}catch{return end(507)}
  }
  if(!await store.write(id,payload))return end(409)
  backups=backups.then(()=>store.backup()).catch(()=>{
    console.error('SQLite saved, but automatic backup failed.')
    res.setHeader(!phone&&req.headers['x-folio-vault']?'X-Folio-Backup':'X-Artha-Backup','failed')
  })
  await backups
  end(204)
}
async function handle(req,res){
  res.setHeader('Cache-Control','no-store')
  res.setHeader('X-Content-Type-Options','nosniff')
  res.setHeader('Referrer-Policy','no-referrer')
  res.setHeader('Content-Security-Policy',"default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; frame-ancestors 'self'")
  const name=req.url.split('?')[0].slice(1)||'index.html'
  try{
    if(name==='local-key'){
      // The Mac can recover its own ledger. Never disclose this secret to
      // LAN clients, cross-origin requests or a DNS-rebound Host.
      if(req.method!=='GET'||!localOnly.includes(req.socket.remoteAddress)||
        !['localhost','127.0.0.1','[::1]'].includes(req.headers.host?.replace(/:\d+$/,''))||
        header(req,'local')!=='1'||(req.headers['sec-fetch-site']&&req.headers['sec-fetch-site']!=='same-origin'))
        return res.writeHead(403).end()
      return res.writeHead(200,{'Content-Type':'text/plain'}).end(await store.localKey())
    }
    if(name==='vault'||name==='phone')return await vault(req,res,name==='phone')
    if(!Object.hasOwn(types,name))return res.writeHead(404).end()
    const data=await readFile(new URL('./dist/'+name,import.meta.url))
    res.writeHead(200,{'Content-Type':types[name]}).end(data)
  }catch{res.writeHead(500).end()}
}
const server=tls?https({cert:await readFile(config('CERT')),key:await readFile(config('KEY'))},handle):http(handle)
server.listen(port,host,()=>{
  console.log('SQLite:',store.file)
  const addresses=host==='0.0.0.0'?Object.values(networkInterfaces()).flat().filter(i=>i.family==='IPv4').map(i=>i.address):[host]
  for(const ip of addresses){
    const url=(tls?'https':'http')+'://'+ip+':'+server.address().port
    console.log(url)
    if(!tls&&phoneHTTP&&privateIPv4(ip))console.log('Artha iPhone sync:',url)
  }
})
