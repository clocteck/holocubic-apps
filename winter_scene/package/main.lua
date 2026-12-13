-- Based on https://github.com/zc9276688-art/holocubic-winter-scene (MIT).
local VERSION = "1.2.1"
local APP_KEY = "APP_WINTER_SCENE"
local DIR = assert(app.current().entry:match("^(.*/)[^/]+$"))
local CONFIG_PATH = DIR .. "config.json"
local previous = rawget(_G, APP_KEY)
if previous and previous.stop then pcall(function() previous.stop("reload") end) end

local W, H = 320, 240
local CX, TREE_TOP, TREE_BASE = 160, 80, 236
local TAU = math.pi * 2
local APP = {
  timer = nil,
  canvas = nil,
  static_canvas = nil,
  snow = {},
  lights = {},
  rockets = {},
  particles = {},
  particle_pool = {},
  firework_side = 1,
  flashes = {},
  pending = {},
  elapsed = 0,
  auto = true,
  interval = 1,
  auto_ms = 0,
  auto_count = 0,
  auto_sent = 0,
  launched = 0,
  stopped = false,
  last_tick_ms = 0,
  perf = {frames = 0, window_frames = 0, window_start = 0, fps = 0}
}
_G[APP_KEY] = APP
for index = 1, 216 do APP.particle_pool[index] = {} end

local function clamp(value, low, high)
  return math.max(low, math.min(high, value))
end

local function px(value)
  return math.floor(value + 0.5)
end

local raw_config = file.getcontents(CONFIG_PATH)
if raw_config then
  local ok, decoded = pcall(sjson.decode, raw_config)
  if ok and type(decoded) == "table" then
    if type(decoded.auto) == "boolean" then APP.auto = decoded.auto end
    if type(decoded.interval) == "number" then APP.interval = clamp(decoded.interval, 1, 8) end
  end
end

math.randomseed(millis())
local root = lv_scr_act()
lv_obj_clean(root)
lv_obj_set_style_bg_color(root, 0x000000, 0)
lv_obj_set_style_bg_opa(root, 255, 0)
APP.canvas = lv_canvas_create(root, W, H, LV_IMG_CF_TRUE_COLOR)
lv_obj_set_pos(APP.canvas, 0, 0)
APP.static_canvas = lv_canvas_create(root, W, H, LV_IMG_CF_TRUE_COLOR)
if APP.static_canvas then lv_obj_set_pos(APP.static_canvas, 0, H) end

local SEG_COORDS = {0, 0, 0, 0}
local SEG_STYLE = {color = 0xFFFFFF, opa = 255, width = 1}
local function segment(canvas, x1, y1, x2, y2, color, opacity, width)
  SEG_COORDS[1], SEG_COORDS[2] = px(x1), px(y1)
  SEG_COORDS[3], SEG_COORDS[4] = px(x2), px(y2)
  SEG_STYLE.color = color
  SEG_STYLE.opa = clamp(px(opacity or 255), 0, 255)
  SEG_STYLE.width = width or 1
  lv_canvas_draw_line(canvas, SEG_COORDS, 2, SEG_STYLE)
end

local function rect(canvas, x, y, width, height, color, opacity)
  if width <= 0 or height <= 0 then return end
  lv_canvas_draw_rect(canvas, px(x), px(y), math.max(1, px(width)), math.max(1, px(height)), color, clamp(px(opacity or 255), 0, 255))
end

local ARC_STYLE = {color = 0xFFFFFF, opa = 255, width = 1}
local function arc(canvas, x, y, radius, color, opacity, width)
  ARC_STYLE.color = color
  ARC_STYLE.opa = clamp(px(opacity or 255), 0, 255)
  ARC_STYLE.width = width or 1
  lv_canvas_draw_arc(canvas, px(x), px(y), math.max(1, px(radius)), 0, 360, ARC_STYLE)
end

local function tree_point(h, x, depth)
  local tier = (h * 9) % 1
  local width = (3 + h * 64) * (0.78 + (1 - tier) * 0.22)
  local z = depth * width
  local top = TREE_TOP + 14
  return CX + x * width * (1 + z / 420) + z * 0.08,
    top + h * (TREE_BASE - top) + z * 0.05
end

local function draw_static_scene(canvas)
  lv_canvas_fill_bg(canvas, 0x000000, 255)

  for tier = 1, 10 do
    local h = tier / 10
    local y = TREE_TOP + 14 + h * (TREE_BASE - TREE_TOP - 14)
    local half = 3 + h * 60
    segment(canvas, CX, y - 14, CX - half, y + 2, 0x71939D, 24, 1)
    segment(canvas, CX, y - 14, CX + half, y + 2, 0xA8C7CF, 32, 1)
  end

  for index = 1, 950 do
    local h = math.random() ^ 0.92
    local angle = math.random() * TAU
    local radial = math.sqrt(math.random())
    local depth = math.sin(angle) * radial
    local front = (depth + 1) * 0.5
    local x, y = tree_point(h, math.cos(angle) * radial, depth)
    local roll = math.random()
    local color = front > 0.56 and 0xE8F6F7 or 0x78919C
    local opacity = (40 + math.random() * 150) * (0.55 + front * 0.65)
    local size = front > 0.62 and roll > 0.48 and 2 or 1
    rect(canvas, x, y, size, 1, color, opacity)
  end

  local ornament_colors = {0xFFD38B, 0xFF8FA9, 0xA5E9DF, 0xF4E7C1}
  for index = 1, 7 do
    local h = 0.22 + index * 0.09
    local angle = index * 2.15
    local x, y = tree_point(h, math.cos(angle) * 0.55, 0.5 + math.sin(index) * 0.35)
    local color = ornament_colors[(index - 1) % #ornament_colors + 1]
    rect(canvas, x - 1, y - 3, 2, 1, 0xD9C69A, 210)
    rect(canvas, x - 1, y - 2, 3, 1, color, 230)
    rect(canvas, x - 2, y - 1, 5, 2, color, 225)
    rect(canvas, x - 1, y + 1, 3, 1, color, 190)
    rect(canvas, x - 1, y - 2, 1, 1, 0xFFFFFF, 225)
  end

  local previous_x, previous_y
  for index = 0, 150 do
    local t = index / 150
    local h = 0.025 + t * 0.965
    local angle = t * TAU * 3.35 + 0.35
    local depth = math.cos(angle)
    local x, y = tree_point(h, math.sin(angle) * 1.06, depth)
    if previous_x then
      segment(canvas, previous_x, previous_y, x, y, 0xDDF5F4, 45 + math.max(0, depth) * 180, 1)
    end
    previous_x, previous_y = x, y
  end

  for index = 1, 48 do
    local x = CX + (math.random() - 0.5) * 155
    local y = 233 + math.random() * 7
    rect(canvas, x, y, 1, 1, 0xB9D4D8, 25 + math.random() * 55)
  end
end

if APP.static_canvas then
  lv_canvas_frame_begin(APP.static_canvas)
  draw_static_scene(APP.static_canvas)
  lv_canvas_frame_end(APP.static_canvas)
end
local STATIC_SOURCE = {canvas_id = APP.static_canvas}
local STATIC_STYLE = {opa = 255}

for index = 1, 30 do
  local h = math.random()
  local angle = math.random() * TAU
  local radial = math.sqrt(math.random())
  local roll = math.random()
  local color = 0xE9FAFF
  if roll > 0.68 and roll <= 0.82 then color = 0xFFD58A
  elseif roll > 0.82 and roll <= 0.9 then color = 0xFF9DB8
  elseif roll > 0.9 then color = 0x8CF2D1 end
  APP.lights[index] = {
    h = h,
    x = math.cos(angle) * radial,
    depth = math.sin(angle) * radial,
    phase = math.random() * TAU,
    speed = 0.8 + math.random() * 2.3,
    color = color,
    size = math.random() > 0.82 and 2 or 1
  }
end
table.sort(APP.lights, function(a, b) return a.depth < b.depth end)

local SNOW_ARMS = {}
for arm = 0, 5 do
  local angle = arm / 6 * TAU
  local a1, a2 = angle + 0.68, angle - 0.68
  SNOW_ARMS[arm + 1] = {
    dx = math.cos(angle), dy = math.sin(angle),
    b1x = math.cos(a1), b1y = math.sin(a1),
    b2x = math.cos(a2), b2y = math.sin(a2)
  }
end

local function reset_snow(flake, initial)
  flake.x = math.random() * (W + 30) - 15
  flake.y = initial and math.random() * H or -8 - math.random() * 30
  flake.depth = 0.3 + math.random() * 0.7
  flake.size = 2.2 + math.random() * 3.4
  flake.speed = 7 + math.random() * 16
  flake.phase = math.random() * TAU
  flake.angle = math.random() * TAU
  flake.spin = (math.random() - 0.5) * 1.5
  flake.flip = math.random() * TAU
  flake.flip_speed = 0.8 + math.random() * 1.9
  flake.drift = (math.random() - 0.5) * 5
end
for index = 1, 22 do
  local flake = {}
  reset_snow(flake, true)
  APP.snow[index] = flake
end

local FIREWORK_COLORS = {0xFFD07B, 0x9DE7FF, 0xFF96B7, 0x8CF2D1, 0xC4A8FF, 0xF4F8FF}

local function launch_firework(target_x, target_y, flight_time)
  if #APP.rockets >= 10 then return false end
  local side
  if type(target_x) == "number" then
    side = target_x < CX and -1 or 1
  else
    side = APP.firework_side
    APP.firework_side = -APP.firework_side
  end
  target_x = side < 0 and (30 + math.random() * 42) or (W - 30 - math.random() * 42)
  if type(target_y) ~= "number" then target_y = 32 + math.random() * 82 end
  target_y = clamp(target_y, 28, 126)
  local start_x = side < 0 and (7 + math.random() * 17) or (W - 7 - math.random() * 17)
  local start_y = H + 4
  local distance = math.sqrt((target_x - start_x) ^ 2 + (target_y - start_y) ^ 2)
  APP.rockets[#APP.rockets + 1] = {
    x = start_x, y = start_y, old_x = start_x, old_y = start_y,
    start_x = start_x, start_y = start_y, target_x = target_x, target_y = target_y,
    elapsed = 0, duration = flight_time or clamp(distance / 118, 0.5, 1.35),
    sway = (math.random() - 0.5) * 12,
    color = FIREWORK_COLORS[math.random(1, #FIREWORK_COLORS)]
  }
  APP.launched = APP.launched + 1
  return true
end

local function queue_firework(delay, x, y)
  if #APP.pending >= 16 then return end
  APP.pending[#APP.pending + 1] = {at = APP.elapsed + delay, x = x, y = y}
end

local function launch_burst()
  for index = 1, 5 do queue_firework((index - 1) * 0.38 + math.random() * 0.08) end
end

local function explode(rocket)
  local total = 72
  -- Live particles stay in launch order. Reuse only as many of the
  -- oldest trails as needed to give this burst a complete set of sparks.
  local pool, live = APP.particle_pool, APP.particles
  local reuse = total - #pool
  if reuse > 0 then
    local n = #live
    table.move(live, 1, reuse, #pool + 1, pool)
    table.move(live, reuse + 1, n, 1)
    for i = n - reuse + 1, n do live[i] = nil end
  end
  for index = 1, total do
    local particle = table.remove(pool)
    local inner = index <= 18
    local angle = math.random() * TAU
    local speed = inner and (3 + math.random() * 19) or (19 + math.random() * 43)
    local life = (inner and 1.25 or 1.35) + math.random() * 0.95
    local color = rocket.color
    if inner and math.random() < 0.62 then color = 0xF4F8FF
    elseif math.random() < 0.16 then color = 0xFFD07B end
    particle.x = rocket.target_x
    particle.y = rocket.target_y
    particle.vx = math.cos(angle) * speed
    particle.vy = math.sin(angle) * speed
    particle.life = life
    particle.max_life = life
    particle.gravity = 13 + math.random() * 9
    particle.drag = inner and 0.85 or 0.48
    particle.color = color
    particle.inner = inner
    particle.size = math.random() > 0.8 and 2 or 1
    APP.particles[#APP.particles + 1] = particle
  end
  APP.flashes[#APP.flashes + 1] = {x = rocket.target_x, y = rocket.target_y, life = 0.28, max_life = 0.28, color = rocket.color}
end

-- At the fastest setting, sample a count once per wall-clock second.
-- Stagger launches so three fireworks never all leave on the same frame.
local function auto_fireworks(ms)
  local period = APP.interval * 1000
  APP.auto_ms = APP.auto_ms + ms
  if APP.auto_count == 0 or APP.auto_ms >= period then
    APP.auto_ms = APP.auto_ms % period
    APP.auto_count = APP.interval == 1 and math.random(1, 3) or 1
    APP.auto_sent = 0
  end
  if APP.auto_sent < APP.auto_count and
     APP.auto_ms >= 120 + 1000 * APP.auto_sent / APP.auto_count then
    -- Equal flight times keep the same spacing at the point of bloom.
    local flight_time = APP.interval == 1 and 1 or nil
    if launch_firework(nil, nil, flight_time) then APP.auto_sent = APP.auto_sent + 1 end
  end
end

local function update(dt, ms)
  APP.elapsed = APP.elapsed + dt
  for index = #APP.pending, 1, -1 do
    local event = APP.pending[index]
    if event.at <= APP.elapsed then
      launch_firework(event.x, event.y)
      table.remove(APP.pending, index)
    end
  end
  if APP.auto then auto_fireworks(ms) end

  for index = #APP.rockets, 1, -1 do
    local rocket = APP.rockets[index]
    rocket.elapsed = rocket.elapsed + dt
    local progress = clamp(rocket.elapsed / rocket.duration, 0, 1)
    local eased = 1 - (1 - progress) ^ 1.25
    rocket.old_x, rocket.old_y = rocket.x, rocket.y
    rocket.x = rocket.start_x + (rocket.target_x - rocket.start_x) * eased + math.sin(progress * math.pi) * rocket.sway
    rocket.y = rocket.start_y + (rocket.target_y - rocket.start_y) * eased
    if progress >= 1 then
      explode(rocket)
      table.remove(APP.rockets, index)
    end
  end

  -- Compact the list once, even when many particles expire on this frame.
  local live, pool, kept = APP.particles, APP.particle_pool, 0
  for index = 1, #live do
    local particle = live[index]
    particle.life = particle.life - dt
    if particle.life <= 0 then
      pool[#pool + 1] = particle
    else
      kept = kept + 1
      live[kept] = particle
      local damping = math.max(0, 1 - particle.drag * dt)
      particle.vx = particle.vx * damping
      particle.vy = particle.vy * damping + particle.gravity * dt
      particle.x = particle.x + particle.vx * dt
      particle.y = particle.y + particle.vy * dt
    end
  end
  for index = kept + 1, #live do live[index] = nil end
  for index = #APP.flashes, 1, -1 do
    APP.flashes[index].life = APP.flashes[index].life - dt
    if APP.flashes[index].life <= 0 then table.remove(APP.flashes, index) end
  end

  for _, flake in ipairs(APP.snow) do
    flake.y = flake.y + flake.speed * (0.45 + flake.depth * 0.55) * dt
    flake.x = flake.x + (flake.drift + math.sin(APP.elapsed * 0.7 + flake.phase) * 2.4) * dt
    flake.angle = flake.angle + flake.spin * dt
    flake.flip = flake.flip + flake.flip_speed * dt
    if flake.y > H + 10 or flake.x < -20 or flake.x > W + 20 then reset_snow(flake, false) end
  end
end

local function draw_tree_lights(canvas)
  for _, light in ipairs(APP.lights) do
    local x, y = tree_point(light.h, light.x, light.depth)
    local pulse = 0.5 + math.sin(APP.elapsed * light.speed + light.phase) * 0.5
    local depth = 0.45 + (light.depth + 1) * 0.27
    local opacity = (55 + pulse * 200) * depth
    if pulse > 0.82 then arc(canvas, x, y, light.size + 1, light.color, opacity * 0.2, 1) end
    rect(canvas, x, y, light.size, light.size, light.color, opacity)
    if light.size == 2 and pulse > 0.86 then
      rect(canvas, x - 1, y, 4, 1, light.color, opacity * 0.4)
      rect(canvas, x, y - 1, 1, 4, light.color, opacity * 0.4)
    end
  end

  for bead = 0, 11 do
    local t = (bead / 12 + APP.elapsed * 0.025) % 1
    local h = 0.025 + t * 0.965
    local angle = t * TAU * 3.35 + 0.35
    local depth = math.cos(angle)
    if depth > -0.1 then
      local x, y = tree_point(h, math.sin(angle) * 1.06, depth)
      rect(canvas, x, y, depth > 0.65 and 2 or 1, 1, 0xF2FFFF, 150 + depth * 100)
      if depth > 0.8 then rect(canvas, x - 2, y, 5, 1, 0xE8FFFF, 65) end
    end
  end

  local star_y = TREE_TOP
  local pulse = 0.86 + math.sin(APP.elapsed * 1.8) * 0.14
  arc(canvas, CX, star_y, 6, 0xE8F7FF, 35 + pulse * 20, 1)
  arc(canvas, CX, star_y, 3, 0xFFF4D6, 55 + pulse * 35, 1)
  for ray = 0, 7 do
    local angle = ray / 8 * TAU
    local length = (ray % 2 == 0 and 12 or 7) * pulse
    segment(canvas, CX, star_y, CX + math.cos(angle) * length, star_y + math.sin(angle) * length, 0xFFF4D6, 235, 1)
  end
  rect(canvas, CX - 2, star_y - 2, 5, 5, 0xF4FBFF, 255)
end

local SNOW_COORDS = {}
for index = 1, 74 do SNOW_COORDS[index] = 0 end
local SNOW_STYLE = {color = 0xE5F5F7, opa = 255, width = 1}
local function snow_point(flake, x, y, cosine, sine, flip, index)
  local sx, sy = x * flip, y * 0.86
  SNOW_COORDS[index] = px(flake.x + sx * cosine - sy * sine)
  SNOW_COORDS[index + 1] = px(flake.y + sx * sine + sy * cosine)
end

local function draw_snowflake(canvas, flake, size, color, opacity, cosine, sine, flip)
  local index = 1
  for arm = 1, 6 do
    local arm_data = SNOW_ARMS[arm]
    local dx, dy = arm_data.dx, arm_data.dy
    local bx, by = dx * size * 1.12, dy * size * 1.12
    local branch = size * 0.68
    snow_point(flake, 0, 0, cosine, sine, flip, index)
    snow_point(flake, dx * size * 2, dy * size * 2, cosine, sine, flip, index + 2)
    snow_point(flake, bx, by, cosine, sine, flip, index + 4)
    snow_point(flake, bx + arm_data.b1x * branch, by + arm_data.b1y * branch, cosine, sine, flip, index + 6)
    snow_point(flake, bx, by, cosine, sine, flip, index + 8)
    snow_point(flake, bx + arm_data.b2x * branch, by + arm_data.b2y * branch, cosine, sine, flip, index + 10)
    index = index + 12
  end
  snow_point(flake, 0, 0, cosine, sine, flip, index)
  SNOW_STYLE.color = color
  SNOW_STYLE.opa = clamp(px(opacity), 0, 255)
  lv_canvas_draw_line(canvas, SNOW_COORDS, 37, SNOW_STYLE)
end

local function draw_snow(canvas)
  for _, flake in ipairs(APP.snow) do
    local flip_raw = math.cos(flake.flip)
    local flip = math.max(0.06, math.abs(flip_raw))
    local alpha = (65 + flake.depth * 185) * (0.45 + flip * 0.55)
    local color = flip_raw < 0 and 0x9DBCCB or 0xE5F5F7
    local cosine, sine = math.cos(flake.angle), math.sin(flake.angle)
    local size = flake.size * (0.62 + flake.depth * 0.38)
    draw_snowflake(canvas, flake, size, color, alpha, cosine, sine, flip)
  end
end

local function draw_fireworks(canvas)
  for _, flash in ipairs(APP.flashes) do
    local ratio = flash.life / flash.max_life
    arc(canvas, flash.x, flash.y, 3 + ratio * 3, flash.color, ratio * 100, 1)
    rect(canvas, flash.x - 1, flash.y - 1, 3, 3, 0xF4F8FF, ratio * 230)
  end
  for _, rocket in ipairs(APP.rockets) do
    segment(canvas, rocket.old_x, rocket.old_y + 8, rocket.x, rocket.y, 0xFFD07B, 135, 2)
    rect(canvas, rocket.x, rocket.y, 2, 2, 0xF4F8FF, 245)
  end
  for _, particle in ipairs(APP.particles) do
    local ratio = particle.life / particle.max_life
    local fade = clamp(ratio * 2.5, 0, 1)
    local opacity = fade * fade * (particle.inner and 190 or 240)
    if particle.inner then
      rect(canvas, particle.x, particle.y, particle.size, particle.size, particle.color, opacity)
    else
      segment(canvas, particle.x - particle.vx * 0.24, particle.y - particle.vy * 0.24,
        particle.x, particle.y, particle.color, opacity * 0.76, 1)
    end
  end
end

local function draw()
  local canvas = APP.canvas
  lv_canvas_frame_begin(canvas)
  lv_canvas_fill_bg(canvas, 0x000000, 255)
  if APP.static_canvas then
    lv_canvas_draw_img(canvas, 0, 0, STATIC_SOURCE, STATIC_STYLE)
  else
    draw_static_scene(canvas)
  end
  draw_fireworks(canvas)
  draw_snow(canvas)
  draw_tree_lights(canvas)
  lv_canvas_frame_end(canvas)
end

local APP_WEB_BASE = app.route_base():gsub("/+$", "")

local function json_response(data, status)
  return {status = status or "200 OK", type = "application/json; charset=utf-8", body = sjson.encode(data)}
end

local function state_payload()
  return {
    ok = true, version = VERSION, auto = APP.auto, interval = APP.interval,
    rockets = #APP.rockets, particles = #APP.particles, queued = #APP.pending,
    launched = APP.launched, fps = math.floor(APP.perf.fps * 10 + 0.5) / 10
  }
end

local function save_config()
  local ok, raw = pcall(sjson.encode, {auto = APP.auto, interval = APP.interval})
  if ok and file and file.putcontents then pcall(file.putcontents, CONFIG_PATH, raw) end
end

local function read_request_body(req)
  if not req then return "" end
  if req.body then return req.body end
  if req.payload then return req.payload end
  if not req.getbody then return "" end
  local chunks, total = {}, 0
  while true do
    local chunk = req.getbody()
    if not chunk or chunk == "" then break end
    total = total + #chunk
    if total > 2048 then return nil end
    chunks[#chunks + 1] = chunk
  end
  return table.concat(chunks)
end

local function request_json(req)
  local raw = read_request_body(req)
  if not raw or raw == "" then return {} end
  local ok, payload = pcall(sjson.decode, raw)
  if ok and type(payload) == "table" then return payload end
  return nil
end

local HTTP_ROUTES = {
  {kind = "GET", path = APP_WEB_BASE},
  {kind = "GET", path = APP_WEB_BASE .. "/"},
  {kind = "GET", path = APP_WEB_BASE .. "/index.html"},
  {kind = "GET", path = "/api/winter-scene/state"},
  {kind = "POST", path = "/api/winter-scene/launch"},
  {kind = "POST", path = "/api/winter-scene/burst"},
  {kind = "POST", path = "/api/winter-scene/auto"},
  {kind = "GET", path = "/api/winter-scene/snapshot"}
}

local function add_http_route(route, handler)
  local method = httpd[route.kind]
  if httpd.unregister then pcall(function() httpd.unregister(method, route.path) end) end
  local ok, err = pcall(function() httpd.dynamic(method, route.path, handler) end)
  if not ok then print("winter_scene: route failed " .. route.path .. " " .. tostring(err)) end
  return ok
end

if httpd and httpd.dynamic and httpd.GET and httpd.POST then
  local function control_page()
    local html = file.getcontents(DIR .. "control.html")
    if not html then return {status = "404 Not Found", body = "Missing control.html"} end
    return {status = "200 OK", type = "text/html; charset=utf-8", body = html}
  end
  local root_ok = add_http_route(HTTP_ROUTES[1], control_page)
  local slash_ok = add_http_route(HTTP_ROUTES[2], control_page)
  add_http_route(HTTP_ROUTES[3], control_page)
  add_http_route(HTTP_ROUTES[4], function()
    if APP.stopped then return json_response({ok = false, error = "应用已停止"}, "503 Service Unavailable") end
    return json_response(state_payload())
  end)
  add_http_route(HTTP_ROUTES[5], function(req)
    if APP.stopped then return json_response({ok = false, error = "应用已停止"}, "503 Service Unavailable") end
    local payload = request_json(req)
    if not payload then return json_response({ok = false, error = "指令格式不正确"}, "400 Bad Request") end
    launch_firework(payload.x, payload.y)
    return json_response(state_payload())
  end)
  add_http_route(HTTP_ROUTES[6], function()
    if APP.stopped then return json_response({ok = false, error = "应用已停止"}, "503 Service Unavailable") end
    launch_burst()
    return json_response(state_payload())
  end)
  add_http_route(HTTP_ROUTES[7], function(req)
    if APP.stopped then return json_response({ok = false, error = "应用已停止"}, "503 Service Unavailable") end
    local payload = request_json(req)
    if not payload or type(payload.enabled) ~= "boolean" then return json_response({ok = false, error = "指令格式不正确"}, "400 Bad Request") end
    APP.auto = payload.enabled
    if type(payload.interval) == "number" then APP.interval = clamp(payload.interval, 1, 8) end
    APP.auto_ms, APP.auto_count, APP.auto_sent = 0, 0, 0
    save_config()
    return json_response(state_payload())
  end)
  add_http_route(HTTP_ROUTES[8], function()
    if APP.stopped then return json_response({ok = false, error = "应用已停止"}, "503 Service Unavailable") end
    local snapshot = lv_snapshot_take(root, LV_IMG_CF_TRUE_COLOR)
    if not snapshot then return json_response({ok = false, error = "截图内存不足"}, "500 Internal Server Error") end
    local path = DIR .. "preview.png"
    local saved = lv_snapshot_save_to_png(snapshot, path)
    lv_snapshot_free(snapshot)
    return json_response({ok = saved and true or false, path = path})
  end)
  if root_ok and slash_ok and app.set_webui then pcall(app.set_webui, true) end
end

draw()
APP.timer = tmr.create()
APP.last_tick_ms = millis()
APP.perf.window_start = APP.last_tick_ms
APP.timer:alarm(40, tmr.ALARM_SEMI, function()
  if APP.stopped then return end
  if app.exiting() then APP.stop(); return end
  local now = millis()
  local ms = (now - APP.last_tick_ms) & 0x7fffffff
  local dt = clamp(ms / 1000, 0.001, 0.12)
  APP.last_tick_ms = now
  update(dt, ms)
  draw()
  local finished = millis()
  APP.perf.frames = APP.perf.frames + 1
  APP.perf.window_frames = APP.perf.window_frames + 1
  local window_ms = (finished - APP.perf.window_start) & 0x7fffffff
  if window_ms >= 1000 then
    APP.perf.fps = APP.perf.window_frames * 1000 / window_ms
    APP.perf.window_start = finished
    APP.perf.window_frames = 0
  end
  -- Leave idle time after each frame. A slow frame never queues catch-up work.
  local cost = (finished - now) & 0x7fffffff
  APP.timer:interval(math.max(40 - cost, 16, (2 * cost + 2) // 3))
  APP.timer:start()
end)
print("winter_scene: v" .. VERSION .. " started")

local PAD_SOURCE = "ble-main"
local PAD_SELECT, PAD_HOME = 4096, 32768

function APP.stop(_reason)
  if APP.stopped then return end
  APP.stopped = true
  if APP.timer then
    pcall(function() APP.timer:stop() end)
    pcall(function() APP.timer:unregister() end)
    APP.timer = nil
  end
  pcall(function() key.off() end)
  if controller and controller.on then controller.on(PAD_SOURCE, nil) end
  if httpd and httpd.unregister then
    for _, route in ipairs(HTTP_ROUTES) do pcall(function() httpd.unregister(httpd[route.kind], route.path) end) end
  end
  if app and app.set_webui then pcall(app.set_webui, false) end
  if lv_obj_clean then pcall(function() lv_obj_clean(root) end) end
  if rawget(_G, APP_KEY) == APP then _G[APP_KEY] = nil end
end
APP.shutdown = APP.stop

local function leave()
  if APP.stopped then return end
  APP.stop()
  app.exit()
end

key.on(key.HOME, function(event_type)
  if event_type == key.SHORT then leave() end
end)
if key.UP then
  key.on(key.UP, function(event_type)
    if event_type == key.SHORT then launch_firework() end
  end)
end
if controller and controller.on then
  controller.on(PAD_SOURCE, function(_, event)
    if (event.pressed & (PAD_SELECT | PAD_HOME)) ~= 0 then leave() end
  end)
end
