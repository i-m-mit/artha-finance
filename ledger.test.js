const test = require('node:test')
const assert = require('node:assert/strict')
const L = require('./dist/ledger.js')

test('daily activity preserves filtered order and nets only income and expenses',()=>{
  const refund={date:'2026-12-02',type:'Income',amount:500}
  const lunch={date:refund.date,type:'Expense',amount:1250}
  const transfer={date:'2026-12-01',type:'Transfer',amount:3000}
  assert.deepEqual(L.activityDays([refund,lunch,transfer]),[
    {date:refund.date,rows:[refund,lunch],net:-750},
    {date:transfer.date,rows:[transfer],net:0}
  ])
  assert.equal(L.activityDays([lunch])[0].net,-1250)
  assert.deepEqual(L.activityDays([]),[])
})

test('year rollover and month boundaries',()=>{
  assert.equal(L.shift('2026-01',-1),'2025-12')
  assert.equal(L.shift('2025-12',2),'2026-02')
})

test('demo totals reconcile for the first and last days of a month',()=>{
  for(const day of [1,31]){
    const db=L.sample(new Date(2026,11,day))
    assert.deepEqual(L.totals(db,'2026-12'),{income:8500000,expenses:4265000,net:4235000})
    assert.equal(L.sum(L.spending(db,'2026-12')),4265000)
    assert.equal(L.totalBalance(db,'2026-12')-L.totalBalance(db,'2026-11'),4235000)
    assert.ok(db.rows.every(r=>r.amount>0&&r.date<='2026-12-'+String(day).padStart(2,'0')))
  }
})

test('transfers change individual accounts, not total balance or cash flow',()=>{
  const db=L.blank()
  db.accounts.push({id:'bank',opening:10000})
  db.rows.push({date:'2026-12-01',type:'Transfer',account:'bank',to:'cash',amount:2500})
  assert.equal(L.balance(db,'2026-11','bank'),10000)
  assert.equal(L.balance(db,'2026-12','bank'),7500)
  assert.equal(L.balance(db,'2026-12','cash'),2500)
  assert.equal(L.totalBalance(db,'2026-12'),10000)
  assert.deepEqual(L.totals(db,'2026-12'),{income:0,expenses:0,net:0})
})

test('debt, refunds, expenses and future entries stay in minor units',()=>{
  const db=L.blank()
  db.accounts[0].opening=-100
  db.rows.push({date:'2026-11-30',type:'Income',account:'cash',amount:211},
    {date:'2026-12-20',type:'Expense',account:'cash',amount:27,cat:'Shopping'},
    {date:'2027-01-01',type:'Income',account:'cash',amount:100})
  assert.equal(L.totalBalance(db,'2026-12'),84)
  assert.equal(L.spending(db,'2026-12')[0].amount,27)
  assert.equal(L.totalBalance(db,'2027-01'),184)
})

test('hashtags normalize case, optional hashes, Unicode and duplicates',()=>{
  assert.deepEqual(L.parseTags(' #GoaTrip,work #GOATRIP  #घर #2026-27 #tax_1'),['goatrip','work','घर','2026-27','tax_1'])
  assert.throws(()=>L.parseTags('#bad!'))
  assert.deepEqual(L.parseTags(''),[])
})
test('inline tags combine with explicit tags without changing old records',()=>{
  const row={tags:['trip','tax'],note:'Dinner #Trip, #Team. No embedded#word'}
  assert.equal(L.tagText(row),'#trip #tax #team')
  row.note=''
  assert.equal(L.tagText(row),'#trip #tax')
  assert.deepEqual(L.tagsFor({}),[])
})
const P=require('./dist/planner.js')
test('monthly catch-up respects the original day, inclusive end, and edits',()=>{
  const db=P.upgrade(L.blank())
  db.schedules.push({id:'m',anchor:31,next:'2024-01-31',frequency:'Monthly',end:'2024-04-30',entry:{amount:400,type:'Expense',account:'cash',cat:'Food & dining'}})
  assert.equal(P.postDue(db,'2024-03-15'),2)
  assert.equal(db.schedules[0].next,'2024-03-31')
  assert.equal(P.postDue(db,'2024-03-15'),0)
  assert.equal(P.postDue(db,'2024-05-01'),2)
  assert.deepEqual(db.rows.map(r=>r.date),['2024-01-31','2024-02-29','2024-03-31','2024-04-30'])
  assert.equal(db.schedules.length,0)
  assert.equal(L.totalBalance(db,'2024-04'),-1600)
})
test('one-off, paused, fortnightly and leap year schedules',()=>{
  const db=P.upgrade(L.blank())
  db.schedules.push({id:'x',next:'2024-01-01',frequency:'Once',paused:true,entry:{}})
  assert.equal(P.postDue(db,'2024-01-01'),0)
  db.schedules[0].paused=false
  assert.equal(P.postDue(db,'2024-01-01'),1)
  assert.equal(P.postDue(db,'2024-02-01'),0)
  assert.equal(P.nextDate('2024-02-29','Yearly',29),'2025-02-28')
  assert.equal(P.nextDate('2024-02-22','Every two weeks',22),'2024-03-07')
})
test('monthly and yearly limits remain separate through renames',()=>{
  const db=P.upgrade(L.blank())
  db.rows=['2024-12','2025-01','2025-02'].map((key,i)=>({date:key+'-01',cat:'Travel',amount:(i+1)*100,type:'Expense',note:'At #Mumbai, India'}))
  db.budgets.Travel=300
  db.yearly.Travel=800
  db.views.push({filters:{cat:'Travel',tag:'mumbai'}})
  P.changeCategory(db,'Expense','Travel','Trips')
  P.changeTag(db,'mumbai','work')
  assert.equal(P.limits(db,'2025-02',true)[0].amount,500)
  assert.equal(P.limits(db,'2025-02',false)[0].ratio,1)
  assert.deepEqual(db.views[0].filters,{cat:'Trips',tag:'work'})
  assert.equal(db.rows[0].note,'At #work, India')
  assert.deepEqual(L.spending(db,'2025-02')[0],{cat:'Trips',amount:300})
})
test('voice input proposes a reviewable name and amount',()=>{
  assert.deepEqual(P.parseVoice('I spent 1,250.50 rupees at Cafe'),{name:'Cafe',amount:'1250.50'})
  assert.equal(P.parseVoice('coffee'),null)
})
test('moving a schedule back over a posted date does not duplicate it',()=>{
  const db=P.upgrade(L.blank())
  const s={id:'rent',next:'2026-06-01',anchor:1,frequency:'Monthly',entry:{amount:50000}}
  db.schedules.push(s)
  P.postDue(db,'2026-06-01')
  s.next='2026-06-01'
  assert.equal(P.postDue(db,'2026-07-01'),1)
  assert.equal(db.rows.length,2)
  assert.equal(s.next,'2026-08-01')
})
