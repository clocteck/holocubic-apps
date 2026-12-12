local old=rawget(_G,"LIGHT_TIMER")
if old then old.stop() end
local base=assert(app.current().entry:match("^(.*)/[^/]+$"))
local Timer=dofile(base.."/timer.lua")
local Gesture=dofile(base.."/gesture.lua")
local Storage=dofile(base.."/store.lua")
local Render=dofile(base.."/render.lua")
local WallClock=dofile(base.."/wallclock.lua")
local Chime=dofile(base.."/chime.lua")
local FruitMotion=dofile(base.."/fruit_motion.lua")

local store=Storage.new(file,sjson,base.."/growth",Timer.valid)
local stamp=millis()
local epoch=time and time.get and time.get() or 0
math.randomseed((math.floor(epoch or 0)~stamp)&0x7fffffff)
local game=Timer.new(store:load(),function(s)return store:save(s)end,math.random)
local gesture=Gesture.new()
local audio=Chime.new(base)
local view=Render.new(lv_scr_act(),base)
local wallclock=WallClock.new(lv_scr_act())
local motion=FruitMotion.new(base)
local poll=tmr.create()
local raw,now,pitch,tilt_at=stamp,0,0,nil
local loader=tmr.create()
local preparing,load_at=false,0
local stopped=false
local PAD_SOURCE="ble-main"
-- HID Pad maps SELECT and HOME to bits 12 and 15.
local PAD_EXIT=0x1000 | 0x8000
local poll_pad,pad_buttons
local last_mode,last_second,last_step,last_stage,last_theme
local sound_mode="garden"
local pressed_mode,pressed_blocked,last_short
gesture:reset(game.mode,0)
local health={ticks=0,render_calls=0,max_render_ms=0,max_digit_ms=0,max_tick_gap_ms=0,max_garden_tick_ms=0,
  feedback_ms=0,load_ms=0,max_load_slice_ms=0}
local function step_clock()
  local n=millis()
  now,raw=now+((n-raw)&0x7fffffff),n
  return now
end
local function stop()
  if stopped then return end
  stopped=true
  pcall(loader.unregister,loader)
  pcall(poll.unregister,poll)
  pcall(app.on,"imu",nil)
  pcall(key.off,key.HOME)
  if controller and controller.on then pcall(controller.on,PAD_SOURCE,nil) end
  pcall(audio.stop,audio)
  pcall(game.flush,game)
  pcall(motion.close,motion)
  pcall(wallclock.close,wallclock)
  pcall(view.close,view)
  if app.set_home_exit then pcall(app.set_home_exit,true) end
  _G.LIGHT_TIMER=nil
end
local function exit() stop();pcall(app.exit) end
local function present()
  if preparing then
    view.dino:tick(now,0,"garden")
    return
  end
  local mode=game.mode
  wallclock:update(mode=="garden",now)
  if sound_mode~=mode and sound_mode=="ringing" then audio:stop() end
  local remaining,stage=game:remaining(now),game:stage()
  local water_step=mode=="water" and math.min(5,1+math.floor((now-game.water_at)/300)) or 0
  local garden=mode=="garden" or mode=="water"
  if mode~=last_mode or remaining~=last_second or water_step~=last_step or stage~=last_stage or game.theme~=last_theme then
    local before=millis()
    if not garden and motion.stage then motion:hide() end
    view:update(mode,game.theme,remaining,game:progress(now),stage,water_step)
    if garden then motion:show(view.background,stage) end
    local draw_ms=(millis()-before)&0x7fffffff
    health.render_calls=health.render_calls+1
    health.max_render_ms=math.max(health.max_render_ms,draw_ms)
    if mode=="running" and last_mode=="running" then health.max_digit_ms=math.max(health.max_digit_ms,draw_ms) end
    last_mode,last_second,last_step,last_stage,last_theme=mode,remaining,water_step,stage,game.theme
  end
  if garden then
    local began=millis()
    local lateral=tilt_at and now-tilt_at<=300 and pitch or 0
    motion:tick(now,lateral)
    view.dino:tick(now,-lateral,mode,water_step)
    health.max_garden_tick_ms=math.max(health.max_garden_tick_ms,(millis()-began)&0x7fffffff)
  end
  if sound_mode~=mode and mode=="ringing" then
    local ok,status=audio:start()
    health.last_sound=ok and "started" or tostring(status)
  end
  sound_mode=mode
end
local last_tick,retry_at=0,0
local function tick()
  if app.exiting() then stop();return end
  if poll_pad then
    local ok,event=pcall(controller.state,PAD_SOURCE)
    local buttons=ok and type(event)=="table" and event.connected~=false and math.tointeger(event.buttons) or 0
    if pad_buttons and (buttons & ~pad_buttons & PAD_EXIT)~=0 then exit();return end
    pad_buttons=buttons
  end
  step_clock()
  if last_tick>0 then health.max_tick_gap_ms=math.max(health.max_tick_gap_ms,now-last_tick) end
  last_tick=now
  game:tick(now)
  if gesture.mode~=game.mode then gesture:reset(game.mode,now) end
  if not preparing then
    while gesture.count>0 do
      local action,at=gesture:pop()
      if game.mode=="garden" then view.dino:react(action,now)
      else game:action(action,at) end
      if gesture.mode~=game.mode then gesture:reset(game.mode,now) end
    end
  end
  if game.dirty and game.mode~="setup" and now>=retry_at then game:flush();retry_at=now+8000 end
  present()
  health.ticks=health.ticks+1
end
local function guarded(fn,...)
  if stopped then return end
  local ok,err=pcall(fn,...)
  if ok then return end
  pcall(print,"Light Timer: "..tostring(err))
  pcall(file.putcontents,base.."/last_error.txt",tostring(err))
  exit()
end
local function load_tick()
  if app.exiting() then stop();return end
  if not preparing then return end
  step_clock()
  local start=raw
  local ready,reason=view:advance_setup()
  if ready or reason then
    loader:stop()
    if reason then
      game:cancel()
      view.dino:hide()
      last_mode=nil
      health.load_error=tostring(reason)
    end
    preparing=false
    step_clock()
    gesture:reset(game.mode,now)
    present()
    health.load_ms=step_clock()-load_at
  end
  health.max_load_slice_ms=math.max(health.max_load_slice_ms,(millis()-start)&0x7fffffff)
end
local function begin_setup()
  load_at=now
  if not view:prepare_setup(game.theme,game:remaining(now)) then
    game:cancel()
    gesture:reset(game.mode,now)
    return
  end
  preparing=true
  if motion.stage then motion:hide() end
  view.dino:react("prepare",now)
  view.dino:tick(now,0,"garden")
  health.feedback_ms=step_clock()-load_at
  loader:alarm(20,tmr.ALARM_AUTO,function()guarded(load_tick)end)
end
_G.LIGHT_TIMER={stop=stop,game=game,view=view,wallclock=wallclock,audio=audio,motion=motion,health=health,
  preparing=function() return preparing end}
assert(app.set_home_exit(false),"固件需要支持 HOME 事件")
-- 固件会合并尚未分发的姿态事件。已送达的短动作必须在回调里识别；
-- 仅入队，不运行渲染、音频或存档操作。相同源时间戳不会重复积分。
app.on("imu",function(_,roll,lateral,gx,gy,gz,source_ms)
  if stopped or type(roll)~="number" or type(lateral)~="number" then return end
  if not (math.abs(roll)<=180 and math.abs(lateral)<=180) then return end
  local delivered=step_clock()
  local at=delivered
  if type(source_ms)=="number" and source_ms%1==0 then
    local age=(raw-source_ms)&0x7fffffff
    if age>500 then return end
    at=delivered-age
  end
  if gesture.mode~=game.mode then gesture:reset(game.mode,delivered) end
  if preparing or pressed_mode or (gesture.since and at<gesture.since) or (gesture.last and at<=gesture.last) then return end
  pitch,tilt_at=lateral,at
  gesture:record(roll,lateral,at,game.mode)
end)
local function home(event)
  step_clock()
  if event==key.LONG_START then exit();return end
  if event==key.START then
    pressed_mode,pressed_blocked=game.mode,preparing
    if game.mode=="ringing" then audio:stop() end
    return
  end
  if event==key.LONG_END then pressed_mode,pressed_blocked=nil,nil;return end
  if event~=key.SHORT then return end
  local accept=not pressed_blocked and not preparing and (not pressed_mode or pressed_mode==game.mode)
  pressed_mode,pressed_blocked=nil,nil
  if not accept or last_short==now then return end
  last_short=now
  if game.mode=="setup" and gesture.mode=="setup" then
    -- 最后一次拨动可能已经确认，尚未轮到界面刷新；按键确认应采用新时长。
    while gesture.count>0 do
      local action,at=gesture:pop()
      game:action(action,at)
    end
  end
  if game.mode=="ringing" then audio:stop() end
  game:tick(now)
  local previous=game.mode
  game:action("home",now)
  if previous=="garden" and game.mode=="setup" then begin_setup() end
  if gesture.mode~=game.mode then
    gesture:reset(game.mode,now)
    pitch,tilt_at=0,nil
  end
end
key.on(key.HOME,function(e) guarded(home,e) end)
if controller then
  poll_pad=controller.state~=nil
  if controller.on then
    local ok,result,reason=pcall(controller.on,PAD_SOURCE,function(_,event)
      if type(event)=="table" and event.connected~=false and type(event.pressed)=="number"
        and (event.pressed & PAD_EXIT)~=0 then guarded(exit) end
    end)
    if ok and result~=false and not reason then poll_pad=false end
  end
end
guarded(tick)
if not stopped then poll:alarm(50,tmr.ALARM_AUTO,function()guarded(tick)end) end
