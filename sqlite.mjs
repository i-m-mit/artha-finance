// Use the sqlite3 CLI shipped with macOS so Node 20 needs no native packages.
// SQL is passed on stdin, never in process arguments. All external values are
// encoded as hex literals or checked integers, including legacy vault content.
import {existsSync} from 'node:fs'
import {spawn} from 'node:child_process'
import {mkdir,readFile,writeFile,link,unlink,chmod,rename} from 'node:fs/promises'
import {randomBytes,createHash} from 'node:crypto'
import {join,resolve} from 'node:path'

const literal=value=>"CAST(X'"+Buffer.from(value).toString('hex')+"' AS TEXT)"
export async function openStore(directory){
  const dir=resolve(directory)
  await mkdir(dir,{recursive:true,mode:0o700})
  // Reuse the previous database rather than silently creating an empty ledger.
  const current=join(dir,'artha.sqlite'), legacyFile=join(dir,'folio.sqlite')
  const file=!existsSync(current)&&existsSync(legacyFile)?legacyFile:current
  await writeFile(file,'',{flag:'a',mode:0o600})
  await chmod(file,0o600)

  function query(sql){
    return new Promise((resolve,reject)=>{
      const proc=spawn(process.platform==='darwin'?'/usr/bin/sqlite3':'sqlite3',['-batch','-bail','-init','/dev/null',file])
      let output='',errors=''
      proc.stdout.setEncoding('utf8')
      proc.stdout.on('data',s=>output+=s)
      proc.stderr.on('data',s=>errors+=s)
      proc.on('error',reject)
      proc.stdin.on('error',reject)
      proc.on('close',code=>code?reject(Error(errors||'SQLite failed')):resolve(output.trim()))
      proc.stdin.end('.timeout 5000\n'+sql+'\n')
    })
  }
  await query(`CREATE TABLE IF NOT EXISTS revisions(
    vault TEXT NOT NULL, version INTEGER NOT NULL CHECK(version>0),
    iv TEXT NOT NULL, ciphertext TEXT NOT NULL,
    saved_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(vault,version)
  ) WITHOUT ROWID;`)

  async function localKey(){
    // Keep a stable recovery key for the Mac, independent of browser storage.
    const target=join(dir,'personal.key')
    try{return await readFile(target,'utf8')}catch(e){if(e.code!=='ENOENT')throw e}
    const temp=target+'.'+randomBytes(8).toString('hex')
    await writeFile(temp,randomBytes(32).toString('base64'),{mode:0o600,flag:'wx'})
    try{await link(temp,target)}catch(e){if(e.code!=='EEXIST')throw e}
    finally{await unlink(temp)}
    return readFile(target,'utf8')
  }
  const hash=id=>createHash('sha256').update(id).digest('hex')
  async function read(id){
    const key=hash(id)
    const latest=()=>query(`SELECT json_object('version',version,'iv',iv,'data',ciphertext)
      FROM revisions WHERE vault='${key}' ORDER BY version DESC LIMIT 1;`)
    let found=await latest()
    if(!found){
      // Older installations saved encrypted files named after the vault hash.
      const legacy=await readFile(join(dir,key),'utf8').catch(e=>{if(e.code!=='ENOENT')throw e})
      if(!legacy)return null
      const {iv,data,version}=JSON.parse(legacy)
      if(!Number.isSafeInteger(version)||version<1||typeof iv!=='string'||typeof data!=='string')throw Error('Invalid legacy vault')
      await query(`INSERT OR IGNORE INTO revisions(vault,version,iv,ciphertext)
        VALUES('${key}',${version},${literal(iv)},${literal(data)});`)
      found=await latest()
    }
    return JSON.parse(found)
  }

  async function write(id,{version,iv,data}){
    if(!Number.isSafeInteger(version)||version<0||typeof iv!=='string'||typeof data!=='string')throw Error('Invalid revision')
    const key=hash(id)
    // Atomic compare-and-swap, including when both launchers are running.
    const result=await query(`BEGIN IMMEDIATE;
      INSERT INTO revisions(vault,version,iv,ciphertext)
      SELECT '${key}',${version+1},${literal(iv)},${literal(data)}
      WHERE COALESCE((SELECT MAX(version) FROM revisions WHERE vault='${key}'),0)=${version};
      SELECT changes();
      DELETE FROM revisions WHERE vault='${key}' AND version <=
        (SELECT MAX(version)-6 FROM revisions WHERE vault='${key}');
      COMMIT;`)
    if(result!=='1')return false
    return true
  }
  async function backup(destination=file+'.bak'){
    const tmp=join(dir,'backup-'+randomBytes(8).toString('hex'))
    try{
      await query('VACUUM INTO '+literal(tmp)+';')
      await chmod(tmp,0o600)
      await rename(tmp,destination)
    }finally{await unlink(tmp).catch(()=>{})}
  }
  const backupBeforePairing=()=>backup(file+'.before-phone-'+Date.now()+'-'+randomBytes(4).toString('hex')+'.bak')
  return {read,write,localKey,backup,backupBeforePairing,file}
}
