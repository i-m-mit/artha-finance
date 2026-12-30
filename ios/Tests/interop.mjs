import {readFileSync,writeFileSync,mkdtempSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {execFileSync} from 'node:child_process'
import {webcrypto} from 'node:crypto'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'
import {openStore} from '../../sqlite.mjs'
import Ledger from '../../dist/ledger.js'
import Planner from '../../dist/planner.js'

const app = readFileSync('dist/app.js','utf8')
const features = readFileSync('dist/features.js','utf8')
const validate = runInNewContext(app.match(/const currencies=.*/)[0]+'\n'+features.slice(features.indexOf('function validate(data)'))+'\nvalidate',{Planner,parseTags:Ledger.parseTags,sum:Ledger.sum})
const db = Planner.upgrade(Ledger.sample(new Date(2026,11,15)))
db.schedules.push({id:'monthly',entry:{name:'Coffee',account:'cash',type:'Expense',amount:12000,date:'2027-01-31',cat:'Food & dining',note:'#trip'},next:'2027-01-31',frequency:'Monthly',anchor:31})
const trial=Planner.subscriptionData(null,9000,'Quarterly',true,'2026-12-01')
db.schedules.push({...db.schedules[0],id:'trial',next:'2027-02-01',anchor:1,paused:false,frequency:'Yearly',
  subscription:Planner.subscriptionData(trial,12000,'Yearly',true,'2026-12-30')})
const stopped=structuredClone(db.schedules[1])
stopped.id='stopped'
Planner.cancelSubscription(stopped,'2026-12-31')
db.schedules.push(stopped)
assert.throws(()=>validate({...db,schedules:[{...stopped,paused:false}]}))
assert.throws(()=>validate({...db,schedules:[{...stopped,frequency:'Once'}]}))
db.views.push({name:'Search',id:'v',filters:{q:'coffee'}})
db.bills.push({name:'Card',id:'c',date:'2027-01-31',amount:10000,anchor:31,repeat:'Monthly'})
db.loans.push({id:'l',name:'Example',kind:'Borrowed',amount:5000,date:'',payments:[]})
validate(db)
const key=await webcrypto.subtle.importKey('raw',Uint8Array.from({length:32},(_,i)=>i),'AES-GCM',false,['encrypt','decrypt'])
const iv=webcrypto.getRandomValues(new Uint8Array(12))
const data=await webcrypto.subtle.encrypt({name:'AES-GCM',iv},key,Buffer.from(JSON.stringify(db)))
const folder=mkdtempSync(join(tmpdir(),'artha-test-'))
try {
  const input=join(folder,'web'),output=join(folder,'phone')
  const store=await openStore(folder)
  const id=Buffer.from(await webcrypto.subtle.digest('SHA-256',Uint8Array.from({length:32},(_,i)=>i))).toString('base64')
  assert.ok(await store.write(id,{version:0,iv:Buffer.from(iv).toString('base64'),data:Buffer.from(data).toString('base64')}))
  writeFileSync(input,JSON.stringify(await store.read(id)))
  execFileSync(process.argv[2],[input,output],{stdio:'inherit'})
  const upload=JSON.parse(readFileSync(output))
  assert.ok(await store.write(id,upload))
  assert.equal(await store.write(id,upload),false)
  const result=await store.read(id)
  assert.equal(result.version,2)
  const plain=await webcrypto.subtle.decrypt({name:'AES-GCM',iv:Buffer.from(result.iv,'base64')},key,Buffer.from(result.data,'base64'))
  const next=validate(JSON.parse(Buffer.from(plain)))
  assert.equal(next.schedules[0].next,'2027-02-28')
  assert.deepEqual(next.schedules.slice(1).map(s=>s.subscription),db.schedules.slice(1).map(s=>s.subscription))
  assert.equal(Planner.subscriptions(next).monthly,1000)
  assert.equal(next.rows.at(-1).note,'#holiday')
  assert.deepEqual(next.rows.slice(0,-1),db.rows)
  assert.deepEqual(next.bills,db.bills)
  assert.deepEqual(next.loans,db.loans)
  console.log('Encrypted browser → Swift → browser round trip passed')
} finally {rmSync(folder,{recursive:true,force:true})}

// Exercise the actual Swift URLSession client against an isolated loopback
// server. Never start a LAN listener or consult the user's personal key.
const {spawn,execFile}=await import('node:child_process')
const {promisify}=await import('node:util')
const {once}=await import('node:events')
const {createInterface}=await import('node:readline')
const {readdirSync,copyFileSync}=await import('node:fs')
const temp=mkdtempSync(join(tmpdir(),'artha-phone-'))
const server=spawn(process.execPath,['server.mjs'],{env:{
  PATH:process.env.PATH,HOST:'127.0.0.1',PORT:'0',ARTHA_VAULT_DIR:temp,ARTHA_PHONE_HTTP:'1'
},stdio:['ignore','pipe','inherit']})
try {
  const lines=createInterface({input:server.stdout})
  let origin
  for await(const line of lines){
    if(line.startsWith('http://127.0.0.1:')){origin=line;break}
  }
  assert.ok(origin)
  const store=await openStore(temp)
  const secret=Buffer.from(await store.localKey(),'base64')
  const id=Buffer.from(await webcrypto.subtle.digest('SHA-256',secret)).toString('base64')
  const aes=await webcrypto.subtle.importKey('raw',secret,'AES-GCM',false,['encrypt','decrypt'])
  const iv=webcrypto.getRandomValues(new Uint8Array(12))
  const body=await webcrypto.subtle.encrypt({name:'AES-GCM',iv},aes,Buffer.from(JSON.stringify(Planner.upgrade(Ledger.blank()))))
  assert.ok(await store.write(id,{version:0,iv:Buffer.from(iv).toString('base64'),data:Buffer.from(body).toString('base64')}))
  const path=join(temp,'test-key')
  writeFileSync(path,secret,{mode:0o600})
  const {stdout}=await promisify(execFile)(process.argv[2],['--phone-test',origin,path],{timeout:45000})
  assert.match(stdout,/Native HTTP sync checks passed/)
  const result=await store.read(id)
  assert.equal(result.version,3)
  const plain=await webcrypto.subtle.decrypt({name:'AES-GCM',iv:Buffer.from(result.iv,'base64')},aes,Buffer.from(result.data,'base64'))
  assert.equal(validate(JSON.parse(Buffer.from(plain))).rows[0].name,'Phone edit')
  const backups=readdirSync(temp).filter(name=>name.includes('.before-phone-'))
  assert.equal(backups.length,1)
  const recovered=await openStore(join(temp,'recovered'))
  copyFileSync(join(temp,backups[0]),recovered.file)
  assert.equal((await recovered.read(id)).version,1)
  console.log('Native phone-first pairing, pre-pair backup, two-way sync and stale-write checks passed')
}finally{
  if(server.exitCode===null&&server.signalCode===null){
    const closed=once(server,'close')
    server.kill()
    await closed
  }
  rmSync(temp,{recursive:true,force:true})
}
