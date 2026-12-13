-- 星雪粒子钟。目录随安装位置解析，运行期间只读 SD 卡。
local old = rawget(_G, "STARCLOCK")
if old and old.stop then old.stop() end

local dir = assert(app.current().entry:match("^(.*/)[^/]+$"), "应用目录无效")
local Clock = dofile(dir .. "clock.lua")
local FPS, PERIOD = 12, 28000
local PAD, EXIT = "ble-main", 0x1000 | 0x8000
local root, image, tick, paint, movie
local done, keyBound, padBound, padPoll, lastPad
local offsets, cursor, frame, retry, warned = {[0] = 0}, 0, -1, 0, false

local function closeMovie()
  if movie then pcall(movie.close, movie); movie = nil end
end

local function stop()
  if done then return end
  done = true
  if tick then pcall(tick.unregister, tick) end
  if keyBound then pcall(key.off, key.HOME) end
  if padBound then pcall(controller.on, PAD, nil) end
  if app.set_home_exit then pcall(app.set_home_exit, true) end
  closeMovie()
  if image then pcall(lv_img_set_src, image, nil) end
  if root then pcall(lv_obj_del, root) end
  root, image, paint, tick = nil, nil, nil, nil
  _G.STARCLOCK = nil
end
_G.STARCLOCK = {stop = stop}

local function leave()
  if done then return end
  stop()
  pcall(app.exit)
end

local function keys()
  if key and key.on and key.HOME then
    key.on(key.HOME, function(e)
      if e == key.SHORT or e == key.LONG_START then leave() end
    end)
    keyBound = true
    if app.set_home_exit then app.set_home_exit(false) end
  end
  if controller and controller.on then
    local ok, value, err = pcall(controller.on, PAD, function(_, state)
      if type(state) == "table" and state.connected ~= false
        and type(state.pressed) == "number" and (state.pressed & EXIT) ~= 0 then leave() end
    end)
    padBound = ok and value ~= false and not err
  end
  padPoll = not padBound and controller and controller.state
end

local function pollPad()
  if not padPoll then return end
  local ok, pad = pcall(padPoll, PAD)
  local mask = ok and type(pad) == "table" and pad.connected ~= false
               and math.tointeger(pad.buttons) or 0
  if lastPad and (mask & ~lastPad & EXIT) ~= 0 then leave() end
  lastPad = mask
end

local function read(fd, count)
  local piece = fd:read(count)
  assert(piece and #piece > 0, "资源读取中断")
  if #piece == count then return piece end
  local parts = {piece}
  count = count - #piece
  while count > 0 do
    piece = fd:read(count)
    assert(piece and #piece > 0, "资源长度不足")
    parts[#parts + 1] = piece
    count = count - #piece
  end
  return table.concat(parts)
end

-- 每条记录为 4 字节小端长度和一张完整 320×240 JPEG。
-- 首轮建立偏移表。遇到卡顿时只读跳过帧的长度，不解码这些帧。
local function present(want)
  if not movie then
    movie = assert(file.open(dir .. "film.mjpg", "r"), "找不到动态背景")
    cursor = 0
  end
  if cursor ~= want and offsets[want] then
    assert(movie:seek("set", offsets[want]))
    cursor = want
  end
  for _ = 1, 6 do
    local a, b, c, d = read(movie, 4):byte(1, 4)
    local size = a | (b << 8) | (c << 16) | (d << 24)
    assert(size > 4 and size <= 131072, "动态背景帧长度无效")
    local index = cursor
    cursor = cursor + 1
    offsets[cursor] = offsets[index] + 4 + size
    if index == want then
      local jpeg = read(movie, size)
      assert(jpeg:byte(1) == 255 and jpeg:byte(2) == 216
        and jpeg:byte(-2) == 255 and jpeg:byte(-1) == 217, "JPEG 帧不完整")
      local value, err = lv_img_set_src(image, jpeg)
      if value == false or err then error(err or "动态背景解码失败", 0) end
      return true
    end
    assert(movie:seek("set", offsets[cursor]))
  end
end

local stamp, phase = 0, 0
local function advance()
  if done then return end
  if app.exiting() then stop(); return end
  local now = millis()
  local elapsed = (now - stamp) & 0x7fffffff
  stamp = now
  phase = (phase + elapsed % PERIOD) % PERIOD
  retry = math.max(0, retry - elapsed)
  local nextFrame = phase * FPS // 1000
  if nextFrame == frame then return end
  frame = nextFrame
  pollPad()
  if done then return end
  local epoch, usec
  if time and time.get then epoch, usec = time.get() end
  local pulse = type(usec) == "number" and (usec // 1000) * FPS // 1000 or frame
  paint(epoch, pulse)
  if retry > 0 then return end
  local ok, err = pcall(present, frame)
  if not ok then
    if not warned then print("[星雪粒子钟] " .. tostring(err)) end
    warned = true
    closeMovie()
    offsets, retry = {[0] = 0}, 4000
  end
end

local function guard(fn)
  local ok, err = pcall(fn)
  if not ok then
    print("[星雪粒子钟] " .. tostring(err))
    leave()
  end
end

local function start()
  root = lv_obj_create(lv_scr_act())
  assert(root and root ~= 0, "无法创建时钟页面")
  lv_obj_remove_style_all(root)
  lv_obj_set_size(root, 320, 240)
  lv_obj_set_pos(root, 0, 0)
  if LV_OBJ_FLAG_SCROLLABLE then lv_obj_clear_flag(root, LV_OBJ_FLAG_SCROLLABLE) end
  lv_obj_set_style_bg_color(root, 0x040B19, 0)
  lv_obj_set_style_bg_opa(root, 255, 0)
  image = lv_img_create(root)
  assert(image and image ~= 0, "无法创建背景")
  lv_obj_set_pos(image, 0, 0)
  if lv_img_set_antialias then pcall(lv_img_set_antialias, image, false) end
  paint = Clock.new(root, dir, read)
  keys()
  tick = tmr.create()
  stamp = millis()
  advance()
  if not done then
    tick:alarm(16, tmr.ALARM_AUTO, function() guard(advance) end)
  end
end

guard(start)
