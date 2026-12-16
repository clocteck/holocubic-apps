-- SPDX-License-Identifier: GPL-3.0-only
local Aquarium = {}
Aquarium.__index = Aquarium
function Aquarium.uses_reef(style) return style==2 or style==3 end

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
-- Use portrait bounds for feeding, fishing and keeping the fins inside the glass.
local neon_catalog={}
for id,size in pairs({blue_dart={27,16},pink_tetra={27,18},minnow={35,19},tetra={30,21},
    plume={61,37},x_tail={43,53},large={73,49},jelly={29,43}}) do
  neon_catalog[id]={half_width=size[1]/2,half_height=size[2]/2,color=catalog[id].color}
end
local fish_order = {"large", "x_tail", "plume", "jelly", "minnow", "tetra", "blue_dart", "pink_tetra"}
local neon_order={table.unpack(fish_order)}
neon_order[#neon_order+1]="seahorse"
neon_catalog.seahorse={half_width=12.5,half_height=23,mouth=10,mouth_y=-9,color=0xFF9950}
neon_catalog.starfish={half_width=12,half_height=9.5,mouth=0}
neon_catalog.snail={half_width=15,half_height=9,mouth=9}
Aquarium.defaults = {
  large=0, x_tail=1, plume=1, jelly=0, minnow=0, tetra=0, blue_dart=1, pink_tetra=1,
  plants=3, plant_style=3, bubbles=6, crabs=1, interval=-1, sound=2, portion=2, hunger=2
}
local reef_defaults = {style=1, chibi_plants=2, reef_bg=5, reef_density=2, reef_air=2, reef_light=1,
  seahorse=1,starfish=1,snail=1,coral=1,neon_fps=20,spongebob=0,patrick=0,buddy_catch_pct=70,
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
  seahorse=6,starfish=6,snail=6,coral=3,spongebob=1,patrick=1,buddy_catch_pct=100,
  fishing=1,difficulty=3,
  style=4, reef_bg=8, reef_density=3, reef_air=3, reef_light=2, fish_image=16777215, bg_image=16777215,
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
-- Breeding: each eaten pellet can produce a fry. A full tank replaces a
-- random existing fish with the newborn, but never drops below two fish.
local breed_limit = 20
local breed_chance = 0.20
local breed_cooldown = 2.0
local min_population = 2
Aquarium.breed_limit = breed_limit
Aquarium.breed_chance = breed_chance
Aquarium.min_population = min_population
local growth_min, growth_max = 20, 100
local scale_min, scale_max = 0.60, 1.00
local growth_start_min, growth_start_max = 45, 80
local growth_gain_min, growth_gain_max = 1, 4
local satiety_max = 100
local satiety_start_min, satiety_start_max = 80, 100
local satiety_gain_min, satiety_gain_max = 12, 22
local satiety_decay = 0.20
local hunger_threshold = 30
local growth_decay = 0.08
local starvation_death_delay = 300
local play_dead_delay = 600
local sleep_interval_min, sleep_interval_max = 25, 90
local sleep_min, sleep_max = 5, 12
local temper_chance = 0.35
local dash_interval_min, dash_interval_max = 8, 18
local dash_time = 1.6
local bonk_time = 0.9
local natural_death_min, natural_death_max = 1200, 3600
local heart_min, heart_max = 2.0, 4.0
local heart_fade = 0.8
local heart_interval_min, heart_interval_max = 6, 14
local happy_satiety, happy_growth = 70, 70
local death_flip_time = 0.6
local death_rise_speed = 18
local death_hold_time = 1.2
local egg_hatch_time = 180
Aquarium.growth_min, Aquarium.growth_max = growth_min, growth_max
Aquarium.satiety_max = satiety_max
Aquarium.hunger_threshold = hunger_threshold
Aquarium.play_dead_delay = play_dead_delay
Aquarium.heart_fade = heart_fade
Aquarium.death_flip_time = death_flip_time
Aquarium.death_rise_speed = death_rise_speed
Aquarium.death_hold_time = death_hold_time
Aquarium.egg_hatch_time = egg_hatch_time
local intervals = {[-1]=true, [0]=true, [15]=true, [30]=true, [60]=true, [120]=true, [300]=true}

function Aquarium.valid(c)
  if type(c) ~= "table" or not intervals[c.interval] then return false end
  if c.neon_fps~=20 and c.neon_fps~=25 then return false end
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
     and c.seahorse+c.starfish+c.snail<=6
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
    if upgraded.neon_fps==30 then upgraded.neon_fps=20
    elseif upgraded.neon_fps==60 then upgraded.neon_fps=25 end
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
local schooling={blue_dart=true,pink_tetra=true,minnow=true,tetra=true}
local agility={large=0,plume=.28,x_tail=.52,blue_dart=1,pink_tetra=.9,minnow=.82,tetra=.86}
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
  for _, id in ipairs(c.style==4 and neon_order or fish_order) do
    for n = (counts[id] or 0) + 1, c[id] do
      local i, kind = #retained + 1, (c.style==4 and neon_catalog or catalog)[id]
      local x = self.left + kind.half_width + ((i * 91 - 69) % (self.right - self.left - 2 * kind.half_width))
      local y = self.waterline + kind.half_height + 15 + ((i * 47 - 46) % 82)
      if c.style==4 then
        y=33+kind.half_height+((i*47)%math.floor(self.bottom-45-2*kind.half_height))
      end
      local direction = i % 2 == 1 and 1 or -1
      if c.style==4 and schooling[id] and n>1 then
        for _,lead in ipairs(retained) do
          if lead.id==id then
            direction=lead.direction
            x=clamp(lead.x-direction*((n//2)*21),self.left+kind.half_width,self.right-kind.half_width)
            y=clamp(lead.y+(n%2==0 and -9 or 9),45+kind.half_height,self.bottom-kind.half_height-3)
            break
          end
        end
      end
      local speed = 14 + i * 7 % 10
      if id=="jelly" then speed=speed*0.56 end
      if id=="seahorse" then
        x=n%2==1 and 277-((n-1)//2)*44 or 43+(n//2-1)*44
        y=151+13*sin(n*2)
        speed=0
      end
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
        home_depth=y, home_x=x, next_course=self.time + math.random(16, 55)/10,
        phase=math.random()*tau, spark=0, next_bite=0, color=color
      }
    end
  end
  self.fish = retained
end

local plant_height={pennywort=21,kelp=29,feather=40}
local plant_order={"pennywort","kelp","feather"}
local function stock_floor(tank,c)
  local old=tank.floor_stock or {}
  tank.floor_stock={}
  if c.style~=4 then return end
  local counts={starfish=0,snail=0}
  for _,f in ipairs(old) do
    if counts[f.id]<c[f.id] then
      counts[f.id]=counts[f.id]+1
      tank.floor_stock[#tank.floor_stock+1]=f
    end
  end
  for _,id in ipairs({"starfish","snail"}) do
    for i=counts[id]+1,c[id] do
      local x=32+((i*93+(id=="snail" and 200 or 62))%249)
      local kind=neon_catalog[id]
      tank.floor_stock[#tank.floor_stock+1]={id=id,species=kind,x=x,y=tank.bottom-kind.half_height,
        anchor=x,track=x-20,facing=i%2==1 and -1 or 1,phase=i*1.8,next_bite=0}
    end
  end
end

-- Describe the parts of a config that decide which fish are initially stocked.
-- A settings save that only changes scenery, feeding or sound keeps the live
-- population, including fish born or lost since the app started.
local function stock_signature(c)
  local parts = {c.style}
  if c.style == 2 then
    for i = 1, 6 do
      parts[#parts + 1] = (c["reef_count" .. i] or 0) .. ":" .. (c["reef_slot" .. i] or 0)
    end
  elseif c.style == 3 then
    for i = 1, 8 do parts[#parts + 1] = c["chibi" .. i] or 0 end
  else
    for _, id in ipairs(fish_order) do parts[#parts + 1] = c[id] or 0 end
    if c.style == 4 then parts[#parts + 1] = c.seahorse or 0 end
  end
  return table.concat(parts, ",")
end

local function growth_scale(growth)
  return scale_min + (scale_max - scale_min) *
    clamp((growth - growth_min) / (growth_max - growth_min), 0, 1)
end

local function init_fish_state(fish, now, growth, reset)
  if reset or fish.growth == nil then
    fish.growth = growth or math.random(growth_start_min, growth_start_max)
  end
  if reset or fish.satiety == nil then
    fish.satiety = math.random(satiety_start_min, satiety_start_max)
  end
  if reset then fish.starve_for = 0 end
  fish.starve_for = fish.starve_for or 0
  if reset or fish.death_at == nil then
    fish.death_at = now + math.random(natural_death_min, natural_death_max)
  end
  if reset or fish.temper == nil then
    fish.temper = math.random() < temper_chance
  end
  if reset or fish.sleeping == nil then fish.sleeping = false end
  if reset then fish.sleep_until = 0 end
  fish.sleep_until = fish.sleep_until or 0
  if reset or fish.next_sleep == nil then
    fish.next_sleep = now + math.random(sleep_interval_min, sleep_interval_max)
  end
  if reset then fish.dash_until = 0 end
  fish.dash_until = fish.dash_until or 0
  if reset or fish.dash_dir == nil then fish.dash_dir = fish.direction or 1 end
  fish.dash_dir = fish.dash_dir or fish.direction or 1
  if reset or fish.next_dash == nil then
    fish.next_dash = now + math.random(dash_interval_min, dash_interval_max)
  end
  if reset then
    fish.bonk, fish.next_bonk = 0, 0
  end
  fish.bonk = fish.bonk or 0
  fish.next_bonk = fish.next_bonk or 0
  if reset then
    fish.heart_until, fish.belly_up, fish.dying = 0, false, false
  end
  fish.heart_until = fish.heart_until or 0
  fish.belly_up = fish.belly_up or false
  fish.dying = fish.dying or false
  if reset or fish.next_heart == nil then
    fish.next_heart = now + math.random(heart_interval_min, heart_interval_max)
  end
  fish.scale = growth_scale(fish.growth)
  return fish
end

local function remove_fish(tank, fish, reason, now)
  for i = #tank.fish, 1, -1 do
    if tank.fish[i] == fish then table.remove(tank.fish, i); break end
  end
  for i = #tank.stock, 1, -1 do
    if tank.stock[i] == fish then table.remove(tank.stock, i); break end
  end
  if tank.angling and tank.angling.fish == fish then tank.angling:reset() end
  fish.dying = true
  fish.belly_up = true
  fish.dying_at = now or tank.time or 0
  fish.dying_x, fish.dying_y = fish.x, fish.y
  fish.dying_arrived_at = nil
  fish.dying_reason = reason
  fish.target, fish.vx, fish.vy = nil, 0, 0
  fish.sleeping, fish.entering = false, nil
  fish.dash_until, fish.spark, fish.heart_until, fish.bonk = 0, 0, 0, 0
  tank.dying = tank.dying or {}
  tank.dying[#tank.dying + 1] = fish
  tank.deaths = (tank.deaths or 0) + 1
  print(string.format("[Aquarium] fish died (%s); fish=%d deaths=%d",
    reason or "unknown", #tank.fish, tank.deaths))
end

-- The visible span is x=7..313, with a spring every six display pixels.
local water_nodes=52
local function new_water()
  local w={height={},velocity={},line={},remainder=0}
  for i=1,water_nodes do w.height[i],w.velocity[i]=0,0 end
  return w
end

function Aquarium:disturb_surface(x,impulse)
  local w=self.neon_water
  if not w then return end
  local center=clamp((x-7)/6+1,1,water_nodes)
  for i=math.max(1,math.floor(center)-2),math.min(water_nodes,math.ceil(center)+2) do
    local d=i-center
    w.velocity[i]=clamp(w.velocity[i]+impulse*math.exp(-.72*d*d),-100,100)
  end
end

local function step_water(tank,dt)
  local w=tank.neon_water
  local h,v=w.height,w.velocity
  -- Fixed steps keep propagation and damping consistent at both frame rates.
  w.remainder=w.remainder+math.min(dt,.16)
  while w.remainder>=1/60 do
    w.remainder=w.remainder-1/60
    for i=1,water_nodes do
      local curve=(h[i-1] or h[i])+(h[i+1] or h[i])-2*h[i]
      v[i]=v[i]+(196*curve-8*h[i]-2.8*v[i])/60
    end
    for i=1,water_nodes do h[i]=h[i]+v[i]/60 end
  end
  local tilt=tank.flow_x*40
  local level=math.max(tank.config.fishing==1 and tank.waterline or 26,abs(tilt)+9)
  local swell=clamp(tank.wave+tank.slosh,-18,18)
  for i=1,water_nodes do
    local u=(i-1)/(water_nodes-1)
    local a=u*tau
    local t=tank.time
    local drift=1.45*sin(2*a-1.8*t)+.8*sin(3*a+1.25*t)
    local rocking=swell*sin(a+3*t)*4*u*(1-u)
    w.line[i]=math.max(8,level-(2*u-1)*tilt+drift+rocking+clamp(h[i],-8,8))
  end
end

function Aquarium:configure(c)
  assert(Aquarium.valid(c))
  Aquarium.apply_presets(c)
  local previous = self.config
  local stock_changed = not previous or previous.style ~= c.style
    or stock_signature(previous) ~= stock_signature(c)
  self.fish = self.stock or self.fish
  if stock_changed then
    self.dying = {}
    self.eggs = {}
    if previous and previous.style ~= c.style then
      self.fish = self.angling and self.angling:switch_style(self, previous.style, c.style) or {}
      self.bubbles, self.food, self.pours = {}, {}, {}
      self.next_bubble = self.time
      self.dying = {}
    end
    if Aquarium.uses_reef(c.style) then self.reef:stock(self, c) else stock_lines(self, c) end
  elseif Aquarium.uses_reef(c.style) then
    self.reef:refresh(self, c)
  end
  stock_floor(self,c)
  self.stock,self.fish=self.fish,{}
  for _,f in ipairs(self.stock) do
    if not f.respawn_at then self.fish[#self.fish+1]=f end
  end
  for _,f in ipairs(self.stock) do init_fish_state(f, self.time) end
  local has_temper = false
  for _,f in ipairs(self.fish) do
    if f.temper then has_temper = true; break end
  end
  if not has_temper and #self.fish > 0 then
    self.fish[math.random(#self.fish)].temper = true
  end
  if not self.config or self.config.fishing~=c.fishing or self.config.interval~=c.interval then
    self.next_feed=c.fishing==1 and math.huge or next_feed(self.time,c.interval)
  end
  if self.config and self.config.fishing~=c.fishing then
    self.impulse_time=-1
    if c.fishing==1 then self.food,self.pours={},{} end
  end
  self.plants={}
  self.bubble_train=nil
  for level=1,math.max(c.pennywort,c.kelp,c.feather) do
    for _,kind in ipairs(plant_order) do
      if c[kind]>=level then
        local i=#self.plants+1
        self.plants[i]={kind=kind,x=self.left+(i-.5)*(self.right-self.left)/c.plants,
          height=plant_height[kind]+i*7%5,round_leaf=kind=="pennywort"}
        if c.style==4 then
          local inset=9+((i-1)//2)*24
          self.plants[i].x=i%2==1 and self.left+inset or self.right-inset
          self.plants[i].height=kind=="kelp" and 55+(i*13)%31 or (kind=="pennywort" and 29 or plant_height[kind])
        end
      end
    end
  end
  local bubble_limit=Aquarium.uses_reef(c.style) and c.reef_air*8 or c.bubbles
  if c.style==4 then
    for i=1,c.coral do
      self.plants[#self.plants+1]={kind="coral",x=math.floor(89+(i-1)*72),height=28+i%2*3}
    end
  end
  while #self.bubbles > bubble_limit do table.remove(self.bubbles) end
  self.appetite = appetites[c.hunger]
  if self.angling then self.angling:configure(self,self.config,c) end
  self.config = c
  if self.buddy_ai then self.buddy_ai.configure(self,c) end
  if c.style==4 then
    self.neon_water=self.neon_water or new_water()
    step_water(self,0)
  else self.neon_water=nil end
end

function Aquarium.new(config,reef)
  local self = setmetatable({
    reef=reef, fish={}, food={}, pours={}, plants={}, bubbles={}, time=0, target_x=0, target_y=0,
    flow_x=0, flow_y=0, wave=0, slosh=0, kick_x=0, kick_y=0,
    impulse_time=-1, fed_at=-10, next_bite=0, next_bubble=0, bubble_turn=0,
    feeds=0, eaten=0, births=0, deaths=0, birth_serial=0, next_birth=0, birth_queue={},
    last_feed="none", still_for=0, neutral_roll=0, neutral_pitch=0,
    play_dead=false, last_interaction=0, dying={}, eggs={}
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
  if self.neon_water then
    local at=clamp((x-7)/6,0,water_nodes-1)
    local i=math.min(math.floor(at)+1,water_nodes-1)
    local line=self.neon_water.line
    return line[i]+(line[i+1]-line[i])*(at-i+1)
  end
  local fraction = (x - self.left) / (self.right - self.left)
  if Aquarium.uses_reef(self.config.style) then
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
  local was_dead = self.play_dead
  if was_dead then
    self.play_dead = false
    for _,f in ipairs(self.fish) do
      f.sleeping, f.sleep_until = false, 0
      f.sleep_y = nil
      f.belly_up = false
      f.next_sleep = now + math.random(sleep_interval_min, sleep_interval_max)
    end
  end
  if was_dead or reason ~= "auto" then self.last_interaction = now end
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
    if not fish.entering and not fish.sleeping and not tank.play_dead and
       now >= fish.next_bite then available = available + 1 end
  end
  for _, pellet in ipairs(tank.food) do
    if available == 0 then break end
    if not pellet.airborne and pellet.age >= tank.appetite.notice then
      local closest, best, facing = nil, math.huge, 1
      for _, f in ipairs(tank.fish) do
        local within_reach=f.id~="seahorse" or (abs(pellet.x-f.x)<44 and abs(pellet.y-f.y)<49)
        if not f.entering and not f.sleeping and not tank.play_dead and
           not f.target and now >= f.next_bite and within_reach then
          local w = f.species.half_width
          local side = pellet.x >= f.x and 1 or -1
          local nose = mouth_offset(f)
          if pellet.x < tank.left+w+nose then side = -1
          elseif pellet.x > tank.right-w-nose then side = 1 end
          local dx = pellet.x - (f.x + side*nose)
          local dy = pellet.y - (f.y+(f.species.mouth_y or 0))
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
    if tank.config.style==4 and agility[fish.id] then
      margin=margin+math.abs(fish.vx)*.48
    end
    if fish.x <= tank.left + margin then
      fish.direction = 1
    elseif fish.x >= tank.right - margin then
      fish.direction = -1
    end
    if fish.direction == 1 then rightward = rightward + 1 end
    if fish.x < leftmost.x then leftmost = fish end
    if fish.x > rightmost.x then rightmost = fish end
  end
  if #tank.fish == 1 or tank.config.style==4 then return end
  if rightward == 0 then
    leftmost.direction = 1
  elseif rightward == #tank.fish then
    rightmost.direction = -1
  end
end

-- Neighbouring small fish of the same species form a loose school. Leaders are
-- picked from the current stock so removing or catching one releases its followers.
local function neon_school(tank)
  local leaders, counts={},{}
  for _,f in ipairs(tank.fish) do
    if schooling[f.id] and not f.entering then
      f.school_vx=nil
      local lead=leaders[f.id]
      if lead then
        local n=counts[f.id]
        local side=lead.direction
        local rank=1+(n-1)//2
        local target_x=lead.x-side*rank*(f.species.half_width+6)
        f.school_vx=clamp(lead.vx+(target_x-f.x)*1.65,-48,48)
        f.depth=lead.y+(n%2==1 and -1 or 1)*(f.species.half_height+2)
        counts[f.id]=n+1
      else
        leaders[f.id],counts[f.id]=f,1
      end
    end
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

local function emit_neon_bubbles(tank,now)
  local train=tank.bubble_train
  if not train then
    local room=tank.config.bubbles-#tank.bubbles
    if room<math.min(2,tank.config.bubbles) then return end
    local fish,plants=tank.fish,tank.plants
    tank.bubble_turn=tank.bubble_turn+1
    train={remaining=math.min(room,math.random(2,5))}
    if #plants>0 and tank.bubble_turn%3==2 then
      train.plant=math.random(#plants)
    elseif #fish>0 and tank.bubble_turn%4==0 then
      train.index=math.random(#fish)
      train.fish=fish[train.index]
    else
      train.vent=math.random(tank.left+8,tank.right-8)
    end
    tank.bubble_train=train
  end
  local x,y
  if train.vent then
    x,y=train.vent,tank.bottom-4
  elseif train.plant then
    x,y=tank:plant_tip(tank.plants[train.plant],train.plant)
  elseif tank.fish[train.index]==train.fish then
    local f=train.fish
    x=f.x+f.facing*mouth_offset(f)
    y=f.y+(f.species.mouth_y or 0)
  end
  local r=.75+1.65*math.random()^1.6
  if x and y-r>tank:surface(x) then
    tank.bubbles[#tank.bubbles+1]={x=clamp(x+math.random()*2-1,tank.left+r,tank.right-r),y=y,r=r,
      speed=17+math.random()*6,phase=math.random()*tau,frequency=1.5+math.random()*1.8,
      sway=2+math.random()*4,stage="rise"}
    train.remaining=train.remaining-1
  else
    train.remaining=0
  end
  if train.remaining==0 then tank.bubble_train=nil end
  tank.next_bubble=now+(train.remaining>0 and .16+math.random()*.22 or .48+math.random()*.85)
end

local function update_neon_bubbles(tank,now,dt)
  local all=tank.bubbles
  local lift=clamp(1+tank.flow_y*.28+tank.kick_y*.004,.4,1.6)
  for i=#all,1,-1 do
    local b=all[i]
    if b.stage=="rise" then
      b.r=math.min(3,b.r+.14*dt)
      local drift=sin(now*b.frequency+b.phase)*b.sway-tank.flow_x*16-tank.kick_x*.45
      for _,fish in ipairs(tank.fish) do
        local dx,dy=b.x-fish.x,b.y-fish.y
        local w,h=fish.species.half_width+2,fish.species.half_height+2
        if abs(dx)<w and abs(dy)<h then
          drift=drift+(dx<0 and -1 or 1)*8*(1-abs(dx)/w)*(1-abs(dy)/h)
        end
      end
      b.x=clamp(b.x+drift*dt,tank.left+b.r,tank.right-b.r)
      b.y=b.y-(b.speed+b.r*5)*lift*dt
      local surface=tank:surface(b.x)
      if b.y-b.r<=surface then
        b.stage=b.r<1.75 and "fade" or "cap"
        if b.stage=="cap" then tank:disturb_surface(b.x,-8*b.r) end
        b.age=0
        b.hold=.16+.10*b.r
        b.y=surface+b.r
      end
    else
      b.age=b.age+dt
      local surface=tank:surface(b.x)
      if b.stage=="cap" then
        b.y=surface+b.r*(.25+.75*math.exp(-b.age*18))
        if b.age>=b.hold then
          b.stage,b.age,b.y="ripple",0,surface+1
          tank:disturb_surface(b.x,12*b.r)
        end
      elseif b.stage=="fade" then
        b.y=surface+b.r*(1-b.age/.20)
        if b.age>=.20 then table.remove(all,i) end
      elseif b.age>=.52 then
        table.remove(all,i)
      else
        b.y=surface+1
      end
    end
  end
  -- Only floating caps coalesce. Preserve their combined cross-sectional area.
  for i=1,#all do
    local a=all[i]
    if a and a.stage=="cap" then
      for j=#all,i+1,-1 do
        local b=all[j]
        if b.stage=="cap" and abs(a.x-b.x)<a.r+b.r then
          local area=a.r*a.r+b.r*b.r
          a.x=a.x+(b.x-a.x)*b.r*b.r/area
          a.r=math.min(4,sqrt(area))
          a.hold=math.max(a.hold,a.age+.12)
          table.remove(all,j)
        end
      end
    end
  end
  if #all<tank.config.bubbles and now>=tank.next_bubble then emit_neon_bubbles(tank,now) end
end

local function update_bubbles(tank, now, dt)
  if tank.config.style==4 then update_neon_bubbles(tank,now,dt);return end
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
      if gap_x > 0 and gap_y > 0 and not a.entering and not b.entering and
         not a.sleeping and not b.sleeping and not tank.play_dead then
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

local function clear_net(fish)
  fish.net_held, fish.net_owner, fish.net_rest, fish.fold, fish.fold_target = nil, nil, nil, nil, nil
end

local function make_fry(tank, parent, now, base_x, base_y)
  local kind = parent.species
  local side = math.random(2) == 1 and 1 or -1
  local x = clamp((base_x or parent.x) - side * math.min(kind.half_width, 24) * 0.5 + math.random(-4, 4),
    tank.left + kind.half_width, tank.right - kind.half_width)
  local y = clamp((base_y or parent.y) + math.random(-8, 8), min_fish_y(tank, {species = kind, x = x}),
    tank.bottom - kind.half_height - 2)
  local baby = {}
  for k, v in pairs(parent) do baby[k] = v end
  baby.target, baby.entering, baby.respawn_at = nil, nil, nil
  baby.following, baby.bite_side = nil, nil
  clear_net(baby)
  baby.x, baby.y = x, y
  baby.direction, baby.facing, baby.face = side, side, side
  baby.vx = side * math.max(12, (parent.cruise_speed or parent.speed or 20) * 0.5)
  baby.vy = 0
  baby.speed = parent.cruise_speed or parent.speed or 20
  baby.cruise_speed = baby.speed
  baby.depth, baby.home_depth, baby.home_x = y, y, x
  baby.next_course = now + math.random(20, 65) / 10
  baby.phase, baby.spark, baby.next_bite = math.random() * tau, 0, 0
  baby.stroke = 0
  if parent.turn_step then baby.turn_step = 3 * side end
  if tank.config.style == 2 or tank.config.style == 3 then
    tank.birth_serial = tank.birth_serial + 1
    baby.id = tostring(parent.id) .. "~" .. tank.birth_serial
  end
  init_fish_state(baby, now, growth_min + math.random(0, 10), true)
  return baby
end

function Aquarium:birth(parent, now)
  if not parent or not parent.species then return false end
  self.eggs = self.eggs or {}
  -- Eggs reserve places in the population limit. At the cap, an existing fish
  -- is replaced while the final two fish are never removed.
  while #self.fish + #self.eggs >= breed_limit do
    if #self.fish <= min_population then return false end
    remove_fish(self, self.fish[math.random(#self.fish)], "cap", now)
  end
  local kind = parent.species
  local floor_y = self.bottom - 4
  local base_x = clamp(parent.x + math.random(-8, 8),
    self.left + kind.half_width, self.right - kind.half_width)
  local start_y = math.min(floor_y,
    parent.y + kind.half_height * (parent.scale or 1) * 0.7 + math.random(0, 4))
  self.eggs[#self.eggs + 1] = {
    kind = "egg",
    x = base_x,
    base_x = base_x,
    y = start_y,
    floor_y = floor_y,
    vy = math.random(18, 26),
    resting = start_y >= floor_y - 0.001,
    laid_at = now,
    hatch_at = now + egg_hatch_time,
    parent = parent,
    phase = math.random() * tau
  }
  self.next_birth = now + breed_cooldown
  print(string.format("[Aquarium] egg laid; eggs=%d", #self.eggs))
  return true
end

local function update_eggs(tank, now, dt)
  local eggs = tank.eggs
  if not eggs or #eggs == 0 then return end
  for i = #eggs, 1, -1 do
    local egg = eggs[i]
    if not egg.resting then
      local floor_y = egg.floor_y or (tank.bottom - 4)
      local base_x = egg.base_x or egg.x
      egg.y = math.min(floor_y, egg.y + (egg.vy or 20) * dt)
      egg.x = base_x + math.sin(now * 2.8 + (egg.phase or 0)) * 1.5
      if egg.y >= floor_y - 0.001 then
        egg.y = floor_y
        egg.x = base_x
        egg.resting = true
      end
    end
    if now >= egg.hatch_at then
      table.remove(eggs, i)
      local parent = egg.parent
      if parent and parent.species then
        local kind = parent.species
        local baby = make_fry(tank, parent, now, egg.x,
          tank.bottom - kind.half_height - 6)
        while #tank.fish + #tank.eggs >= breed_limit do
          if #tank.fish <= min_population then break end
          remove_fish(tank, tank.fish[math.random(#tank.fish)], "cap", now)
        end
        tank.fish[#tank.fish + 1] = baby
        tank.stock[#tank.stock + 1] = baby
        tank.births = (tank.births or 0) + 1
        baby.spark, baby.spark_x, baby.spark_y = now + 0.9, baby.x, baby.y - 10
        print(string.format("[Aquarium] egg hatched; fish=%d births=%d",
          #tank.fish, tank.births))
      end
    end
  end
end

local function bite_near_mouth(tank, fish, now)
  if tank.play_dead or fish.sleeping then return end
  if now < fish.next_bite or now < tank.next_bite then return end
  local mouth_x = fish.x + fish.facing*mouth_offset(fish)
  local max_y = tank.bottom-fish.species.half_height-2
  for i,p in ipairs(tank.food) do
    if not p.airborne and p.age >= math.max(p.edible*tank.appetite.pause, tank.appetite.notice) and abs(p.x-mouth_x) <= 6+p.radius then
      -- At the floor or a tilted surface the fish can dip or raise its snout,
      -- while its body must still remain fully inside the water.
      local reachable_y = clamp(p.y-(fish.species.mouth_y or 0),fish.min_y,max_y)
      if abs(reachable_y-fish.y) <= 5+p.radius then
        fish.spark_x, fish.spark_y, fish.spark = p.x, p.y, now+0.32
        fish.next_bite = now + tank.appetite.pause*math.random(95,160)/100
        tank.next_bite = now + 0.45*tank.appetite.pause
        tank.eaten = tank.eaten+1
        table.remove(tank.food,i)
        fish.satiety = math.min(satiety_max,
          (fish.satiety or satiety_max) + math.random(satiety_gain_min, satiety_gain_max))
        fish.growth = math.min(growth_max,
          (fish.growth or growth_min) + math.random(growth_gain_min, growth_gain_max))
        fish.starve_for = 0
        fish.scale = growth_scale(fish.growth)
        fish.heart_until = math.max(fish.heart_until or 0,
          now + math.random(heart_min, heart_max))
        if tank.config.fishing ~= 1 and now >= tank.next_birth and
           math.random() < breed_chance then
          tank.next_birth = now + breed_cooldown
          tank.birth_queue[#tank.birth_queue + 1] = fish
        end
        return
      end
    end
  end
end

local function sand_y(x)
  return 222+1.5*sin(x*.062)+.7*sin(x*.14)
end

-- Track distance increases down the left pane, across the sand, then up the
-- right pane. Each rounded corner keeps the foot in contact while it turns.
local radius=12
local bend=math.pi*radius/2
local bottom_left,bottom_right=20,300
local span=bottom_right-bottom_left
local function crawl(tank,f,now,dt)
  local low=-bend-(sand_y(bottom_left)-radius-tank:surface(8)-17)
  local high=span+bend+(sand_y(bottom_right)-radius-tank:surface(312)-17)
  local stride=3.8+.65*sin(now*2+f.phase)
  f.track=clamp(f.track+f.facing*stride*dt,low,high)
  if f.track<=low then f.facing=1 elseif f.track>=high then f.facing=-1 end
  local d=f.track
  local x,y,a
  if d<0 then
    a=clamp(-d/radius,0,math.pi/2)
    x=bottom_left-radius*sin(a)
    y=sand_y(bottom_left)-radius*(1-cos(a))+math.min(0,d+bend)
  elseif d>span then
    a=-clamp((d-span)/radius,0,math.pi/2)
    x=bottom_right-radius*sin(a)
    y=sand_y(bottom_right)-radius*(1-cos(a))-math.max(0,d-span-bend)
  else
    x=bottom_left+d
    y=sand_y(x)
    a=0
  end
  f.x,f.y=x+6*sin(a),y-6*cos(a)
  f.tilt=math.floor(a*4/math.pi+.5)
  return f.x+f.facing*9*cos(a)-3*sin(a),f.y+f.facing*9*sin(a)+3*cos(a)
end

local function graze(tank,now,dt)
  for _,f in ipairs(tank.floor_stock) do
    local mouth_x,mouth_y
    if f.id=="snail" then
      mouth_x,mouth_y=crawl(tank,f,now,dt)
    else
      f.x=f.anchor+.8*sin(now*1.3+f.phase)
      f.y=sand_y(f.anchor)-f.species.half_height+2
      mouth_x,mouth_y=f.x,f.y+4
    end
    if now>=f.next_bite then
      for i,p in ipairs(tank.food) do
        if not p.airborne and p.age>=p.edible and abs(p.x-mouth_x)<=5+p.radius and abs(p.y-mouth_y)<=5+p.radius then
          table.remove(tank.food,i)
          tank.eaten=tank.eaten+1
          f.next_bite=now+tank.appetite.pause
          break
        end
      end
    end
  end
end

-- Velocities in display pixels per second. Stock, bites, catches and collision
-- bounds all use these positions, including the seahorse's home after feeding.
local function neon_velocity(tank,f,now,vx,vy)
  local phase=f.phase
  if f.id=="seahorse" then
    local home=f.home_x+4*sin(now*.44+phase)
    local depth=f.home_depth+8*sin(now*.56+phase)+3*sin(now*.97+phase)
    return clamp((home-f.x)*1.4,-18,18),clamp((depth-f.y)*1.4,-17,17)
  elseif f.id=="jelly" then
    local pulse=(now*.62+phase)%1
    local depth=f.home_depth+26*sin(now*.16+phase)
    return vx*.65+4*sin(now*.39+phase), (depth-f.y)*.62+9-30*math.exp(-pulse*5)+tank.flow_y*16
  elseif f.id=="large" or f.id=="x_tail" or f.id=="plume" then
    local beat=now*.9+phase
    local glide=f.id=="large" and .83 or (f.id=="plume" and .70 or 1.05)
    return vx*glide*(1+.16*sin(beat)),vy+sin(beat*.55)*(f.id=="x_tail" and 10 or 4)
  end
  return (f.school_vx or vx)*(1+.14*sin(now*2+phase)),vy
end

-- Portable equivalent of src/swim.c for desktop previews and older firmware.
local function swim_fallback(vx,vy,face,cycle,gx,gy,cruise,agile,arc,dt)
  local dir=gx>2 and 1 or (gx< -2 and -1 or face)
  local yaw=dt*(2.7+3.3*agile)
  face=face+clamp(dir-face,-yaw,yaw)
  local broadside=face*face
  local speed=clamp(abs(vx)/cruise,0,2)
  local effort=clamp(abs(gx-vx)/cruise,0,1)
  cycle=(cycle+dt*(.42+.54*agile+speed*(.55+.65*agile)+effort))%1
  local thrust=clamp(1-abs(4*cycle-1),0,1)
  local drive=gx*(.90+.40*thrust)*(.55+.45*broadside)
  return smooth(vx,drive,2.7+2.2*agile,dt),smooth(vy,gy+arc*(1-broadside),3.8,dt),face,cycle
end

local function update_vitals(tank, now, delta)
  if not tank.play_dead and #tank.fish > 0 and
     now - (tank.last_interaction or 0) >= play_dead_delay then
    tank.play_dead = true
    for _,f in ipairs(tank.fish) do
      f.sleeping, f.sleep_y, f.target, f.vx, f.vy = false, nil, nil, 0, 0
    end
    print("[Aquarium] fish play dead")
  end
  for i = #tank.fish, 1, -1 do
    local fish = tank.fish[i]
    if fish.growth == nil or fish.scale == nil then init_fish_state(fish, now) end
    local satiety = math.max(0, (fish.satiety or satiety_max) - satiety_decay * delta)
    fish.satiety = satiety
    if fish.starve_for == nil then fish.starve_for = 0 end
    if satiety <= 0 then
      fish.starve_for = fish.starve_for + delta
    else
      fish.starve_for = 0
    end
    if satiety < hunger_threshold then
      fish.growth = math.max(growth_min, fish.growth - growth_decay * delta)
    end
    fish.scale = growth_scale(fish.growth)
    if fish.sleeping then
      fish.sleep_y = fish.sleep_y or fish.y
      if now >= (fish.sleep_until or 0) then
        fish.sleeping = false
        fish.sleep_y = nil
      end
    elseif not tank.play_dead and not fish.entering and tank.config.fishing ~= 1 and
           now >= (fish.next_sleep or 0) then
      fish.sleeping = true
      fish.sleep_y = clamp(fish.y, min_fish_y(tank, fish),
        tank.bottom - fish.species.half_height - 2)
      fish.sleep_until = now + math.random(sleep_min, sleep_max)
      fish.next_sleep = now + math.random(sleep_interval_min, sleep_interval_max)
    end
    if not tank.play_dead and not fish.sleeping and now >= (fish.next_heart or 0) then
      if fish.satiety >= happy_satiety or fish.growth >= happy_growth then
        fish.heart_until = math.max(fish.heart_until or 0,
          now + math.random(heart_min, heart_max))
      end
      fish.next_heart = now + math.random(heart_interval_min, heart_interval_max)
    end
    fish.belly_up = tank.play_dead and not fish.entering
    if fish.temper and not tank.play_dead and not fish.sleeping and
       now >= (fish.next_dash or 0) then
      fish.dash_dir = fish.x < (tank.left + tank.right) * 0.5 and -1 or 1
      fish.dash_until = now + dash_time
      fish.next_dash = now + math.random(dash_interval_min, dash_interval_max)
    end
    if fish.starve_for >= starvation_death_delay then
      if #tank.fish > min_population then remove_fish(tank, fish, "starve", now) end
    elseif now >= (fish.death_at or math.huge) then
      if #tank.fish > min_population then
        remove_fish(tank, fish, "random", now)
      else
        fish.death_at = now + math.random(natural_death_min, natural_death_max)
      end
    end
  end
end

local function update_dying(tank, now, dt)
  local list = tank.dying
  if not list or #list == 0 then return end
  for i = #list, 1, -1 do
    local fish = list[i]
    local age = now - (fish.dying_at or 0)
    local x = fish.dying_x or fish.x
    local half = fish.species.half_height * (fish.scale or 1)
    local target_y = tank:surface(x) - half * 0.5
    fish.x = x
    if age < death_flip_time then
      fish.y = (fish.dying_y or fish.y) + math.sin(age * 8) * 0.6
    elseif not fish.dying_arrived_at then
      if fish.y > target_y then
        fish.y = math.max(target_y, fish.y - death_rise_speed * dt)
      else
        fish.y = target_y
      end
      if fish.y <= target_y + 0.01 then
        fish.y = target_y
        fish.dying_arrived_at = now
      end
    else
      fish.y = target_y + math.sin(now * 2 + (fish.phase or 0)) * 0.6
      if now - fish.dying_arrived_at >= death_hold_time then
        table.remove(list, i)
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
  if self.neon_water then step_water(self,dt) end
  advance_pours(self, now)
  if now >= self.next_feed then self:feed(now, "auto") end
  update_vitals(self, now, elapsed or dt)
  update_dying(self, now, dt)
  update_eggs(self, now, dt)

  for i = #self.food, 1, -1 do
    local pellet = self.food[i]
    pellet.age = pellet.age + dt
    if pellet.airborne then
      pellet.x = clamp(pellet.x + pellet.vx*dt, self.left+5, self.right-5)
      local entry = self:surface(pellet.x)+pellet.radius
      local progress = clamp((now-pellet.released_at)/pellet.flight,0,1)
      if progress >= 1 or entry <= pellet.launch_y then
        pellet.y, pellet.vy, pellet.airborne = entry, pellet.speed+12, false
        self:disturb_surface(pellet.x,11*pellet.radius)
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
  if self.config.style==4 then neon_school(self) end
  if self.config.style==2 then self.reef:school(self,now) end
  assign_food(self, now)
  local angling=self.config.fishing==1 and self.angling
  if angling then angling:advance(self,now,dt) end
  for _, fish in ipairs(self.fish) do
    local kind = fish.species
    local left, right = self.left + kind.half_width, self.right - kind.half_width
    if (self.play_dead or fish.sleeping) and not fish.entering then
      fish.vx, fish.vy = 0, 0
      fish.target = nil
    else
    local pellet = fish.target
    local vx = fish.speed * (fish.direction + self.flow_x * 0.68)
    local depth = fish.depth + sin(now * 0.85 + fish.phase) * 10
    local vy = (depth - fish.y) * 1.15 + self.flow_y * 40
    if self.config.style==4 then vx,vy=neon_velocity(self,fish,now,vx,vy) end
    if self.buddies and #self.buddies>0 and not pellet then
      -- Steer upward before the belly enters the partners’ casting space.
      local cruising_bottom=self.bottom-76-kind.half_height
      vy=math.min(vy,(cruising_bottom-fish.y)*1.3)
    end
    if pellet then
      local aim_x = clamp(pellet.x - fish.bite_side*mouth_offset(fish), left, right)
      local pursuit=self.appetite.pursuit*(pellet==angling and 0.88 or 1)
      vx = pursuit*clamp((aim_x - fish.x)*3.2, -62, 62) + self.flow_x*5
      vy = pursuit*clamp((pellet.y - (kind.mouth_y or 0) - fish.y)*2.9, -52, 52) + self.flow_y*5
    end
    if fish.dash_until and now < fish.dash_until then
      vx = fish.dash_dir * 95
      fish.direction = fish.dash_dir
    end
    if self.config.style==4 and agility[fish.id] then
      local advance=self.swim_advance or swim_fallback
      local arc=fish.y<(self.bottom+self:surface(fish.x))/2 and 18 or -18
      fish.vx,fish.vy,fish.face,fish.stroke=advance(fish.vx,fish.vy,fish.face or fish.facing,
        fish.stroke or fish.phase%1,vx,vy,math.max(1,fish.cruise_speed),agility[fish.id],arc,dt)
      fish.facing=fish.face>=0 and 1 or -1
      -- Close to a pellet the mouth can still have to point opposite the
      -- approach velocity. Ease into that pose before making contact.
      if pellet and abs(vx)<5 then
        fish.face=smooth(fish.face,fish.bite_side,8,dt)
        fish.facing=fish.face>=0 and 1 or -1
      end
    else
      fish.vx = smooth(fish.vx, vx, 5.5, dt)
      fish.vy = smooth(fish.vy, vy, 4, dt)
      if pellet then fish.facing = fish.bite_side
      elseif abs(fish.vx) > (fish.id=="seahorse" and 8 or 2) then fish.facing = fish.vx > 0 and 1 or -1 end
    end
    if fish.entering then
      local side=fish.entering
      fish.direction,fish.facing,fish.vx=side,side,side*math.max(32,fish.cruise_speed)
      fish.x=fish.x+fish.vx*dt
      if (side==1 and fish.x>=left) or (side==-1 and fish.x<=right) then fish.entering=nil end
    else
      local next_x = fish.x + fish.vx * dt
      if fish.temper and now >= (fish.next_bonk or 0) and
         (next_x <= left or next_x >= right) then
        fish.bonk = now + bonk_time
        fish.next_bonk = now + math.random(dash_interval_min, dash_interval_max)
        fish.dash_until = 0
      end
      fish.x = clamp(next_x, left, right)
    end
    end
    fish.bounded_x = fish.x
    local sleeping = fish.sleeping and not fish.entering
    local playing_dead = self.play_dead and not fish.entering
    if sleeping then
      local anchor = fish.sleep_y or fish.y
      fish.y = anchor + math.sin(now * 1.6 + fish.phase) * 1.2
      fish.min_y = min_fish_y(self, fish)
    elseif playing_dead then
      local scale = fish.scale or 1
      local target_y = self:surface(fish.x) + kind.half_height * scale * 0.5
        + math.sin(now * 1.5 + fish.phase) * 1.2
      fish.y = fish.y + (target_y - fish.y) * math.min(dt * 2.4, 1)
      fish.min_y = target_y - 4
    else
      fish.min_y = min_fish_y(self, fish)
      fish.y = clamp(fish.y + fish.vy * dt, fish.min_y, self.bottom - kind.half_height - 2)
    end

  end

  -- Neon fish can pass in front of one another at the same screen position.
  if self.config.style~=4 then keep_apart(self, dt) end
  -- A sideways pass can put a fish below a different part of the tilted surface.
  for _, fish in ipairs(self.fish) do
    if fish.x ~= fish.bounded_x then
      fish.min_y = min_fish_y(self,fish)
      fish.y = math.max(fish.y,fish.min_y)
    end
    if not fish.entering and not fish.sleeping and not self.play_dead then
      bite_near_mouth(self,fish,now)
    end
  end
  if #self.birth_queue > 0 then
    local queue = self.birth_queue
    self.birth_queue = {}
    for _, parent in ipairs(queue) do
      local alive = false
      for _, fish in ipairs(self.fish) do
        if fish == parent then alive = true; break end
      end
      if alive then self:birth(parent, now) end
    end
  end
  if Aquarium.uses_reef(self.config.style) then
    self.reef:animate(self,dt)
    self.reef:bubbles(self,now,dt)
  else update_bubbles(self,now,dt) end
  if self.config.style==4 then graze(self,now,dt) end
  if self.buddies and #self.buddies>0 then self.buddy_ai.step(self,now,dt) end
  if angling then angling:contact(self,now,mouth_offset) end
end

return Aquarium
