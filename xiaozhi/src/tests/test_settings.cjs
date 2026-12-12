// Execute the real page script against a small DOM double; no browser/network writes.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const path=require('node:path');
const root=path.resolve(__dirname,'../../..');
async function run(){
for(const app of ['xiaozhi','xiaozhi-service']){
  const html=fs.readFileSync(path.join(root,app,'package/settings.html'),'utf8');
  assert.match(html,/<header>[\s\S]*<a class="home-button" id="backHome" href="\/" data-t="backHome">/);
  assert.equal(new URL('/', 'http://192.168.1.30/xiaozhi-service/').href,'http://192.168.1.30/');
  assert.equal(new URL('/', 'http://192.168.1.80:8080/xiaozhi/').href,'http://192.168.1.80:8080/');
  function element(){return {dataset:{},value:'',textContent:'',children:[],
    append(child){this.children.push(child)},replaceChildren(){this.children=[]},addEventListener(){}}}
  const elements=new Map();
  const get=id=>{if(!elements.has(id))elements.set(id,element());return elements.get(id)};
  const home=get('#backHome');home.dataset.t='backHome';home.textContent='Back to home';
  const hint=element();hint.dataset.t='pairHint';
  hint.textContent=html.match(/data-t="pairHint">([^<]+)/)[1];
  const events={};
  const document={documentElement:{},hidden:false,querySelector:get,createElement:element,
    addEventListener(type,fn){events[type]=fn},querySelectorAll(selector){
      if(selector==='[data-t]')return [home,hint];
      if(selector==='option[data-style-id]')return [...elements.values()].flatMap(e=>e.children).filter(e=>e.dataset.styleId);
      return [];
    }};
  const context=vm.createContext({document,location:{pathname:'/xiaozhi-service/'},
    setTimeout(fn,ms){if(ms===1000)fn()},clearTimeout(){},setInterval(){throw Error('unexpected polling')},
    fetch(){throw Error('unexpected network')}});
  const js=html.match(/<script>([\s\S]*?)<\/script>/)[1]
    .replace('refresh();setInterval(refresh,3000);','');
  vm.runInContext(js,context);
  context.crypto=require('node:crypto').webcrypto;
  const macs=vm.runInContext('Array.from({length:512},newIdentityMac)',context);
  assert.equal(new Set(macs).size,512);
  assert(macs.every(mac=>/^[0-9a-f][26ae](:[0-9a-f]{2}){5}$/.test(mac)));
  context.AbortController=AbortController;
  context.location.pathname='/xiaozhi-service-3/';
  context.fetch=async url=>{
    assert.equal(url,'/xiaozhi-service/api/repair');
    return {status:500,ok:false,text:async()=> '...ps/xiaozhi/store.lua: prior error'};
  };
  await assert.rejects(vm.runInContext("api('repair',{})",context),/repair HTTP 500.*store.lua/);
  vm.runInContext("lang='zh-CN';options('#appStyle',['subtitle','wechat','custom-theme'],'wechat');options('#floatStyle',['window','subtitle','wechat','assistant'],'window');translate()",context);
  assert.deepEqual(get('#appStyle').children.map(e=>e.textContent),['字幕模式','聊天气泡','custom-theme']);
  assert.deepEqual(get('#appStyle').children.map(e=>e.value),['subtitle','wechat','custom-theme']);
  assert.equal(hint.textContent,'在 xiaozhi.me 官网中输入配对码。');
  assert.equal(home.textContent,'返回主页');
  assert.deepEqual(get('#floatStyle').children.map(e=>e.textContent),['悬浮窗口','字幕模式','聊天气泡','角色助手']);
  assert.match(html,/<strong data-t="backgroundDetails">/);
  vm.runInContext("dirty.add('ui');lang='en';translate()",context);
  assert.deepEqual(get('#appStyle').children.map(e=>e.textContent),['Subtitles','Chat bubbles','custom-theme']);
  assert.equal(hint.textContent,'Enter the code at xiaozhi.me.');
  assert.equal(get('#appStyle').value,'wechat','translation must preserve unsaved selection');
  assert.equal(get('#floatStyle').value,'window');
  assert.equal(home.textContent,'Back to home');
  for(const [lang,label,back] of [['zh-TW','聊天氣泡','返回首頁'],['de','Chatblasen','Zur Startseite'],['ja','チャット吹き出し','ホームに戻る']]){
    vm.runInContext('lang='+JSON.stringify(lang)+';translate()',context);
    assert.equal(get('#appStyle').children[1].textContent,label);
    assert.equal(home.textContent,back);
    assert.equal(get('#appStyle').value,'wechat');
  }
  // An empty Lua list arrives as {} when the foreground app is absent.
  context.snapshot={ok:true,state:'idle',resolved_language:'zh-CN',service_mode:true,
    app_installed:false,app_ui_type:'subtitle',wake_service_enabled:true,
    ui_options:{app_styles:{},service_styles:['assistant','window'],characters:['xiaozhi_chibi']},
    service_ui_mode:'app',service_ui_type:'window',service_ui_character:'xiaozhi_chibi',
    session_idle_timeout_sec:30,identities:[],deny_app_options:[]};
  await vm.runInContext("dirty.clear();api=async()=>snapshot;refresh()",context);
  assert.equal(get('#modeBadge').dataset.error,'false');
  assert.equal(get('#appStyleRow').hidden,true);
  assert.equal(get('#pairPrompt').hidden,true);
  context.snapshot.pairing_code='057855';
  await vm.runInContext('refresh()',context);
  assert.equal(get('#pairPrompt').hidden,false);
  assert.equal(get('#pairCode').textContent,'配对码: 057855');
  context.snapshot={...context.snapshot,device_mac:'02:00:00:00:00:02',pairing_code:''};
  await vm.runInContext('refresh()',context);
  assert.equal(get('#pairPrompt').hidden,true);
  assert.equal(get('#pairCode').textContent,'');
  assert.equal(get('#mode option[value=app]').disabled,true);
  assert.equal(get('#mode').value,'floating');
  assert.equal(get('#enabled').checked,true);
  assert.equal(get('#timeout').value,30);
  assert.deepEqual(get('#floatStyle').children.map(e=>e.value),['assistant','window']);
  assert.equal(get('#character').children[0].value,'xiaozhi_chibi');
  get('#deny').querySelectorAll=()=>[];
  assert.doesNotMatch(html,/id="(?:saveVolume|savePreferences|saveUi|saveServer|renameIdentity)"/);
  const writes=[];
  context.write=async(path,body)=>{writes.push([path,JSON.parse(JSON.stringify(body))]);return {ok:true}};
  vm.runInContext("api=write",context);
  function edit(id,form,value){
    const target=get('#'+id);
    Object.assign(target,{id,value,closest:()=>({dataset:{form}})});
    events.input({target});
    return events.change({target});
  }
  edit('floatStyle','ui','assistant');
  edit('timeout','ui','60');
  get('#enabled').checked=false;
  edit('enabled','ui','');
  edit('volume','volume','43');
  edit('language','preferences','en');
  edit('identityName','identity','Desk');
  edit('version','server','3');
  await vm.runInContext('queue',context);
  assert.deepEqual(writes.map(w=>w[0]),['ui','ui','wake','volume','preferences','identity','server']);
  assert.equal(writes[0][1].service_ui_type,'assistant');
  assert.equal(writes[0][1].service_ui_mode,'floating');
  assert.equal('app_ui_type' in writes[0][1],false);
  assert.equal(writes[1][1].session_idle_timeout_sec,60);
  assert.equal(writes[2][1].enabled,false);
  assert.equal(writes[3][1].volume,43);
  assert.equal(writes[4][1].language,'en');
  assert.equal(writes[5][1].action,'rename');
  assert.equal(writes[6][1].keep_token,true);
  vm.runInContext("api=async()=>snapshot",context);
  context.snapshot.service_mode=false;
  context.snapshot.ui_options.app_styles=['subtitle','wechat'];
  await vm.runInContext('loaded=false;refresh()',context);
  assert.equal(get('#appStyleRow').hidden,false);
  assert.equal(get('#appStyle').value,'subtitle');
  console.log(app+': localized style labels / stable IDs / service-only load and save / live language changes / home URL PASS');
}

}
run().catch(err=>{console.error(err);process.exitCode=1});
