-- SPDX-License-Identifier: GPL-3.0-only
local Aquarium = {}
Aquarium.__index = Aquarium

Aquarium.left, Aquarium.right = 14, 306
Aquarium.top, Aquarium.bottom = 10, 224
Aquarium.waterline = Aquarium.bottom - (Aquarium.bottom - Aquarium.top) * 0.75
Aquarium.glyph_width = 8
Aquarium.fish_row_height = 12

local abs, sin, cos, sqrt = math.abs, math.sin, math.cos, math.sqrt
local tau = 2 * math.pi
local horizontal_gain = 1.30
local fish_colors = {
  0xFF9A51, 0xFFC36A, 0xFFE477, 0xC8E981, 0x89E98F,
  0x6AE1AB, 0x62DBCF, 0x56D3EF, 0x69BBFF, 0x799CFF
}
local opposite = { ["<"] = ">", [">"] = "<", ["("] = ")", [")"] = "(",
  ["/"] = "\\", ["\\"] = "/" }

local function clamp(value, low, high)
  return math.min(math.max(value, low), high)
end

local function smooth(value, target, rate, dt)
  return value + (target - value) * math.min(rate * dt, 1)
end

local function axis(angle, limit, gain)
  angle = (angle + 180) % 360 - 180
  local magnitude = clamp((abs(angle) - 2) * gain / (limit - 2), 0, 1)
  return angle < 0 and -magnitude or magnitude
end

local function mirror(text)
  return text:reverse():gsub(".", function(c) return opposite[c] or c end)
end

local function species(frames, row_height)
  row_height = row_height or Aquarium.fish_row_height
  local left_frames = {}
  local width = #frames[1][1]
  for i, frame in ipairs(frames) do
    left_frames[i] = {}
    for row, text in ipairs(frame) do
      assert(#text == width)
      left_frames[i][row] = mirror(text)
    end
  end
  return {
    right = frames, left = left_frames, row_height = row_height,
    half_width = width * Aquarium.glyph_width / 2,
    half_height = 6.5 + (#frames[1] - 1) * row_height / 2
  }
end

local large = species({
  { [[   /^^\   ]], [[><(::o )> ]], [[   \__/   ]] },
  { [[   /^^\   ]], [[>:(::o )> ]], [[   \__/   ]] }
})
local minnow = species({ {"><-o>"}, {">:-o>"} })
local tetra = species({ {"><:o>"}, {">.:o>"} })
-- Printable fish glyphs from POWER-PILL/ASCII-Aquarium v2.39.
local blue_dart = species({{">)))'>"}})
blue_dart.wave, blue_dart.color = true, 0x0096FF
local pink_tetra = species({{">(')>"}})
pink_tetra.wave, pink_tetra.color = true, 0xFF9EC8

-- HoloCubic-S3 kFishStyles[1] in a compact bitmap scale.
local x_tail = species({
  {[[/  /\  ]], [[X<((o)>]], [[\  \/  ]]},
  {[[/  /\  ]], [[x<((o)>]], [[\  \/  ]]}
}, 9)
x_tail.advance, x_tail.half_width, x_tail.half_height = 9, 31.5, 18
x_tail.color, x_tail.fin_color = 0xFFB077, 0xBE9AFB

-- Adapted from Asciiquarium's add_old_fish(). See FISH-CREDITS.txt.

local plume = species({
  {[[      \:.   ]], [[\;, ,;\\\,  ]], [[ \\;;:::::o>]], [[ //;;:::::/ ]], [[/;'  '///'  ]]},
  {[[      \:.   ]], [[ ;, ,;\\\,  ]], [[>\\;;:::::o>]], [[ //;;:::::/ ]], [[ ;'  '///'  ]]}
}, 6)
plume.half_width, plume.half_height = 36, 17

plume.color = 0x62DBCF

local jelly={half_width=18,half_height=21,color=0xFFC16C}
local catalog = {large=large, minnow=minnow, tetra=tetra, blue_dart=blue_dart, pink_tetra=pink_tetra, x_tail=x_tail, plume=plume,jelly=jelly}
local fish_order = {"large", "x_tail", "plume", "jelly", "minnow", "tetra", "blue_dart", "pink_tetra"}
Aquarium.defaults = {
  large=0, x_tail=1, plume=1, jelly=0, minnow=0, tetra=0, blue_dart=1, pink_tetra=1,
  plants=3, plant_style=3, bubbles=6, crabs=1, interval=-1, sound=2, portion=2, hunger=2
}
local reef_defaults = {style=1, chibi_plants=2, reef_bg=5, reef_density=2, reef_air=2, reef_light=1,
  fishing=0,difficulty=3,
  reef_slot1=0, reef_slot2=2, reef_slot3=10, reef_slot4=3, reef_slot5=4, fish_image=0, bg_image=0}
Aquarium.reef_presets={{2,1,1,1,1,1},{4,2,2,1,2,1},{4,4,4,3,3,2}}
function Aquarium.apply_presets(c)
  local preset=Aquarium.reef_presets[c.reef_density]
  if preset then
    for group,n in ipairs(preset) do c["reef_count"..group]=n end
  end
  local n=c.plants
  if c.plant_style==4 then
    if type(c.kelp)=="number" and type(c.pennywort)=="number" and type(c.feather)=="number" then
      c.plants=c.kelp+c.pennywort+c.feather
    end
  elseif type(n)=="number" then
    c.kelp=c.plant_style==1 and n or (c.plant_style==3 and math.floor(n/2) or 0)
    c.pennywort=n-c.kelp
    c.feather=0
  end
  return c
end
for i=1,8 do reef_defaults["chibi"..i]=1 end
for k,v in pairs(reef_defaults) do Aquarium.defaults[k]=v end
Aquarium.apply_presets(Aquarium.defaults)
local line_group_limit=10
local limits = {
  fishing=1,difficulty=3,
  style=3, reef_bg=8, reef_density=3, reef_air=3, reef_light=2, fish_image=16777215, bg_image=16777215,
  reef_slot1=15, reef_slot2=15, reef_slot3=15, reef_slot4=15, reef_slot5=15,
  plants=6, plant_style=4, kelp=6, pennywort=6, feather=6, bubbles=12, crabs=2, sound=3, portion=3, hunger=3
}
for _,id in ipairs(fish_order) do limits[id]=line_group_limit end
for group=1,6 do limits["reef_count"..group]=4 end
for i=1,8 do limits["chibi"..i]=4 end
local portions = {{3,5}, {4,6}, {6,8}}
local appetites = {
  {notice=0, pursuit=1, pause=1},
  {notice=0, pursuit=1.32, pause=0.68},
  {notice=0, pursuit=1.70, pause=0.45}
}
local feed_cooldown = 2.5
local intervals = {[-1]=true, [0]=true, [15]=true, [30]=true, [60]=true, [120]=true, [300]=true}

function Aquarium.valid(c)
  if type(c) ~= "table" or not intervals[c.interval] then return false end
  for key, limit in pairs(limits) do
    local n = c[key]
    if type(n) ~= "number" or n % 1 ~= 0 or n < 0 or n > limit then return false end
  end
  if c.style<1 or c.difficulty<1 or c.reef_bg==1 or (c.reef_bg==8 and c.bg_image==0) then return false end
  if c.chibi_plants~=2 and c.chibi_plants~=4 and c.chibi_plants~=6 then return false end
  for i=1,5 do if c["reef_slot"..i]==14 and c.fish_image==0 then return false end end
  if c.chibi1+c.chibi2+c.chibi3+c.chibi4>10 or c.chibi5+c.chibi6+c.chibi7+c.chibi8>10 then return false end
  for key in pairs(c) do
    if Aquarium.defaults[key] == nil then return false end
  end
  if c.portion < 1 or c.hunger < 1 or c.plant_style < 1 then return false end
  return c.large + c.x_tail + c.plume + c.jelly <= line_group_limit
     and c.kelp+c.pennywort+c.feather<=6
     and c.minnow + c.tetra + c.blue_dart + c.pink_tetra <= line_group_limit
end

-- The preview stored its draft fish roster in dart/box/sail. Switch to the
-- selected lineup on upgrade, while keeping the feeding and scenery settings.
function Aquarium.saved_config(c)
  if Aquarium.valid(c) then return Aquarium.apply_presets(c) end
  if type(c) ~= "table" then return nil end
  if c.dart == nil then
    local upgraded = {}
    for k,v in pairs(c) do upgraded[k]=v end
    if upgraded.reef_bg==1 then upgraded.reef_bg=2 end
    for k,v in pairs(reef_defaults) do if upgraded[k]==nil then upgraded[k]=v end end
    if upgraded.jelly==nil then upgraded.jelly=0 end
    if upgraded.plant_style == nil then upgraded.plant_style=Aquarium.defaults.plant_style end
    Aquarium.apply_presets(upgraded)
    if upgraded.portion == nil then upgraded.portion=Aquarium.defaults.portion end
    if upgraded.hunger == nil then upgraded.hunger=Aquarium.defaults.hunger end
    if Aquarium.valid(upgraded) then return upgraded end
    return nil
  end
  if c.box == nil or c.sail == nil then return nil end
  local upgraded = {}
  for key, value in pairs(Aquarium.defaults) do upgraded[key] = value end
  for _, key in ipairs({"interval", "sound", "plants", "bubbles", "crabs"}) do
    upgraded[key] = c[key]
  end
  Aquarium.apply_presets(upgraded)
  if Aquarium.valid(upgraded) then return upgraded end
end

local function next_feed(now, interval)
  if interval == 0 then return math.huge end
  return now + (interval == -1 and math.random(30, 60) or interval)
end

-- Keep existing fish (and their motion) when the Web UI changes another setting.
local function stock_lines(self,c)
  local retained, used, counts = {}, {}, {}
  for _, f in ipairs(self.fish) do
    local n = (counts[f.id] or 0) + 1
    if n <= c[f.id] then
      retained[#retained + 1], used[f.color], counts[f.id] = f, true, n
    end
  end
  local palette = {}
  for _, color in ipairs(fish_colors) do
    if not used[color] then palette[#palette + 1] = color end
  end
  for _, id in ipairs(fish_order) do
    for n = (counts[id] or 0) + 1, c[id] do
      local i, kind = #retained + 1, catalog[id]
      local x = self.left + kind.half_width + ((i * 91 - 69) % (self.right - self.left - 2 * kind.half_width))
      local y = self.waterline + kind.half_height + 15 + ((i * 47 - 46) % 82)
      local direction = i % 2 == 1 and 1 or -1
      local speed = 14 + i * 7 % 10
      if id=="jelly" then speed=speed*0.56 end
      local color
      if kind.color then
        color = kind.color
      else
        if #palette==0 then palette={table.unpack(fish_colors)} end
        local color_index = math.random(#palette)
        if #self.fish == 0 and i == 1 then color_index = math.random(#palette - 1, #palette)
        elseif #self.fish == 0 and i == 2 then color_index = math.random(2) end
        color = table.remove(palette, color_index)
      end
      retained[i] = {
        id=id, species=kind, x=x, y=y, direction=direction, facing=direction,
        vx=speed*direction, vy=0, speed=speed, depth=y, cruise_speed=speed,
        home_depth=y, next_course=self.time + math.random(16, 55)/10,
        phase=math.random()*tau, spark=0, next_bite=0, color=color
      }
    end
  end
  self.fish = retained
end

local plant_height={pennywort=21,kelp=29,feather=40}
local plant_order={"pennywort","kelp","feather"}
function Aquarium:configure(c)
  assert(Aquarium.valid(c))
  Aquarium.apply_presets(c)
  self.fish=self.stock or self.fish
  if self.config and self.config.style~=c.style then
    self.fish=self.angling and self.angling:switch_style(self,self.config.style,c.style) or {}
    self.bubbles,self.food,self.pours={},{},{}
    self.next_bubble=self.time
  end
  if c.style~=1 then self.reef:stock(self,c) else stock_lines(self,c) end
  self.stock,self.fish=self.fish,{}
  for _,f in ipairs(self.stock) do
    if not f.respawn_at then self.fish[#self.fish+1]=f end
  end
  if not self.config or self.config.fishing~=c.fishing or self.config.interval~=c.interval then
    self.next_feed=c.fishing==1 and math.huge or next_feed(self.time,c.interval)
  end
  if self.config and self.config.fishing~=c.fishing then
    self.impulse_time=-1
    if c.fishing==1 then self.food,self.pours={},{} end
  end
  self.plants={}
  for level=1,math.max(c.pennywort,c.kelp,c.feather) do
    for _,kind in ipairs(plant_order) do
      if c[kind]>=level then
        local i=#self.plants+1
        self.plants[i]={kind=kind,x=self.left+(i-.5)*(self.right-self.left)/c.plants,
          height=plant_height[kind]+i*7%5,round_leaf=kind=="pennywort"}
      end
    end
  end
  local bubble_limit=c.style~=1 and c.reef_air*8 or c.bubbles
  while #self.bubbles > bubble_limit do table.remove(self.bubbles) end
  self.appetite = appetites[c.hunger]
  if self.angling then self.angling:configure(self,self.config,c) end
  self.config = c
end

function Aquarium.new(config,reef)
  local self = setmetatable({
    reef=reef, fish={}, food={}, pours={}, plants={}, bubbles={}, time=0, target_x=0, target_y=0,
    flow_x=0, flow_y=0, wave=0, slosh=0, kick_x=0, kick_y=0,
    impulse_time=-1, fed_at=-10, next_bite=0, next_bubble=0, bubble_turn=0,
    feeds=0, eaten=0, last_feed="none", still_for=0, neutral_roll=0, neutral_pitch=0
  }, Aquarium)
  self:configure(config or Aquarium.defaults)
  return self
end

local function angle_delta(angle, reference)
  return (angle-reference+180)%360-180
end

function Aquarium:orient(roll, pitch)
  if type(roll) ~= "number" or type(pitch) ~= "number" or
     roll ~= roll or pitch ~= pitch or abs(roll) == math.huge or abs(pitch) == math.huge then return end
  -- Compare with a stationary anchor so slow movement accumulates, while sensor
  -- noise around a parked position does not keep restarting the twenty-second wait.
  if not self.anchor_roll or abs(angle_delta(roll,self.anchor_roll)) > 1.4 or
      abs(angle_delta(pitch,self.anchor_pitch)) > 1.4 then
    self.anchor_roll, self.anchor_pitch, self.still_for = roll, pitch, 0
  end
  self.roll, self.pitch = roll, pitch
end

local function update_orientation(tank, dt, elapsed)
  if not tank.roll then return end
  tank.still_for = tank.still_for + elapsed
  if tank.still_for > 20 then
    local blend = 1-math.exp(-math.min(dt,tank.still_for-20)/9)
    tank.neutral_roll = angle_delta(tank.neutral_roll + angle_delta(tank.roll,tank.neutral_roll)*blend, 0)
    tank.neutral_pitch = angle_delta(tank.neutral_pitch + angle_delta(tank.pitch,tank.neutral_pitch)*blend, 0)
  end
  tank.target_x = -axis(angle_delta(tank.pitch,tank.neutral_pitch), 36, horizontal_gain)
  tank.target_y = -axis(angle_delta(tank.roll,tank.neutral_roll), 32, 1)
end

function Aquarium:surface(x)
  local fraction = (x - self.left) / (self.right - self.left)
  if self.config.style~=1 then
    local level=self.config.fishing==1 and 58 or 17
    return level-(fraction*2-1)*self.flow_x*11+sin(fraction*tau-self.time*2.8)*1.5
  end
  local tilt = self.flow_x * 40
  local level = math.max(self.waterline, abs(tilt) + 7)
  local envelope = 2 * math.min(fraction, 1 - fraction)
  local motion = clamp(self.wave + self.slosh, -22, 22)
  local ripple = sin(fraction * tau * 2 - self.time * 2.8) * 1.5
  local swell = sin(fraction * tau + self.time * 4.8) * motion * envelope
  -- Keep the high edge visible at full tilt and let waves fall off at both walls.
  return level - (fraction * 2 - 1) * tilt + ripple + swell
end

local function drop_pellet(tank, pour)
  pour.emitted = pour.emitted+1
  local i = pour.emitted
  local x = pour.left + math.random()*pour.span
  local radius = 2 + (i-1+pour.size_offset)%3
  local y = math.max(radius+1, tank:surface(x)-math.random(7,13))
  tank.food[#tank.food+1] = {
    x=x, y=y, age=0, radius=radius, speed=math.random(12,25), phase=i*1.78,
    vx=math.random(-8,8), vy=0, edible=math.random(30,65)/100,
    airborne=true, launch_y=y, released_at=pour.next_drop, flight=math.random(16,23)/100
  }
  if i < pour.count then
    -- The last launch is at most 0.36 s from the trigger. Its flight takes
    -- at most 0.23 s, leaving a little margin inside the 0.60 s serving.
    local slot = i
    if i < pour.count-1 then slot = slot + (math.random()-0.5)*0.20 end
    pour.next_drop = pour.started + pour.duration*slot/(pour.count-1)
  end
end

local function advance_pours(tank, now)
  for i=#tank.pours,1,-1 do
    local pour = tank.pours[i]
    while pour.emitted < pour.count and now >= pour.next_drop do drop_pellet(tank,pour) end
    if pour.emitted == pour.count then table.remove(tank.pours,i) end
  end
end

function Aquarium:feed(now, reason)
  if self.config.fishing==1 then return false end
  local cooldown_ms = feed_cooldown*1000
  if reason == "sound" and self.last_feed == "sound" then cooldown_ms = 100 end
  if math.floor((now-self.fed_at)*1000+0.5) < cooldown_ms then return false end
  local used = #self.food
  for _, active in ipairs(self.pours) do used = used + active.count-active.emitted end
  local range = portions[self.config.portion]
  local available = math.min(range[2],36-used)
  if available < range[1] then return false end
  local count, span = math.random(range[1],available), 50
  local pour = {
    left=math.random(self.left+8,self.right-span-8), span=span, count=count, emitted=0,
    started=now, next_drop=now, duration=math.random(33,36)/100, size_offset=math.random(0,2)
  }
  self.pours[#self.pours+1] = pour
  self.fed_at, self.feeds, self.last_feed = now, self.feeds+1, reason or "manual"
  self.next_feed = next_feed(now,self.config.interval)
  drop_pellet(self,pour)
  return true
end

function Aquarium:sample(ax, ay, az, seq, now)
  if type(ax) ~= "number" or type(ay) ~= "number" or type(az) ~= "number" or
     seq == nil or seq == self.last_seq then
    return
  end
  ax, ay, az = ax / 4096, ay / 4096, az / 4096
  local last = self.last_accel
  self.last_seq = seq
  self.last_accel = {ax, ay, az}
  if not last then return end

  -- A slow turn preserves |a|. Look for two short acceleration impulses.
  local dx, dy, dz = ax - last[1], ay - last[2], az - last[3]
  local delta = sqrt(dx * dx + dy * dy + dz * dz)
  local force = sqrt(ax * ax + ay * ay + az * az)
  if delta > 0.075 then self.still_for = 0 end
  if delta > 0.12 then
    self.kick_x = clamp(self.kick_x + dx*105*horizontal_gain, -150, 150)
    self.kick_y = clamp(self.kick_y - dy*85 - dz*35, -110, 110)
  end
  if self.config.fishing==1 or now - self.fed_at < feed_cooldown or delta < 0.52 or abs(force - 1) < 0.23 then return end
  if self.impulse_time >= 0 and now - self.impulse_time <= 0.36 then
    self.impulse_time = -1
    self.slosh = 20
    self:feed(now, "shake")
  else
    self.impulse_time = now
  end
end

local function mouth_offset(fish)
  if fish.id=="jelly" then return 0 end
  return fish.species.mouth or fish.species.half_width - 3
end

local function assign_food(tank, now)
  local available = 0
  for _, fish in ipairs(tank.fish) do
    fish.target = nil
    if not fish.entering and now >= fish.next_bite then available = available + 1 end
  end
  for _, pellet in ipairs(tank.food) do
    if available == 0 then break end
    if not pellet.airborne and pellet.age >= tank.appetite.notice then
      local closest, best, facing = nil, math.huge, 1
      for _, f in ipairs(tank.fish) do
        if not f.entering and not f.target and now >= f.next_bite then
          local w = f.species.half_width
          local side = pellet.x >= f.x and 1 or -1
          local nose = mouth_offset(f)
          if pellet.x < tank.left+w+nose then side = -1
          elseif pellet.x > tank.right-w-nose then side = 1 end
          local dx = pellet.x - (f.x + side*nose)
          local dy = pellet.y - f.y
          local score = dx*dx + dy*dy
          if score < best then closest, best, facing = f, score, side end
        end
      end
      if closest then
        closest.target, closest.bite_side = pellet, facing
        available = available - 1
      end
    end
  end
end

local function choose_courses(tank, now)
  if #tank.fish == 0 then return end
  local rightward = 0
  local leftmost, rightmost = tank.fish[1], tank.fish[1]
  for _, fish in ipairs(tank.fish) do
    if now >= fish.next_course then
      fish.next_course = now + math.random(20, 65) / 10
      fish.speed = fish.cruise_speed * math.random(80, 128) / 100
      fish.depth = fish.home_depth + math.random(-14, 14)
      fish.direction = math.random(2) == 1 and -1 or 1
    end
    local margin = fish.species.half_width + 1
    if fish.x <= tank.left + margin then
      fish.direction = 1
    elseif fish.x >= tank.right - margin then
      fish.direction = -1
    end
    if fish.direction == 1 then rightward = rightward + 1 end
    if fish.x < leftmost.x then leftmost = fish end
    if fish.x > rightmost.x then rightmost = fish end
  end
  if #tank.fish == 1 then return end
  if rightward == 0 then
    leftmost.direction = 1
  elseif rightward == #tank.fish then
    rightmost.direction = -1
  end
end

function Aquarium:plant_tip(plant, index)
  if plant.kind~="kelp" then
    local sway = sin(self.time*1.35 + index*1.4)*2.5 + self.flow_x*4
    return plant.x+sway, self.bottom-2-plant.height
  end
  local bend = sin(self.time * 1.8 + index * 1.3) * 4 + self.flow_x * 3 - 2
  return plant.x - 4 + bend, self.bottom - 2 - plant.height
end

local function update_bubbles(tank, now, dt)
  for i = #tank.bubbles, 1, -1 do
    local b = tank.bubbles[i]
    local lift = clamp(1 + tank.flow_y*0.28 + tank.kick_y*0.004, 0.4, 1.6)
    b.y = b.y - b.speed*lift*dt
    b.x = clamp(b.x + (sin(now*2 + b.phase)*6 - tank.flow_x*16 - tank.kick_x*0.45)*dt, tank.left + b.r, tank.right - b.r)
    if b.y - b.r <= tank:surface(b.x) then table.remove(tank.bubbles, i) end
  end
  local count = tank.config.bubbles
  if #tank.bubbles >= count or now < tank.next_bubble then return end
  local fish, plants = tank.fish, tank.plants
  if #fish + #plants == 0 then return end
  tank.next_bubble = now + 5 / count
  tank.bubble_turn = tank.bubble_turn + 1
  local x, y
  if #fish > 0 and (#plants == 0 or tank.bubble_turn % 2 == 1) then
    local f = fish[math.random(#fish)]
    x, y = f.x + f.facing * (f.id=="jelly" and 0 or f.species.half_width - 2), f.y
  else
    local i = math.random(#plants)
    x, y = tank:plant_tip(plants[i], i)
  end
  local r = math.random(2, 4)
  x = clamp(x, tank.left + r, tank.right - r)
  if y - r > tank:surface(x) then
    tank.bubbles[#tank.bubbles + 1] = {x=x, y=y, r=r, phase=math.random()*tau, speed=math.random(18, 27)}
  end
end

-- Separate intersecting swim paths along the shorter axis. Prefer vertical
-- passing when horizontal room runs out at a wall, and vice versa near the floor.
local function split_gap(gap, room_a, room_b, dt)
  local move = math.min(gap*math.min(dt*13, 1), dt*90, room_a + room_b)
  local a = clamp(move/2, math.max(0, move-room_b), math.min(move, room_a))
  return a, move-a
end

local function keep_apart(tank, dt)
  local fish = tank.fish
  for i=1,#fish-1 do
    local a = fish[i]
    for j=i+1,#fish do
      local b = fish[j]
      local dx, dy = b.x-a.x, b.y-a.y
      -- Head-on swimmers can brush fins as they pass. Slow or parallel fish
      -- need a little more space because they otherwise travel together.
      local passing = (a.vx > 8 and b.vx < -8) or (b.vx > 8 and a.vx < -8)
      local width = a.species.half_width + b.species.half_width
      local height = a.species.half_height + b.species.half_height
      local gap_x = (passing and width*0.88 or width+6) - abs(dx)
      local gap_y = (passing and height*0.75 or height+6) - abs(dy)
      if gap_x > 0 and gap_y > 0 and not a.entering and not b.entering then
        local left, right = a, b
        if dx < 0 then left, right = b, a end
        local upper, lower = a, b
        if dy < 0 then upper, lower = b, a end
        local room_left = left.x-tank.left-left.species.half_width
        local room_right = tank.right-right.x-right.species.half_width
        local up = math.max(0,upper.y-upper.min_y)
        local down = math.max(0,tank.bottom-lower.species.half_height-2-lower.y)
        if ((passing or gap_y <= gap_x) and up+down >= gap_y) or room_left+room_right < gap_x then
          local u, d = split_gap(gap_y,up,down,dt)
          upper.y, lower.y = upper.y-u, lower.y+d
        else
          local l, r = split_gap(gap_x,room_left,room_right,dt)
          left.x, right.x = left.x-l, right.x+r
        end
      end
    end
  end
end

local function min_fish_y(tank, fish)
  local kind, x = fish.species, fish.x
  local surface = math.max(tank:surface(x-kind.half_width),tank:surface(x),tank:surface(x+kind.half_width))
  return surface+kind.half_height+4
end

local function bite_near_mouth(tank, fish, now)
  if now < fish.next_bite or now < tank.next_bite then return end
  local mouth_x = fish.x + fish.facing*mouth_offset(fish)
  local max_y = tank.bottom-fish.species.half_height-2
  for i,p in ipairs(tank.food) do
    if not p.airborne and p.age >= math.max(p.edible*tank.appetite.pause, tank.appetite.notice) and abs(p.x-mouth_x) <= 6+p.radius then
      -- At the floor or a tilted surface the fish can dip or raise its snout,
      -- while its body must still remain fully inside the water.
      local reachable_y = clamp(p.y,fish.min_y,max_y)
      if abs(reachable_y-fish.y) <= 5+p.radius then
        fish.spark_x, fish.spark_y, fish.spark = p.x, p.y, now+0.32
        fish.next_bite = now + tank.appetite.pause*math.random(95,160)/100
        tank.next_bite = now + 0.45*tank.appetite.pause
        tank.eaten = tank.eaten+1
        table.remove(tank.food,i)
        return
      end
    end
  end
end

function Aquarium:step(now, dt, elapsed)
  self.time = now
  if self.angling and self.angling.has_absences then self.angling:restock(self,now) end
  update_orientation(self,dt,elapsed or dt)
  local change_x = self.target_x - self.flow_x
  self.flow_x = smooth(self.flow_x, self.target_x, 5, dt)
  self.flow_y = smooth(self.flow_y, self.target_y, 4, dt)
  self.wave = smooth(self.wave, 7 * self.flow_y + 12 * change_x, 4, dt)
  self.slosh = smooth(self.slosh, 0, 0.95, dt)
  advance_pours(self, now)
  if now >= self.next_feed then self:feed(now, "auto") end

  for i = #self.food, 1, -1 do
    local pellet = self.food[i]
    pellet.age = pellet.age + dt
    if pellet.airborne then
      pellet.x = clamp(pellet.x + pellet.vx*dt, self.left+5, self.right-5)
      local entry = self:surface(pellet.x)+pellet.radius
      local progress = clamp((now-pellet.released_at)/pellet.flight,0,1)
      if progress >= 1 or entry <= pellet.launch_y then
        pellet.y, pellet.vy, pellet.airborne = entry, pellet.speed+12, false
      else
        pellet.y = pellet.launch_y+(entry-pellet.launch_y)*progress*(0.6+0.4*progress)
      end

    else
      pellet.vx = smooth(pellet.vx, self.flow_x*40 + self.kick_x + sin(now*3 + pellet.phase)*5, 6, dt)
      pellet.vy = smooth(pellet.vy, pellet.speed + self.flow_y*18 + self.kick_y, 6, dt)
      pellet.x = clamp(pellet.x + dt*pellet.vx, self.left+5, self.right-5)
      pellet.y = clamp(pellet.y + dt*pellet.vy, self:surface(pellet.x)+pellet.radius+2, self.bottom-5)
    end

    if pellet.age >= 34 then table.remove(self.food, i) end
  end

  self.kick_x = smooth(self.kick_x, 0, 3, dt)
  self.kick_y = smooth(self.kick_y, 0, 3, dt)
  choose_courses(self, now)
  if self.config.style==2 then self.reef:school(self,now) end
  assign_food(self, now)
  local angling=self.config.fishing==1 and self.angling
  if angling then angling:advance(self,now,dt) end
  for _, fish in ipairs(self.fish) do
    local kind = fish.species
    local left, right = self.left + kind.half_width, self.right - kind.half_width
    local pellet = fish.target
    local vx = fish.speed * (fish.direction + self.flow_x * 0.68)
    local depth = fish.depth + sin(now * 0.85 + fish.phase) * 10
    local vy = (depth - fish.y) * 1.15 + self.flow_y * 40
    if pellet then
      local aim_x = clamp(pellet.x - fish.bite_side*mouth_offset(fish), left, right)
      local pursuit=self.appetite.pursuit*(pellet==angling and 0.88 or 1)
      vx = pursuit*clamp((aim_x - fish.x)*3.2, -62, 62) + self.flow_x*5
      vy = pursuit*clamp((pellet.y - fish.y)*2.9, -52, 52) + self.flow_y*5
    end
    fish.vx = smooth(fish.vx, vx, 5.5, dt)
    fish.vy = smooth(fish.vy, vy, 4, dt)
    if pellet then fish.facing = fish.bite_side
    elseif abs(fish.vx) > 2 then fish.facing = fish.vx > 0 and 1 or -1 end
    if fish.entering then
      local side=fish.entering
      fish.direction,fish.facing,fish.vx=side,side,side*math.max(32,fish.cruise_speed)
      fish.x=fish.x+fish.vx*dt
      if (side==1 and fish.x>=left) or (side==-1 and fish.x<=right) then fish.entering=nil end
    else
      fish.x = clamp(fish.x + fish.vx * dt, left, right)
    end
    fish.min_y = min_fish_y(self, fish)
    fish.bounded_x = fish.x
    fish.y = clamp(fish.y + fish.vy * dt, fish.min_y, self.bottom - kind.half_height - 2)

  end

  keep_apart(self, dt)
  -- A sideways pass can put a fish below a different part of the tilted surface.
  for _, fish in ipairs(self.fish) do
    if fish.x ~= fish.bounded_x then
      fish.min_y = min_fish_y(self,fish)
      fish.y = math.max(fish.y,fish.min_y)
    end
    if not fish.entering then bite_near_mouth(self,fish,now) end
  end
  if self.config.style~=1 then
    self.reef:animate(self,dt)
    self.reef:bubbles(self,now,dt)
  else update_bubbles(self,now,dt) end
  if angling then angling:contact(self,now,mouth_offset) end
end

return Aquarium
