-- HoloCubic foreground app. Start from the Cubic launcher.
local key_name = "GLASS_AQUARIUM_MVP"
local prior = rawget(_G, key_name)
if prior then prior.stop() end

local current = assert(app.current(), "玻璃鱼缸需要 Cubic 启动器")
local path = assert(current.entry:match("^(.*)/[^/]+$"), "无法确定应用目录")

local Rules = dofile(path .. "/rules.lua")
local Storage = dofile(path .. "/storage.lua")
local Game = dofile(path .. "/game.lua")
local Scenes = dofile(path .. "/scenes.lua")
local Water = dofile(path .. "/water.lua")
local Display = dofile(path .. "/display.lua")
local Tank = dofile(path .. "/tank_layout.lua")
local Tide = dofile(path .. "/tide.lua")
local TideView = dofile(path .. "/tide_view.lua")
local Breath = dofile(path .. "/breath.lua")
local FeedChime = dofile(path .. "/feed_chime.lua")

local function wall_clock()
  if not time or not time.get then return end
  local ok, seconds = pcall(time.get)
  if ok and type(seconds) == "number" and seconds >= 1704067200 and seconds < 4102444800 then
    return math.floor(seconds)
  end
end

local function local_calendar()
  if not wall_clock() or not time.getlocal then return end
  local ok, cal = pcall(time.getlocal)
  if ok and type(cal) == "table" then return cal end
end

local function local_day()
  local cal = local_calendar()
  if not cal then return end
  local year = math.tointeger(tonumber(cal.year))
  local month = math.tointeger(tonumber(cal.mon or cal.month))
  local day = math.tointeger(tonumber(cal.day))
  if year and year >= 2024 and month and month >= 1 and month <= 12 and day and day >= 1 and day <= 31 then
    return string.format("%04d-%02d-%02d", year, month, day)
  end
end

local clock_at, clock_digits = 0, "----"

local function watch_clock(now)
  if now < clock_at then return clock_digits end
  clock_at = now + 1
  local cal = local_calendar()
  local hour = cal and math.tointeger(tonumber(cal.hour))
  local minute = cal and math.tointeger(tonumber(cal.min))
  if hour and hour >= 0 and hour < 24 and minute and minute >= 0 and minute < 60 then
    clock_digits = string.format("%02d%02d", hour, minute)
  else
    clock_digits = "----"
  end
  return clock_digits
end

local random_seed = (math.floor(wall_clock() or 0) ~ millis()) & 0x7fffffff
math.randomseed(random_seed)
local store = Storage.new(file, sjson, path .. "/progress", Rules.valid)
local game = Game.new({rules=Rules,store=store,day=local_day,rng=math.random,tide=Tide,tank=Tank},0)
local scenes = Scenes.new(Water,nil,Tank,TideView)
local breath, chime = Breath.new(i2s), FeedChime.new(i2s)
local root = lv_scr_act()
lv_obj_clean(root)
local ready, screen = pcall(function()
  return Display.new(root, path, dofile(path .. "/atlas.lua"))
end)
if not ready then
  print("Glass Aquarium: " .. tostring(screen))
  breath:close()
  chime:close()
  app.exit()
  return
end
local timer = tmr.create()
local raw_time = millis()
local now, roll, pitch = 0, 0, 0
local previous, shock_time, shock_since, shock_seq
local lean_start, lean_direction, lean_armed
local next_feed_side = "left"
local TILT_TRIGGER, TILT_HOLD = 18, .14
local last_knock = -1
local stopped = false

local function stop()
  if stopped then return end
  stopped = true
  timer:unregister()
  app.on("imu", nil)
  key.off(key.HOME)
  if breath then breath:close() end
  chime:close()
  if game.feeding then scenes:end_feed(game,now) end
  if app.set_home_exit then app.set_home_exit(true) end
  screen:close()
  _G[key_name] = nil
end

_G[key_name] = {stop=stop}
assert(app.set_home_exit and app.set_home_exit(false), "Firmware must support app HOME events")

app.on("imu", function(_, r, p)
  roll, pitch = tonumber(r) or 0, tonumber(p) or 0
end)

local function confirm()
  if game.feeding then scenes:end_feed(game, now) end
  game:act("confirm", now)
end

local function feed()
  local side=next_feed_side
  if math.abs(pitch)>=8 then side=pitch>0 and "left" or "right" end
  if game:feed(now,side=="left" and 77 or 243,side) then
    next_feed_side=side=="left" and "right" or "left"
    if breath then breath:close(); breath=nil end
    chime:play(side,now)
  end
end

key.on(key.HOME, function(evt)
  if stopped then return end
  if evt == key.LONG_START then
    stop()
    app.exit()
  elseif evt == key.SHORT then
    confirm()
  end
end)

local function sample_shock()
  if not imu or not imu.raw then return end
  local ax, ay, az, _, _, _, _, seq = imu.raw()
  if not ax or not ay or not az or not seq or seq == shock_seq then return end
  shock_seq = seq
  if previous and math.abs(roll) < 26 and math.abs(pitch) < 26 and now-last_knock > .38 then
    local distance = math.sqrt((ax-previous[1])^2+(ay-previous[2])^2+(az-previous[3])^2)/4096
    local magnitude = math.sqrt(ax*ax+ay*ay+az*az)/4096
    if distance > .52 and math.abs(magnitude-1) > .23 then
      if shock_time and shock_since==game.since and now-shock_time <= .36 then
        local x = math.min(280, math.max(40, 160-pitch*6))
        game:knock(now, x)
        last_knock, shock_time = now, nil
      else shock_time,shock_since=now,game.since end
    end
  end
  previous = {ax, ay, az}
end

local function sample_watch_tilt()
  if game.scene~="watch" then
    lean_start,lean_direction,lean_armed=nil,nil,false
  elseif math.abs(roll)<=8 and math.abs(pitch)<=12 then
    lean_start,lean_direction,lean_armed=nil,nil,true
  elseif lean_armed and math.abs(roll)>=TILT_TRIGGER and math.abs(pitch)<=16 then
    local direction=roll>0 and 1 or -1
    if direction~=lean_direction then lean_start,lean_direction=now,direction end
    if now-lean_start>=TILT_HOLD then
      lean_start,lean_direction,lean_armed=nil,nil,false
      if direction>0 then
        scenes:blow(game,now)
      else
        feed()
      end
    end
  else
    lean_start,lean_direction=nil,nil
  end
end

local function render_tick()
  local current_ms = millis()
  local elapsed = ((current_ms - raw_time) & 0xffffffff) / 1000
  now, raw_time = now + elapsed, current_ms
  if app.exiting() then stop(); return end
  game:tick(now)
  sample_shock()
  sample_watch_tilt()
  local dt = math.min(.12, elapsed)
  game:update_tide(now,dt,-pitch,roll)
  scenes:update(game,now,dt,-pitch)
  if not chime:poll(now) then
    if not breath then breath=Breath.new(i2s) end
    if breath:poll(now) then scenes:blow(game,now) end
  end
  scenes:draw(screen, game, now, game.scene=="watch" and watch_clock(now) or nil)
end

local function checked_tick()
  local ok, err = pcall(render_tick)
  if not ok then
    print("Glass Aquarium: " .. tostring(err))
    stop()
    if app.exit then app.exit() end
  end
end

checked_tick()
if not stopped then timer:alarm(40, tmr.ALARM_AUTO, checked_tick) end
