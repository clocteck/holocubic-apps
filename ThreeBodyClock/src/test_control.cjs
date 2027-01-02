const {JSDOM}=require('jsdom'),fs=require('node:fs'),assert=require('node:assert/strict')
const mode=['space11','space34','space43','eight','lagrange','euler','butterfly','yin']
let d={mode:'yin',loop:0,period:32,trail:8,gain:1,token:'1234',sensor:'imu',clock:'12:13',date:'2027.01.01',suffix:''}
let poll
const page=new JSDOM(fs.readFileSync('package/control.html','utf8'),{runScripts:'dangerously',pretendToBeVisual:true,beforeParse(w){
 w.setInterval=fn=>poll=fn
 w.fetch=async (url,opts)=>{
  if(url==='settings') Object.assign(d,JSON.parse(opts.body))
  return {ok:true,json:async()=>({...d,upNext:mode[(mode.indexOf(d.mode)+1)%8]})}
 }
}})
const $=id=>page.window.document.querySelector(id)
const wait=()=>new Promise(resolve=>setImmediate(resolve))
;(async()=>{
 await wait()
 assert.equal($('#mode .options').children.length,8)
 $('#loop').click();await wait()
 assert.equal(d.loop,1);assert.match($('#upNext').textContent,/空间 1/)
 d.mode='space11'
 $('#gain button[value="2"]').click();await wait()
 assert.equal(d.mode,'space11');assert.equal(d.loop,1)
 poll();await wait()
 assert.equal($('#mode [aria-pressed=true]').value,'space11')
 $('#mode button[value="eight"]').click();await wait()
 assert.equal(d.mode,'eight');assert.equal(d.loop,0);assert(!$('#loop').checked)
 $('#loop').click();await wait()
 d.mode='lagrange';$('#loop').click();await wait()
 assert.equal(d.mode,'lagrange');assert.equal(d.loop,0)
 for(const [tag,title] of [['en','Three Body Motion Clock'],['zh-TW','三體運動時鐘'],['zh-CN','三体运动时钟'],['fr','Three Body Motion Clock']]){
  d.language=tag
  poll();await wait()
  assert.equal($('h1').textContent,title)
  assert.equal($('#mode .options').children.length,8)
  $('#mode button[value="euler"]').click();await wait()
  assert.equal(d.mode,'euler')
 }
 page.window.close()
 const info=fs.readFileSync('package/info.html','utf8')
 const card=new JSDOM(info,{runScripts:'dangerously'})
 const doc=card.window.document
 assert.equal(doc.querySelector('img').src.split(',')[1],fs.readFileSync('package/main.png').toString('base64'))
 for(const button of doc.querySelectorAll('button')){
  button.click()
  const panels=doc.querySelectorAll('section:not([hidden])')
  assert.equal(panels.length,1)
  assert.equal(panels[0].lang,button.lang)
  assert.match(panels[0].textContent,/HOME \/ SELECT/)
 }
 card.window.close()
 console.log('PASS checkbox, active orbit, stale polling, manual override')
})()
