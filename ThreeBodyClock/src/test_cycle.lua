-- Run from project root. Use the device's real settings handlers and timer.
local loadfile0=dofile
local callbacks,now,tick,writes={},0,nil,0
local lang='zh-CN'
local saved={mode='yin',period=18,gain=2,trail=4}
local function noop() end
local function copy(t)
  local a={}
  for k,v in pairs(t) do a[k]=v end
  return a
end
local function identity(t) return t end
sjson={encode=copy,decode=identity}
file={getcontents=function(path)
  if path=='/sd/apps/settings.json' then return {language=lang} end
  if path:match('preferences.json$') then return copy(saved) end
  if path:match('.orb$') then local f=assert(io.open(path,'rb'));local b=f:read('*a');f:close();return b end
end,putcontents=function(path,d)
  assert(path:match('preferences.json$'),tostring(d))
  writes=writes+1;saved=copy(d)
end}
function dofile(path)
  if path:match('render.lua$') then return {new=function() return {} end,frame=noop,time=noop} end
  return loadfile0(path)
end
app={current=function()return {entry='package/main.lua'} end,route_base=function()return '' end,
  on=noop,set_home_exit=noop,exiting=noop,exit=function()error('unexpected exit')end}
httpd={dynamic=function(_,key,f)callbacks[key]=f end,start=noop}
tmr={now=function() return 1 end,create=function() return {alarm=function(_,_,_,f)tick=f end} end}
lv_scr_act=noop;lv_obj_clean=noop;lv_obj_set_style_bg_color=noop;lv_obj_set_style_bg_opa=noop;lv_obj_clear_flag=noop
function millis() return now end
local function wait(n)
  for i=1,n*10 do now=now+100;tick() end
end
local function state() return callbacks['/state']().body end
local function change(d)
  d.token=state().token
  return callbacks['/settings']({getbody=function() return d end})
end
dofile('package/main.lua')
assert(state().loop==0 and state().mode=='yin' and state().gain==2)
wait(19);assert(state().mode=='yin')
assert(change({loop=2}).status=='400 Bad Request')
assert(change({loop=1}).body.loop==1)
dofile('package/main.lua')
assert(state().loop==1 and state().mode=='yin')
for _,key in ipairs({'space11','space34','space43','eight','lagrange','euler','butterfly','yin'}) do
  assert(state().upNext==key)
  wait(18)
  if state().mode~=key then now=now+100;tick() end
  assert(state().mode==key)
end
assert(writes==1)
wait(9);change({period=32});wait(15);assert(state().mode=='yin')
wait(2);assert(state().mode=='space11')
change({loop=0});wait(33);assert(state().mode=='space11')
change({loop=1});wait(2);change({mode='butterfly',loop=0});wait(34)
assert(state().mode=='butterfly' and state().loop==0)
print('PASS migration, eight transitions, wrap, speed, writes, restart and manual override')
for tag,want in pairs({['zh-CN']='zh-CN',zh_Hant='zh-TW',['zh-TW']='zh-TW',en='en',fr='en'}) do
  lang=tag
  dofile('package/main.lua')
  assert(state().language==want)
end
print('PASS locale selection and fallback')
