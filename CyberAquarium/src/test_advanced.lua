-- Run with Lua 5.3 from the repository root.
local dir="CyberAquarium/package/"
local A=dofile(dir.."aquarium.lua")
local Fishing=dofile(dir.."fishing.lua")
local Reef=dofile(dir.."espresso.lua")
local options={"growth","breeding","mortality","sleep","play_dead","temper"}
local function config(style)
  local c={}
  for k,v in pairs(A.defaults) do c[k]=v end
  c.style,c.interval=style,0
  return c
end
local function all(c,value)
  for _,key in ipairs(options) do c[key]=value end
  return c
end
local function tank(c)
  local t=A.new(c,A.uses_reef(c.style) and Reef.new(dir))
  t.angling=Fishing.new()
  return t
end
math.randomseed(42)

local old=config(4)
old.seahorse=3
for _,key in ipairs(options) do assert(old[key]==0);old[key]=nil end
local saved=assert(A.saved_config(old))
assert(saved.seahorse==3 and saved.interval==0)
for _,key in ipairs(options) do assert(saved[key]==0) end
saved.breeding=3
assert(not A.valid(saved))
local basic=tank(config(1))
basic:step(4000,.04,4000)
assert(not basic.advanced and not basic.play_dead and #basic.fish==4 and not basic.fish[1].scale)
assert(not basic:birth(basic.fish[1],4000))

-- Check the feeding roll on both sides of 30%, independently of the egg roll.
do
  local c=config(1)
  c.growth,c.x_tail,c.plume,c.pink_tetra,c.bubbles=1,0,0,0,0
  local t=tank(c)
  local f=t.fish[1]
  local random=math.random
  local function bite(now,roll)
    local count=t.eaten
    f.x,f.y,f.facing,f.vx=160,130,1,0
    t.food={{x=f.x+f.species.half_width-3,y=f.y,age=3,edible=0,radius=2,
             phase=0,vx=0,vy=0,speed=1}}
    math.random=function(...) if select("#",...)==0 then return roll end return random(...) end
    t:step(now,0)
    math.random=random
    assert(t.eaten==count+1)
  end
  assert(f.next_heart>=45 and f.next_heart<=90)
  bite(1,.30)
  assert(not f.heart_until)
  bite(3,.299)
  local first=f.heart_until
  assert(first>=4 and first<=5)
  bite(6,0)
  assert(f.heart_until==first)
  bite(18,0)
  assert(f.heart_until>=19 and f.next_heart>=63 and f.next_heart<=108)
  f.satiety=100
  local due=f.next_heart
  t:step(due,0)
  assert(f.heart_until>due and f.next_heart>=due+45 and f.next_heart<=due+90)
end

-- Custom stocks can exceed 20. The first egg must never cull a group of fish.
for _,style in ipairs({2,4}) do
  local c=config(style)
  c.breeding=1
  if style==2 then
    c.reef_density=0
    for i=1,6 do c["reef_count"..i]=4 end
  else
    c.large,c.minnow,c.seahorse=8,8,6
    c.starfish,c.snail=0,0
  end
  local n=style==2 and 24 or 26
  local t=tank(c)
  assert(#t.fish==n and t.breed_limit==n)
  assert(not t:birth(t.fish[1],1) and #t.fish==n and t.deaths==0)
  c.breeding=2
  t:configure(c)
  assert(t:birth(t.fish[1],1) and #t.fish==n-1 and #t.eggs==1 and t.deaths==1)
  assert(not t:birth(t.fish[1],2))
  t:step(181,.04)
  assert(#t.fish==n and #t.eggs==0 and t.births==1)
end

for style=1,4 do
  local c=all(config(style),1)
  local t=tank(c)
  local n=#t.fish
  local f=t.fish[1]
  f.next_sleep=0
  f.y=t:surface(f.x)+f.species.half_height+4
  for i=1,120 do
    t:orient(0,40*math.sin(i/16))
    t:step(i/30,1/30)
    assert(f.sleeping and f.y-f.species.half_height>=t:surface(f.x))
  end
  assert(t:birth(f,4))
  for i=1,450 do t:step(4+i/30,1/30) end
  assert(t.eggs[1].resting and t.eggs[1].y==t.bottom-4)
  c.portion=1
  t:configure(c)
  assert(#t.eggs==1)
  t:step(183.99,.04)
  assert(#t.fish==n)
  t:step(184,.04)
  local fry=t.fish[n+1]
  assert(fry.growth<=30 and fry.scale>=.6 and fry.scale<=.65 and #t.eggs==0)
  f.satiety,f.starve_for=0,299.99
  t:step(185,.04)
  assert(#t.dying==1 and t.dying[1]==f and f.belly_up and #t.fish==n)
  for _,fish in ipairs(t.fish) do fish.life_left=0 end
  t:step(186,.04)
  assert(#t.fish==2)
  t:configure(all(c,0))
  assert(not t.advanced and #t.fish==n and #t.dying==0 and #t.eggs==0)
  for _,fish in ipairs(t.fish) do
    assert(not fish.scale and not fish.sleeping and not fish.temper and not fish.belly_up)
  end
end

local c=all(config(1),1)
local t=tank(c)
t:step(601,.04)
assert(t.play_dead and t.fish[1].belly_up)
assert(t:feed(601,"manual") and not t.play_dead and not t.fish[1].belly_up)
t:step(1202,.04)
assert(t.play_dead)
c.fishing=1
t:configure(c)
local life,satiety=t.fish[1].life_left,t.fish[1].satiety
for i=1,18030 do t:step(1202+i/30,1/30) end
assert(not t.play_dead and t.fish[1].life_left==life and t.fish[1].satiety==satiety)
local rod=t.angling
rod:press(t,t.time)
for i=1,4500 do
  t:step(t.time+1/30,1/30)
  if rod.phase=="hooked" then break end
end
assert(rod.phase=="hooked","no bite after 601 seconds idle in fishing mode")
rod:press(t,t.time)
for i=1,540 do t:step(t.time+1/30,1/30) end
assert(#t.fish==4 and t.fish[4].scale and t.fish[4].life_left)
print("PASS default migration, full tanks, eggs, sleep bounds, mortality, toggle reset and idle fishing")
