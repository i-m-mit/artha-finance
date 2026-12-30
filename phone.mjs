import {createHash,createHmac,hkdfSync,timingSafeEqual} from 'node:crypto'
import {isIPv4} from 'node:net'

export function privateIPv4(ip){
  if(!isIPv4(ip))return false
  const [a,b]=ip.split('.').map(Number)
  return a===10 || (a===172&&b>=16&&b<=31) || (a===192&&b===168)
}

export function allowHTTP(socket,phone,enabled){
  if(['127.0.0.1','::1'].includes(socket.remoteAddress))return true
  return phone&&enabled&&privateIPv4(socket.remoteAddress)&&privateIPv4(socket.localAddress)
}

// Native clients sign both directions. Neither the pairing code nor the vault
// identifier used by the browser protocol is sent over the LAN.
const used=new Map()
export function authenticatePhone(req,body,code){
  const key=Buffer.from(code,'base64')
  const nonce=req.headers['x-artha-nonce']
  const signature=req.headers['x-artha-signature']
  const action=req.headers['x-artha-action']
  const version=req.headers['x-artha-version']
  if(key.length!==32 || !/^\d{10}:[0-9A-F-]{36}$/.test(nonce??'') ||
     !/^[A-Za-z0-9+/]{43}=$/.test(signature??'') || !/^\d{1,16}$/.test(version??'') ||
     !(action==='sync'||(action==='seed'&&req.method==='PUT')))return null
  const now=Math.floor(Date.now()/1000)
  const time=Number(nonce.split(':')[0])
  if(Math.abs(time-now)>120 || used.has(nonce))return null
  const signingKey=hkdfSync('sha256',key,'','Artha phone v1',32)
  const mac=(prefix,data)=>createHmac('sha256',signingKey).update(prefix+'\n').update(data).digest()
  const expected=mac(['request',req.method,action,nonce,version].join('\n'),body)
  if(!timingSafeEqual(expected,Buffer.from(signature,'base64')))return null
  for(const [token,expiry] of used)if(expiry<now)used.delete(token)
  used.set(nonce,time+120)
  return {
    id:createHash('sha256').update(key).digest('base64'),
    seed:action==='seed',
    sign:(status,warning,data)=>mac(['response',signature,status,warning].join('\n'),data).toString('base64')
  }
}
