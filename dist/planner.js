const Planner = (() => {
  const {categories,shift,period,sum,tagsFor,parseTags}=typeof module==='undefined'?Ledger:require('./ledger.js')
  const frequencies=['Once','Daily','Weekly','Every two weeks','Monthly','Quarterly','Yearly']
  function upgrade(db){
    db.categories??={Expense:[...categories.Expense],Income:[...categories.Income]}
    db.yearly??={}
    db.schedules??=[]
    db.tags??=[]
    db.views??=[]
    db.loans??=[]
    db.bills??=[]
    return db
  }
  const dayIn=(key,day)=>{
    const date=new Date(key+'-01T12:00:00')
    date.setMonth(date.getMonth()+1,0)
    return key+'-'+String(Math.min(day,date.getDate())).padStart(2,'0')
  }
  function nextDate(date,freq,anchor){
    const days={Daily:1,Weekly:7,'Every two weeks':14}[freq]
    if(days){
      const next=new Date(date+'T00:00:00Z')
      next.setUTCDate(next.getUTCDate()+days)
      return next.toISOString().slice(0,10)
    }
    const count={Monthly:1,Quarterly:3,Yearly:12}[freq]
    return count?dayIn(shift(date.slice(0,7),count),anchor):null
  }
  // Advance the cursor together with each posted row. An edited or deleted
  // occurrence never changes the series, or reappears on the next login.
  function postDue(db,through){
    let count=0
    const posted=new Set(db.rows.map(row=>row.id))
    for(const s of db.schedules){
      while(!s.paused&&s.next&&s.next<=through&&(!s.end||s.next<=s.end)){
        const id=s.id+':'+s.next
        if(!posted.has(id)){
          db.rows.push({...s.entry,date:s.next,id,series:s.id})
          posted.add(id)
          count++
        }
        s.next=nextDate(s.next,s.frequency,s.anchor)
      }
    }
    db.schedules=db.schedules.filter(s=>s.next&&(!s.end||s.next<=s.end))
    return count
  }
  function limits(db,month,yearly){
    const rows=period(db,yearly?month.slice(0,4):month).filter(r=>r.type==='Expense')
    return Object.entries(yearly?db.yearly:db.budgets).map(([cat,limit])=>{
      const amount=sum(rows.filter(r=>r.cat===cat))
      return {cat,limit,amount,ratio:amount/limit,yearly}
    }).sort((a,b)=>b.ratio-a.ratio)
  }
  const entries=db=>[...db.rows,...db.schedules.map(s=>s.entry)]
  const tags=db=>[...new Set([...db.tags,...entries(db).flatMap(tagsFor)])].sort()
  function changeTag(db,from,to){
    for(const r of entries(db)){
      if(r.tags)r.tags=[...new Set(r.tags.map(t=>t===from?to:t).filter(Boolean))]
      if(r.note)r.note=r.note.replace(/(^|\s)#([\p{L}\p{M}\p{N}_-]+)/gu,(whole,prefix,tag)=>
        parseTags(tag)[0]===from?prefix+(to?'#'+to:tag):whole)
    }
    for(const v of db.views)if(v.filters.tag===from)v.filters.tag=to
    db.tags=db.tags.filter(t=>t!==from)
    if(to)db.tags.push(to)
  }
  function changeCategory(db,type,from,to){
    const cats=db.categories[type]
    if(!from){cats.push(to);return}
    if(to)cats[cats.indexOf(from)]=to
    else cats.splice(cats.indexOf(from),1)
    for(const r of entries(db))if(r.cat===from)r.cat=to
    for(const v of db.views)if(v.filters.cat===from)v.filters.cat=to
    for(const limits of [db.budgets,db.yearly]){
      if(Object.hasOwn(limits,from)){
        const amount=limits[from]
        delete limits[from]
        if(to)limits[to]=amount
      }
    }
  }
  function parseVoice(text){
    const match=text.replace(/(\d),(?=\d)/g,'$1').match(/\d+(?:\.\d{1,2})?/)
    if(!match)return null
    const name=match.input.replace(match[0],' ').replace(/\b(i|spent|paid|for|at|on|rupees?|rs|inr|dollars?)\b|[₹$]/gi,' ').replace(/\s+/g,' ').trim()
    return {name:name||'Expense',amount:match[0]}
  }
  return {upgrade,frequencies,postDue,dayIn,nextDate,limits,entries,tags,changeTag,changeCategory,parseVoice}
})()
if(typeof module!=='undefined')module.exports=Planner
