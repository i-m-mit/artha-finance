import test from 'node:test'
import assert from 'node:assert/strict'
import {mkdtemp,rm,writeFile,copyFile,mkdir} from 'node:fs/promises'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {createHash} from 'node:crypto'
import {openStore} from './sqlite.mjs'

async function fixture(t){
  const dir=await mkdtemp(join(tmpdir(),'artha-test-'))
  t.after(()=>rm(dir,{recursive:true,force:true}))
  return {dir,store:await openStore(dir)}
}
const first={version:0,data:"test data ' ; --",iv:'test'}
test('SQLite recovers the same key and isolated revisions after reopening',async t=>{
  const {dir,store}=await fixture(t)
  const code=await store.localKey()
  assert.equal(await store.write('one',first),true)
  const next=await openStore(dir)
  assert.equal(await next.localKey(),code)
  assert.deepEqual(await next.read('one'),{...first,version:1})
  assert.equal(await next.read('other'),null)
})
test('two processes cannot overwrite the same base revision',async t=>{
  const {dir,store}=await fixture(t)
  const second=await openStore(dir)
  const results=await Promise.all([store.write('one',first),second.write('one',first)])
  assert.deepEqual(results.sort(),[false,true])
  assert.equal(await second.write('one',{...first,version:4}),false)
  assert.equal((await store.read('one')).version,1)
})
test('backup is a standalone SQLite database; legacy file stays readable',async t=>{
  const {dir,store}=await fixture(t)
  const name=createHash('sha256').update('legacy').digest('hex')
  const legacy={...first,version:7}
  await writeFile(join(dir,name),JSON.stringify(legacy))
  assert.deepEqual(await store.read('legacy'),legacy)
  await store.backup()
  assert.ok(await store.write('legacy',legacy))
  const restore=await fixture(t)
  await copyFile(store.file+'.bak',restore.store.file)
  assert.deepEqual(await restore.store.read('legacy'),legacy)
  assert.equal((await store.read('legacy')).version,8)
})
test('Artha reopens an existing database without creating a second ledger',async t=>{
  const {dir,store}=await fixture(t)
  assert.equal(store.file,join(dir,'artha.sqlite'))
  const key=await store.localKey()
  await store.write('existing',first)
  const oldDir=join(dir,'previous')
  const oldFile=join(oldDir,'folio.sqlite')
  await mkdir(oldDir)
  await copyFile(store.file,oldFile)
  await copyFile(join(dir,'personal.key'),join(oldDir,'personal.key'))
  const reopened=await openStore(oldDir)
  assert.equal(reopened.file,oldFile)
  assert.equal(await reopened.localKey(),key)
  assert.deepEqual(await reopened.read('existing'),{...first,version:1})
})
