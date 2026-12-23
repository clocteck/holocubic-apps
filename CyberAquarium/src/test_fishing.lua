-- Run with Lua 5.3 from the repository root.
local dir="CyberAquarium/package/"
local A=dofile(dir.."aquarium.lua")
local F=dofile(dir.."fishing.lua")
local Reef=dofile(dir.."espresso.lua")
local function setup(style,difficulty)
  local c={}
  for k,v in pairs(A.defaults) do c[k]=v end
  c.style,c.interval,c.fishing,c.difficulty=style,0,1,difficulty
  local t=A.new(c,style==2 and Reef.new(dir) or nil)
  t.angling=F.new()
  return t,t.angling
end
local function step(t,n)
  for _=1,n do t:step(t.time+1/30,1/30) end
end
local function bite(t,r)
  r:press(t,t.time)
  assert(r.phase=="cast" and #t.food==0)
  for _=1,4500 do
    step(t,1)
    if r.phase=="hooked" then return end
  end
  error("fish never bit the bait")
end
for _,style in ipairs({1,2}) do
  for difficulty,window in ipairs({.56,1,1.5}) do
    math.randomseed(140+style*10+difficulty)
    local t,r=setup(style,difficulty)
    bite(t,r)
    assert(r.count==0 and #t.food==0 and t.eaten==0 and r.fish.spark<=t.time)
    do
      local marks={}
      local function record(_, ...)
        local words={}
        for _,v in ipairs({...}) do
          if type(v)=="table" then words[#words+1]=table.concat(v,",")..":"..(v.color or "")
          else words[#words+1]=tostring(v) end
        end
        marks[#marks+1]=table.concat(words,"/")
      end
      lv_canvas_draw_text,lv_canvas_draw_arc,lv_canvas_draw_line=record,record,record
      r:draw(1,t);local hooked=table.concat(marks,";");marks={}
      r.phase="wait";r:draw(1,t);assert(table.concat(marks,";")~=hooked);r.phase="hooked"
      assert(r:tug(r.bitten+.10)>6 and r:tug(r.bitten+.35)>4 and r:tug(r.bitten+.48)==0)
    end
    assert(math.abs(r.deadline-r.bitten-window)<.00001)
    assert(not t:feed(t.time,"sound") and #t.food==0)
    local deadline=r.deadline
    t:step(deadline,.03)
    local stock,gone=#t.fish,r.fish
    r:press(t,deadline)
    assert(r.phase=="lift" and r.count==0 and #t.fish==stock-1)
    r:press(t,deadline);assert(r.count==0)
    local seen_air,seen_splash,seen_small=false,false,false
    for _=1,44 do
      step(t,1)
      if r.phase=="lift" then
        local x,y=r:position(r.fish)
        seen_air=seen_air or y+r.fish.species.half_height<t:surface(x)
        seen_splash=seen_splash or r.splash_at~=nil
        seen_small=seen_small or (r.scale<.3 and x>260 and y<24)
      end
    end
    assert(seen_air and seen_splash and seen_small and r.phase=="idle" and r.count==1)
    t:configure(t.config);assert(#t.fish==stock-1)
    t:step(gone.respawn_at-.01,.033);assert(#t.fish==stock-1)
    t:step(gone.respawn_at,.001);assert(#t.fish==stock)
    local fresh=t.fish[#t.fish]
    assert(fresh~=gone and fresh.id==gone.id and fresh.entering)
    assert(fresh.x+fresh.species.half_width<0 or fresh.x-fresh.species.half_width>320)
    local start_x=fresh.x
    step(t,8);assert(fresh.entering and math.abs(fresh.x-start_x)>6 and math.abs(fresh.x-start_x)<20)
    step(t,150);assert(not fresh.entering)
    bite(t,r);t:step(r.deadline+.001,.033);r:press(t,t.time)
    assert(r.phase=="retrieve" and r.count==1)
    step(t,12);r:press(t,t.time);step(t,2);r:press(t,t.time)
    assert(r.phase=="retrieve" and r.count==1)
  end
end
local t,r=setup(1,3)
local off={};for k,v in pairs(t.config) do off[k]=v end
off.fishing=0;t:configure(off)
r:press(t,t.time);assert(r.phase=="idle" and t:feed(8,"sound"))
local on={};for k,v in pairs(off) do on[k]=v end
on.fishing,on.interval=1,15;t:configure(on)
assert(#t.food==0 and #t.pours==0 and t.next_feed==math.huge)
local feeds=t.feeds
for _,source in ipairs({"auto","manual","shake","sound"}) do assert(not t:feed(30,source)) end
t:sample(0,0,4096,1,30);t:sample(5000,0,4200,2,30.05);t:sample(-5000,0,4200,3,30.12)
t:step(600,.033);assert(t.feeds==feeds and #t.food==0 and #t.pours==0)
off.interval=15;t:configure(off);assert(t.next_feed==615)
t:step(615,.033);assert(t.feeds==feeds+1)
off.fishing,off.difficulty=nil,nil
local migrated=A.saved_config(off)
assert(migrated.fishing==0 and migrated.difficulty==3)

-- Separate catches keep separate replacement times, including across a
-- settings update or a trip to the other display style.
do
  local pond,rod=setup(1,3)
  pond.reef=Reef.new(dir)
  local total=#pond.fish
  local first,second
  for i=1,2 do
    bite(pond,rod)
    local caught=rod.fish;rod:press(pond,pond.time);step(pond,33)
    if i==1 then first=caught else second=caught end
  end
  assert(first~=second and first.respawn_at<second.respawn_at and #pond.fish==total-2)
  local original=pond.config
  local other={};for k,v in pairs(original) do other[k]=v end
  other.style=2;pond:configure(other);pond:configure(original)
  assert(#pond.fish==total-2)
  pond:step(first.respawn_at,.001);assert(#pond.fish==total-1)
  pond:step(second.respawn_at,.001);assert(#pond.fish==total)
end

-- Measured bait coordinates are also the coordinates the fish pursue.
for _,style in ipairs({1,2}) do
  local pond,rod=setup(style,3)
  rod:press(pond,0);step(pond,26);assert(rod.phase=="wait")
  rod.visit=math.huge
  local tx=rod:tip(pond,pond.time)
  for _,dir in ipairs({1,-1}) do
    pond:orient(0,-dir*36);step(pond,55)
    assert(dir*(rod.x-tx)>12)
    local sx,sy=rod:tip(pond,pond.time)
    assert(math.abs(math.sqrt((rod.x-sx)^2+(rod.y-sy)^2)-rod.line_length)<.001)
  end
  pond:orient(0,0);step(pond,100)
  assert(math.abs(rod.x-rod:tip(pond,pond.time))<.1)
  pond:sample(0,0,4096,1,pond.time)
  pond:sample(5500,0,4096,2,pond.time+.01);step(pond,6)
  assert(rod.x>tx+4 and pond.feeds==0)
  step(pond,100);assert(math.abs(rod.x-rod:tip(pond,pond.time))<.2)
  rod.visit=pond.time
  for i=1,1500 do
    pond:orient(0,12*math.sin(i/20));step(pond,1)
    if rod.phase=="hooked" then break end
  end
  assert(rod.phase=="hooked")
  step(pond,3)
  local f=rod.fish
  local x,y=rod:position(f,pond.time)
  local nose=(f.turn_step and f.turn_step/3 or f.facing)*(f.id=="jelly" and 0 or f.species.mouth or f.species.half_width-3)
  assert(math.abs(x+nose-rod.x)<=3.5 and math.abs(y+(f.species.mouth_y or 0)-rod.y)<=1.1)
end

local handlers,casts,toggles,exits={},0,0,0
local key={HOME=1,DOWN=2,UP=3,START=1,SHORT=2,LONG_START=3,LONG_REPEAT=4,LONG_END=5}
key.on=function(code,fn)
  assert(type(fn)=="function","key.on expects a callback")
  handlers[code]=fn
end
key.off=function(code) handlers[code]=nil end
local input=dofile(dir.."fishing_input.lua").new(key,function()casts=casts+1 end,
  function()toggles=toggles+1 end,function()exits=exits+1 end)
assert(not handlers[key.UP] and not handlers[key.DOWN])
for ms=0,3000,100 do input:orientation(38,ms) end
for ms=3100,6100,100 do input:orientation(-35,ms) end
assert(toggles==0)
for ms=6200,8700,100 do input:orientation(-36,ms) end
assert(toggles==0);input:orientation(-36,8701);assert(toggles==1)
for ms=8800,12000,100 do input:orientation(-45,ms) end
assert(toggles==1);input:orientation(-30,12002)
input:orientation(-40,12100);input:orientation(-40,15100);assert(toggles==1)
for ms=15200,17600,100 do input:orientation(-40,ms) end
assert(toggles==1);input:orientation(-40,17601);assert(toggles==2)
handlers[key.HOME](key.SHORT)
for _,mask in ipairs({0,16,16,0,4096,0,32768,0}) do input:pad({connected=true,buttons=mask},5000) end
input:pad(nil,5100);input:pad({connected=true,buttons=16},5110)
assert(casts==2 and toggles==2 and exits==2)
local other_handler=function() end
key.on(key.UP,other_handler)
input.exit=function() input:close();exits=exits+1 end
handlers[key.HOME](key.LONG_START)
assert(exits==3 and handlers[key.HOME]==nil and handlers[key.UP]==other_handler)

-- A physical toggle and the web form share persisted settings and revision.
do
  local pond=setup(1,2)
  local saved,writes=nil,0
  app={route_base=function()return "/CyberAquarium" end}
  tmr={now=function()return 10 end}
  sjson={encode=function(doc)saved=doc;return "{}" end}
  file={getcontents=function()end,putcontents=function()writes=writes+1;return true end}
  local web=dofile(dir.."web.lua").new(dir,A)
  web.config=pond.config
  local mic={set=function(self,n)self.level=n end}
  web:toggle_fishing(pond,mic)
  assert(pond.config.fishing==0 and mic.level==pond.config.sound and saved.revision==1)
  web:toggle_fishing(pond,mic)
  assert(pond.config.fishing==1 and mic.level==0 and saved.revision==2 and writes==2)
  file.putcontents=function()return false end
  web:toggle_fishing(pond,mic);assert(pond.config.fishing==1 and web.revision==2)
  assert(web.notice.error=="modeUnsaved")

  -- A language change does not touch the aquarium's own revision or SD slots.
  local routes,settings={},nil
  httpd={GET="GET",POST="POST",start=function()end,
    dynamic=function(_,path,handler) routes[path]=handler end}
  file.getcontents=function(path)
    assert(path=="/sd/apps/settings.json")
    return settings
  end
  sjson.decode=function(raw) return assert(raw) end
  mic.rms=0
  web:start(pond,mic,nil,{})
  assert(routes["/CyberAquarium/labels.js"])
  local function check_language(doc,expected)
    settings=doc
    routes["/CyberAquarium/state"]()
    assert(saved.language==expected and saved.revision==2 and writes==2)
  end
  check_language(nil,"zh-CN")
  check_language({language="zh_Hant_HK"},"zh-TW")
  check_language({lang="zh-MO"},"zh-TW")
  check_language({language="zh-Hans"},"zh-CN")
  check_language({locale="ja-JP"},"ja")
  check_language({language="DE_de",locale="ja"},"de")
  check_language(nil,"de")
  check_language({language="en-US"},"en")
  check_language({language="fr"},"en")
end
print("PASS randomized tackle, sway, bait contact, reel windows, respawn, feed lockout and backward tilt")
