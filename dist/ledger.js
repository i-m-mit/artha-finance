const Ledger = (() => {
  // Store explicit tags separately so editing a note removes its inline tags.
  function parseTags(input){
    const tags=input.normalize().toLowerCase().split(/[\s,#]+/u).filter(Boolean)
    if(tags.some(t=>!/^[-\p{L}\p{M}\p{N}_]+$/u.test(t)))
      throw Error('Use letters, numbers, underscores or hyphens in hashtags.')
    return [...new Set(tags)]
  }
  function tagsFor(row){
    const inline=String(row.note||'').match(/(?:^|\s)#[\p{L}\p{M}\p{N}_-]+/gu)||[]
    return [...new Set([...(row.tags||[]),...parseTags(inline.join(' '))])]
  }
  const tagText=row=>tagsFor(row).map(tag=>'#'+tag).join(' ')
  const categories = {
    Expense: ['Food & dining','Shopping','Transport','Entertainment','Bills & utilities','Housing','Groceries','Health','Travel','Education','Other'],
    Income: ['Salary','Freelance','Investments','Refunds','Other income']
  }
  const monthKey = date => date.getFullYear()+'-'+String(date.getMonth()+1).padStart(2,'0')
  const shift = (key,n) => {
    const d = new Date(key+'-01T12:00:00')
    d.setMonth(d.getMonth()+n)
    return monthKey(d)
  }
  const sum = rows => rows.reduce((total,row)=>total+row.amount,0)
  const period = (db,key) => db.rows.filter(r=>r.date.startsWith(key))
  // Preserve the filtered list's order, including newest-first within a date.
  function activityDays(rows){
    const days=[]
    for(const row of rows){
      if(days.at(-1)?.date!==row.date)days.push({date:row.date,rows:[],net:0})
      const day=days.at(-1)
      day.rows.push(row)
      day.net+=row.type==='Income'?row.amount:row.type==='Expense'?-row.amount:0
    }
    return days
  }
  function totals(db,key){
    const rows = period(db,key)
    const income = sum(rows.filter(r=>r.type==='Income'))
    const expenses = sum(rows.filter(r=>r.type==='Expense'))
    return {income,expenses,net:income-expenses}
  }
  function balance(db,key,id){
    return db.rows.reduce((value,r)=>{
      if(r.date.slice(0,7)>key) return value
      if(r.to===id) return value+r.amount
      if(r.account!==id) return value
      return value+(r.type==='Income'?r.amount:-r.amount)
    },db.accounts.find(a=>a.id===id).opening)
  }
  // Build a bank-statement view without coupling ledger calculations to the UI.
  // Debit reduces an account balance; credit increases it. Transfers are debit
  // on the source account and credit on the destination account.
  function accountStatement(db,id){
    const account=db.accounts.find(a=>a.id===id)
    if(!account)return null
    const rows=db.rows.filter(r=>r.account===id||r.to===id)
      .sort((a,b)=>a.date.localeCompare(b.date)||String(a.id).localeCompare(String(b.id)))
    let running=account.opening
    const entries=rows.map(row=>{
      const incoming=row.to===id
      const debit=!incoming&&(row.type==='Expense'||row.type==='Transfer')
      const credit=incoming||row.type==='Income'
      running+=credit?row.amount:-row.amount
      return {row,debit:debit?row.amount:0,credit:credit?row.amount:0,balance:running,counterpartId:incoming?row.account:row.to||'',incoming}
    })
    return {account,opening:account.opening,entries,closing:running}
  }
  function buildStatementsPdf(statements,options={}){
    if(!statements||!statements.length)return null
    const currency=options.currency||'INR'
    const accountNames=new Map((options.accounts||[]).map(a=>[a.id,a.name]))
    const exported=options.exported||new Date().toISOString().slice(0,10)
    const includeOverview=Boolean(options.includeOverview)
    const clean=v=>String(v??'')
      .replace(/₹/g,'Rs. ')
      .replace(/[—–−]/g,'-')
      .replace(/·/g,'|')
      .replace(/[‘’]/g,"'")
      .replace(/[“”]/g,'"')
      .replace(/…/g,'...')
      .replace(/\u00a0/g,' ')
      .replace(/[^\x20-\x7e]/g,'?')
    const escPdf=s=>clean(s).replace(/\\/g,'\\\\').replace(/\(/g,'\\(').replace(/\)/g,'\\)')
    const charWidth=(ch,bold)=>{
      if(ch===' '||ch==="'"||ch==='|')return 278
      if('ilI.,:;!'.includes(ch))return bold?278:250
      if('fjrt-()/'.includes(ch))return 333
      if('MW'.includes(ch))return bold?944:889
      if('mw'.includes(ch))return bold?833:722
      if(ch>='A'&&ch<='Z')return bold?722:667
      if(ch>='0'&&ch<='9'||ch==='$')return 556
      return bold?580:520
    }
    const textWidth=(str,size,bold=false)=>{
      let w=0
      for(const ch of clean(str))w+=charWidth(ch,bold)
      return w*size/1000
    }
    const fitText=(str,maxWidth,size,bold=false)=>{
      const s=clean(str)
      if(textWidth(s,size,bold)<=maxWidth)return s
      let out=''
      for(const ch of s){
        if(textWidth(out+'...',size,bold)>maxWidth)break
        out+=ch
      }
      return (out||s.slice(0,1))+'...'
    }
    const prefixes={INR:'INR ',USD:'$',EUR:'EUR ',GBP:'GBP ',CAD:'CA$',AUD:'A$'}
    const pdfMoney=amount=>{
      const sign=amount<0?'-':''
      const prefix=prefixes[currency]||(currency+' ')
      const formatted=(Math.abs(amount)/100).toLocaleString(currency==='INR'?'en-IN':'en-US',{minimumFractionDigits:2,maximumFractionDigits:2})
      return sign+prefix+formatted
    }
    const fmtDate=d=>new Date(d+'T12:00:00').toLocaleDateString('en-GB',{day:'2-digit',month:'short',year:'numeric'})
    const pages=[]
    let ops=[]
    let y=800
    const txt=(x,yy,str,size=10,bold=false,rgb='0.11 0.12 0.16')=>{
      ops.push(`BT /${bold?'F2':'F1'} ${size} Tf ${rgb} rg 1 0 0 1 ${x.toFixed(2)} ${yy.toFixed(2)} Tm (${escPdf(str)}) Tj ET`)
    }
    const txtRight=(xRight,yy,str,size=10,bold=false,rgb='0.11 0.12 0.16')=>{
      const s=clean(str)
      txt(xRight-textWidth(s,size,bold),yy,s,size,bold,rgb)
    }
    const rect=(x,yy,w,h,fillRgb,strokeRgb)=>{
      ops.push(`${fillRgb} rg ${x.toFixed(2)} ${yy.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re f`)
      if(strokeRgb)ops.push(`0.6 w ${strokeRgb} RG ${x.toFixed(2)} ${yy.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re S`)
    }
    const hline=(x1,x2,yy,rgb='0.88 0.89 0.92')=>{
      ops.push(`0.6 w ${rgb} RG ${x1.toFixed(2)} ${yy.toFixed(2)} m ${x2.toFixed(2)} ${yy.toFixed(2)} l S`)
    }
    const drawOverviewHeader=()=>{
      rect(40,y-18,515,22,'0.93 0.92 0.98')
      txt(48,y-11,'ACCOUNT',8,true,'0.38 0.40 0.48')
      txtRight(280,y-11,'OPENING',8,true,'0.38 0.40 0.48')
      txtRight(368,y-11,'DEBITS',8,true,'0.38 0.40 0.48')
      txtRight(456,y-11,'CREDITS',8,true,'0.38 0.40 0.48')
      txtRight(547,y-11,'CLOSING',8,true,'0.38 0.40 0.48')
      y-=22
    }
    const newOverviewPage=(first=false)=>{
      if(ops.length)pages.push(ops)
      ops=[]
      if(first){
        const totalOpening=statements.reduce((s,st)=>s+st.opening,0)
        const totalDebits=statements.reduce((s,st)=>s+st.entries.reduce((a,e)=>a+e.debit,0),0)
        const totalCredits=statements.reduce((s,st)=>s+st.entries.reduce((a,e)=>a+e.credit,0),0)
        const totalClosing=statements.reduce((s,st)=>s+st.closing,0)
        const totalEntries=statements.reduce((s,st)=>s+st.entries.length,0)
        txt(40,800,'ARTHA  |  ALL ACCOUNTS LEDGER',8.5,true,'0.314 0.251 0.812')
        txt(40,778,'Consolidated account statements',18,true)
        txt(40,761,`${statements.length} account${statements.length===1?'':'s'}  |  Currency: ${currency}  |  Exported: ${exported}`,8.5,false,'0.42 0.45 0.52')
        txtRight(555,786,'TOTAL BALANCE',8,true,'0.42 0.45 0.52')
        txtRight(555,766,pdfMoney(totalClosing),15,true,totalClosing<0?'0.78 0.16 0.16':'0.11 0.12 0.16')
        rect(40,702,515,44,'0.965 0.96 0.99','0.88 0.87 0.94')
        const cols=[
          ['OPENING TOTAL',pdfMoney(totalOpening),'0.11 0.12 0.16'],
          ['TOTAL DEBITS',pdfMoney(totalDebits),'0.78 0.16 0.16'],
          ['TOTAL CREDITS',pdfMoney(totalCredits),'0.11 0.50 0.29'],
          ['TRANSACTIONS',String(totalEntries),'0.11 0.12 0.16']
        ]
        cols.forEach(([label,val,color],i)=>{
          const cx=52+i*128
          txt(cx,731,label,7.5,true,'0.42 0.45 0.52')
          txt(cx,714,val,10.5,true,color)
        })
        y=684
      }else{
        txt(40,802,'All Accounts Ledger - Summary (continued)',10,true,'0.314 0.251 0.812')
        txtRight(555,802,`Exported: ${exported}`,8.5,false,'0.42 0.45 0.52')
        y=786
      }
      drawOverviewHeader()
    }
    if(includeOverview){
      newOverviewPage(true)
      for(const st of statements){
        if(y-34<56)newOverviewPage(false)
        const debits=st.entries.reduce((s,e)=>s+e.debit,0)
        const credits=st.entries.reduce((s,e)=>s+e.credit,0)
        txt(48,y-13,fitText(st.account.name,148,9.2,true),9.2,true)
        txt(48,y-25,`${st.account.kind} | ${st.entries.length} entr${st.entries.length===1?'y':'ies'}`,7.8,false,'0.42 0.45 0.52')
        txtRight(280,y-17,pdfMoney(st.opening),8.8,false,'0.25 0.28 0.34')
        txtRight(368,y-17,pdfMoney(debits),8.8,false,debits?'0.78 0.16 0.16':'0.42 0.45 0.52')
        txtRight(456,y-17,pdfMoney(credits),8.8,false,credits?'0.11 0.50 0.29':'0.42 0.45 0.52')
        txtRight(547,y-17,pdfMoney(st.closing),9,true,st.closing<0?'0.78 0.16 0.16':'0.11 0.12 0.16')
        y-=34
        hline(40,555,y)
      }
    }
    const drawTableHeader=()=>{
      rect(40,y-18,515,22,'0.93 0.92 0.98')
      txt(48,y-11,'DATE',8,true,'0.38 0.40 0.48')
      txt(122,y-11,'DESCRIPTION',8,true,'0.38 0.40 0.48')
      txtRight(388,y-11,'DEBIT',8,true,'0.38 0.40 0.48')
      txtRight(468,y-11,'CREDIT',8,true,'0.38 0.40 0.48')
      txtRight(547,y-11,'BALANCE',8,true,'0.38 0.40 0.48')
      y-=22
    }
    for(const statement of statements){
      const {account,opening,entries,closing}=statement
      const totalDebits=entries.reduce((s,e)=>s+e.debit,0)
      const totalCredits=entries.reduce((s,e)=>s+e.credit,0)
      const newPage=(first=false)=>{
        if(ops.length)pages.push(ops)
        ops=[]
        if(first){
          txt(40,800,'ARTHA  |  ACCOUNT STATEMENT',8.5,true,'0.314 0.251 0.812')
          txt(40,778,fitText(account.name,330,18,true),18,true)
          txt(40,761,`${account.kind}  |  Currency: ${currency}  |  Exported: ${exported}`,8.5,false,'0.42 0.45 0.52')
          txtRight(555,786,'CURRENT BALANCE',8,true,'0.42 0.45 0.52')
          txtRight(555,766,pdfMoney(closing),15,true,closing<0?'0.78 0.16 0.16':'0.11 0.12 0.16')
          rect(40,702,515,44,'0.965 0.96 0.99','0.88 0.87 0.94')
          const cols=[
            ['OPENING BALANCE',pdfMoney(opening),'0.11 0.12 0.16'],
            ['TOTAL DEBITS',pdfMoney(totalDebits),'0.78 0.16 0.16'],
            ['TOTAL CREDITS',pdfMoney(totalCredits),'0.11 0.50 0.29'],
            ['ENTRIES',String(entries.length),'0.11 0.12 0.16']
          ]
          cols.forEach(([label,val,color],i)=>{
            const cx=52+i*128
            txt(cx,731,label,7.5,true,'0.42 0.45 0.52')
            txt(cx,714,val,10.5,true,color)
          })
          y=684
        }else{
          txt(40,802,fitText(`${account.name} - Account Statement (continued)`,380,10,true),10,true,'0.314 0.251 0.812')
          txtRight(555,802,`Exported: ${exported}`,8.5,false,'0.42 0.45 0.52')
          y=786
        }
        drawTableHeader()
      }
      newPage(true)
      // Opening balance row
      rect(40,y-30,515,30,'0.98 0.98 0.99')
      txt(122,y-13,'Opening balance',9.5,true)
      txt(122,y-24,'Before recorded transactions',8,false,'0.42 0.45 0.52')
      txtRight(388,y-17,'-',9.5,false,'0.42 0.45 0.52')
      txtRight(468,y-17,'-',9.5,false,'0.42 0.45 0.52')
      txtRight(547,y-17,pdfMoney(opening),9.5,true,opening<0?'0.78 0.16 0.16':'0.11 0.12 0.16')
      y-=30
      hline(40,555,y)
      if(!entries.length){
        txt(48,y-24,'No transactions have been recorded for this account.',9.5,false,'0.42 0.45 0.52')
      }else{
        for(const {row:r,debit,credit,balance:running,counterpartId,incoming} of entries){
          if(y-34<56)newPage(false)
          const other=accountNames.get(counterpartId)||''
          const meta=`${r.type}${other?' | '+(incoming?'From ':'To ')+other:''}${r.cat&&r.cat!=='Transfer'?' | '+r.cat:''}`
          txt(48,y-13,fmtDate(r.date),8.8,false,'0.25 0.28 0.34')
          txt(122,y-13,fitText(r.name,192,9.2,true),9.2,true)
          txt(122,y-25,fitText(meta,192,7.8,false),7.8,false,'0.42 0.45 0.52')
          txtRight(388,y-17,debit?pdfMoney(debit):'-',9,false,debit?'0.78 0.16 0.16':'0.42 0.45 0.52')
          txtRight(468,y-17,credit?pdfMoney(credit):'-',9,false,credit?'0.11 0.50 0.29':'0.42 0.45 0.52')
          txtRight(547,y-17,pdfMoney(running),9,true,running<0?'0.78 0.16 0.16':'0.11 0.12 0.16')
          y-=34
          hline(40,555,y)
        }
      }
    }
    pages.push(ops)
    const totalPages=pages.length
    const encoder=new TextEncoder()
    const pageObjects=[]
    const contentObjects=[]
    const firstPageObjId=5
    pages.forEach((pageOps,idx)=>{
      const footerOps=[
        `0.6 w 0.88 0.89 0.92 RG 40.00 40.00 m 555.00 40.00 l S`,
        `BT /F1 8 Tf 0.42 0.45 0.52 rg 1 0 0 1 40.00 26.00 Tm (Generated by Artha) Tj ET`,
        `BT /F1 8 Tf 0.42 0.45 0.52 rg 1 0 0 1 ${(555-textWidth(`Page ${idx+1} of ${totalPages}`,8)).toFixed(2)} 26.00 Tm (Page ${idx+1} of ${totalPages}) Tj ET`
      ]
      const streamStr=pageOps.concat(footerOps).join('\n')
      const streamBytes=encoder.encode(streamStr)
      const pageId=firstPageObjId+idx*2
      const contentId=pageId+1
      pageObjects.push({id:pageId,body:`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${contentId} 0 R >>`})
      contentObjects.push({id:contentId,streamBytes})
    })
    const kids=pageObjects.map(p=>`${p.id} 0 R`).join(' ')
    const objects=[
      {id:1,body:'<< /Type /Catalog /Pages 2 0 R >>'},
      {id:2,body:`<< /Type /Pages /Kids [ ${kids} ] /Count ${totalPages} >>`},
      {id:3,body:'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>'},
      {id:4,body:'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>'}
    ]
    for(let i=0;i<pageObjects.length;i++)objects.push(pageObjects[i],contentObjects[i])
    const chunks=[encoder.encode('%PDF-1.4\n')]
    const offsets=[0]
    let offset=chunks[0].length
    for(const obj of objects){
      offsets[obj.id]=offset
      if(obj.streamBytes){
        const head=encoder.encode(`${obj.id} 0 obj\n<< /Length ${obj.streamBytes.length} >>\nstream\n`)
        const tail=encoder.encode('\nendstream\nendobj\n')
        chunks.push(head,obj.streamBytes,tail)
        offset+=head.length+obj.streamBytes.length+tail.length
      }else{
        const bytes=encoder.encode(`${obj.id} 0 obj\n${obj.body}\nendobj\n`)
        chunks.push(bytes)
        offset+=bytes.length
      }
    }
    const xrefStart=offset
    let xref=`xref\n0 ${objects.length+1}\n0000000000 65535 f \n`
    for(let id=1;id<=objects.length;id++){
      xref+=String(offsets[id]).padStart(10,'0')+' 00000 n \n'
    }
    const trailer=`trailer\n<< /Size ${objects.length+1} /Root 1 0 R >>\nstartxref\n${xrefStart}\n%%EOF\n`
    chunks.push(encoder.encode(xref+trailer))
    const totalLength=chunks.reduce((s,c)=>s+c.length,0)
    const pdf=new Uint8Array(totalLength)
    let pos=0
    for(const c of chunks){pdf.set(c,pos);pos+=c.length}
    return pdf
  }
  function accountStatementPdf(statement,options={}){
    return buildStatementsPdf(statement?[statement]:[],{...options,includeOverview:false})
  }
  function allAccountsLedgerPdf(db,options={}){
    if(!db||!Array.isArray(db.accounts)||!db.accounts.length)return null
    const statements=db.accounts.map(a=>accountStatement(db,a.id)).filter(Boolean)
    return buildStatementsPdf(statements,{currency:db.currency,accounts:db.accounts,...options,includeOverview:true})
  }
  const totalBalance = (db,key)=>db.accounts.reduce((v,a)=>v+balance(db,key,a.id),0)
  function spending(db,key){
    const expenses = period(db,key).filter(r=>r.type==='Expense')
    return (db.categories||categories).Expense.map(cat=>({cat,amount:sum(expenses.filter(r=>r.cat===cat))})).sort((a,b)=>b.amount-a.amount)
  }
  function blank(){
    return {currency:'INR',accounts:[{id:'cash',name:'Cash',kind:'Cash',opening:0}],rows:[],budgets:{}}
  }
  function sample(now){
    const db=blank()
    db.accounts=[
      {id:'hdfc',name:'HDFC Bank',kind:'Bank',opening:4725080},
      {id:'icici',name:'ICICI Bank',kind:'Bank',opening:3100000},
      {id:'cash',name:'Cash',kind:'Cash',opening:800000}]
    const key=monthKey(now)
    const amounts=[[39000,25000],[51000,32000],[41500,30000],[57000,42500],[45000,37500],[61000,39100],[48000,29500],[62500,38800],[53000,34250],[72000,45000],[65000,49800],[85000,42650]]
    amounts.forEach(([income,expense],i)=>{
      const month=shift(key,i-11)
      const last=i===11?now.getDate():28
      function add(name,amount,c,day,account='hdfc'){
        const type=c<0?'Income':'Expense'
        db.rows.push({id:String(db.rows.length+1),name,amount:amount*100,type,account,cat:categories[type][c<0?-1-c:c],date:month+'-'+String(Math.min(last,Math.max(1,day))).padStart(2,'0')})
      }
      add('Salary',income-12000,-1,1)
      add('Design project',12000,-2,12,'icici')
      const part = n=>Math.round(n*expense/42650)
      add('Electricity bill',part(2400),4,2)
      add('Reliance Digital',part(6350),1,4,'icici')
      add('Food subscription',part(7200),0,6)
      add('Metro pass',part(3220),2,8,'icici')
      add('Movie tickets',part(1800),3,10)
      add('Zomato',part(2550),0,11)
      add('Myntra',part(1850),1,13)
      add('Fuel',part(3350),2,14)
      add('Concert tickets',part(2901),3,15,'icici')
      add('Barbeque Nation',part(3860),0,16)
      add('Pharmacy',part(2010),7,17,'cash')
      add('Uber',part(280),2,last-2,'cash')
      add('Netflix',part(649),3,last-1,'icici')
      add('Amazon',part(2450),1,last)
      add('Swiggy',expense-sum(period(db,month).filter(r=>r.type==='Expense'))/100,0,last)
    })
    db.budgets={'Food & dining':1800000,Shopping:1200000,Transport:800000,Entertainment:600000}
    return db
  }
  return {categories,monthKey,shift,sum,period,totals,activityDays,balance,accountStatement,accountStatementPdf,allAccountsLedgerPdf,totalBalance,spending,blank,sample,parseTags,tagsFor,tagText}
})()
if(typeof module!=='undefined') module.exports=Ledger

// Shared application context during the incremental UI migration. This lives
// in the existing ledger entry point so the no-build-step server keeps serving
// a stable set of assets.
const appStorage=typeof localStorage==='undefined'?null:localStorage
const storagePrefix=appStorage?.getItem('artha.storagePrefix')||
  (appStorage&&Object.keys(appStorage).some(key=>key.startsWith('folio.'))?'folio':'artha')
appStorage?.setItem('artha.storagePrefix',storagePrefix)
let mode=appStorage?.getItem(storagePrefix+'.mode')==='personal'?'personal':'demo'
let snapshot
let db
let page='Overview'
let month=Ledger.monthKey(new Date())
let range=6
let reportYear=String(new Date().getFullYear())
let filters={}
let timer
let accountLedgerId=''
