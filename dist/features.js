let annual=false
let hiddenAmounts=localStorage.getItem(storagePrefix+'.hide')==='yes'
const extras=['Accounts','Schedules','Subscriptions','Categories','Tags','Loans','Card bills']
const uid=()=>crypto.randomUUID?.()||Array.from(crypto.getRandomValues(new Uint8Array(16)),n=>n.toString(16).padStart(2,'0')).join('')
const dateField=(label,key,value,optional=false)=>field(label,key,value,'type="date" min="1900-01-01" max="9999-12-31" '+(optional?'':'required'))
const item=(title,sub,actions)=>`<div class="line"><div><b>${title}</b><p>${sub}</p></div><div class="actions">${actions}</div></div>`
const edit=(action,id,title)=>btn(action,icon('edit'),'round',id,'Edit '+title)
const empty=text=>`<p class="empty">${text}</p>`
const add=(action,title,id='')=>btn(action,icon('plus')+title,'border',id)
const panel=(title,actions,body)=>`<section class="panel"><div class="heading"><h2>${title}</h2>${actions}</div>${body}</section>`
function more(){
  const badges=[['wallet','accent'],['calendar','blue'],['renew','purple'],['Overview','purple'],['tag','pink'],['user','income'],['card','amber','orange']]
  const tabs=extras.map((t,i)=>btn(t,badge(badges[i])+t,page===t?'active':'')).join('')
  const content=[accounts,schedules,subscriptions,categoryList,tagList,loans,bills][extras.indexOf(page)]
  return '<div class="tabs">'+tabs+'</div>'+content()
}
function budgetGauge(limits){
  const spent=sum(limits),total=limits.reduce((n,l)=>n+l.limit,0)
  const ratio=spent/total
  return `<div class="gauge" style="--progress:var(--${ratio>=1?'expense':ratio>=.8?'amber':'accent'})">
    <div class="dial">
      <svg viewBox="0 0 240 128" aria-hidden="true" fill="none" stroke-linecap="round" stroke-width="16">
        <path d="M8 120a112 112 0 0 1 224 0" stroke="var(--line)"/>
        ${spent?`<path d="M8 120a112 112 0 0 1 224 0" stroke="var(--progress)" pathLength="100" stroke-dasharray="${Math.min(100,ratio*100)} 100"/>`:''}
      </svg>
      <div>${spent>total?'Over budget':'Remaining'}<b>${money(Math.abs(total-spent),2)}</b></div>
    </div>
    <div class="heading"><div>Spent<b>${money(spent,2)}</b></div><div>Budget<b>${money(total,2)}</b></div></div>
  </div>`
}
function budgets(){
  const data=Planner.limits(db,month,annual)
  const rows=data.map(({cat,amount,limit,ratio})=>btn('budget',`
    <div class="heading"><b>${badge(categoryBadge(cat))}${esc(cat)}</b><span class="${ratio>=1?'negative':ratio>=.8?'warning':''}">${Math.floor(ratio*100)}% ${icon('edit',15)}</span></div>
    <div class="track"><div style="width:${Math.min(100,ratio*100)}%;background:${categoryColor(cat)}"></div></div>
    <span>${money(amount)} of ${money(limit)} · ${money(Math.abs(limit-amount))} ${ratio>1?'over budget':'left'}</span>`,'budget',cat)).join('')
  return '<div class="tabs">'+btn('monthly','Monthly',annual?'':'active')+btn('yearly','Yearly',annual?'active':'')+'</div>'+
    panel(annual?'Yearly · '+month.slice(0,4):dateLabel(month),data.length<db.categories.Expense.length?add('budget','Add budget'):'',
      rows?`<div class="budgetLayout">${budgetGauge(data)}<div>${rows}</div></div>`:empty('Add a spending limit to track your budget.'))
}
function budget(id){
  const limits=annual?db.yearly:db.budgets
  const label=annual?'Yearly':'Monthly'
  const form=modal(id?'Edit budget':'Add budget',select('Category','cat',db.categories.Expense.filter(c=>!Object.hasOwn(limits,c)||c===id),id)+amountField(label+' limit',limits[id])+'<p>Repeats every '+(annual?'calendar year':'month')+'. Alerts appear on Overview at 80% and 100%.</p>','Save budget',id)
  bind(form,v=>{delete limits[id];limits[v.cat]=v.amount;save('Budget saved')},id&&{message:'Remove this spending limit?',action:()=>delete limits[id]})
}
function alerts(){
  const limits=[...Planner.limits(db,month,false),...Planner.limits(db,month,true)].filter(l=>l.ratio>=.8)
  const due=db.bills.filter(b=>b.date<=new Date(Date.now()+7*86400000).toLocaleDateString('sv-SE'))
  const horizon=Planner.nextDate(today(),'Weekly')
  const renewals=Planner.subscriptions(db).active.filter(s=>s.next<=horizon)
  if(!limits.length&&!due.length&&!renewals.length)return ''
  return '<div class="alerts">'+
    renewals.map(s=>btn('Subscriptions',icon('renew')+esc(s.entry.name)+' · '+money(s.entry.amount)+' · '+(s.subscription.trial?'Trial ends ':'Renews ')+s.next,'notice')).join('')+
    (limits.length?btn('alerts',icon('Budgets')+limits.length+' budget alert'+(limits.length===1?'':'s')+' · '+esc(limits[0].cat)+' at '+Math.floor(limits[0].ratio*100)+'%','notice'):'')+
    (due.length?btn('Card bills',icon('card')+due.length+' card bill reminder'+(due.length===1?'':'s'),'notice'):'')+'</div>'
}
function alertsModal(){
  modal('Budget alerts',[false,true].map(y=>Planner.limits(db,month,y).filter(l=>l.ratio>=.8).map(l=>item(esc(l.cat), (y?'Yearly':'Monthly')+' · '+money(l.amount)+' of '+money(l.limit),btn(y?'yearly':'monthly',Math.floor(l.ratio*100)+'% used','border'))).join('')).join(''))
}
function schedules(){
  return panel('Upcoming transactions',add('schedule','Schedule'),db.schedules.filter(s=>!s.subscription).sort((a,b)=>a.next.localeCompare(b.next)).map(s=>
    item(esc(s.entry.name)+' · '+money(s.entry.amount),esc(s.frequency)+' · '+(s.paused?'Paused':'Next')+' '+esc(s.next),
      btn('pause',s.paused?'Resume':'Pause','link',s.id)+edit('schedule',s.id,s.entry.name))).join('')||empty('Schedule a payment, transfer or income. Due entries post when Artha opens.'))+
    '<p>Edit a repeating expense and select Track as subscription to move it to Subscriptions.</p>'
}
function subscriptions(){
  const plans=Planner.subscriptions(db)
  const status=filters.status||'active'
  const tabs=['Active','Paused','Cancelled'].map(label=>{
    const key=label.toLowerCase()
    return btn('planStatus',label+' ('+plans[key].length+')',status===key?'active':'',key)
  }).join('')
  const costs=`<div class="planCosts">
    <div>Monthly cost<strong>${money(plans.monthly,2)}</strong></div>
    <div>Annual cost<strong>${money(plans.annual,2)}</strong></div>
  </div><p>Estimated at active rates, including trials after they convert.</p>`
  const list=plans[status].map(s=>{
    const sub=s.subscription
    const timing=sub.cancelledOn?'Stopped '+sub.cancelledOn:
      (s.paused?'Paused · Next date ':sub.trial?'Trial ends ':'Renews ')+s.next
    const history=[...sub.prices].reverse().map(p=>
      `<p>${p.date} · ${money(p.amount)} · ${esc(p.frequency)}</p>`).join('')
    const controls=sub.cancelledOn?'':btn('pause',s.paused?'Resume':'Pause','link',s.id)+
      edit('subscription',s.id,s.entry.name)+btn('stopSubscription','Cancel','link danger',s.id)
    return `<div class="planRow">
      ${badge(categoryBadge(s.entry.cat))}
      <div><b>${esc(s.entry.name)}</b><p>${timing} · ${esc(accountName(s.entry.account))}</p></div>
      <div class="planRate"><b>${money(s.entry.amount)}</b><p>${esc(s.frequency)}</p></div>
      <details><summary>Price history</summary>${history}</details>
      <div class="actions">${controls}</div>
    </div>`
  }).join('')
  return panel('Subscription costs','',costs)+
    '<div class="tabs planTabs">'+tabs+'</div>'+
    panel(status==='active'?'Upcoming renewals':status==='paused'?'Paused subscriptions':'Cancelled subscriptions','',
      list||empty('No '+status+' subscriptions.'))+
    '<p>To move a recurring expense here, edit it in Schedules and select Track as subscription. Artha records expenses but never makes payments.</p>'
}
function post(){
  if(dialog.open||document.hidden||locked)return
  const n=Planner.postDue(db,today())
  if(n)save(n+' scheduled transaction'+(n===1?'':'s')+' posted')
}
function insights(){
  const now=totals(db,month),prev=totals(db,shift(month,-1)),change=now.expenses-prev.expenses
  const top=spending(db,month).filter(r=>r.amount)
  const avg=Math.round(months(4).slice(0,3).reduce((sum,k)=>sum+totals(db,k).expenses,0)/3)
  return '<div class="charts">'+cashflow()+breakdown()+'</div>'+panel('Monthly insights','',
    item('Net cash flow',now.income?Math.round(now.net/now.income*100)+'% of income left after expenses':'Income minus expenses',money(now.net))+
    item('Spending vs last month',change>0?'More spent':change<0?'Less spent':'No change',money(Math.abs(change)))+
    item('Average monthly spending','Previous three calendar months, including months without entries',money(avg))+
    (top[0]?item('Largest spending category',esc(top[0].cat)+' · '+Math.round(top[0].amount/now.expenses*100)+'% of expenses',btn('category',money(top[0].amount),'border',top[0].cat)):''))
}
function categoryList(){
  return ['Expense','Income'].map(type=>panel(type+' categories',add('newCat','Add category',type),
    db.categories[type].map(c=>item(btn('category',badge(categoryBadge(c))+esc(c),'link',''+c),db.rows.filter(r=>r.cat===c).length+' transactions',edit('editCat',c,c))).join(''))).join('')
}
function categoryEditor(type,id=''){
  const canRemove=id&&db.categories[type].length>1&&!Planner.entries(db).some(r=>r.cat===id)&&!db.budgets[id]&&!db.yearly[id]
  const form=modal(id?'Rename category':'New '+type.toLowerCase()+' category',field('Name','name',id)+(id&&!canRemove?'<p>Keep one category per type. Only unused categories without budgets can be deleted.</p>':''),'Save category',canRemove)
  bind(form,({name})=>{
    const reserved=['Transfer','Others',...Object.getOwnPropertyNames(Object.prototype)]
    if([...reserved,...db.categories.Expense,...db.categories.Income].some(c=>c!==id&&c.toLowerCase()===name.toLowerCase()))return error('Choose a different category name.')
    Planner.changeCategory(db,type,id,name)
    save('Category saved')
  },canRemove&&{message:'Remove this category?',action:()=>Planner.changeCategory(db,type,id,'')})
}
function tagList(){
  const rows=period(db,month)
  return panel('Tags · '+dateLabel(month,'short'),add('editTag','Add tag'),Planner.tags(db).map(t=>{
    const list=rows.filter(r=>tagsFor(r).includes(t))
    return item(btn('hashtag','#'+esc(t),'hashtag',t),list.length+' transactions · '+money(sum(list.filter(r=>r.type==='Expense')))+' spent',edit('editTag',t,'#'+t))
  }).join('')||empty('Create a tag or add a #hashtag to any transaction.'))
}
function tagEditor(id){
  const form=modal(id?'Edit tag':'Add tag',field('Hashtag','name',id)+(id?'<p>Changes apply to all transactions, schedules, notes and saved views.</p>':''),'Save tag',id)
  bind(form,({name})=>{
    let tags
    try{tags=parseTags(name)}catch(err){return error(err.message)}
    if(tags.length!==1||tags[0]!==id&&Planner.tags(db).includes(tags[0]))return error('Enter one unique tag.')
    Planner.changeTag(db,id,tags[0]);save('Tag saved')
  },id&&{message:'Remove this tag everywhere? Inline tags will become plain text.',action:()=>Planner.changeTag(db,id,'')})
}
function views(){
  return '<div class="viewbar">'+btn('view',icon('plus',16)+'Save view','link')+db.views.map(v=>'<div>'+btn('openView',esc(v.name),'link',v.id)+edit('view',v.id,v.name)+'</div>').join('')+'</div>'
}
function view(id){
  const v=db.views.find(v=>v.id===id)
  const form=modal(v?'Edit view':'Save current view',field('View name','name',v?.name||'')+(v?'<label class="check"><input name="replace" type="checkbox">Replace with current filters</label>':'<p>Saves search, filters and the All dates setting. Otherwise follows the selected month.</p>'),'Save view',v)
  bind(form,({name,replace})=>{
    const next={name,id:id||uid(),filters:v&&!replace?v.filters:{...filters}}
    if(v)Object.assign(v,next);else db.views.push(next)
    save('View saved')
  },v&&{message:'Delete this saved view?',action:()=>db.views.splice(db.views.indexOf(v),1)})
}
function loans(){
  return panel('Lent & borrowed',add('loan','Add loan'),db.loans.map(l=>{
    const remaining=l.amount-sum(l.payments)
    return item(esc(l.name)+' · '+(l.kind==='Lent'?'Owed to you':'You owe')+' '+money(remaining),money(l.amount)+' '+l.kind.toLowerCase()+(l.date?' · Due '+esc(l.date):''),btn('loan',remaining?'Repayments':'Settled','border',l.id))
  }).join('')||empty('Track who owes whom. Loan records are separate from account balances.'))
}
function loan(id){
  const l=db.loans.find(l=>l.id===id)
  if(!l){
    const form=modal('Track a loan',field('Person','name')+select('Direction','kind',['Lent','Borrowed'])+amountField('Principal')+dateField('Due date (optional)','date','',true)+'<p>This tracker does not change account balances.</p>','Save loan')
    bind(form,v=>{db.loans.push({...v,id:uid(),payments:[]});save('Loan saved')})
    return
  }
  const left=l.amount-sum(l.payments)
  const form=modal(esc(l.name)+' · '+money(left)+' left',l.payments.map((p,i)=>item(money(p.amount),esc(p.date),btn('undoPayment','Remove','link',l.id+':'+i))).join('')+
    (left?amountField('Repayment',left)+dateField('Date','date',today()):'<p>Fully repaid</p>'),left?'Log payment':'Done',true)
  bind(form,v=>{
    if(v.amount>left)return error('Payment exceeds outstanding balance.')
    if(left)l.payments.push(v)
    save('Loan updated')
  },{message:'Delete this loan and payment history?',action:()=>db.loans.splice(db.loans.indexOf(l),1)})
}
function bills(){
  return panel('Credit card reminders',add('bill','Add reminder'),db.bills.map(b=>
    item(esc(b.name)+' · '+money(b.amount),(b.date<today()?'Overdue · ':'Due ')+esc(b.date),
      btn('paid','Mark paid','border',b.id)+edit('bill',b.id,b.name))).join('')||empty('Add a bill to see a reminder on Overview seven days before it’s due.'))
}
function bill(id){
  const b=db.bills.find(b=>b.id===id)
  const form=modal('Card bill',field('Card name','name',b?.name||'')+amountField('Amount',b?.amount)+dateField('Due date','date',b?.date||today())+
    select('Repeat','repeat',['Once','Monthly'],b?.repeat)+'<p>In-app reminder only. Record your actual payment separately as a transfer.</p>','Save reminder',b)
  bind(form,v=>{
    const next={...v,id:id||uid(),anchor:Number(v.date.slice(-2))}
    if(b)Object.assign(b,next);else db.bills.push(next)
    save('Reminder saved')
  },b&&{message:'Remove this reminder?',action:()=>db.bills.splice(db.bills.indexOf(b),1)})
}
function attachmentField(){
  return '<div class="receipt"><label>Receipt or photo<input type="file" id="photo" accept="image/*"></label><div id="preview"></div></div>'
}
function wireAttachment(form,row){
  const state={data:row.receipt,busy:false}
  const input=form.querySelector('#photo'), preview=form.querySelector('#preview')
  function show(){
    preview.replaceChildren()
    if(!state.data)return
    const image=new Image()
    image.src=state.data
    image.alt='Attached receipt'
    image.onclick=()=>image.classList.toggle('large')
    const remove=document.createElement('button')
    remove.type='button';remove.className='danger';remove.textContent='Remove photo'
    remove.onclick=()=>{state.data=null;input.value='';show()}
    preview.append(image,remove)
  }
  input.onchange=async()=>{
    if(!input.files.length)return
    state.busy=true;input.disabled=true
    const url=URL.createObjectURL(input.files[0])
    try{
      const img=new Image()
      img.src=url;await img.decode()
      const canvas=document.createElement('canvas')
      const scale=Math.min(1,1200/Math.max(img.width,img.height))
      canvas.width=Math.max(1,Math.round(img.width*scale))
      canvas.height=Math.max(1,Math.round(img.height*scale))
      canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height)
      state.data=canvas.toDataURL('image/jpeg',.68)
      show()
    }catch{input.value='';if(form.isConnected)error('Choose a supported image, such as JPEG or PNG.')}
    finally{URL.revokeObjectURL(url);state.busy=false;input.disabled=false}
  }
  show()
  return state
}
function voice(){
  const form=$('form'),input=form.elements.name
  const Speech=window.SpeechRecognition||window.webkitSpeechRecognition
  function fill(text){
    const parsed=Planner.parseVoice(text)
    if(!parsed)return error('Include a number, for example “Coffee 120”.')
    input.value=parsed.name;form.elements.amount.value=parsed.amount
    error('Review the amount and category before saving.')
  }
  if(!Speech){
    input.focus()
    error('Use keyboard dictation to enter “Coffee 120” in Name, then tap Voice again.')
    if(/\d/.test(input.value))fill(input.value)
    return
  }
  const mic=new Speech()
  mic.lang=db.currency==='INR'?'en-IN':'en-US'
  mic.onresult=e=>{if(form.isConnected)fill(e.results[0][0].transcript)}
  mic.onerror=()=>{if(form.isConnected)error('Speech unavailable. Use keyboard dictation or type instead.')}
  error('Listening… Say a name and amount, like “Coffee 120”.')
  try{mic.start()}catch{mic.onerror()}
  dialog.addEventListener('close',()=>mic.abort(),{once:true})
}
function preferences(){
  return '<div class="pair">'+btn('theme',document.documentElement.classList.contains('dark')?'Light mode':'Dark mode','border')+btn('mask',hiddenAmounts?'Show amounts':'Hide amounts','border')+'</div>'+
    '<div class="pair">'+btn('privacy','App lock','border')+btn('sync','Sync & backups','border')+'</div>'
}
function featureClick(action,id){
  if(extras.includes(action))return go(action)
  switch(action){
    case 'More':go('Accounts');break
    case 'schedule':transaction(id,true);break
    case 'subscription':transaction(id,true,true);break
    case 'planStatus':filters.status=id;render();break
    case 'stopSubscription':{
      const s=db.schedules.find(s=>s.id===id)
      const form=modal('Cancel subscription?',`<p>Stop recording ${esc(s.entry.name)}? Past expenses stay in Transactions. Cancel with the provider separately to stop billing.</p>`,'Cancel subscription')
      bind(form,()=>{
        Planner.cancelSubscription(s,today())
        filters.status='cancelled'
        save('Subscription cancelled')
      })
      break
    }
    case 'pause':{
      const s=db.schedules.find(s=>s.id===id)
      if(s.paused&&s.next<today()&&!confirm('Resume and post past due entries? Edit the next date first to skip them.'))return
      s.paused=!s.paused
      Planner.postDue(db,today())
      if(s.subscription)filters.status=s.subscription.cancelledOn?'cancelled':s.paused?'paused':'active'
      save((s.subscription?'Subscription':'Schedule')+(s.paused?' paused':' resumed'));break
    }
    case 'monthly':case 'yearly':annual=action==='yearly';go('Budgets');break
    case 'alerts':alertsModal();break
    case 'view':view(id);break
    case 'openView':go('Transactions',{...db.views.find(v=>v.id===id).filters});break
    case 'newCat':categoryEditor(id);break
    case 'editCat':categoryEditor(db.categories.Expense.includes(id)?'Expense':'Income',id);break
    case 'editTag':tagEditor(id);break
    case 'loan':loan(id);break
    case 'undoPayment':{
      const [key,index]=id.split(':')
      const record=db.loans.find(l=>l.id===key)
      if(record&&confirm('Remove this payment?')){record.payments.splice(Number(index),1);save('Payment removed')}
      break
    }
    case 'bill':bill(id);break
    case 'paid':{
      const b=db.bills.find(b=>b.id===id)
      if(!confirm('Mark this bill paid? No transaction will be added.'))return
      if(b.repeat==='Once')db.bills.splice(db.bills.indexOf(b),1)
      else b.date=Planner.nextDate(b.date,'Monthly',b.anchor)
      save('Marked paid');break
    }
    case 'mask':
      hiddenAmounts=!hiddenAmounts;localStorage.setItem(storagePrefix+'.hide',hiddenAmounts?'yes':'no')
      render();if(dialog.open)settings();break
    case 'theme':
      localStorage.setItem(storagePrefix+'.theme',document.documentElement.classList.toggle('dark')?'dark':'light');settings();break
    case 'voice':voice();break
    case 'privacy':privacy();break
    case 'sync':syncPanel();break
    case 'lock':lock();break
  }
}
function validate(data){
  Planner.upgrade(data)
  const {accounts,rows,categories,budgets,yearly,schedules,views,loans,bills,tags}=data
  const valid=s=>typeof s==='string'&&!!s.trim()&&s.length<=250
  const amount=v=>Number.isSafeInteger(v)&&v>0
  const date=d=>typeof d==='string'&&/^\d{4}-\d\d-\d\d$/.test(d)&&d>='1900-01-01'&&new Date(d).toISOString().slice(0,10)===d
  const tag=t=>valid(t)&&parseTags(t).length===1&&parseTags(t)[0]===t
  const unique=list=>Array.isArray(list)&&list.every(r=>valid(r.id))&&new Set(list.map(r=>r.id)).size===list.length
  const ids=new Set(accounts.map(a=>a.id))
  const cats=[...categories.Expense,...categories.Income]
  const validSubscription=s=>{
    const sub=s.subscription
    if(sub===undefined)return true
    return sub&&s.entry.type==='Expense'&&s.frequency!=='Once'&&(!s.end||s.end>=s.next)&&
      typeof sub.trial==='boolean'&&typeof s.paused==='boolean'&&
      (sub.cancelledOn===undefined||s.paused&&date(sub.cancelledOn))&&
      Array.isArray(sub.prices)&&sub.prices.at(-1)?.amount===s.entry.amount&&
      sub.prices.at(-1).frequency===s.frequency&&sub.prices.every(p=>
        date(p.date)&&amount(p.amount)&&p.frequency!=='Once'&&Planner.frequencies.includes(p.frequency))
  }
  const validEntry=r=>valid(r.name)&&ids.has(r.account)&&amount(r.amount)&&date(r.date)&&
    (r.tags===undefined||Array.isArray(r.tags)&&r.tags.every(tag))&&
    (r.note===undefined||typeof r.note==='string')&&
    (r.receipt===undefined||typeof r.receipt==='string'&&/^data:image\/jpeg;base64,[a-z0-9+/=]+$/i.test(r.receipt))&&
    (r.type==='Transfer'?r.cat==='Transfer'&&ids.has(r.to)&&r.to!==r.account:['Income','Expense'].includes(r.type)&&categories[r.type].includes(r.cat)&&!r.to)
  if(!Object.hasOwn(currencies,data.currency)||!accounts.length||![accounts,rows,schedules,views,loans,bills].every(unique)||
    !accounts.every(a=>valid(a.name)&&['Bank','Cash','Credit card','Investment','Other'].includes(a.kind)&&Number.isSafeInteger(a.opening)&&
      (a.creditLimit===undefined||a.creditLimit===null||Number.isSafeInteger(a.creditLimit)&&a.creditLimit>0))||
    ![categories.Expense,categories.Income].every(a=>Array.isArray(a)&&a.length)||new Set(cats).size!==cats.length||
    !cats.every(c=>valid(c)&&!Object.hasOwn(Object.prototype,c)&&c!=='Transfer')||
    ![budgets,yearly].every(b=>b&&typeof b==='object'&&!Array.isArray(b)&&Object.entries(b).every(([c,v])=>categories.Expense.includes(c)&&amount(v)))||
    !Array.isArray(tags)||!tags.every(tag)||!rows.every(validEntry)||
    !schedules.every(s=>validEntry(s.entry)&&date(s.next)&&(!s.end||date(s.end))&&Planner.frequencies.includes(s.frequency)&&Number.isInteger(s.anchor)&&s.anchor>0&&s.anchor<=31&&validSubscription(s))||
    !views.every(v=>valid(v.name)&&v.filters&&typeof v.filters==='object'&&Object.entries(v.filters).every(([key,val])=>key==='all'?typeof val==='boolean':['account','cat','type','q','tag'].includes(key)&&typeof val==='string'))||
    !loans.every(l=>valid(l.name)&&amount(l.amount)&&['Lent','Borrowed'].includes(l.kind)&&(!l.date||date(l.date))&&Array.isArray(l.payments)&&l.payments.every(p=>date(p.date)&&amount(p.amount))&&sum(l.payments)<=l.amount)||
    !bills.every(b=>valid(b.name)&&amount(b.amount)&&date(b.date)&&['Monthly','Once'].includes(b.repeat)&&Number.isInteger(b.anchor)&&b.anchor>0&&b.anchor<=31))throw Error('Invalid Artha backup')
  return data
}
