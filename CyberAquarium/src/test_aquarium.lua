-- SPDX-License-Identifier: GPL-3.0-only
-- Run from the repository root with Lua 5.3 + lua-zlib or supply zlib.inflate via lupa.
local aquarium = dofile("CyberAquarium/package/aquarium.lua")
math.randomseed(42)

assert(math.abs((aquarium.bottom - aquarium.waterline) / (aquarium.bottom - aquarium.top) - 0.75) < 0.001)
local flat = aquarium.new()
for i = 1, 24 do
  flat:orient(0, 0)
  flat:step(i * 0.06, 0.06)
end
assert(math.abs(flat:surface(flat.right) - flat:surface(flat.left)) < 0.1,
  "zero reported tilt did not produce a level waterline")
for i = 25, 44 do
  flat:orient(0, 6)
  flat:step(i * 0.06, 0.06)
end
assert(flat:surface(flat.right) - flat:surface(flat.left) > 3,
  "gentle reported tilt was suppressed")
for i = 45, 77 do
  flat:orient(0, 0)
  flat:step(i * 0.06, 0.06)
end
assert(math.abs(flat:surface(flat.right) - flat:surface(flat.left)) < 0.1,
  "water did not settle level after returning to rest")

local idle = aquarium.new()
local chosen = {}
for _, fish in ipairs(idle.fish) do chosen[fish.id] = fish end
assert(#idle.fish == 4 and chosen.blue_dart and chosen.pink_tetra and chosen.plume and chosen.x_tail)
assert(chosen.blue_dart.species.right[1][1] == ">)))'>" and chosen.blue_dart.color == 0x0096FF)
assert(chosen.pink_tetra.species.right[1][1] == ">(')>" and chosen.pink_tetra.color == 0xFF9EC8)
assert(#chosen.plume.species.right[1] == 5 and chosen.plume.color == 0x62DBCF)
assert(chosen.x_tail.species.right[1][2] == "X<((o)>" and chosen.x_tail.species.left[1][2] == "<(o))>X")
assert(chosen.x_tail.species.right[2][2] == "x<((o)>" and chosen.x_tail.species.half_width == 31.5 and chosen.plume.species.half_width == 36)


-- A brief rest keeps the full tilt. On a parked device the new neutral
-- position is learned gradually, even if orientation events stop arriving.
local parked = aquarium.new()
parked:orient(7,24)
for i=1,200 do parked:step(i/10,0.1) end
local flat_delta = function(t) return t:surface(t.right)-t:surface(t.left) end
local slope20=flat_delta(parked)
assert(slope20>48 and math.abs(parked.neutral_pitch)<0.00001)
for i=201,250 do parked:step(i/10,0.1) end
assert(flat_delta(parked)>10 and flat_delta(parked)<slope20-10)
for i=251,650 do parked:step(i/10,0.1) end
assert(math.abs(flat_delta(parked))<0.2)
local neutral=parked.neutral_pitch
parked:orient(7,8)
for i=651,675 do parked:step(i/10,0.1) end
assert(parked.neutral_pitch==neutral and flat_delta(parked)<-25, "moving should immediately tilt against the learned zero")
local moving=aquarium.new()
for i=1,600 do
  moving:orient(0,20+math.sin(i*0.06)*4)
  moving:step(i/10,0.1)
end
assert(moving.neutral_pitch==0, "motion should suspend calibration")
local knocked=aquarium.new()
knocked:orient(0,20)
for i=1,360 do
  knocked:sample(i%99==0 and 3000 or 0,0,4096,i,i/10)
  knocked:step(i/10,0.1)
end
assert(knocked.neutral_pitch==0, "raw motion should interrupt the idle wait")

-- Identical bubbles with opposite tilt or opposite acceleration move in opposite
-- horizontal directions. In each case buoyancy opposes the pull on the food.
local function bubble_after(pitch, impulse)
  local t=aquarium.new()
  t:orient(0,pitch)
  for i=1,15 do t:step(i/30,1/30) end
  local b={x=160,y=195,phase=1.7,r=3,speed=22}
  t.bubbles={b}
  t:sample(0,0,4096,1,0.5)
  t:sample(impulse,0,4096,2,0.51)
  for i=16,27 do t:step(i/30,1/30) end
  assert(b.y<195)
  return b.x
end
local bx=bubble_after(0,0)
assert(bubble_after(-28,0)<bx-3 and bubble_after(28,0)>bx+3)
assert(bubble_after(0,5200)<bx-4 and bubble_after(0,-5200)>bx+4)

local extreme = aquarium.new()
for i = 1, 24 do
  extreme:orient(0, -55)
  extreme:step(i * 0.06, 0.06)
end
local extreme_delta = extreme:surface(extreme.left) - extreme:surface(extreme.right)
assert(math.abs(extreme_delta - 80) < 0.02, "the full waterline tilt should span 80 px")
extreme.slosh = 20
for x = extreme.left, extreme.right do
  assert(extreme:surface(x) >= 1, "strong shake should keep waterline on screen")
end
local right = aquarium.new()
local left = aquarium.new()
for i=1, 12 do
  local t=i*0.06
  idle:step(t, 0.06)
  right:orient(0, -25)
  left:orient(0, 25)
  right:step(t, 0.06)
  left:step(t, 0.06)
end
assert(right:surface(306) - right:surface(14) < -25, "water should rise on screen toward the lowered right edge")
assert(left:surface(306) - left:surface(14) > 25, "water should rise on screen toward the lowered left edge")
assert(math.abs((right:surface(306)+right:surface(14))*0.5 - aquarium.waterline) < 2)
assert(math.abs((left:surface(306)+left:surface(14))*0.5 - aquarium.waterline) < 2)
assert(right.fish[1].x > idle.fish[1].x and idle.fish[1].x > left.fish[1].x)
local vertical = aquarium.new()
for i=1, 12 do
  vertical:orient(20, 0)
  vertical:step(i*0.06, 0.06)
end
assert(vertical.fish[1].y < idle.fish[1].y)
assert(math.abs((vertical:surface(306)+vertical:surface(14))*0.5 - aquarium.waterline) < 3)
assert(#right.food == 0 and #left.food == 0)
local automatic = aquarium.new()
for _, f in ipairs(automatic.fish) do f.next_bite=math.huge end
local scheduled = automatic.next_feed
assert(scheduled >= 30 and scheduled <= 60)
automatic:step(scheduled - 0.06, 0.06)
assert(#automatic.food == 0)
automatic:step(scheduled, 0.06)
assert(#automatic.food == 1, "automatic feed should start with a single falling pellet")
assert(automatic.next_feed - scheduled >= 30 and automatic.next_feed - scheduled <= 60)
local reversed, neighbours = false, false
local sink_speeds = {}
local function watch_pour(t, start)
  local pour = t.pours[1]
  assert(pour.span==50, "each feeding must use a 50-pixel surface interval")
  local expected = pour.count
  local left, right = pour.left, pour.left + pour.span
  local last, prev_x, last_drop = #t.food, t.food[#t.food].x, start
  assert(prev_x >= left and prev_x <= right and expected >= 3 and expected <= 8)
  for i=1,18 do
    local now = start + i/30
    t:step(now, 1/30)
    if #t.food > last then
      assert(#t.food == last+1 and now-last_drop >= 0.03, "separate pellets should arrive over time")
      local p = t.food[#t.food]
      assert(p.speed>=12 and p.speed<=25, "pellet sinking speed out of range")
      sink_speeds[p.speed] = true
      assert(p.x >= left-1 and p.x <= right+1 and p.y < t:surface(p.x))
      reversed = reversed or p.x < prev_x
      neighbours = neighbours or math.abs(p.x-prev_x) < 3
      last, prev_x, last_drop = #t.food, p.x, now
    end
  end
  assert(#t.pours == 0 and #t.food == expected and last_drop-start <= 0.6)
  for _, p in ipairs(t.food) do assert(not p.airborne, "food should reach calm water within 0.6 s") end
end

watch_pour(automatic, scheduled)
assert(#automatic.food >= 4 and #automatic.food <= 6)
assert(automatic.food[1].radius ~= automatic.food[2].radius)
local amounts, starts = {}, {}
for i=1,60 do
  automatic.food = {}
  local now=i*60 + 120
  assert(automatic:feed(now))
  starts[math.floor(automatic.food[1].x)] = true
  watch_pour(automatic,now)
  amounts[#automatic.food] = true
end
assert(not amounts[3] and amounts[4] and amounts[5] and amounts[6] and next(starts,next(starts)))
for speed=12,25 do assert(sink_speeds[speed], "missing pellet sinking speed "..speed) end
assert(reversed and neighbours, "independent drops should sometimes reverse or land close together")

local tank = aquarium.new()
local seq = 0
local function raw(x, y, z, time)
  seq = seq + 1
  tank:sample(x, y, z, seq, time)
end
for i=1, 12 do
  raw(i*120, 0, math.floor(math.sqrt(4096^2 - (i*120)^2)), i*0.06)
  tank:step(i*0.06, 0.06)
end
assert(#tank.food == 0, "slow tilt spawned food")
raw(5200, 0, 4200, 0.82)
tank:sample(-5200, 0, 4200, seq, 0.88)
assert(#tank.food == 0, "duplicate sample counted twice")
raw(-5200, 0, 4200, 0.94)
local portion = #tank.food
assert(portion == 1 and tank.food[1].airborne, "shake should start a pour")
assert(tank.slosh >= 18, "shake should make a prominent wave")
raw(5200, 0, 4200, 1)
raw(-5200, 0, 4200, 1.06)
assert(#tank.food == portion and tank.fed_at == 0.94, "cooldown dropped another portion")
tank.next_feed = math.huge
local fish = tank.fish[1]
local pellet = tank.food[1]
pellet.x, pellet.y, pellet.airborne = fish.x+fish.species.half_width-3, fish.y, false
tank:step(1.12, 0.06)
assert(tank.food[1] == pellet, "a fresh pellet disappeared on contact")
pellet.age = 12
pellet.x, pellet.y, pellet.vx, pellet.vy = fish.x+fish.species.half_width-3, fish.y, 0, 0
tank.kick_x, tank.kick_y = 0, 0
fish.next_bite = 0
tank.next_bite = 0
tank:step(1.18, 0.06)
assert(tank.food[1] ~= pellet and fish.spark > 1.18, "fish did not eat mature food")
for i=20, 620 do
  local time = i*0.06
  tank:orient(math.sin(time)*25, math.cos(time)*35)
  tank:step(time, 0.06)
  for _, fish in ipairs(tank.fish) do
    assert(fish.x >= 14+fish.species.half_width and fish.x <= 306-fish.species.half_width)
    assert(fish.y-fish.species.half_height > tank:surface(fish.x))
  end
end
assert(#tank.food == 0, "food did not expire")
raw(5200, 0, 4200, 38.12)
raw(-5200, 0, 4200, 38.18)
raw(5200, 0, 4200, 38.24)
assert(#tank.food == 1 and tank.food[1].airborne, "new shake after cooldown did not start a pour")
local colors = {}
for _, fish in ipairs(idle.fish) do
  assert(type(fish.color) == "number" and not colors[fish.color], "each fish should get a distinct color")
  colors[fish.color] = true
end
for _ = 1, 20 do
  local warm, cool = false, false
  for _, fish in ipairs(aquarium.new().fish) do
    local r, g, b = fish.color >> 16, (fish.color >> 8) & 255, fish.color & 255
    warm = warm or (r > 220 and g < 210 and b < 120)
    cool = cool or (r < 130 and g < 202 and b > 230)
  end
  assert(warm and cool, "a tank should include both orange and blue fish")
end
-- The selected fish keep their preview colors across restarts.
local other = aquarium.new()
for _, fish in ipairs(other.fish) do assert(fish.color == chosen[fish.id].color) end

local roaming = aquarium.new()
local mixed_frames, changed_course = 0, false
local initial_depth = roaming.fish[1].depth
for i = 1, 400 do
  roaming:step(i * 0.06, 0.06)
  local leftward, rightward = false, false
  for _, fish in ipairs(roaming.fish) do
    leftward = leftward or fish.vx < -3
    rightward = rightward or fish.vx > 3
  end
  if leftward and rightward then mixed_frames = mixed_frames + 1 end
  changed_course = changed_course or roaming.fish[1].depth ~= initial_depth
end
assert(changed_course and mixed_frames > 360, "fish should roam independently in both directions")
print("PASS: 75% waterline, 80px tilt, randomized fish, mixed directions, varied food sizes, feeding and bounds")
local function config(changes)
  local c = {}
  for k,v in pairs(aquarium.defaults) do c[k] = v end
  for k,v in pairs(changes) do c[k] = v end
  return c
end

assert(not aquarium.valid(config({interval=1})) and not aquarium.valid(config({interval=1.5})))
local timed = aquarium.new(config({interval=15}))
assert(timed.next_feed==15)
local hand = aquarium.new(config({interval=0}))
assert(hand:feed(0,"sound"))
hand:step(0.09,0.09)
assert(not hand:feed(0.099,"sound") and hand:feed(0.100,"sound"))
for i=1,24 do hand:step(1+i/30,1/30) end
assert(not hand:feed(2,"shake") and not hand:feed(2,"auto"))
hand:sample(0,0,4096,1,2.9)
hand:sample(5400,0,4096,2,3)
hand:sample(-5400,0,4096,3,3.05)
assert(hand.feeds==3 and hand.last_feed=="shake")
for i=1,24 do hand:step(3.05+i/30,1/30) end
assert(not hand:feed(4.05,"sound") and hand:feed(5.55,"sound"))

-- Separate mic events can start overlapping servings before the previous
-- grain stream finishes. Already promised grains also count toward capacity.
local eight_seen=false
for seed=1,30 do
  math.randomseed(seed)
  local t=aquarium.new(config({interval=0,portion=3,x_tail=0,plume=0,blue_dart=0,pink_tetra=0}))
  local promised=0
  for k=0,9 do
    local now=k/10
    t:step(now,0.1)
    if k>0 then assert(not t:feed(now-0.001,"sound")) end
    local ok=t:feed(now,"sound")
    if 36-promised>=6 then
      assert(ok)
      local n=t.pours[#t.pours].count
      eight_seen = eight_seen or n==8
      promised=promised+n
    else
      assert(not ok)
    end
    assert(promised<=36)
  end
  t:step(1.5,0.1)
  assert(#t.pours==0 and #t.food==promised)
  for _, p in ipairs(t.food) do assert(not p.airborne) end
end
assert(eight_seen)

-- Each large design must be able to eat at both walls, including the floor.
for _, id in ipairs({"plume","x_tail"}) do
  for _, x in ipairs({aquarium.left+5,aquarium.left+44,aquarium.right-44,aquarium.right-5}) do
    local c = config({x_tail=0,plume=0,blue_dart=0,pink_tetra=0,interval=0})
    c[id] = 1
    local t = aquarium.new(c)
    local fish = t.fish[1]
    fish.x,fish.y=160,160
    t.food = {{x=x,y=t.bottom-5,radius=2,speed=4,age=3,edible=0.5,phase=0,vx=0,vy=0}}
    for i=1,360 do t:step(i/30,1/30); if t.eaten>0 then break end end
    assert(t.eaten==1 and #t.food==0,"uneaten bottom pellet: "..id.." at "..x)
  end
end
local meal = aquarium.new(config({interval=0}))
for i=1,120 do meal:step(i/30,1/30) end
assert(meal:feed(4))
local portion = meal.pours[1].count
for i=1,540 do
  meal:step(4+i/30,1/30)
  if meal.eaten==portion then break end
end
assert(meal.eaten==portion and #meal.food==0, "fish should finish a normal meal before food expires")

local old = config({large=1,plume=0,tetra=1,crabs=2})
old.portion, old.hunger = nil, nil
assert(not aquarium.valid(old))
local upgraded = aquarium.saved_config(old)
assert(upgraded.portion==2 and upgraded.hunger==2 and upgraded.large==1 and upgraded.plume==0 and upgraded.crabs==2)
assert(not aquarium.valid(config({portion=0})) and not aquarium.valid(config({hunger=4})))
for tier, range in ipairs({{3,5},{4,6},{6,8}}) do
  local counts={}
  for seed=1,50 do
    local sampler=aquarium.new(config({portion=tier}))
    assert(sampler:feed(0))
    for _,f in ipairs(sampler.fish) do f.next_bite=math.huge end
    local n=sampler.pours[1].count
    watch_pour(sampler,0)
    assert(n>=range[1] and n<=range[2])
    counts[n]=true
  end
  assert(counts[range[1]] and counts[range[2]])
end

-- One hungry fish reaches the same distant food faster at each higher setting.
local function bite_time(tier)
  math.randomseed(18)
  local t=aquarium.new(config({hunger=tier,x_tail=0,plume=0,pink_tetra=0,interval=0}))
  local f=t.fish[1]
  f.x,f.y,f.vx,f.vy=80,135,0,0
  t.food={{x=220,y=135,radius=2,speed=5,age=0,edible=0.5,phase=0,vx=0,vy=0}}
  for i=1,450 do t:step(i/30,1/30); if t.eaten==1 then return i/30 end end
  error("hunger level failed to eat")
end
local low_appetite=aquarium.new(config({hunger=1})).appetite
assert(low_appetite.pursuit==1 and low_appetite.pause==1 and low_appetite.notice==0)
local normal_appetite=aquarium.new(config({hunger=2})).appetite
local high_appetite=aquarium.new(config({hunger=3})).appetite
assert(normal_appetite.pursuit==1.32 and normal_appetite.pause==0.68 and normal_appetite.notice==0)
assert(high_appetite.pursuit>normal_appetite.pursuit and high_appetite.pause<normal_appetite.pause)
local slow,normal,fast=bite_time(1),bite_time(2),bite_time(3)
assert(slow>normal+0.25 and normal>fast+0.2)

local garden = aquarium.new(config({plants=4,plant_style=3}))
assert(#garden.plants==4 and garden.plants[1].round_leaf and not garden.plants[2].round_leaf)
assert(garden.plants[3].round_leaf and not garden.plants[4].round_leaf)
local resident=garden.fish[1]
for style=1,2 do
  garden:configure(config({plants=4,plant_style=style}))
  assert(garden.fish[1]==resident)
  for i,plant in ipairs(garden.plants) do
    assert(plant.round_leaf==(style==2))
    local x,y=garden:plant_tip(plant,i)
    assert(x>garden.left and x<garden.right and y<garden.bottom and y>garden:surface(x))
  end
end
assert(not aquarium.valid(config({plant_style=0})) and not aquarium.valid(config({plant_style=5})))
do
  local plants=config({plant_style=4,pennywort=2,kelp=2,feather=2})
  local pond=aquarium.new(plants)
  assert(pond.config.plants==6 and #pond.plants==6)
  local ranges={pennywort={21,25},kelp={29,33},feather={40,44}}
  for _,plant in ipairs(pond.plants) do
    local bounds=ranges[plant.kind]
    assert(plant.height>=bounds[1] and plant.height<=bounds[2])
  end
  assert(not aquarium.valid(config({plant_style=4,kelp=4,pennywort=2,feather=1})))
  local legacy=config({plants=5,plant_style=3});legacy.jelly,legacy.kelp,legacy.pennywort,legacy.feather=nil,nil,nil,nil
  local upgraded=aquarium.saved_config(legacy)
  assert(upgraded.jelly==0 and upgraded.kelp==2 and upgraded.pennywort==3 and upgraded.feather==0)
  local j=config({jelly=10,large=0,x_tail=0,plume=0})
  assert(aquarium.valid(j));pond:configure(j)
  local jelly_count=0
  for _,fish in ipairs(pond.fish) do if fish.id=="jelly" then jelly_count=jelly_count+1 end end
  assert(jelly_count==10)
  j.large=1;assert(not aquarium.valid(j))
end
local old_garden=config({plants=6,portion=3})
old_garden.plant_style=nil
local new_garden=aquarium.saved_config(old_garden)
assert(new_garden.plant_style==3 and new_garden.plants==6 and new_garden.portion==3)

local preview_config = config({large=1,x_tail=0,plume=1,minnow=1,tetra=0,blue_dart=0,pink_tetra=0})
preview_config.dart, preview_config.box, preview_config.sail = 2, 1, 1
preview_config.blue_dart, preview_config.pink_tetra, preview_config.x_tail = nil, nil, nil
assert(not aquarium.valid(preview_config))
local migrated = aquarium.saved_config(preview_config)
assert(migrated and migrated.blue_dart == 1 and migrated.pink_tetra == 1 and migrated.x_tail == 1)
assert(migrated.plume == 1 and migrated.large == 0 and migrated.minnow == 0)
assert(migrated.plants == preview_config.plants and migrated.interval == preview_config.interval)

local empty = aquarium.new(config({x_tail=0, plume=0, blue_dart=0, pink_tetra=0, plants=0, interval=0}))
for i=1,200 do empty:step(i/25, 0.04) end
assert(#empty.fish == 0 and #empty.bubbles == 0 and empty.next_feed == math.huge)
empty:configure(config({x_tail=0, plume=0, blue_dart=0, pink_tetra=0, plants=1, interval=15}))
empty:step(8.04,0.04)
local tip_x, tip_y = empty:plant_tip(empty.plants[1],1)
assert(#empty.bubbles == 1 and empty.bubbles[1].x == tip_x and empty.bubbles[1].y == tip_y)
assert(empty.next_feed == 23)
empty:configure(config({x_tail=0, plume=0, blue_dart=0, pink_tetra=0, minnow=1, plants=0, bubbles=0}))
assert(#empty.bubbles == 0)
empty:configure(config({x_tail=0, plume=0, blue_dart=0, pink_tetra=0, minnow=1, plants=0, bubbles=1}))
empty:step(15,0.04)
local f,b = empty.fish[1], empty.bubbles[1]
assert(b and b.y == f.y and math.abs(b.x - f.x - f.facing*(f.species.half_width - 2)) < 0.001)

local populated = config({large=1,x_tail=1,plume=1,minnow=2,tetra=1,blue_dart=1,pink_tetra=2,plants=6,bubbles=12,crabs=2})
assert(aquarium.valid(populated))
for _, bad in ipairs({{minnow=9}, {large=9}, {tetra=11}, {plume=11}, {interval=19}, {plants=-1}, {sound=1.5}, {bubbles=13}, {other=1}}) do
  assert(not aquarium.valid(config(bad)))
end
do
  local full=config({large=10,x_tail=0,plume=0,minnow=10,tetra=0,blue_dart=0,pink_tetra=0})
  assert(aquarium.valid(full) and aquarium.saved_config(full)==full)
  local t=aquarium.new(full)
  for i=1,60 do t:step(i/30,1/30) end
  assert(#t.fish==20)
  for _,fish in ipairs(t.fish) do assert(type(fish.color)=="number") end
  full.minnow,full.tetra=4,6
  t:configure(full)
  assert(#t.fish==20)
end
local crowded = aquarium.new(populated)
local first = crowded.fish[1]
crowded:configure(populated)
assert(#crowded.fish == 9 and #crowded.plants == 6 and crowded.fish[1] == first)
local ids = {}
for _, fish in ipairs(crowded.fish) do ids[fish.id] = true end
assert(ids.blue_dart and ids.pink_tetra and ids.x_tail and ids.plume)
for _, f in ipairs(crowded.fish) do f.next_bite=math.huge end
crowded:feed(1,"auto")
local first_pellet = crowded.food[1]
for i=1,75 do crowded:step(1+i/30,1/30) end
assert(crowded.food[1] == first_pellet and #crowded.food >= 3 and #crowded.food <= 6)
local n = #crowded.food
crowded:feed(4,"shake")
assert(crowded.food[1] == first_pellet and #crowded.food == n+1)


local at_x = first_pellet.x
crowded:sample(0,0,4096,1,4.05)
crowded:sample(6000,0,4096,2,4.1)
for i=1,15 do crowded:step(4.1+i/30,1/30) end
assert(first_pellet.x > at_x+8, "raw shake did not move old food during feeding cooldown")
local capped = aquarium.new(config({x_tail=0,plume=0,blue_dart=0,pink_tetra=0,interval=0}))
for i=1,850 do
  local now=i/30
  capped:feed(now,"shake")
  capped:step(now,1/30)
  assert(#capped.food <= 36)
end
assert(#capped.food >= 33 and #capped.food <= 36)
for i=1,1500 do
  crowded:orient(math.sin(i/37)*45,math.cos(i/40)*40)
  crowded:step(126+i/30,1/30)
  assert(#crowded.bubbles <= 12 and #crowded.food <= 36)
  for _, f2 in ipairs(crowded.fish) do
    assert(f2.x-f2.species.half_width >= crowded.left and f2.y-f2.species.half_height >= crowded:surface(f2.x))
  end
end

-- Put two opposite swimmers on intersecting headings with their fins at
-- different depths. They should cross naturally without being pushed apart.
local pass_tank = aquarium.new(config({x_tail=0,plume=0,interval=0}))
local a,b = pass_tank.fish[1], pass_tank.fish[2]
for i,f in ipairs(pass_tank.fish) do
  f.direction = i==1 and 1 or -1
  f.speed, f.vx, f.vy = 24, 24*f.direction, 0
  f.x = i==1 and 145 or 171
  f.y = i==1 and 120 or 132
  f.depth, f.phase, f.next_course = f.y, 0, 100
end
local brushed=false
for i=1,40 do
  pass_tank:step(i/30,1/30)
  if math.abs(a.x-b.x)<20 and math.abs(a.y-b.y)<a.species.half_height+b.species.half_height then brushed=true end
end
assert(brushed and a.x>b.x, "fish should be able to pass with overlapping fin boundaries")

-- Measure substantial body overlap. A passing fin or tail need not trigger avoidance.
local function check_spacing(c, max_fraction)
  local t = aquarium.new(c)
  local overlap = 0
  for i=1,2400 do
    local sec=i/30
    t:orient(17*math.sin(sec/6),22*math.sin(sec/4))
    t:step(sec,1/30)
    local touching=false
    for a=1,#t.fish-1 do
      for b=a+1,#t.fish do
        local f,g=t.fish[a],t.fish[b]
        if math.abs(f.x-g.x)<0.5*(f.species.half_width+g.species.half_width) and
           math.abs(f.y-g.y)<0.5*(f.species.half_height+g.species.half_height) then
          touching=true
        end
      end
    end
    if touching then overlap=overlap+1 end
  end
  assert(t.feeds>=4 and overlap/2400 < max_fraction, "frequent sprite overlap: "..overlap)
end
math.randomseed(42)
check_spacing(config({interval=15}),0.15)
local full = config({large=1,minnow=2,tetra=1,pink_tetra=2,interval=15})
check_spacing(full,0.40)

local Mic = dofile("CyberAquarium/package/microphone.lua")
local mic = Mic.new()
local sound_tank = aquarium.new(config({interval=0}))
local chunk = ""
local starts, stops = 0, 0
i2s = {MODE_MASTER=1, MODE_RX=2, CHANNEL_ONLY_LEFT=1, FORMAT_I2S=1,
  start=function() starts=starts+1 end, stop=function() stops=stops+1 end,
  read=function(_,_,wait) assert(wait==0); return chunk end}
local function pcm(amp, dc)
  return (string.pack("<i4i4", (dc + amp)*65536, (dc - amp)*65536)):rep(64)
end
mic:set(2)
chunk=pcm(10,700)
mic:poll(0,sound_tank); mic:poll(0.5,sound_tank)
assert(mic.rms == 10 and mic.state == "listening")
local loud=pcm(1900,700)
chunk=loud:sub(1,150); mic:poll(1,sound_tank)
assert(#sound_tank.food==0)
chunk=loud:sub(151); mic:poll(1,sound_tank)
assert(sound_tank.feeds==1 and sound_tank.last_feed=="sound")
sound_tank:step(1.09,0.09)
chunk=pcm(9,700); mic:poll(1.095,sound_tank)
chunk=loud; mic:poll(1.099,sound_tank)
assert(sound_tank.feeds==1, "99 ms is too early for the next clap")
chunk=pcm(9,700); mic:poll(1.0995,sound_tank)
chunk=loud; mic:poll(1.1,sound_tank)
assert(sound_tank.feeds==2 and sound_tank.fed_at==1.1, "a new clap at 100 ms should feed")
for i=1,60 do sound_tank:step(2+i/30,1/30) end
chunk=loud; mic:poll(5,sound_tank)
assert(sound_tank.feeds==2, "sustained noise repeatedly fed fish")

mic:set(0); mic:poll(15,sound_tank)
assert(starts==1 and stops==1 and mic.state=="off")
i2s.start=function() error("busy") end
mic:set(3); mic:poll(16,sound_tank)
assert(mic.state=="busy" and stops==1)
print("PASS: selectable species, bounds, bubble origins, shake inertia, feeding pace and recoil-safe RMS feeding")

-- Style-specific stock, resource ownership and old SD settings.
local Reef = dofile("CyberAquarium/package/espresso.lua")
local real = Reef.new("CyberAquarium/package")
local old_line = config({interval=15,plume=0,large=1,plants=6})
for key in pairs(old_line) do
  if key=="style" or key:match("^reef_") or key:match("_image$") then old_line[key]=nil end
end
local converted=aquarium.saved_config(old_line)
assert(converted.style==1 and converted.plants==6 and converted.large==1 and converted.interval==15)
local stocked=config({style=2,reef_slot1=1,reef_slot2=2,reef_slot3=10,reef_slot4=7,reef_slot5=4})
do
  local old_dense=config({style=2,reef_density=3,reef_slot5=12})
  for i=1,6 do old_dense["reef_count"..i]=nil end
  local migrated=aquarium.saved_config(old_dense)
  assert(migrated.reef_slot5==12 and migrated.reef_count1==4 and migrated.reef_count2==4 and migrated.reef_count6==2)
  assert(not aquarium.valid(config({reef_density=0,reef_count1=-1})))
  assert(not aquarium.valid(config({reef_count5=5})))
  local custom=config({style=2,reef_density=0})
  for i=1,6 do custom["reef_count"..i]=4 end
  local t=aquarium.new(custom,real)
  assert(#t.fish==24 and aquarium.saved_config(custom).reef_count6==4)
  local member=t.fish[5]
  custom.reef_count1=0;t:configure(custom)
  assert(#t.fish==20 and t.fish[1]==member)
  custom.reef_slot5=15;t:configure(custom)
  assert(#t.fish==16)
  for i=1,6 do custom["reef_count"..i]=0 end
  t:configure(custom);t:step(1/30,1/30)
  assert(#t.fish==0)
  for key in pairs(real:required(custom)) do assert(key==real:background(custom)) end
end
assert(not aquarium.valid(config({reef_slot3=14})) and not aquarium.valid(config({reef_bg=8})))
local retired=config({style=2,reef_bg=1,reef_air=3})
local migrated_bg=aquarium.saved_config(retired)
assert(not aquarium.valid(retired) and migrated_bg.reef_bg==2 and migrated_bg.reef_air==3)
local fish_tank=aquarium.new(stocked,real)
assert(#fish_tank.fish==12 and fish_tank.fish[1].breed==1)
local specimen=fish_tank.fish[1]
stocked.reef_bg=2
fish_tank:configure(stocked)
assert(fish_tank.fish[1]==specimen and fish_tank:surface(160)<30)
for i=1,150 do fish_tank:step(i/20,1/20) end
assert(#fish_tank.bubbles>0)
-- Each neon reversal takes six rendered frames even with timer jitter.
local turning=fish_tank.fish[1]
for _,side in ipairs({-1,1}) do
  turning.turn_step,turning.facing=-3*side,side
  for frame=1,6 do
    local before=turning.swim_phase
    real:animate(fish_tank,frame%2==0 and 0.038 or 0.029)
    assert(turning.swim_phase~=before)
    assert(turning.turn_step==side*(frame-3))
  end
end
local old_custom=config({style=2,fish_image=10,reef_slot2=14})
file={exists=function(path) return path:match("user11r9%.bmp$")~=nil end}
assert(real:pose_count(old_custom,14)==3)
old_custom.fish_image=11
assert(real:pose_count(old_custom,14)==10)

-- Each source owns its emission clock and capacity. Switching modes removes
-- disabled sources while the remaining columns can continue uninterrupted.
for mode,n in ipairs({1,2,4}) do
  local c=config({style=2,reef_air=mode})
  local r=Reef.new("CyberAquarium/package")
  local t=aquarium.new(c,r)
  r:bubbles(t,0,0)
  assert(#t.bubbles==n)
  local seen={}
  for _,b in ipairs(t.bubbles) do
    seen[b.source]=true
    if b.source==1 then assert(math.abs(b.x-(t.right-36))<=3 and b.y==t.bottom-2)
    elseif b.source==2 then assert(math.abs(b.x-(t.left+37))<=3 and b.y==t.bottom-2)
    elseif b.source==3 then
      local at_mouth=false
      for _,f in ipairs(t.fish) do
        at_mouth=at_mouth or (f.breed~=5 and b.y==f.y+(f.species.mouth_y or 0) and math.abs(b.x-(f.x+f.turn_step/3*(f.species.mouth or f.species.half_width-3)))<0.001)
      end
      assert(at_mouth)
    else assert(b.y>t:surface(b.x)+4 and b.y<=t.bottom-18) end
  end
  for i=1,n do assert(seen[i]) end
  for i=1,250 do t:step(i/25,0.04) end
  assert(#t.bubbles<=mode*8)
  t:configure(config({style=2,reef_air=1}))
  t:step(10.04,0.04)
  for _,b in ipairs(t.bubbles) do assert(b.source==1) end
end
local assets,freed={},{}
if not zlib then
  local lib=require("zlib")
  zlib={inflate=function(data) return lib.inflate()(data) end}
end
local pack_reads=0
file.getcontents=function(path)
  assert(path:match("%.pak$"))
  local f=io.open(path,"rb")
  if not f then return nil end
  local data=f:read("*a")
  f:close()
  pack_reads=pack_reads+1
  return data
end
local bmp_reads=0
local function reads() return bmp_reads+pack_reads end
local tiles,next_tile={},0
LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED,LV_IMG_CF_TRUE_COLOR_ALPHA,LV_OBJ_FLAG_HIDDEN=7,5,1
lv_scr_act=function()return 1 end
lv_canvas_create=function(_,w,h,fmt)
  assert(fmt==LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
  next_tile=next_tile+1; tiles[next_tile]={w=w,h=h};return next_tile
end
lv_obj_add_flag=function(id,flag)assert(tiles[id] and flag==LV_OBJ_FLAG_HIDDEN)end
lv_obj_del=function(id)assert(tiles[id]);tiles[id]=nil end
lv_canvas_frame_begin=function(id)assert(tiles[id] and not tiles[id].writing);tiles[id].writing=true end
lv_canvas_frame_end=function(id)assert(tiles[id].writing);tiles[id].writing=false end
lv_canvas_blit_rgb565=function(id,x,y,w,h,data,opts)
  local tile=tiles[id]
  assert(tile.writing and x==0 and y==0 and w==tile.w and h==tile.h and #data==w*h*2 and opts.full_rewrite)
  tile.data=opts.byte_order=="be" and data:gsub("(.)(.)","%2%1") or data
end
lv_snapshot_take=function(id,fmt)
  local tile=assert(tiles[id])
  assert(fmt==LV_IMG_CF_TRUE_COLOR_ALPHA and not tile.writing)
  assets[#assets+1]=assert(tile.data)
  return #assets
end
local function drawn_source(source)
  assert(source and source.handle and not source.canvas_id,"draw poses with stable handles")
  assert(not freed[source.handle])
  return assert(assets[source.handle])
end
lv_img_load_bmp565=function(path)
  bmp_reads=bmp_reads+1
  -- The device's previously imported fish still consists of individual BMPs.
  if path:match("/user1[01][lr]%d%.bmp$") then
    assets[#assets+1]=path
    return #assets
  end
  local f=io.open(path,"rb")
  if not f then return 0 end
  assert(f:read(2)=="BM")
  f:close()
  assets[#assets+1]=path
  return #assets
end
lv_img_free_handle=function(h) assert(not freed[h]);freed[h]=true end
assert(real:prepare_frame(fish_tank,true) and real.pending)
assert(reads()==6,"five unique species and one backdrop")
lv_canvas_fill_bg=function(_,color,opacity) assert(color==0 and opacity==255) end
local file_draws=0
lv_canvas_draw_img=function(_,x,y,source)
  drawn_source(source)
  if source.handle and assets[source.handle]:match("/bg2%.bmp$") then assert(x==0 and y==114) end
  file_draws=file_draws+1
end
lv_canvas_draw_line=function()end
lv_canvas_draw_arc=function()end
real:draw(1,fish_tank)
assert(file_draws==#fish_tank.fish+1)
for i=1,300 do
  fish_tank:step(10+i/30,1/30)
  assert(real:prepare_frame(fish_tank))
  real:draw(1,fish_tank)
  if not real.pending then break end
end
assert(not real.pending and not next(real.packs))
assert(reads()==6,"warm-up should not reopen species packs")
local size=reads()
assert(real:prepare(stocked) and reads()==size)
local missing=config({style=2,reef_bg=8,bg_image=120})
assert(not real:prepare(missing))
assert(real:prepare(stocked))
for _,density in ipairs({1,3}) do
  local c=config({style=2,reef_density=density})
  fish_tank:configure(c)
  assert(#fish_tank.fish==(density==1 and 7 or 20))
end
local bare=config({style=2,reef_slot1=15,reef_slot2=15,reef_slot3=15,reef_slot4=15,reef_slot5=15,reef_air=0})
fish_tank:configure(bare)
assert(#fish_tank.fish==4 and #fish_tank.bubbles==0)
do
  local c=config({style=2,reef_slot1=16,reef_slot2=15,reef_slot3=15,reef_slot4=15,reef_slot5=15,
                  reef_density=0,reef_count1=0,reef_count2=1})
  assert(aquarium.valid(c) and aquarium.saved_config(c).reef_slot1==16)
  assert(not aquarium.valid(config({reef_slot1=26})))
  fish_tank:configure(c)
  local f=fish_tank.fish[1]
  assert(#fish_tank.fish==1 and f.image=="f16" and f.poses==16)
  -- The slow cowfish banks into the turn and passes through head-on.
  f.turn_step,f.facing=3,-1
  for frame=1,12 do
    real:animate(fish_tank,1/30)
    assert(f.turn_step==3-math.floor(frame/2))
  end
  assert(real:prepare_frame(fish_tank,true))
  while real.pending do assert(real:prepare_frame(fish_tank)) end
  for _,side in ipairs({"l","r"}) do
    for pose=0,14 do assert(#drawn_source(real.cache["f16"..side..pose])==60*30*2) end
  end
  assert(#drawn_source(real.cache.f16r15)==60*30*2 and not real.cache.f16l15)
  for id=17,25 do
    local new=config({style=2,reef_slot1=id,reef_slot2=15,reef_slot3=15,reef_slot4=15,reef_slot5=15,
                      reef_density=0,reef_count1=0,reef_count2=1})
    fish_tank:configure(assert(aquarium.saved_config(new)))
    local fish=fish_tank.fish[1]
    assert(fish.image=="f"..id and fish.poses==16)
    assert(real:prepare_frame(fish_tank,true))
    while real.pending do assert(real:prepare_frame(fish_tank)) end
    for step=-3,3 do
      fish.turn_step=step
      local pixels=drawn_source(real:sprite_source(fish))
      assert(#pixels==fish.species.half_width*fish.species.half_height*8)
      if step==0 then assert(fish.display_key==fish.image.."r15") end
    end
  end
end
fish_tank:configure(converted)
real:trim(converted)
assert(#fish_tank.fish==4 and real.discard)
while real.discard do real:release_unused() end
for _,retained in pairs(real.cache) do
  assert(retained.snapshot and retained.drawn and not freed[retained.handle])
end
-- A saved tank from before the pixel style keeps its settings; all eight new
-- fish can feed, turn through the shared frontal pose, and leave the cache.
local old_settings=config({style=2,hunger=3})
old_settings.chibi_plants=nil
for i=1,8 do old_settings["chibi"..i]=nil end
local upgraded=assert(aquarium.saved_config(old_settings))
assert(upgraded.style==2 and upgraded.hunger==3 and upgraded.chibi8==1 and upgraded.chibi_plants==2)
local pixel=config({style=3})
local pt=aquarium.new(pixel,real)
local before_switch=reads()
assert(#pt.fish==8 and real:prepare(pixel))
assert(reads()==before_switch+9,"switch should load one planted strip and eight initial poses")
real:trim(pixel)
local function draw_pixel_frame()
  local draws={}
  lv_canvas_draw_img=function(_,_,_,source)
    draws[#draws+1]=drawn_source(source)
  end
  real:draw(1,pt)
  assert(draws[1]:match("/qbed"..pt.config.chibi_plants.."%.bmp$"))
  return draws
end
assert(#draw_pixel_frame()==9)
real:trim(converted)
assert(real.discard)
assert(real:prepare(pixel))
real:trim(pixel)
assert(reads()==before_switch+9 and not real.discard,"rapid return should reuse live poses")
while real.pending do
  local previous=#assets
  assert(real:prepare_frame(pt))
  assert(#assets==previous+1,"warm one snapshot per frame")
end
-- Leaving the style dropped the compressed bytes, but the first snapshots
-- survived. Read each of the eight packs once for the remaining frames.
assert(reads()==before_switch+9+8 and not next(real.packs))
local headings={}
for step=3,-3,-1 do
  for _,f in ipairs(pt.fish) do f.turn_step=step end
  local calls=draw_pixel_frame()
  assert(#calls==9)
  if step==0 then
    for i,f in ipairs(pt.fish) do
      local pack=assert(io.open("CyberAquarium/package/chibi/q"..i..".pak","rb"))
      local data=pack:read("*a")
      local first=string.unpack("<I4",data,9+15*4)
      assert(calls[i+1]==zlib.inflate(data:sub(first+1)),"wrong front pose for "..f.image)
      pack:close()
    end
  end
  headings[step]=calls[2]
end
assert(headings[-2]~=headings[2] and headings[-1]~=headings[1])
for step=1,3 do
  local stride=pt.fish[1].species.half_width*4
  for i=1,#headings[step],stride do
    local right=headings[step]:sub(i,i+stride-1)
    local left=headings[-step]:sub(i,i+stride-1)
    assert(left==right:reverse():gsub("(.)(.)","%2%1"),"wrong pixel order in mirrored frame")
  end
end
local hooked=table.remove(pt.fish,1)
local caught_frame=real:sprite_source(hooked)
pt.angling={phase="lift",fish=hooked,air_x=120,air_y=30,scale=.6}
assert(#draw_pixel_frame()==9 and real:sprite_source(hooked)==caught_frame)
pt.angling=nil
table.insert(pt.fish,1,hooked)
for _,n in ipairs({4,6,2}) do
  local c=config({style=3,chibi_plants=n})
  assert(real:prepare(c))
  pt:configure(c)
  real:trim(c)
  assert(#draw_pixel_frame()==9)
end
assert(pt:feed(1,"sound"))
pt:step(1.033,.033)
for _,id in ipairs({10,11}) do
  local c=config({style=2,reef_density=0,reef_slot2=14,reef_count3=1,fish_image=id})
  assert(real:prepare(c))
  pt:configure(c);real:trim(c)
  local saw_import=false
  for _,f in ipairs(pt.fish) do
    if f.breed==14 then
      assert(f.poses==(id==10 and 3 or 10))
      assert(assets[real:sprite_source(f).handle]:match("/user"..id.."[lr]%d%.bmp$"))
      saw_import=true
    end
  end
  assert(saw_import)
end
real:trim()
assert(not next(real.packs) and not next(tiles))
for h=1,#assets do assert(freed[h]) end
print("PASS chibi stock migration, keyed assets, swim/turn headings and feeding")
print("PASS Espresso stock, habitat, cache, settings migration and line-mode return")
