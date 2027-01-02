local dir=assert(app.current().entry:match('^(.*)/[^/]+$'))
local orbit=dofile(dir..'/orbit.lua')
local view=dofile(dir..'/render.lua')
local root=lv_scr_act()
lv_obj_clean(root)
lv_obj_set_style_bg_color(root,0,0)
lv_obj_set_style_bg_opa(root,255,0)
lv_obj_clear_flag(root,LV_OBJ_FLAG_SCROLLABLE)
app.set_home_exit(true)
local motion=dofile(dir..'/motion.lua').new()
app.on('imu',function(_,roll,pitch) motion:tilt(roll,pitch) end)
local display=view.new(dir,root)
local function read(path)
  local ok,x=pcall(function() return sjson.decode(file.getcontents(path)) end)
  return ok and type(x)=='table' and x or {}
end
local sequence={'space11','space34','space43','eight','lagrange','euler','butterfly','yin'}
local successor={}
for i,key in ipairs(sequence) do
  assert(orbit.valid(key))
  successor[key]=sequence[i%#sequence+1]
end
local function valid(d)
  return type(d)=='table' and (d.period==18 or d.period==32 or d.period==60)
    and (d.trail==8 or d.trail==4 or d.trail==0)
    and (d.loop==0 or d.loop==1) and orbit.valid(d.mode) and (d.gain==0 or d.gain==1 or d.gain==2)
end
local path=dir..'/preferences.json'
local config=read(path)
config.mode=config.mode or 'space11'
config.gain=config.gain or 1
config.loop=config.loop or 0
if not valid(config) then config={period=32,trail=8,mode='space11',gain=1,loop=0} end
local progress=0
local sim=orbit.new(dir,config.mode)
local loaded=config.mode
local twelve,zone,ntp,lastText,language
local function locale(value)
  local tag=tostring(value or ''):lower():gsub('_','-')
  if tag:match('^zh') then
    if tag:find('hant') or tag:find('tw') or tag:find('hk') or tag:find('mo') then return 'zh-TW' end
    return 'zh-CN'
  end
  return 'en'
end
local function settings()
  local sys=read('/sd/apps/settings.json')
  language=locale(sys.language or sys.locale or sys.lang)
  twelve=tostring(sys.time_format)=='12'
  if sys.timezone and zone~=sys.timezone and time and time.settimezone then
    zone=sys.timezone
    pcall(time.settimezone,zone)
  end
end
local state={frames=0,fps=0,clock='--:--',date='',suffix='',additive=display.add}
local function updateClock()
  local ok,t=pcall(function()
    if time and time.getlocal then return time.getlocal() end
    return os.date('*t')
  end)
  if ok and type(t)=='table' and (tonumber(t.year) or 0)>=2024 then
    state.clock=string.format('%02d:%02d',twelve and (t.hour+11)%12+1 or t.hour,t.min)
    state.date=string.format('%04d.%02d.%02d',t.year,t.mon or t.month,t.day)
    state.suffix=twelve and (t.hour<12 and ' AM' or ' PM') or ''
  elseif not ntp and time and time.initntp then
    ntp=true
    pcall(time.initntp,'ntp.aliyun.com')
  end
  local full=state.clock..state.date..state.suffix
  if lastText~=full then
    view.time(display,state.clock,state.date,state.suffix)
    lastText=full
  end
end
settings()
updateClock()
view.frame(display,orbit.update(sim,0,config.period),config.trail)
local base=app.route_base()
local routes={}
local function serve(method,suffix,fn)
  local url=base..suffix
  local err=httpd.dynamic(method,url,fn)
  assert(not err,tostring(err))
  routes[#routes+1]={method,url}
end
local function respond(data,kind)
  return {status='200 OK',type=kind or 'application/json; charset=utf-8',
    headers={['Cache-Control']='no-store'},body=data}
end
local token=tostring(tmr.now())..'-'..math.random(10000000)
local function current()
  state.language=language
  state.period,state.trail,state.token=config.period,config.trail,token
  state.mode,state.gain=config.mode,config.gain
  state.loop,state.upNext=config.loop,successor[config.mode]
  state.samples,state.events=motion.samples,motion.events
  state.sensor=motion.age<.4 and 'imu' or (motion.events>0 and 'tilt' or 'waiting')
  state.yaw,state.tilt=math.floor(motion.x*57.296+.5),math.floor(motion.y*57.296+.5)
  state.depth=display.zoom~=nil
  return respond(sjson.encode(state))
end
httpd.start({webroot=dir,auto_index=httpd.INDEX_NONE,max_handlers=64})
serve(httpd.GET,'/',function() return respond(file.getcontents(dir..'/control.html'),'text/html; charset=utf-8') end)
serve(httpd.GET,'/state',current)
serve(httpd.GET,'/main.png',function() return respond(file.getcontents(dir..'/main.png'),'image/png') end)
serve(httpd.GET,'/orbits.png',function() return respond(file.getcontents(dir..'/orbits.png'),'image/png') end)
serve(httpd.POST,'/settings',function(req)
  local ok,d=pcall(sjson.decode,req.getbody())
  if ok and type(d)=='table' then
    -- A delayed control page must not rewind an automatic transition.
    for _,k in ipairs({'mode','period','trail','gain','loop'}) do
      if d[k]==nil then d[k]=config[k] end
    end
  end
  if not ok or not valid(d) or d.token~=token then
    return {status='400 Bad Request',type='application/json',body='{}'}
  end
  if d.center==true then motion:center();return current() end
  local nextConfig={period=math.floor(d.period),trail=math.floor(d.trail),mode=d.mode,gain=d.gain,loop=d.loop}
  file.putcontents(path,sjson.encode(nextConfig))
  local check=read(path)
  if check.period~=nextConfig.period or check.trail~=nextConfig.trail or check.mode~=d.mode or check.gain~=d.gain or check.loop~=d.loop then
    return {status='500 Internal Server Error',type='application/json',body='{}'}
  end
  if config.gain==0 and d.gain~=0 then motion:center() end
  if config.loop~=d.loop or config.mode~=d.mode then progress=0 end
  config=nextConfig
  return current()
end)
local timer=tmr.create()
local stopped=false
local function stop()
  if stopped then return end
  stopped=true
  app.on('imu',nil)
  timer:unregister()
  for _,r in ipairs(routes) do pcall(httpd.unregister,r[1],r[2]) end
end
local last=millis()
local dtClock,dtSettings,dtFPS,frames,buttons=0,0,0,0,0
local function tick()
  if app.exiting() then stop();return end
  local pad=controller and controller.state and controller.state('ble-main')
  local b=pad and tonumber(pad.buttons) or 0
  if (b & (~buttons) & (4096|32768))~=0 then stop();app.exit();return end
  buttons=b
  local now=millis()
  local ms=(now-last)&0x7fffffff
  last=now
  dtSettings,dtClock,dtFPS=dtSettings+ms,dtClock+ms,dtFPS+ms
  if dtSettings>=30000 then dtSettings=dtSettings%30000;settings() end
  if dtClock>=250 then dtClock=dtClock%250;updateClock() end
  local dt=math.min(ms,500)*.001
  local advance=dt
  if config.loop==1 then
    -- Count simulated cycles, even if the display speed changes mid-orbit.
    progress=progress+dt/config.period
    if progress>=1 then
      progress=progress-1
      -- Keep rotation in RAM. Only explicit settings changes write to SD.
      config.mode=successor[config.mode]
      advance=progress*config.period
    end
  end
  if loaded~=config.mode then
    sim=orbit.new(dir,config.mode)
    loaded=config.mode
  end
  motion:update(dt,config.gain)
  local points=orbit.update(sim,advance,config.period,motion)
  view.frame(display,points,config.trail,motion)
  state.frames,frames=state.frames+1,frames+1
  if dtFPS>=3000 then
    state.fps=math.floor(frames*10000/dtFPS+.5)/10
    dtFPS,frames=0,0
  end
end
timer:alarm(33,tmr.ALARM_AUTO,function()
  local ok,err=pcall(tick)
  if not ok then
    pcall(file.putcontents,dir..'/last-error.txt',tostring(err))
    pcall(stop)
    app.exit()
  end
end)
