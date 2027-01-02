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
  return {categories,monthKey,shift,sum,period,totals,activityDays,balance,accountStatement,totalBalance,spending,blank,sample,parseTags,tagsFor,tagText}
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
