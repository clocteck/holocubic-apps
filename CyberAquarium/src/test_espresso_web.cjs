// Run from the repo root with node CyberAquarium/src/test_espresso_web.cjs.
const assert=require("node:assert/strict");
const fs=require("node:fs");
const vm=require("node:vm");
const html=fs.readFileSync("CyberAquarium/package/control.html","utf8");
const nodes={}, timers=new Map();
let nextTimer=0, hold, lastRequest, posts=0;
let navigated=null;
let feedRequests=0,feedOutcome=true;
function element(tag=""){
  return {tag,options:[],files:[],children:[],attrs:{},style:{setProperty(k,v){this[k]=v}},value:"",classList:{toggle(){}},
    set id(id){nodes[id]=this;this.key=id},get id(){return this.key},get firstElementChild(){return this.children[0]},
    add(o){this.options.push(o)},append(...children){this.children.push(...children)},setAttribute(k,v){this.attrs[k]=v},
    dispatchEvent(event){if(event.bubbles && event.type==="change")nodes.controls.change({target:this})},
    addEventListener(type,cb){this[type]=cb},
    querySelector(selector){return this.options.find(o=>o.value===selector.match(/"(\d+)"/)[1])}
  };
}
for(const m of html.matchAll(/\bid="([^"]+)"/g))element().id=m[1];
for(const m of html.matchAll(/<select id="([^"]+)">([\s\S]*?)<\/select>/g)){
  for(const o of m[2].matchAll(/<option value="(-?\d+)"[^>]*>/g))nodes[m[1]].add({value:o[1]});
}
const document={documentElement:{lang:"zh-CN"},hidden:true,body:element(),getElementById:id=>nodes[id],
  querySelectorAll:()=>[],createElement:element};
const ctx=vm.createContext({document,Event,location:{assign(url){navigated=url}},Option:class{constructor(text,value){this.text=text;this.value=value}},
  setTimeout(fn,ms){timers.set(++nextTimer,{fn,ms});return nextTimer},clearTimeout(id){timers.delete(id)},
  fetch:async(path,req)=>{
    if(path==="state")return {ok:true,json:async()=>structuredClone(state)};
    if(path==="feed"){
      feedRequests++;
      assert.equal(JSON.parse(req.body).token,state.token);
      return {ok:feedOutcome!==null,json:async()=>({fed:feedOutcome})};
    }
    assert.equal(path,"settings");
    const doc=JSON.parse(req.body);posts++;
    if(hold) await new Promise(resolve=>hold=resolve);
    if(doc.revision!==state.revision)return {ok:false,status:409};
    lastRequest=doc;
    state={...state,config:doc.config,revision:state.revision+1};
    return {ok:true,json:async()=>structuredClone(state)};
  }
});
vm.runInContext(fs.readFileSync("CyberAquarium/package/labels.js","utf8"),ctx);
vm.runInContext(fs.readFileSync("CyberAquarium/package/espresso-ui.js","utf8"),ctx);
vm.runInContext(html.match(/<script>([\s\S]*?)<\/script>/)[1],ctx);
const copy=vm.runInContext("labels",ctx);
for(const [,key] of html.matchAll(/data-(?:i|aria)="([^"]+)"/g))assert.ok(copy[key],key);
for(const [key,row] of Object.entries(copy)){
  assert.equal(row.length,5,key);
  assert.doesNotMatch(row[2]+row[4],/[\u3400-\u9fff]/,key);
  for(const value of row){
    assert.ok(value,key);
    assert.deepEqual(value.match(/\{\d+\}/g),row[0].match(/\{\d+\}/g),key);
  }
}
const keys=vm.runInContext("fields.slice()",ctx);
let state={language:"zh-CN",revision:1,token:"fixture",asset_dir:"/sd/apps/CyberAquarium/espresso",random_bg:2,
  reef_presets:[[2,1,1,1,1,1],[4,2,2,1,2,1],[4,4,4,3,3,2]],
  config:Object.fromEntries(keys.map(k=>[k,0]))};
Object.assign(state.config,{style:1,neon_fps:20,chibi_plants:2,hunger:2,portion:2,reef_bg:5,reef_density:2,interval:60,
  reef_slot1:1,reef_slot2:2,reef_slot3:10,reef_slot4:3,reef_slot5:4,fish_image:0,bg_image:0});
state.reef_presets[1].forEach((n,i)=>state.config["reef_count"+(i+1)]=n);
ctx.state=structuredClone(state);vm.runInContext("syncForm(state)",ctx);
function edit(id,value){nodes[id].value=String(value);nodes.controls.change({target:nodes[id]})}
function flush(){
  const timer=[...timers].find(([,v])=>v.ms<1800);
  assert.ok(timer,"an edit must schedule its own save");
  timers.delete(timer[0]);return timer[1].fn();
}
(async()=>{
  assert.match(html,/<a href="\/main"[^>]+id="home"/);
  assert.doesNotMatch(html,/<button[^>]*type="submit"/i);
  assert.deepEqual(nodes.neon_fps.options.map(o=>o.value),["20","25"]);
  assert.ok(html.includes('body.neon .neon-source'));
  assert.ok(html.includes('href="https://github.com/youxia173/youxia173-holocubic-apps"'));
  assert.equal(nodes.espresso.hidden,true);
  assert.equal(nodes.feedLabel.textContent,"投喂一次");
  const feeding=nodes.feedNow.click();
  assert.equal(nodes.feedNow.attrs["aria-busy"],"true");
  await nodes.feedNow.click();await feeding;
  assert.equal(feedRequests,1);
  assert.equal(nodes.feedLabel.textContent,"已投喂");
  assert.equal(nodes.feedNow.disabled,true);
  const [timeout,reset]=[...timers].find(([,t])=>t.ms===2500);
  timers.delete(timeout);reset.fn();
  assert.equal(nodes.feedNow.disabled,false);
  for(const result of [false,null]){
    feedOutcome=result;
    await nodes.feedNow.click();
    assert.equal(nodes.feedNow.disabled,false);
    assert.equal(nodes.notice.textContent,copy[result===null?"feedFailed":"wait"][0]);
  }
  const small=nodes.smallGrid.children[0],steppers=small.children[3].children;
  assert.equal(steppers[0].disabled,true);
  for(let i=0;i<10;i++)steppers[2].click();
  assert.equal(steppers[2].disabled,true);
  assert.equal(nodes.smallGrid.children[1].children[3].children[2].disabled,true);
  const big=nodes.bigGrid.children.map(card=>card.children[3].children);
  assert.equal(nodes.smallGrid.children.length,4);assert.equal(big.length,4);
  assert.equal(nodes.gardenGrid.children.length,4);
  const plants=nodes.gardenGrid.children.filter(card=>!card.hidden).map(card=>card.children[3].children);
  assert.equal(plants.length,3);
  for(let i=0;i<6;i++)plants[i%3][2].click();
  assert.equal(nodes.gardenTotal.textContent,"6 / 6 丛");assert.ok(plants.every(step=>step[2].disabled));
  for(let i=0;i<10;i++)big[i%big.length][2].click();
  assert.equal(nodes.smallTotal.textContent,"10 / 10 条");assert.equal(nodes.bigTotal.textContent,"10 / 10 条");
  assert.ok(big.every(step=>step[2].disabled));
  steppers[0].click();await flush();assert.equal(lastRequest.config.blue_dart,9);
  assert.equal(lastRequest.config.jelly,2);assert.equal(lastRequest.config.plant_style,4);
  assert.equal(lastRequest.config.feather,2);
  assert.equal(big[0][2].disabled,true);assert.equal(steppers[2].disabled,false);
  nodes.reefStyle.click();edit("reef_light",2);
  const slots=nodes.slots.children.filter(n=>n.tag==="button");
  assert.equal(slots.length,6);
  for(let i=0;i<5;i++)assert.equal(nodes["reef_slot"+(i+1)].type,"hidden");
  const choices=nodes.choices.children;
  assert.equal(choices.length,26);
  const cowfish=choices[14], [custom,empty]=choices.slice(-2);
  assert.equal(cowfish.children[1].textContent,"牛角鱼");
  const additions=choices.slice(15,-2);
  assert.deepEqual(additions.map(button=>button.children[1].textContent),
    ["金鱼","锦鲤","斗鱼","神仙鱼","七彩神仙鱼","斑马鱼","玛丽鱼","地图鱼","鹦鹉鱼"]);
  // Language can change independently of the config revision during a pending edit.
  document.hidden=false;
  for(const [tag,name] of [["zh-TW","牛角魚"],["ja","コンゴウフグ"],["de","Kuhkofferfisch"],["en","Longhorn cowfish"],["zh-CN","牛角鱼"]]){
    state.language=tag;
    await vm.runInContext("poll()",ctx);
    assert.equal(document.documentElement.lang,tag);
    assert.equal(nodes.reef_light.value,"2");
    assert.equal(cowfish.children[1].textContent,name);
    assert.equal(nodes.espresso.hidden,false);
    assert.equal(posts,1);
  }
  document.hidden=true;
  for(const [column,button] of choices.slice(1,-2).entries()){
    assert.equal(button.firstElementChild.style.backgroundSize,"2300% 100%");
    assert.equal(button.firstElementChild.style.backgroundPositionX,(column*100/22)+"%");
  }
  assert.equal(custom.disabled,true);
  slots[3].click();nodes.choices.children[12].click();
  assert.equal(nodes.choices.children[12].attrs["aria-pressed"],"true");
  assert.equal(nodes.espresso.hidden,false);assert.equal(nodes.big.hidden,true);
  await flush();assert.equal(posts,2);assert.equal(lastRequest.config.reef_slot3,12);
  slots[0].click();assert.equal(nodes.choices.hidden,true);assert.equal(nodes.reefMore.disabled,true);
  nodes.reefLess.click();await flush();assert.equal(lastRequest.config.reef_count1,3);
  assert.equal(lastRequest.config.reef_density,0);
  slots[5].click();nodes.reefLess.click();assert.equal(nodes.reefLess.disabled,true);
  assert.equal(nodes.choices.hidden,false);await flush();assert.equal(lastRequest.config.reef_count6,0);
  edit("reef_density",3);await flush();assert.equal(lastRequest.config.reef_count1,4);
  assert.equal(lastRequest.config.reef_count6,2);assert.equal(nodes.fixedSchool.textContent,"共 20 条");
  cowfish.click();await flush();
  assert.equal(lastRequest.config.reef_slot5,16);
  assert.equal(cowfish.attrs["aria-pressed"],"true");
  for(const [offset,button] of additions.entries()){
    button.click();await flush();
    assert.equal(lastRequest.config.reef_slot5,17+offset);
    assert.equal(button.attrs["aria-pressed"],"true");
  }
  empty.click();assert.equal(nodes.reefMore.disabled,true);
  assert.equal(nodes.reefQuantity.textContent,"0 / 4");await flush();
  assert.equal(lastRequest.config.reef_slot5,15);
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
  assert.equal(nodes.advancedCount.textContent,"全部关闭");
  assert.equal(nodes.lifeStats.hidden,true);
  const extras=["growth","breeding","mortality","sleep","play_dead","temper"];
  for(const key of extras){
    assert.equal(nodes[key].value,"0");
    edit(key,key==="breeding"?2:1);
  }
  Object.assign(state,{fish:24,eggs:0,breed_limit:24,growth_avg:65,hungry:1,births:2,deaths:1,sleeping:2});
  await flush();
  assert.equal(lastRequest.config.breeding,2);
  assert.equal(nodes.advancedCount.textContent,"已开启 6 项");
  assert.match(nodes.lifeStats.textContent,/平均成长 65%.*上限 24/);
  for(const key of extras)edit(key,0);
  await flush();
  assert.equal(nodes.lifeStats.hidden,true);
  assert.ok(extras.every(key=>lastRequest.config[key]===0));
  nodes.fishMode.click();edit("difficulty",1);await flush();
  assert.equal(nodes.feedNow.disabled,true);
  await nodes.feedNow.click();assert.equal(feedRequests,3);
  assert.equal(lastRequest.config.fishing,1);assert.equal(lastRequest.config.difficulty,1);
  assert.equal(nodes.difficultyRow.hidden,false);
  nodes.watchMode.click();await flush();assert.equal(nodes.difficultyRow.hidden,true);
  nodes.chibiStyle.click();
  assert.equal(nodes.chibiGarden.hidden,false);
  assert.equal(nodes.qPlant2.attrs["aria-pressed"],"true");
  nodes.qPlant6.click();assert.equal(nodes.qPlant6.attrs["aria-pressed"],"true");
  const clownPlus=nodes.chibiSmallGrid.children[0].children[3].children[2];
  for(let i=0;i<4;i++)clownPlus.click();
  assert.equal(clownPlus.disabled,true);
  assert.equal(nodes.chibiBigGrid.children.length,4);
  assert.equal(nodes.chibiSmall.hidden,false);assert.equal(nodes.big.hidden,true);
  assert.equal(nodes.espresso.hidden,true);
  await flush();assert.equal(lastRequest.config.style,3);assert.equal(lastRequest.config.chibi1,4);
  assert.equal(lastRequest.config.chibi_plants,6);
  document.hidden=false;
  state.notice={error:"readFrame",asset:"q4"};
  await vm.runInContext("poll()",ctx);
  assert.equal(nodes.notice.textContent,"无法读取鱼的动作帧 q4");
  state.language="en";
  await vm.runInContext("poll()",ctx);
  assert.equal(nodes.notice.textContent,"Cannot read fish frame q4");
  delete state.notice;
  await vm.runInContext("poll()",ctx);
  assert.equal(nodes.notice.textContent,"");
  document.hidden=true;
  nodes.home.href="/main";
  nodes.home.click({preventDefault(){throw Error("clean form should use native navigation")}});
  hold=true;nodes.reefStyle.click();
  let prevented=false;
  nodes.home.click({preventDefault(){prevented=true}});
  assert.equal(prevented,true);assert.equal(navigated,null);
  const finish=hold;hold=null;finish();await new Promise(setImmediate);
  assert.equal(lastRequest.config.style,2);assert.equal(navigated,"/main");
  console.log("PASS card selection, stock limits, autosave, conflict merge and return home after saving");
})().catch(e=>{console.error(e);process.exitCode=1});
