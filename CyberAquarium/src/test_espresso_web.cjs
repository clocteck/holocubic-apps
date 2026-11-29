// Run from the repo root with node CyberAquarium/src/test_espresso_web.cjs.
const assert=require("node:assert/strict");
const fs=require("node:fs");
const vm=require("node:vm");
const html=fs.readFileSync("CyberAquarium/package/control.html","utf8");
const nodes={}, timers=new Map();
let nextTimer=0, hold, lastRequest, posts=0;
function element(){
  return {options:[],files:[],style:{},value:"",classList:{toggle(){}},
    set id(id){nodes[id]=this;this.key=id},get id(){return this.key},
    add(o){this.options.push(o)},append(){},setAttribute(){},
    addEventListener(type,cb){this[type]=cb},
    querySelector(selector){return this.options.find(o=>o.value===selector.match(/"(\d+)"/)[1])}
  };
}
for(const m of html.matchAll(/\bid="([^"]+)"/g))element().id=m[1];
for(const m of html.matchAll(/<select id="([^"]+)">([\s\S]*?)<\/select>/g)){
  for(const o of m[2].matchAll(/<option value="(-?\d+)">/g))nodes[m[1]].add({value:o[1]});
}
const document={hidden:true,body:element(),getElementById:id=>nodes[id],
  querySelectorAll:()=>[],createElement:element};
const ctx=vm.createContext({document,Option:class{constructor(text,value){this.text=text;this.value=value}},
  setTimeout(fn,ms){timers.set(++nextTimer,{fn,ms});return nextTimer},clearTimeout(id){timers.delete(id)},
  fetch:async(path,req)=>{
    if(path==="state")return {ok:true,json:async()=>structuredClone(state)};
    assert.equal(path,"settings");
    const doc=JSON.parse(req.body);posts++;
    if(hold) await new Promise(resolve=>hold=resolve);
    if(doc.revision!==state.revision)return {ok:false,status:409};
    lastRequest=doc;
    state={...state,config:doc.config,revision:state.revision+1};
    return {ok:true,json:async()=>structuredClone(state)};
  }
});
vm.runInContext(fs.readFileSync("CyberAquarium/package/espresso-ui.js","utf8"),ctx);
vm.runInContext(html.match(/<script>([\s\S]*?)<\/script>/)[1],ctx);
const keys=vm.runInContext("fields.slice()",ctx);
let state={revision:1,token:"fixture",asset_dir:"/sd/apps/CyberAquarium/espresso",random_bg:2,
  config:Object.fromEntries(keys.map(k=>[k,0]))};
Object.assign(state.config,{style:1,hunger:2,portion:2,reef_bg:5,reef_density:2,interval:60,
  reef_slot1:1,reef_slot2:2,reef_slot3:10,reef_slot4:3,reef_slot5:4,fish_image:0,bg_image:0});
ctx.state=structuredClone(state);vm.runInContext("syncForm(state)",ctx);
function edit(id,value){nodes[id].value=String(value);nodes.controls.change({target:nodes[id]})}
function flush(){
  const timer=[...timers].find(([,v])=>v.ms<1800);
  assert.ok(timer,"an edit must schedule its own save");
  timers.delete(timer[0]);return timer[1].fn();
}
(async()=>{
  assert.doesNotMatch(html,/<button\b/i);assert.equal(nodes.espresso.hidden,true);
  edit("style",2);edit("reef_light",2);edit("reef_slot3",12);
  assert.equal(nodes.espresso.hidden,false);assert.equal(nodes.big.hidden,true);
  await flush();assert.equal(posts,1);assert.equal(lastRequest.config.reef_slot3,12);
  hold=true;edit("reef_air",1);const saving=flush();
  edit("reef_air",2);edit("portion",3);
  const resume=hold;hold=null;resume();await saving;await flush();
  assert.equal(lastRequest.config.reef_air,2);assert.equal(lastRequest.config.portion,3);
  state.revision++;state.config.interval=300;
  edit("reef_bg",6);await flush();await flush();
  assert.equal(lastRequest.config.interval,300);assert.equal(lastRequest.config.reef_bg,6);
  edit("style",1);await flush();
  assert.equal(nodes.espresso.hidden,true);assert.equal(nodes.small.hidden,false);
  assert.equal(lastRequest.config.reef_slot3,12);assert.equal(lastRequest.config.style,1);
  console.log("PASS immediate mode changes, autosave debounce, in-flight updates, cross-client conflict merge");
})().catch(e=>{console.error(e);process.exitCode=1});
