// Exercise the actual launcher functions without touching a device.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
const root=path.resolve(__dirname,'..'),html=fs.readFileSync(path.join(root,'launcher/package/main.html'),'utf8');
const script=html.match(/<script data-inline="launcher-control">([\s\S]*?)<\/script>/)[1];
const panel=html.match(/<section [^>]*id="settingsPanel">([\s\S]*?)<\/section>/)[1];
assert.doesNotMatch(panel,/data-i18n="savedOnDevice"|type="submit"/);
assert.match(panel,/id="restorePreview"/);
const elements=new Map();
function q(id){
  if(!elements.has(id))elements.set(id,{
    value:'',listeners:{},classList:{add(){},remove(){}},focus(){},
    addEventListener(event,fn){this.listeners[event]=fn},
    emit(event,props={}){return this.listeners[event]?.call(this,props)}
  });
  return elements.get(id);
}
function change(id,value){const node=q(id);node.value=value;return node.emit('change')}
let disk={time_format:'24',timezone:'CST-8',temperature_unit:'F',weather_address:'Tokyo',language:'ja',brightness:70,
  volume:37,alarms:[{hour:13,minute:5}],weather_location_id:'123',unknown_future_field:{keep:true}};
let uploads=0;
const errors=[];
const c=vm.createContext({
  document:{querySelector:q,querySelectorAll:selector=>selector==='[data-language-select]'?[q('#dashboardLanguage')]:[]},
  window:{clearTimeout(){},addEventListener(){}},localStorage:{getItem:()=>'',setItem:()=>{}},
  errors,fetch:async()=>({ok:true,status:200,json:async()=>structuredClone(disk)}),
  upload:async(url,init)=>{assert(url.startsWith('/api/system/fs/upload?'));disk=JSON.parse(init.body);uploads++;return {ok:true}}
});
vm.runInContext(script.replace(/  boot\(\)\.catch[^\n]+/,[
  'api=upload;',
  'loadVolume=async function(){};',
  'applyLanguage=function(lang){state.language=lang};',
  'showToast=function(message,error){if(error)errors.push(message)};',
  'Object.assign(globalThis,{loadSettings,persistSettings,bindGeneralSettings});'
].join('\n')),c);
(async()=>{
  c.bindGeneralSettings();
  await c.loadSettings();assert.equal(q('#timeFormatPreview').value,'24');assert.equal(q('#temperatureUnitPreview').value,'F');
  assert.equal(uploads,0);
  await Promise.all([change('#autostartPreview','weather'),change('#timeFormatPreview','12')]);
  assert.equal(disk.autostart_enabled,true);assert.equal(disk.autostart_app_id,'weather');
  assert.equal(disk.time_format,'12');assert.equal(disk.volume,37);assert.equal(disk.weather_location_id,'123');
  assert.deepEqual(disk.alarms,[{hour:13,minute:5}]);assert.deepEqual(disk.unknown_future_field,{keep:true});
  await c.loadSettings();assert.equal(q('#timeFormatPreview').value,'12');
  disk.time_format=12;await c.loadSettings();assert.equal(q('#timeFormatPreview').value,'12');
  delete disk.time_format;await c.loadSettings();assert.equal(q('#timeFormatPreview').value,'24');
  disk.time_format='garbage';await c.loadSettings();assert.equal(q('#timeFormatPreview').value,'24');
  const input=q('#weatherLocationPreview'),edit=()=>q('#weatherLocationEdit').emit('click');
  const key=(key,isComposing=false)=>input.emit('keydown',{key,isComposing,preventDefault(){}});
  const start=uploads;
  edit();
  for(const part of ['b','bei','北','北京']){input.value=part;await input.emit('input')}
  await key('Enter',true);
  assert.equal(uploads,start,'typing and IME confirmation do not write');
  await change('#timezonePreview','JST-9');
  assert.equal(disk.timezone,'JST-9');assert.equal(disk.weather_address,'Tokyo','no partial address');
  await Promise.all([key('Enter'),input.emit('blur')]);
  assert.equal(disk.weather_address,'北京');assert.equal(uploads,start+2,'one timezone and one weather write');
  edit();input.value=' 北京 ';await input.emit('blur');
  edit();input.value='上海';await key('Escape');await input.emit('blur');
  assert.equal(input.value,'北京');assert.equal(uploads,start+2,'unchanged and cancelled edits do not write');
  edit();input.value=' 上海 ';await input.emit('blur');
  assert.equal(uploads,start+3);assert.equal(disk.weather_address,'上海');
  await Promise.all([change('#dashboardLanguage','zh-CN'),change('#temperatureUnitPreview','C'),
    change('#apModePreview','false'),change('#autostartPreview','')]);
  assert.equal(disk.language,'zh-CN');assert.equal(disk.temperature_unit,'C');assert.equal(disk.ap_enabled,false);
  assert.equal(disk.autostart_enabled,false);assert.equal(disk.autostart_app_id,'');
  assert.equal(errors.length,0);
  await q('#restorePreview').emit('click');
  assert.equal(disk.weather_address,'');assert.equal(disk.ap_enabled,true);assert.equal(disk.language,'zh-CN');
  assert.equal(disk.time_format,'24');assert.equal(disk.temperature_unit,'C');assert.equal(disk.volume,37);
  assert.deepEqual(disk.alarms,[{hour:13,minute:5}]);
  await Promise.all([c.persistSettings({time_format:'12'}),c.persistSettings({volume:46})]);
  assert.equal(disk.time_format,'12');assert.equal(disk.volume,46);
  const before=uploads;c.fetch=async()=>({ok:true,json:async()=>{throw Error('bad JSON')}});
  await assert.rejects(c.persistSettings({time_format:'24'}));assert.equal(uploads,before);
  edit();input.value='Tokyo';await input.emit('blur');
  assert.equal(uploads,before);assert.equal(input.value,'');assert.deepEqual(errors,['bad JSON']);
  console.log('PASS: Launcher autosave, weather editing, time formats, reset, queued writes and error handling');
})().catch(e=>{console.error(e);process.exitCode=1});
