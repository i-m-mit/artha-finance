import test from 'node:test'
import assert from 'node:assert/strict'
import {randomBytes,randomUUID,createHmac,hkdfSync} from 'node:crypto'
import {allowHTTP,authenticatePhone,privateIPv4} from './phone.mjs'

test('only private IPv4 LAN addresses qualify for phone HTTP',()=>{
  for(const ip of ['10.0.0.2','192.168.1.200','172.16.0.1','172.31.255.254'])assert.ok(privateIPv4(ip))
  for(const ip of ['127.0.0.1','::1','172.15.0.1','172.32.0.1','192.169.1.1','10.01.0.1',
    '8.8.8.8','169.254.1.2','::ffff:10.0.0.2','localhost'])assert.ok(!privateIPv4(ip))
})

test('LAN HTTP requires the native route, explicit opt-in and two private addresses',()=>{
  const lan={remoteAddress:'192.168.1.10',localAddress:'192.168.1.11'}
  assert.ok(allowHTTP(lan,true,true))
  assert.ok(!allowHTTP(lan,false,true))
  assert.ok(!allowHTTP(lan,true,false))
  assert.ok(!allowHTTP({...lan,remoteAddress:'203.0.113.1'},true,true))
  assert.ok(!allowHTTP({...lan,localAddress:'203.0.113.1'},true,true))
  assert.ok(allowHTTP({remoteAddress:'127.0.0.1'},false,false))
})

test('phone authentication covers action, body, method and revision; responses bind status and backup warning',()=>{
  const secret=randomBytes(32),code=secret.toString('base64')
  const key=hkdfSync('sha256',secret,'','Artha phone v1',32)
  const sign=(...parts)=>createHmac('sha256',key).update(parts.join('\n')).digest('base64')
  const now=Math.floor(Date.now()/1000)
  function headers(time){
    const nonce=time+':'+randomUUID().toUpperCase()
    return {'x-artha-action':'seed','x-artha-version':'3','x-artha-nonce':nonce,
      'x-artha-signature':sign('request','PUT','seed',nonce,3,'payload')}
  }
  const h=headers(now)
  const verify=(overrides={},method='PUT',body='payload')=>authenticatePhone({method,headers:{...h,...overrides}},Buffer.from(body),code)
  assert.equal(verify(headers(now-500)),null)
  assert.equal(verify(headers(now+500)),null)
  assert.equal(verify({'x-artha-action':'sync'}),null)
  assert.equal(verify({'x-artha-version':'4'}),null)
  assert.equal(verify({},'GET'),null)
  assert.equal(verify({},'PUT','other'),null)
  const auth=verify()
  assert.ok(auth.seed)
  assert.equal(auth.sign(204,'failed',''),sign('response',h['x-artha-signature'],204,'failed',''))
  assert.equal(verify(),null)
})
