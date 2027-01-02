const {categories,monthKey,shift,sum,period,totals,balance,accountStatement,accountStatementPdf,allAccountsLedgerPdf,totalBalance,spending,blank,sample,parseTags,tagsFor,tagText}=Ledger
const $=s=>document.querySelector(s)
const main=$('main'), dialog=$('dialog')
const paths={
  dining:'M4 3v6q0 3 3 3t3-3V3M7 3v18M19 21V3q-5 2-5 11h5',
  bag:'M4 8h16l1 13H3zM8 10V6a4 4 0 0 1 8 0v4',
  car:'M3 17v-6l2-6h14l2 6v6H3zM3 11h18M6 14h1m10 0h1M5 18v2m14-2v2',
  film:'M3 3h18v18H3zM7 3v18M17 3v18M3 12h18M3 7h4m10 0h4M3 17h4m10 0h4',
  bolt:'M14 2 4 14h7l-1 8 10-13h-7z',
  cart:'M2 4h3l3 12h11l3-9H6M10 20a1 1 0 1 1-2 0 1 1 0 1 1 2 0M20 20a1 1 0 1 1-2 0 1 1 0 1 1 2 0',
  heart:'M12 21 4 13C-2 6 7 0 12 7c5-7 14-1 8 6z',
  plane:'M2 10l8-2V4q2-5 4 0v4l8 2v3l-8-1v6l3 2v1l-5-1-5 1v-1l3-2v-6l-8 1z',
  school:'M2 9 12 4l10 5-10 5zM6 12v5q6 5 12 0v-5M22 9v7',
  case:'M3 7h18v14H3zM8 7V3h8v4M3 12h18M12 11v3',
  laptop:'M4 5h16v12H4zM2 20h20',
  refund:'M9 5 3 11l6 6M4 11h10q7 0 7 8',
  cash:'M2 5h20v14H2zM15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0M5 12h.1M19 12h.1',
  tag:'M3 3h9l10 10-9 9L3 12zM8 8h.1',
  user:'M16 8a4 4 0 1 1-8 0 4 4 0 1 1 8 0M4 21v-2a5 5 0 0 1 5-5h6a5 5 0 0 1 5 5v2',
  More:'M4 12h1m6 0h1m6 0h1M4 11h1v2H4zM11 11h1v2h-1zM18 11h1v2h-1z',
  hide:'M3 3l18 18M10 5a12 12 0 0 1 12 7l-3 4M6 6l-4 6q6 10 15 6M9 9a4 4 0 0 0 6 6',
  eye:'M2 12q10-15 20 0-10 15-20 0zM15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0',
  Overview:'M2 11 12 3l10 8M5 9v12h5v-7h4v7h5V9',
  Transactions:'M3 7h17l-4-4 M21 17H4l4 4',
  Budgets:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M18 12a6 6 0 1 1-12 0 6 6 0 1 1 12 0M14 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
  Insights:'M3 20V10h4v10zM10 20V4h4v16zM17 20v-7h4v7z',
  Reports:'M3 3h18v18H3zM7 17v-5m5 5V7m5 10v-8',
  Accounts:'M2 9l10-6 10 6H2z M5 12v6 M10 12v6 M14 12v6 M19 12v6 M2 21h20',
  wallet:'M20 8V5a2 2 0 0 0-2-2L5 6a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1V9a1 1 0 0 0-1-1H4 M21 12h-5a2 2 0 0 0 0 4h5',
  settings:'M9 4l1-2h4l1 2 2 1 2-.2 2 3.5-1.4 2v3.4l1.4 2-2 3.5-2-.2-2 1-1 2h-4l-1-2-2-1-2 .2-2-3.5 1.4-2v-3.4L3 8.3l2-3.5L7 5z M15.5 12a3.5 3.5 0 1 1-7 0 3.5 3.5 0 1 1 7 0',
  calendar:'M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2z M7 3v4m10-4v4M3 10h18',
  renew:'M20 10a8 8 0 0 0-14-4L3 9m0-5v5h5 M4 14a8 8 0 0 0 14 4l3-3m0 5v-5h-5',
  chevron:'M6 9l6 6 6-6',plus:'M12 5v14M5 12h14',close:'M6 6l12 12M6 18L18 6',
  income:'M18 6L6 18M6 6v12h12',expenses:'M6 18L18 6M6 6h12v12',
  up:'M3 17l7-7 4 4 7-8m-7 0h7v7',down:'M3 7l7 7 4-4 7 8m-7 0h7v-7',
  edit:'M4 15L16 3l5 5L9 20l-6 1z M13 6l5 5',
  search:'M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0m-2 5 6 6',
  download:'M12 3v12m-5-5 5 5 5-5M3 16v4h18v-4',
  card:'M3 5h18v14H3zM3 10h18M6 15h4',next:'M9 6l6 6-6 6',prev:'M15 6l-6 6 6 6'
}
const icon=(name,size=18)=>`<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name]}"/></svg>`
const esc=s=>String(s).replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';')
const btn=(action,html,cls='',id='',label='')=>`<button type="button" class="${cls}" data-action="${action}" data-id="${esc(id)}" ${label?'aria-label="'+esc(label)+'" title="'+esc(label)+'"':''}>${html}</button>`
const options=(items,sel)=>items.map(item=>{
  const [v,t]=Array.isArray(item)?item:[item,item]
  return `<option value="${esc(v)}" ${sel===v?'selected':''}>${esc(t)}</option>`
}).join('')
const dateLabel=(key,month='long',year='numeric')=>new Date(key+'-01T12:00:00').toLocaleDateString('en-GB',{month,year:year||undefined})
const today=()=>monthKey(new Date())+'-'+String(new Date().getDate()).padStart(2,'0')
const pages=['Overview','Transactions','Budgets','Insights','Reports']
const currencies={INR:'₹',USD:'$',EUR:'€',GBP:'£',CAD:'CA$',AUD:'A$'}
// Preserve existing offline ledgers, passkeys and preferences in place.
// ── Persistence and notifications ───────────────────────────────────────────
function load(){
  snapshot=mode==="personal"?state.body:localStorage.getItem(storagePrefix+'.demo')
  return Planner.upgrade(snapshot?JSON.parse(snapshot):mode==='demo'?sample(new Date()):blank())
}
window.addEventListener('storage',event=>{
  if(mode==="demo"&&(event.key===storagePrefix+'.'+mode||event.key===null)&&!dialog.open){
    db=load()
    filters={}
    render()
    notify('Updated from another tab')
  }
})
function notify(msg){
  clearTimeout(timer)
  $('#toast').textContent=msg
  $('#toast').className='show'
  timer=setTimeout(()=>$('#toast').className='',3000)
}
function save(msg){
  const scrollY=window.scrollY
  if(mode==="personal")return savePersonal(msg)
  const key=storagePrefix+'.'+mode
  if(localStorage.getItem(key)!==snapshot){
    db=load()
    dialog.close()
    filters={}
    render();window.requestAnimationFrame(()=>window.scrollTo(0,scrollY))
    alert('Another tab changed these records. Your last edit was not saved. Review the latest data and try again.')
    return
  }
  try{
    const next=JSON.stringify(db)
    localStorage.setItem(key,next)
    snapshot=next
  }catch{
    db=load()
    dialog.close()
    render();window.requestAnimationFrame(()=>window.scrollTo(0,scrollY))
    alert('Unable to save. Check your browser storage.')
    return
  }
  dialog.close();render();window.requestAnimationFrame(()=>window.scrollTo(0,scrollY));notify(msg)
}
const money=(value,digits=value%100?2:0)=> hiddenAmounts?'****':(value<0?'−':'')+currencies[db.currency]+(Math.abs(value)/100).toLocaleString(db.currency==='INR'?'en-IN':'en-US',{minimumFractionDigits:digits,maximumFractionDigits:2})
const months=n=>Array.from({length:n},(_,i)=>shift(month,i-n+1))
// Match Badge.category and Badge.account in ios/Artha/Palette.swift.
// Only predefined names reach the SVG and CSS attributes.
const categoryBadges = new Map([
  ['Food & dining',['dining','amber','orange']],
  ['Shopping',['bag','blue','cyan']],
  ['Transport',['car','accent','indigo']],
  ['Entertainment',['film','pink','rose']],
  ['Bills & utilities',['bolt','expense','red']],
  ['Housing',['Overview','purple','violet']],
  ['Groceries',['cart','income','green']],
  ['Health',['heart','expense','rose']],
  ['Travel',['plane','aqua','teal']],
  ['Education',['school','blue']],
  ['Salary',['case','income','mint']],
  ['Freelance',['laptop','accent']],
  ['Investments',['up','income']],
  ['Refunds',['refund','blue']],
  ['Transfer',['Transactions','aqua']],
  ['Others',['More','muted']]
])
const accountBadges = new Map([
  ['Bank',['Accounts','blue']],['Cash',['cash','income']],
  ['Credit card',['card','amber','orange']],['Investment',['up','purple']]
])
const customColors=['blue','pink','income','amber','purple','aqua']
function categoryBadge(name){
  if(categoryBadges.has(name))return categoryBadges.get(name)
  const index=new TextEncoder().encode(name).reduce((n,b)=>(31*n+b)%customColors.length,0)
  return ['tag',customColors[index]]
}
function categoryColor(name){
  const [,ink,fill=ink]=categoryBadge(name)
  return 'var(--'+fill+')'
}
function badge([symbol,ink,fill=ink]){
  return `<span class="avatar" style="--ink:var(--${ink});--fill:var(--${fill})">${icon(symbol,19)}</span>`
}
// ── Overview visualizations ──────────────────────────────────────────────────
function wave(){
  return `<svg class="wave" viewBox="0 0 200 180" aria-hidden="true" fill="none" stroke="white" stroke-opacity=".16" stroke-width="1.2">${Array.from({length:9},(_,i)=>`<ellipse cx="196" cy="196" rx="${56+7*i}" ry="${83+7*i}" transform="rotate(32 196 196)"/>`).join('')}</svg>`
}
function spark(type){
  const values=months(12).map(k=>totals(db,k)[type])
  if(!Math.max(...values))return ''
  const min=Math.min(...values),diff=Math.max(...values)-min||1
  const pts=values.map((v,i)=>[i*10,41-36*(v-min)/diff])
  let d='M'+pts[0]
  pts.slice(1).forEach(([x,y],i)=>d+=` C${x-6} ${pts[i][1]} ${x-4} ${y} ${x} ${y}`)
  return `<svg class="spark ${type}" viewBox="0 0 112 56" aria-hidden="true"><defs><linearGradient id="${type}" x2="0" y2="1"><stop stop-color="currentColor" stop-opacity=".27"/><stop offset="1" stop-color="currentColor" stop-opacity="0"/></linearGradient></defs><path d="${d}V56H0Z" fill="url(#${type})"/><path d="${d}" stroke="currentColor" stroke-width="2.5" fill="none" stroke-linecap="round"/></svg>`
}
function summary(){
  const prev=shift(month,-1),a=totals(db,month),b=totals(db,prev)
  return '<div class="summary">'+[['wallet','Total balance',totalBalance(db,month),totalBalance(db,prev)],['income','Income',a.income,b.income],['expenses','Expenses',a.expenses,b.expenses]].map(([key,title,v,old])=>{
    const change=old?(v-old)/Math.abs(old)*100:null
    const trend=change===null?'No previous data':`<b class="${change===0?'':(change>0)!==(key==='expenses')?'positive':'negative'}">${change?icon(change>0?'up':'down',15):''}${Math.abs(change).toFixed(1)}%</b> vs last month`
    return `<section class="metric ${key}">${key==='wallet'?wave():spark(key)}<h3><span class="circle">${icon(key,19)}</span>${title}</h3><strong>${money(v,2)}</strong><div class="trend">${trend}</div></section>`
  }).join('')+'</div>'
}
function cashflow(){
  const data=months(range).map(key=>({key,...totals(db,key)}))
  const peak=Math.max(10000,...data.flatMap(r=>[r.income,r.expenses]))/100
  const base=10**Math.floor(Math.log10(peak/4))
  const step=[1,1.5,2,2.5,3,4,5,6,8,10].find(x=>x*base*4>=peak)*base
  const tick=v=>hiddenAmounts?'****':currencies[db.currency]+(v>=1e6?v/1e6+'M':v>=1000?v/1000+'k':v)
  return `<section class="cashflow"><div class="heading"><h2>Cash flow</h2><select aria-label="Cash flow period" id="range">${options([3,6,12].map(n=>[n,'Last '+n+' months']),range)}</select></div>
  <div class="legend"><span><i></i>Income</span><span><i></i>Expenses</span></div>
  <div class="plot">${Array.from({length:5},(_,i)=>`<div class="gridline" style="bottom:${i*25}%"><span>${tick(step*i)}</span></div>`).join('')}
  ${data.map(r=>btn('inspect',`<em style="height:${r.income/(step*4)}%"></em><em style="height:${r.expenses/(step*4)}%"></em><span>${dateLabel(r.key,'short',false)}</span><div class="tip">${dateLabel(r.key)}<br>Income: ${money(r.income)}<br>Expenses: ${money(r.expenses)}</div>`,'group',r.key)).join('')}</div></section>`
}
function breakdown(){
  const cats=spending(db,month).filter(c=>c.amount),total=sum(cats)
  const parts=cats.length>5?[...cats.slice(0,4),{cat:'Others',amount:sum(cats.slice(4))}]:cats
  let start=0
  const arcs=parts.map(({cat,amount})=>{
    const length=100*amount/total, gap=parts.length===1?0:Math.min(.65,length/3)
    const arc=`<circle cx="100" cy="100" r="84" stroke="${categoryColor(cat)}" fill="none" stroke-width="30" pathLength="100" stroke-dasharray="${length-gap} ${100-length+gap}" stroke-dashoffset="${-start}" transform="rotate(-90 100 100)"><title>${esc(cat)}: ${money(amount)}</title></circle>`
    start+=length;return arc
  }).join('')
  return `<section class="breakdown"><div class="heading"><h2>Spending by category</h2>${btn('details',icon('next'),'round','','View spending details')}</div>
  <div class="split"><div class="ring"><svg viewBox="0 0 200 200">${arcs||'<circle cx="100" cy="100" r="84" fill="none" stroke="var(--line)" stroke-width="30"/>'}</svg><div>Total spent<strong>${money(total)}</strong></div></div>
  <div class="rank">${parts.map(({cat,amount})=>btn(cat==='Others'?'details':'category',`${badge(categoryBadge(cat))}${esc(cat)}<b>${money(amount)}</b>`,'',cat)).join('')||'No expenses this month'}</div></div></section>`
}
const accountName=id=>db.accounts.find(a=>a.id===id)?.name
function rows(){
  const {q='',cat='',account='',type='',tag='',year='',all=false}=filters
  return [...(all?db.rows:period(db,month))].reverse().filter(r=>
    (!year||r.date.startsWith(year))&&(!cat||cat===r.cat)&&(!account||account===r.account||account===r.to)&&(!type||type===r.type)&&
    (!tag||tagsFor(r).includes(tag))&&
    [r.name,r.cat,accountName(r.account),accountName(r.to)||'',r.note||'',tagText(r)].join(' ').normalize().toLowerCase().includes(q.normalize().toLowerCase()))
    .sort((a,b)=>b.date.localeCompare(a.date))
}
function table(recent=false){
  const list=recent?rows().slice(0,5):rows()
  if(!list.length)return '<div class="empty">No transactions to show.</div>'
  function entryRow(r){
    const tags=tagsFor(r).map(tag=>btn('hashtag','#'+esc(tag),'hashtag',tag)).join('')
    const account=esc(accountName(r.account))+(r.to?' → '+esc(accountName(r.to)):'')
    const category=categoryBadge(r.cat)
    const edit=btn('transaction',esc(r.name),'editRow',r.id,'Edit '+r.name)
    return `<div class="row entry">
      <span class="merchant">${badge(category)}<span>${edit}${tags?'<span class="hashtags">'+tags+'</span>':''}</span></span>
      <span class="transactionCategory"><small class="tag" style="--ink:var(--${category[1]});--fill:${categoryColor(r.cat)}">${esc(r.cat)}</small></span>
      <span class="transactionAccount">${account}</span>
      <span class="transactionDate">${recent?new Date(r.date+'T12:00:00').toLocaleDateString('en-GB',{day:'numeric',month:'short',year:'numeric'}):''}<span class="compactMeta">${recent?' · ':''}${esc(r.cat)} · ${account}</span></span>
      <b class="${r.type==='Income'?'positive':''}">${r.type==='Expense'?'−':r.type==='Income'?'+':''}${money(r.amount,2)}</b>${icon('next',16)}
    </div>`
  }
  if(recent)return '<div class="row labels"><span>Transaction</span><span>Category</span><span>Account</span><span>Date</span><span>Amount</span><span></span></div>'+list.map(entryRow).join('')
  const format=new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'long',year:filters.all?'numeric':undefined})
  return Ledger.activityDays(list).map(day=>
    `<section class="activityDay"><h2>${format.format(new Date(day.date+'T12:00:00'))}<span>${money(day.net)}</span></h2>${day.rows.map(entryRow).join('')}</section>`
  ).join('')
}
const accountOptions=()=>db.accounts.map(a=>[a.id,a.name])
const filter=(key,label,values)=>`<select aria-label="${label}" data-filter="${key}">${options([['',label],...values],filters[key])}</select>`
// ── Transaction and report views ─────────────────────────────────────────────
function transactions(){
  const tags=Planner.tags(db)
  if(filters.tag&&!tags.includes(filters.tag))filters.tag=''
  return `<section>${views()}<div class="filters"><label class="search">${icon('search')}<input id="query" placeholder="Search or #hashtag" value="${esc(filters.q||'')}"></label>
  ${filter('type','All types',['Income','Expense','Transfer'])}${filter('cat','All categories',[...db.categories.Expense,...db.categories.Income,'Transfer'])}
  ${filter('account','All accounts',accountOptions())}
  ${filter('tag','All hashtags',tags.map(t=>[t,'#'+t]))}
  <label class="check"><input id="all" type="checkbox" ${filters.all?'checked':''}>All dates</label>
  ${btn('export',icon('download')+' CSV','border')}${btn('exportXlsx',icon('download')+' Excel','border')}</div></section><div id="results">${table()}</div>`
}
function reportRows(){return db.rows.filter(r=>r.date.startsWith(reportYear)).sort((a,b)=>a.date.localeCompare(b.date))}
function reports(){
  const list=reportRows(),income=list.filter(r=>r.type==='Income').reduce((sum,r)=>sum+r.amount,0),expenses=list.filter(r=>r.type==='Expense').reduce((sum,r)=>sum+r.amount,0),net=income-expenses
  const months=Array.from({length:12},(_,i)=>{const key=reportYear+'-'+String(i+1).padStart(2,'0'),items=list.filter(r=>r.date.startsWith(key));return {label:new Date(key+'-01T12:00:00').toLocaleDateString('en-GB',{month:'short'}),income:items.filter(r=>r.type==='Income').reduce((sum,r)=>sum+r.amount,0),expenses:items.filter(r=>r.type==='Expense').reduce((sum,r)=>sum+r.amount,0),count:items.length}})
  const categories=[...new Set(list.map(r=>r.cat))].map(cat=>{const items=list.filter(r=>r.cat===cat),spent=items.filter(r=>r.type==='Expense').reduce((sum,r)=>sum+r.amount,0);return {cat,spent,income:items.filter(r=>r.type==='Income').reduce((sum,r)=>sum+r.amount,0),count:items.length}}).sort((a,b)=>b.spent-a.spent)
  const maxMonth=Math.max(1,...months.map(m=>Math.max(m.income,m.expenses)))
  const years=[...new Set([String(new Date().getFullYear()),...db.rows.map(r=>r.date.slice(0,4))])].sort().reverse()
  return `<div class="reportDashboard">
    <section class="reportHero"><div><p class="eyebrow">Executive financial review</p><h2>Annual report</h2><p class="reportSub">A banker-style view of income, spending, liquidity and account position.</p></div><div class="reportActions"><select id="reportYear" aria-label="Report year">${options(years,reportYear)}</select>${btn('exportXlsx',icon('download')+' Export annual Excel','primary')}</div></section>
    <div class="reportKpis"><div class="reportKpi"><span>Income</span><strong class="positive">${money(income,2)}</strong><small>${list.filter(r=>r.type==='Income').length} inflows</small></div><div class="reportKpi"><span>Expenses</span><strong class="negative">${money(expenses,2)}</strong><small>${list.filter(r=>r.type==='Expense').length} outflows</small></div><div class="reportKpi"><span>Net cash flow</span><strong class="${net>=0?'positive':'negative'}">${money(net,2)}</strong><small>${income?((net/income)*100).toFixed(1):'0.0'}% retained</small></div><div class="reportKpi"><span>Average monthly spend</span><strong>${money(Math.round(expenses/12),2)}</strong><small>${list.length} transactions</small></div></div>
    <section class="reportPanel"><div class="heading"><div><p class="eyebrow">Liquidity trend</p><h2>Monthly cash flow</h2></div><span class="reportLegend"><i></i>Income <i></i>Expenses</span></div><div class="reportBars">${months.map(m=>`<div class="reportMonth"><div class="reportBarGroup"><b style="height:${Math.max(3,m.income/maxMonth*100)}%" title="Income ${money(m.income)}"></b><b class="expenseBar" style="height:${Math.max(3,m.expenses/maxMonth*100)}%" title="Expenses ${money(m.expenses)}"></b></div><small>${m.label}</small></div>`).join('')}</div></section>
    <div class="reportColumns"><section class="reportPanel"><div class="heading"><div><p class="eyebrow">Concentration</p><h2>Top spending categories</h2></div></div><div class="reportTable">${categories.slice(0,8).map(c=>`<div class="reportLine"><span>${esc(c.cat)}<small>${c.count} transactions</small></span><b>${money(c.spent,2)}</b></div>`).join('')||'<p class="empty">No transactions for this year.</p>'}</div></section><section class="reportPanel"><div class="heading"><div><p class="eyebrow">Position</p><h2>Account balances</h2></div></div><div class="reportTable">${db.accounts.map(a=>`<div class="reportLine"><span>${esc(a.name)}<small>${esc(a.kind)}</small></span><b>${money(balance(db,month,a.id),2)}</b></div>`).join('')}</div></section></div>
    <section class="reportPanel"><div class="heading"><div><p class="eyebrow">Audit trail</p><h2>Annual transaction register</h2></div>${btn('reportYearTransactions',icon('next',16)+'Open transactions','link',reportYear)}</div><p class="reportSub">The Excel export includes every transaction in ${reportYear}, with account movements, signed impact, categories, notes and credit-card position.</p></section>
  </div>`
}
function accounts(){
  const details=a=>{
    const current=balance(db,month,a.id)
    if(a.kind!=='Credit card'||!Number.isSafeInteger(a.creditLimit))return `<b>${money(current,2)}</b>`
    const outstanding=Math.max(0,-current),available=Math.max(0,a.creditLimit-outstanding)
    return `<div class="accountCredit"><b>${money(outstanding,2)}</b><small>${money(available,2)} available of ${money(a.creditLimit,2)}</small></div>`
  }
  return `<section><div class="heading"><h2>Total balance · ${money(totalBalance(db,month),2)}</h2><div class="actions">${db.accounts.length?btn('exportAllLedgersPdf',icon('download')+' Export all PDF','border'):''}${btn('account',icon('plus')+'Add account','border')}</div></div>
  ${db.accounts.map(a=>`<div class="account">${badge(accountBadges.get(a.kind)||['wallet','accent'])}${btn('history','<b>'+esc(a.name)+'</b><span>'+a.kind+'</span>','accountTitle',a.id)}${details(a)}${btn('account',icon('edit'),'round',a.id,'Edit '+a.name)}</div>`).join('')}</section>`
}
// ── Account views ────────────────────────────────────────────────────────────
function accountLedger(){
  const statement=accountStatement(db,accountLedgerId)
  if(!statement)return '<section><p class="empty">Account not found.</p></section>'
  const {account:a,opening,entries,closing}=statement
  const rows=entries.map(({row:r,debit,credit,balance:running,counterpartId,incoming})=>{
    const other=accountName(counterpartId)
    return `<div class="ledgerRow">
      <span class="ledgerDate">${new Date(r.date+'T12:00:00').toLocaleDateString('en-GB',{day:'2-digit',month:'short',year:'numeric'})}</span>
      <span class="ledgerDescription"><b>${btn('transaction',esc(r.name),'editRow',r.id,'Edit '+r.name)}</b><small>${esc(r.type)}${other?' · '+esc(incoming?'From ':'To ')+esc(other):''}${r.cat&&r.cat!=='Transfer'?' · '+esc(r.cat):''}</small></span>
      <span class="ledgerAmount debit">${debit?money(debit,2):'—'}</span>
      <span class="ledgerAmount credit">${credit?money(credit,2):'—'}</span>
      <b class="ledgerBalance ${running<0?'negative':''}">${money(running,2)}</b>
    </div>`
  }).join('')
  return `<section class="ledgerPanel">
    <div class="ledgerHero"><div><p class="eyebrow">Account statement</p><h2>${esc(a.name)}</h2><p class="reportSub">${esc(a.kind)} · Opening balance ${money(opening,2)}</p></div><div class="ledgerCurrent"><span>Current balance</span><strong>${money(closing,2)}</strong></div></div>
    <div class="ledgerTable" role="table" aria-label="${esc(a.name)} account statement">
      <div class="ledgerRow ledgerLabels" role="row"><span>Date</span><span>Description</span><span>Debit</span><span>Credit</span><span>Balance</span></div>
      <div class="ledgerRow openingRow"><span></span><span><b>Opening balance</b><small>Before recorded transactions</small></span><span>—</span><span>—</span><b class="ledgerBalance">${money(opening,2)}</b></div>
      ${rows||'<p class="empty">No transactions have been recorded for this account.</p>'}
    </div>
  </section>`
}
// ── Rendering and forms ──────────────────────────────────────────────────────
function render(){
  document.documentElement.classList.toggle("masked",hiddenAmounts)
  $('nav').innerHTML=[...pages,'More'].map(p=>btn(p,icon(p)+p,(page===p||p==='More'&&extras.includes(page))?'active':'')).join('')
  $('.tools').innerHTML=(mode==='demo'?btn('settings','Demo','demo'):'')+btn('mask',icon(hiddenAmounts?'hide':'eye',21),'round','',hiddenAmounts?'Show amounts':'Hide amounts')+btn('settings',icon('settings',21),'round','','Settings')+btn('settings',icon('user',19),'profile','','Profile and data')
  const actions=page==='Subscriptions'?btn('subscription',icon('plus',20)+'Add subscription','primary'):
    btn('month',icon('calendar')+dateLabel(month)+icon('chevron',15),'border')+btn('transaction',icon('plus',20)+'Add transaction','primary')
  const ledgerActions=page==='Account ledger'?btn('backAccounts',icon('prev')+'Back to accounts','border')+(accountStatement(db,accountLedgerId)?btn('exportLedgerPdf',icon('download')+' Download PDF','border'):'')+btn('transaction',icon('plus',20)+'Add transaction','primary'):actions
  main.innerHTML=`<div class="title"><div><h1>${page==='Account ledger'?'Ledger':page}</h1>${mode==="personal"?btn("sync",'<span id="dbStatus">'+esc(status)+'</span>',"dbBadge"):""}</div><div class="actions">${ledgerActions}</div></div>`+
    (page==='Overview'?summary()+alerts()+'<div class="charts">'+cashflow()+breakdown()+'</div><section class="recent"><div class="heading"><h2>Recent transactions</h2>'+btn('Transactions','View all '+icon('next',15),'link')+'</div>'+table(true)+'</section>':page==='Transactions'?transactions():page==='Budgets'?budgets():page==='Insights'?insights():page==='Reports'?reports():page==='Account ledger'?accountLedger():more())
}
function modal(title,body,submit='',remove=''){
  dialog.innerHTML=`<form><div class="heading"><h2>${title}</h2>${btn('close',icon('close',22),'round','','Close')}</div>${body}<div role="alert"></div>${submit?`<footer>${remove?btn('delete','Delete','danger'):''}${btn('close','Cancel','border')}<button class="primary">${submit}</button></footer>`:''}</form>`
  if(!dialog.open)dialog.showModal()
  dialog.scrollTop=0
  return $('form')
}
const field=(label,key,value='',attrs='required maxlength="60"')=>`<label>${label}<input name="${key}" value="${esc(value)}" ${attrs}></label>`
const amountField=(label,value,negative=false,key='amount')=>field(label+' ('+currencies[db.currency]+')',key,value===undefined?'':value/100,`type="number" min="${negative?-99999999999:0.01}" max="99999999999" step="0.01" placeholder="0.00" required`)
const select=(label,key,values,value)=>`<label>${label}<select name="${key}" required>${options(values,value)}</select></label>`
function bind(form,handler,remove){
  form.onsubmit=e=>{
    e.preventDefault()
    const values=Object.fromEntries(new FormData(form))
    for(const key in values)values[key]=values[key].trim()
    if('name' in values&&!values.name)return error('Enter a name.')
    for(const key of ['amount','creditLimit'])if(values[key])values[key]=Math.round(Number(values[key])*100)
    handler(values)
  }
  if(remove)form.querySelector('[data-action="delete"]').onclick=()=>{
    const confirmForm=modal('Confirm deletion','<p>'+remove.message+'</p>','Delete')
    confirmForm.onsubmit=e=>{e.preventDefault();remove.action();save('Deleted')}
  }
}
function error(message){$('form [role=alert]').textContent=message}
function transaction(id,scheduled=false,subscription=false){
  const series=scheduled?db.schedules.find(s=>s.id===id):null
  const subscriptionMode=subscription||!!series?.subscription
  const row=series?{...series.entry,date:series.next}:db.rows.find(r=>r.id===id)
  const r=row||{type:'Expense',date:month===monthKey(new Date())?today():month+'-01',account:filters.account||db.accounts[0].id,cat:filters.cat}
  const title=subscriptionMode?(series?'Edit subscription':'Add subscription'):scheduled?(series?'Edit schedule':'Schedule transaction'):row?'Edit transaction':'Add transaction'
  const form=modal(title,`
    ${subscriptionMode?'<input type="hidden" name="type" value="Expense">':`<div class="segments">${['Expense','Income','Transfer'].map(t=>`<label><input type="radio" name="type" value="${t}" ${r.type===t?'checked':''}><span>${t}</span></label>`).join('')}</div>`}
    <div class="nameVoice"><div id="entryBadge"></div>${field('Name','name',r.name||'','required maxlength="60" placeholder="e.g. Groceries"')}${btn('voice','Voice','border')}</div>
    <div class="pair">${amountField('Amount',r.amount)}${dateField('Date','date',subscriptionMode&&!series?today():r.date)}</div>
    <div class="pair">${select('Account','account',accountOptions(),r.account)}<div id="target"></div></div>
    ${!row||scheduled?`<div class="pair">${select('Repeat','frequency',subscriptionMode?Planner.frequencies.slice(1):Planner.frequencies,series?.frequency||(scheduled?'Monthly':'Once'))}${dateField('Ends (optional)','end',series?.end||'',true)}</div>
    <label class="check" id="trackPlan"><input type="checkbox" name="track">Track as subscription</label>
    <div id="trialOptions"><label class="check"><input type="checkbox" name="trial" ${series?.subscription?.trial?'checked':''}>Free trial</label>
    <p id="billingHint"></p></div>`:''}
    ${field('Hashtags (optional)','tags',row?tagText({tags:r.tags}):filters.tag?'#'+filters.tag:'','placeholder="#travel #work" aria-describedby="tagHelp"')}
    <p id="tagHelp">Separate tags with spaces or commas, or add #tags in the note.</p>
    ${attachmentField(r)}${field('Note (optional)','note',r.note||'','maxlength="250"')}${mode==='demo'?'<p>Demo mode · Switch to personal in Settings for your own records.</p>':''}`,subscriptionMode?'Save subscription':scheduled?'Save schedule':row?'Save changes':'Add transaction',row&&!subscriptionMode)
  function target(){
    const t=form.elements.type.value
    const other=accountOptions().filter(([a])=>a!==form.elements.account.value)
    if(t!=='Transfer')return $('#target').innerHTML=select('Category','cat',db.categories[t],r.cat)
    if(!other.length)return $('#target').innerHTML='<p>Add another account first.</p>'
    $('#target').innerHTML=select('To account','to',other,r.to)+'<p id="transferHint" class="formHint"></p>'
    const from=db.accounts.find(a=>a.id===form.elements.account.value)
    const to=db.accounts.find(a=>a.id===form.elements.to.value)
    if(from?.kind==='Credit card'||to?.kind==='Credit card')$('#transferHint').textContent='Credit-card payments are transfers, not expenses. The card limit is not recorded as income.'
  }
  function updateBadge(){
    $('#entryBadge').innerHTML=badge(categoryBadge(form.elements.cat?.value || 'Transfer'))
  }
  const receipt=wireAttachment(form,r)
  const repeat=form.elements.frequency
  if(repeat){
    const updatePlan=()=>{
      form.elements.end.disabled=repeat.value==='Once'
      form.elements.end.closest('label').style.visibility=repeat.value==='Once'?'hidden':'visible'
      const {track,trial,date}=form.elements
      track.disabled=subscriptionMode||repeat.value==='Once'||form.elements.type.value!=='Expense'
      $('#trackPlan').style.display=track.disabled?'none':''
      trial.disabled=!subscriptionMode&&(track.disabled||!track.checked)
      $('#trialOptions').hidden=trial.disabled
      date.parentElement.firstChild.textContent=trial.disabled?'Date':trial.checked?'First charge':'Next renewal'
      $('#billingHint').textContent=trial.checked?'Choose a future first charge date. No expense posts during the trial.':'Artha records renewals as expenses. It does not make payments.'
    }
    form.addEventListener('change',updatePlan)
    updatePlan()
  }
  target()
  updateBadge()
  form.onchange=e=>{
    if(e.target.name==='type'||(e.target.name==='account'&&form.elements.type.value==='Transfer'))target()
    if(['type','cat'].includes(e.target.name))updateBadge()
  }
  bind(form,v=>{
    if(v.type==='Transfer'){
      if(!v.to||v.to===v.account)return error('Choose a different destination account.')
      v.cat='Transfer'
    }
    try{v.tags=parseTags(v.tags)}catch(err){return error(err.message)}
    if(receipt.busy)return error('Please wait for the photo to finish loading.')
    if(receipt.data)v.receipt=receipt.data
    const {frequency,end,date,track,trial}=v
    delete v.track
    delete v.trial
    delete v.frequency
    delete v.end
    if(scheduled||(!row&&(frequency!=='Once'||date>today()))){
      if(end&&end<date)return error('End date must be on or after the first date.')
      const schedule={id:id||uid(),next:date,frequency,anchor:series&&series.next===date?series.anchor:Number(date.slice(-2)),end:frequency==='Once'?'':end,entry:v,paused:series?.paused||false}
      if(subscriptionMode||track){
        if(trial&&date<=today())return error('Choose a future first charge date for the trial.')
        schedule.subscription=Planner.subscriptionData(series?.subscription,v.amount,frequency,!!trial,today())
      }
      if(series)Object.assign(series,schedule)
      else db.schedules.push(schedule)
      Planner.postDue(db,today())
      page=schedule.subscription?'Subscriptions':'Schedules'
      filters=schedule.subscription?{status:schedule.subscription.cancelledOn?'cancelled':schedule.paused?'paused':'active'}:{}
      save(schedule.subscription?'Subscription saved':'Schedule saved')
      return
    }
    const entry={...v,id:id||uid()}
    if(row)db.rows[db.rows.indexOf(row)]=entry
    else db.rows.push(entry)
    if(page!=='Transactions'){month=v.date.slice(0,7);filters={}}
    save(row?'Transaction updated':'Transaction added')
  },subscriptionMode?null:series?{message:'End this schedule? Posted transactions will be kept.',action:()=>db.schedules.splice(db.schedules.indexOf(series),1)}:row&&{message:'Delete this transaction and update balances?',action:()=>db.rows.splice(db.rows.indexOf(row),1)})
}
function account(id){
  const a=db.accounts.find(a=>a.id===id)
  const canDelete=a&&db.accounts.length>1&&!Planner.entries(db).some(r=>r.account===id||r.to===id)&&!db.views.some(v=>v.filters.account===id)
  const form=modal(a?'Edit account':'Add account',field('Account name','name',a?.name||'')+select('Type','kind',['Bank','Cash','Credit card','Investment','Other'],a?.kind)+`<div id="creditLimitField">${amountField('Credit limit',a?.creditLimit,false,'creditLimit')}<p>The limit is borrowing capacity, not income. Purchases are expenses; payments should be transfers to this card.</p></div>`+amountField('Opening balance',a?.opening||0,true)+'<p>Opening balances apply before all recorded transactions. Enter outstanding debt as a negative amount.</p>'+(a&&!canDelete?'<p>Only unused accounts can be deleted. Keep at least one account.</p>':''),'Save account',canDelete)
  const limitField=form.elements.creditLimit,limitWrap=$('#creditLimitField')
  const updateLimit=()=>{const visible=form.elements.kind.value==='Credit card';limitWrap.hidden=!visible;limitField.required=visible}
  form.elements.kind.addEventListener('change',updateLimit);updateLimit()
  bind(form,({name,kind,amount,creditLimit})=>{
    if(db.accounts.some(b=>a!==b&&b.name.toLowerCase()===name.toLowerCase()))return error('That account name already exists.')
    if(kind==='Credit card'&&(!creditLimit||creditLimit<=0))return error('Enter a positive credit limit.')
    if(a)Object.assign(a,{name,kind,opening:amount,creditLimit:kind==='Credit card'?creditLimit:undefined})
    else db.accounts.push({id:uid(),name,kind,opening:amount,creditLimit:kind==='Credit card'?creditLimit:undefined})
    save('Account saved')
  },canDelete&&{message:'Delete this account?',action:()=>db.accounts.splice(db.accounts.indexOf(a),1)})
}
// ── Calendar, settings, and exports ──────────────────────────────────────────
function calendar(year=Number(month.slice(0,4))){
  modal('Choose month',`<div class="heading">${btn('year',icon('prev'),'round',Math.max(1900,year-1),'Previous year')}<b>${year}</b>${btn('year',icon('next'),'round',Math.min(9999,year+1),'Next year')}</div><div class="months">${Array.from({length:12},(_,i)=>{
    const k=year+'-'+String(i+1).padStart(2,'0')
    return btn('selectMonth',dateLabel(k,'short',false),k===month?'primary':'border',k)
  }).join('')}</div>${btn('selectMonth','This month','border',monthKey(new Date()))}`)
}
function settings(){
  const demo=mode==='demo'
  const form=modal('Settings',`<div class="mode"><b>${demo?'Demo':'Personal'} workspace</b><p>${demo?'Explore with sample data. Switch to personal to track your own finances separately.':'Check the SQLite status on your dashboard. Export a backup regularly.'}</p>${btn('switch',demo?'Switch to personal':'Explore demo','primary')}</div>
    ${preferences()}
    ${!demo&&onMac&&state?.code?btn('pairingCode','Show pairing code','border'):''}
    ${select('Display currency','currency',Object.entries(currencies).map(([k,v])=>[k,k+' ('+v+')']),db.currency)}
    <p>Changes the currency label without converting amounts.</p>
    <div class="pair">${btn('backup','Export backup','border')}${btn('restore','Restore backup','border')}</div><input hidden id="file" type="file" accept=".json">`,'Save settings')
  bind(form,v=>{db.currency=v.currency;save('Settings saved')})
  $('#file').onchange=async e=>{
    const file=e.target.files[0]
    if(!file)return
    try{
      const data=JSON.parse(await file.text())
      validate(data)
      const confirmForm=modal('Restore backup?',`<p>Replace all ${mode} records with ${data.rows.length} transactions and ${data.accounts.length} accounts? This cannot be undone.</p>`,'Restore')
      bind(confirmForm,()=>{db=data;filters={};save('Backup restored')})
    }catch{error('Invalid Artha backup. Choose a JSON file exported from Settings.')}
  }
}
function download(text,ext){
  const a=document.createElement('a')
  a.href=URL.createObjectURL(new Blob([text],{type:ext==='csv'?'text/csv':'application/json'}))
  a.download='artha-'+mode+'-'+today()+'.'+ext
  a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)
}
const xmlEscape=value=>String(value??'').replace(/[&<>'"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;',"'":'&apos;','"':'&quot;'}[c]))
const excelColumn=n=>{let name='';while(n){const rest=(n-1)%26;name=String.fromCharCode(65+rest)+name;n=Math.floor((n-1)/26)}return name}
function excelCell(value,style=0){
  if(value===null||value===undefined||value==='')return ''
  if(typeof value==='number'&&Number.isFinite(value))return `<c r="${style}" s="${style}"><v>${value}</v></c>`
  return `<c s="${style}" t="inlineStr"><is><t xml:space="preserve">${xmlEscape(value)}</t></is></c>`
}
function excelSheet(rows,freeze=true){
  const body=rows.map((row,index)=>`<row r="${index+1}">${row.map((cell,column)=>{
    const value=cell&&typeof cell==='object'?cell.value:cell
    const style=cell&&typeof cell==='object'?(cell.style||0):0
    const ref=excelColumn(column+1)+(index+1)
    if(value===null||value===undefined||value==='')return ''
    if(typeof value==='number'&&Number.isFinite(value))return `<c r="${ref}" s="${style}"><v>${value}</v></c>`
    return `<c r="${ref}" s="${style}" t="inlineStr"><is><t xml:space="preserve">${xmlEscape(value)}</t></is></c>`
  }).join('')}</row>`).join('')
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0">${freeze?'<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>':''}</sheetView></sheetViews><sheetFormatPr defaultRowHeight="18"/><sheetData>${body}</sheetData></worksheet>`
}
function excelStyles(){
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="₹#,##0.00;[Red]-₹#,##0.00"/><numFmt numFmtId="165" formatCode="0.0%"/></numFmts><fonts count="3"><font><sz val="10"/><name val="Aptos"/></font><font><b/><sz val="10"/><name val="Aptos"/></font><font><b/><sz val="16"/><name val="Aptos Display"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFE8E8F2"/><bgColor indexed="64"/></patternFill></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEDEBFF"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellXfs count="8"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="0" fontId="2" fillId="2" borderId="0"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0"/><xf numFmtId="0" fontId="1" fillId="1" borderId="0"/><xf numFmtId="164" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="165" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="0" fillId="0" borderId="0" applyAlignment="1"><alignment wrapText="1" vertical="top"/></xf></cellXfs></styleSheet>`
}
function crc32(data){
  if(!crc32.table)crc32.table=Array.from({length:256},(_,n)=>{let c=n;for(let k=0;k<8;k++)c=(c&1)?0xedb88320^(c>>>1):c>>>1;return c>>>0})
  let crc=0xffffffff
  for(const byte of data)crc=crc32.table[(crc^byte)&255]^(crc>>>8)
  return (crc^0xffffffff)>>>0
}
function u16(value){return [value&255,(value>>>8)&255]}
function u32(value){return [value&255,(value>>>8)&255,(value>>>16)&255,(value>>>24)&255]}
function xlsxZip(files){
  const encoder=new TextEncoder(),parts=[],central=[];let offset=0
  for(const [name,content] of files){
    const nameBytes=encoder.encode(name),data=typeof content==='string'?encoder.encode(content):content,crc=crc32(data)
    const local=new Uint8Array([0x50,0x4b,0x03,0x04,20,0,0,0,0,0,0,0,0,0,...u32(crc),...u32(data.length),...u32(data.length),...u16(nameBytes.length),0,0,...nameBytes,...data])
    parts.push(local)
    central.push(new Uint8Array([0x50,0x4b,0x01,0x02,20,0,20,0,0,0,0,0,0,0,0,0,...u32(crc),...u32(data.length),...u32(data.length),...u16(nameBytes.length),0,0,0,0,0,0,0,0,0,0,0,0,...u32(offset),...nameBytes]))
    offset+=local.length
  }
  const centralSize=central.reduce((sum,part)=>sum+part.length,0),end=new Uint8Array([0x50,0x4b,0x05,0x06,0,0,0,0,...u16(files.length),...u16(files.length),...u32(centralSize),...u32(offset),0,0])
  return new Blob([...parts,...central,end],{type:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'})
}
function downloadXlsx(blob){
  const a=document.createElement('a'),url=URL.createObjectURL(blob)
  a.href=url;a.download='artha-'+mode+'-'+today()+'.xlsx';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)
}
function exportXlsx(list=rows(),scopeOverride=''){
  const currency=db.currency,balanceKey=scopeOverride?.startsWith('Year ')?reportYear:month,exported=new Date().toISOString().slice(0,10),income=list.filter(r=>r.type==='Income').reduce((sum,r)=>sum+r.amount,0),expenses=list.filter(r=>r.type==='Expense').reduce((sum,r)=>sum+r.amount,0)
  const scope=scopeOverride||(filters.all?'All dates':dateLabel(month)),viewFilters=scopeOverride?'Annual report':([filters.type,filters.cat,filters.account&&accountName(filters.account),filters.tag&&'#'+filters.tag].filter(Boolean).join(' · ')||'All transactions')
  const moneyCell=value=>({value:(value||0)/100,style:4}),header=values=>values.map(value=>({value,style:3})),label=value=>({value,style:2})
  const summary=[
    [{value:'Artha transaction export',style:1}],
    ['Exported on',exported],['Scope',scope],['View filters',viewFilters],['Currency',currency],
    [],[ {value:'Ledger summary',style:2} ],header(['Metric','Amount']),
    ['Transactions',list.length],['Income',moneyCell(income)],['Expenses',moneyCell(expenses)],['Net',moneyCell(income-expenses)],
    [],[{value:'Account balances through '+scope,style:2}],header(['Account','Type','Opening balance','Current balance','Credit limit','Available credit']),
    ...db.accounts.map(a=>{const current=balance(db,balanceKey,a.id),card=a.kind==='Credit card'&&Number.isSafeInteger(a.creditLimit),outstanding=Math.max(0,-current);return [a.name,a.kind,moneyCell(a.opening),moneyCell(current),card?moneyCell(a.creditLimit):'',card?moneyCell(Math.max(0,a.creditLimit-outstanding)):'']}),
    [],[{value:'Category summary',style:2}],header(['Category','Expenses','Income','Net','Transactions','Share of expenses']),
    ...[...new Set(list.map(r=>r.cat))].sort().map(cat=>{const subset=list.filter(r=>r.cat===cat),expense=subset.filter(r=>r.type==='Expense').reduce((sum,r)=>sum+r.amount,0),incomeAmount=subset.filter(r=>r.type==='Income').reduce((sum,r)=>sum+r.amount,0);return [cat,moneyCell(expense),moneyCell(incomeAmount),moneyCell(incomeAmount-expense),subset.length,{value:expenses?expense/expenses:0,style:6}]}),
  ]
  const transactions=[header(['Date','Transaction ID','Description','Type','Category','From account','To account','Amount','Currency','Signed impact','Hashtags','Note','Receipt'])]
  for(const r of list)transactions.push([r.date,r.id,r.name,r.type,r.cat,accountName(r.account),accountName(r.to)||'',moneyCell(r.amount),currency,moneyCell(r.type==='Income'?r.amount:r.type==='Expense'?-r.amount:0),tagText(r),r.note||'',r.receipt?'Attached':''])
  const accounts=[header(['Account','Type','Opening balance','Balance through '+scope,'Credit limit','Available credit','Outstanding card debt'])]
  for(const a of db.accounts){const current=balance(db,balanceKey,a.id),card=a.kind==='Credit card'&&Number.isSafeInteger(a.creditLimit),outstanding=Math.max(0,-current);accounts.push([a.name,a.kind,moneyCell(a.opening),moneyCell(current),card?moneyCell(a.creditLimit):'',card?moneyCell(Math.max(0,a.creditLimit-outstanding)):'',card?moneyCell(outstanding):''])}
  const workbook='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Summary" sheetId="1" r:id="rId1"/><sheet name="Transactions" sheetId="2" r:id="rId2"/><sheet name="Accounts" sheetId="3" r:id="rId3"/></sheets></workbook>'
  const rels='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/><Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>'
  const contentTypes='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>'
  const rootRels='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>'
  downloadXlsx(xlsxZip([['[Content_Types].xml',contentTypes],['_rels/.rels',rootRels],['xl/workbook.xml',workbook],['xl/_rels/workbook.xml.rels',rels],['xl/styles.xml',excelStyles()],['xl/worksheets/sheet1.xml',excelSheet(summary,false)],['xl/worksheets/sheet2.xml',excelSheet(transactions)],['xl/worksheets/sheet3.xml',excelSheet(accounts)] ]))
  notify('Excel workbook exported')
}
function exportLedgerPdf(){
  const statement=accountStatement(db,accountLedgerId)
  if(!statement)return
  const pdf=accountStatementPdf(statement,{currency:db.currency,accounts:db.accounts,exported:today()})
  const slug=statement.account.name.toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'')||'account'
  const a=document.createElement('a'),url=URL.createObjectURL(new Blob([pdf],{type:'application/pdf'}))
  a.href=url;a.download='artha-ledger-'+slug+'-'+today()+'.pdf';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)
  notify('Account ledger PDF downloaded')
}
function exportAllLedgersPdf(){
  const pdf=allAccountsLedgerPdf(db,{currency:db.currency,accounts:db.accounts,exported:today()})
  if(!pdf)return
  const a=document.createElement('a'),url=URL.createObjectURL(new Blob([pdf],{type:'application/pdf'}))
  a.href=url;a.download='artha-all-ledgers-'+today()+'.pdf';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)
  notify('All account ledgers PDF downloaded')
}
function csv(){
  const body=rows().map(r=>[r.date,r.name,r.type,r.cat,accountName(r.account),accountName(r.to)||'',(r.amount/100).toFixed(2),db.currency,r.note||'',tagText(r)])
  const quote=v=>'"'+(/^[=+@\-\t\r]/.test(v)?"'":'')+v.replaceAll('"','""')+'"'
  download('Date,Name,Type,Category,Account,Destination,Amount,Currency,Note,Hashtags\r\n'+body.map(row=>row.map(quote).join(',')).join('\r\n'),'csv')
}
function details(){
  modal('Spending by category','<p>'+dateLabel(month)+'</p>'+spending(db,month).filter(r=>r.amount).map(({cat,amount})=>btn('category',`${badge(categoryBadge(cat))}${esc(cat)}<b>${money(amount)}</b>`,'detail',cat)).join('')+'<b>Total spent: '+money(totals(db,month).expenses)+'</b>')
}
// ── Navigation and event delegation ──────────────────────────────────────────
function go(p,f={}){
  page=p;filters=f;dialog.close();render();post();window.scrollTo(0,0)
}
// Keep account and category filters out of URLs and persisted browser history.
const activityRoutes=new Map()
function openActivity(filter){
  const source=uid(),destination=uid()
  activityRoutes.set(source,{page,month,details:dialog.open,scroll:dialog.scrollTop})
  activityRoutes.set(destination,{page:'Transactions',month,filter})
  history.replaceState({route:source},'')
  history.pushState({route:destination},'')
  go('Transactions',{...filter})
}
window.addEventListener('popstate',event=>{
  const route=activityRoutes.get(event.state?.route)
  if(!route||locked)return
  month=route.month
  go(route.page,{...route.filter})
  if(route.details){details();dialog.scrollTop=route.scroll}
})
document.addEventListener('click',e=>{
  const button=e.target.closest('[data-action]')
  if(!button)return
  const {action,id}=button.dataset
  if(pages.includes(action))return go(action)
  switch(action){
    default:featureClick(action,id);break
    case 'month':calendar();break
    case 'year':calendar(Number(id));break
    case 'selectMonth':month=id;filters.all=false;dialog.close();render();break
    case 'inspect':month=id;go('Transactions');break
    case 'reportYearTransactions':go('Transactions',{all:true,year:id});break
    case 'category':openActivity({cat:id});break
    case 'hashtag':go('Transactions',{...filters,tag:id});break
    case 'history':accountLedgerId=id;go('Account ledger');break
    case 'backAccounts':accountLedgerId='';filters={};go('Accounts');break
    case 'Accounts':go('Accounts');break
    case 'switch':
      activityRoutes.clear()
      mode=mode==='demo'?'personal':'demo';localStorage.setItem(storagePrefix+'.mode',mode)
      dialog.close();page="Overview";filters={};month=monthKey(new Date());startWorkspace();break
    case 'close':dialog.close();break
    case 'backup':download(JSON.stringify(db),'json');break
    case 'restore':$('#file').click();break
    case 'export':csv();break
    case 'exportLedgerPdf':exportLedgerPdf();break
    case 'exportAllLedgersPdf':exportAllLedgersPdf();break
    case 'exportXlsx':exportXlsx(page==='Reports'?reportRows():rows(),page==='Reports'?'Year '+reportYear:'');break
    case 'settings':settings();break
    case 'pairingCode':showPairingCode();break
    case 'details':details();break
    case 'account':account(id);break
    case 'transaction':transaction(id);break
    case 'budget':budget(id);break
  }
})
main.onchange=e=>{
  const el=e.target
  if(el.id==='query')return // Already filtered on input; keep the clicked row mounted on blur.
  if(el.id==='reportYear'){reportYear=el.value;render();return}
  if(el.id==='range'){range=Number(el.value);$('.cashflow').outerHTML=cashflow();return}
  if(el.id==='all')filters.all=el.checked
  if(el.dataset.filter)filters[el.dataset.filter]=el.value
  if($('#results'))$('#results').innerHTML=table()
}
main.oninput=e=>{if(e.target.id==='query'){filters.q=e.target.value;$('#results').innerHTML=table()}}
