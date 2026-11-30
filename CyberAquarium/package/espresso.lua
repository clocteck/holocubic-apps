-- SPDX-License-Identifier: GPL-3.0-only
-- Aquarium Espresso artwork is licensed separately; see espresso/LICENSE.txt.
local Reef = {}
Reef.__index = Reef
local sin, floor = math.sin, math.floor
local kinds = {}
-- Swim box, default vertical band and cruising speed, in screen pixels.
for id,v in ipairs({
  {28,14,72,23},{46,28,85,18},{38,24,122,18},{40,24,196,12},
  {36,16,207,7},{40,22,45,20},{44,20,122,16},{52,32,102,15},
  {37,19,130,13},{38,24,104,18},{44,19,57,21},{48,25,180,14},
  {36,20,115,19},{48,28,98,17}
}) do
  kinds[id]={half_width=v[1]/2, half_height=v[2]/2, depth=v[3], speed=v[4]}
end
-- Fixed neon school followed by the five assignable places in the upstream sketch.
local pools={{1,6,8,9,10,11,12,13,5},{2,6,8,9,10,11,13},{2,6,8,9,10,11,13},{3,7},{4,12}}
local function pick(t) return t[math.random(#t)] end

function Reef.new(dir)
  local self=setmetatable({dir=dir, cache={}, choices={}, random_bg=math.random(2,7)},Reef)
  for i,pool in ipairs(pools) do self.choices[i]=pick(pool) end
  return self
end

function Reef:species(c, group)
  if group==1 then return 1 end
  local value=c["reef_slot"..(group-1)]
  return value==0 and self.choices[group-1] or math.tointeger(value)
end

local function prefix(c,id)
  return id==14 and string.format("user%d",c.fish_image) or ("f"..id)
end

function Reef:background(c)
  if c.reef_bg==8 then return string.format("userbg%d",c.bg_image) end
  return string.format("bg%d",c.reef_bg==0 and self.random_bg or c.reef_bg)
end

function Reef:pose_count(c,id)
  if id~=14 then return 10 end
  -- Custom fish imported with 0.3.0/0.3.1 have three poses. They remain usable.
  if self.custom_id~=c.fish_image then
    self.custom_id=c.fish_image
    local last=self.dir.."/espresso/"..prefix(c,id).."r9.bmp"
    self.custom_poses=file.exists(last) and 10 or 3
  end
  return self.custom_poses
end

function Reef:required(c)
  local files={}
  if c.style==2 then
    files[self:background(c)]=true
    for group=1,6 do
      local id=self:species(c,group)
      if c["reef_count"..group]>0 and kinds[id] then
        local key=prefix(c,id)
        for _,side in ipairs({"l","r"}) do
          for pose=0,self:pose_count(c,id)-1 do files[key..side..pose]=true end
        end
      end
    end
  end
  return files
end

function Reef:load_bitmap(key)
  local ok,h=pcall(lv_img_load_bmp565,self.dir.."/espresso/"..key..".bmp")
  if not ok or type(h)~="number" or h<=0 then return false,"无法载入写实素材 "..key end
  self.cache[key]={handle=h}
  return true
end

-- Settings changes validate all selected assets before committing the change.
function Reef:prepare(c)
  local added={}
  for key in pairs(self:required(c)) do
    if not self.cache[key] then
      local ok,why=self:load_bitmap(key)
      if not ok then
        for _,k in ipairs(added) do lv_img_free_handle(self.cache[k].handle); self.cache[k]=nil end
        return false,why
      end
      added[#added+1]=key
    end
  end
  return true
end

function Reef:trim(c)
  local keep=c and self:required(c) or {}
  for key,source in pairs(self.cache) do
    if keep[key] then keep[key]=nil
    else lv_img_free_handle(source.handle); self.cache[key]=nil end
  end
  self.pending=next(keep) and keep or nil
end

function Reef:stock(tank,c)
  local previous={}
  for _,fish in ipairs(tank.fish) do previous[fish.id]=fish end
  local fish={}
  for group=1,6 do
    local n=c["reef_count"..group]
    local id=self:species(c,group)
    local kind=kinds[id]
    if kind then
      for member=1,n do
        local key=group..":"..member..":"..id
        local f=previous[key]
        if not f then
          local side=group%2==1 and 1 or -1
          local x=math.max(tank.left+kind.half_width,math.min(tank.right-kind.half_width,
            35+((group*71+member*23)%252)))
          local y=kind.depth+math.random(-13,13)
          f={id=key, species=kind, breed=id, group=group, x=x,y=y,
            depth=y, home_depth=y, direction=side, facing=side, vx=side*kind.speed, vy=0,
            speed=kind.speed,cruise_speed=kind.speed,phase=math.random()*6.28,
            next_course=tank.time+math.random(2,7), spark=0, next_bite=0,
            turn_step=3*side,swim_phase=math.random()*2*math.pi}
        end
        f.image=prefix(c,id)
        f.poses=self:pose_count(c,id)
        fish[#fish+1]=f
      end
    end
  end
  tank.fish=fish
end

function Reef:school(tank,now)
  -- Neon and glass fish cruise as loose schools. Bottom feeders keep lower lanes.
  for _,f in ipairs(tank.fish) do
    if f.breed==1 or f.breed==7 then
      local bearing=sin(now*0.19+f.group*1.3)
      local target_x=160+bearing*100+sin(f.phase)*32
      if math.abs(f.x-target_x)>12 then f.direction=f.x<target_x and 1 or -1 end
      f.depth=f.home_depth+sin(now*0.4+f.group)*9
    end
  end
end

function Reef:animate(tank,dt)
  for _,f in ipairs(tank.fish) do
    local speed=math.abs(f.vx)+0.35*math.abs(f.vy)
    f.swim_phase=(f.swim_phase+dt*(4.6+math.min(speed,70)*0.055))%(2*math.pi)
    -- Rotate through narrower profiles on a change of heading; keep the
    -- position and phase continuous even if a food target changes mid-turn.
    -- -3 and +3 are the two full profiles, six rendered frames apart.
    local delta=3*f.facing-f.turn_step
    f.turn_step=f.turn_step+math.max(-1,math.min(1,delta))
  end
end

local source_caps={8,8,5,3}
local source_interval={0.55,0.55,1.05,1.45}

function Reef:bubbles(tank,now,dt)
  local mode=tank.config.reef_air
  local sources=mode==3 and 4 or mode
  if not self.bubble_due then self.bubble_due={0,0,0,0};self.bubble_counts={} end
  local due,counts=self.bubble_due,self.bubble_counts
  for source=1,4 do counts[source]=0 end
  local bubbles=tank.bubbles
  for i=#bubbles,1,-1 do
    local b=bubbles[i]
    b.y=b.y-b.speed*dt
    b.x=math.max(tank.left+b.r,math.min(tank.right-b.r,b.x+(sin(now*4+b.phase)*5-tank.flow_x*13-tank.kick_x*0.25)*dt))
    if b.source>sources or b.y-b.r<=tank:surface(b.x) then table.remove(bubbles,i)
    else counts[b.source]=counts[b.source]+1 end
  end
  for source=1,sources do
    if counts[source]<source_caps[source] and now>=due[source] then
      local x,y
      if source<=2 then
        x=(source==1 and tank.right-36 or tank.left+37)+math.random(-3,3)
        y=tank.bottom-2
      elseif source==3 and #tank.fish>0 then
        local i=math.random(#tank.fish)
        -- Shrimp are bottom dwellers; select an actual fish mouth.
        for _=1,#tank.fish do
          local f=tank.fish[i]
          if f.breed~=5 then
            x=f.x+(f.turn_step/3)*(f.species.half_width-3)
            y=f.y
            break
          end
          i=i%#tank.fish+1
        end
      elseif source==4 then
        x=math.random(tank.left+8,tank.right-8)
        y=math.random(math.ceil(tank:surface(x))+9,tank.bottom-18)
      end
      due[source]=now+source_interval[source]*(0.70+math.random()*0.6)
      if x and y>tank:surface(x)+4 then
        bubbles[#bubbles+1]={source=source,x=x,y=y,r=math.random(1,source<=2 and 3 or 2),
          speed=math.random(28,41),phase=math.random()*6.28}
      end
    end
  end
end

local function sprite_key(f)
  local side=f.turn_step>=0 and "r" or "l"
  local pose
  if f.poses==3 then
    local stroke=sin(f.swim_phase)
    pose=stroke>0.38 and 1 or stroke< -0.38 and 2 or 0
  elseif math.abs(f.turn_step)<=1 then pose=9
  elseif math.abs(f.turn_step)==2 then pose=8
  else pose=floor(f.swim_phase*8/(2*math.pi)+0.5)%8 end
  return f.image..side..pose
end

-- Load the exact poses needed for this frame. Warm one additional pose on
-- frames that required no reads, until the entire selected stock is cached.
function Reef:prepare_frame(tank,first)
  if first then
    self.pending=self:required(tank.config)
    local bg=self:background(tank.config)
    local ok,why=self:load_bitmap(bg)
    if not ok then return false,why end
    self.pending[bg]=nil
  end
  if not self.pending then return true end
  local loaded=first
  if tank.angling and tank.angling.phase=="lift" then
    local key=sprite_key(tank.angling.fish)
    if self.pending[key] then
      local ok,why=self:load_bitmap(key)
      if not ok then return false,why end
      self.pending[key],loaded=nil,true
    end
  end
  for _,f in ipairs(tank.fish) do
    local key=sprite_key(f)
    if self.pending[key] then
      local ok,why=self:load_bitmap(key)
      if not ok then return false,why end
      self.pending[key]=nil
      loaded=true
    end
  end
  local key=next(self.pending)
  if not key then self.pending=nil
  elseif not loaded then
    local ok,why=self:load_bitmap(key)
    if not ok then return false,why end
    self.pending[key]=nil
  end
  return true
end

function Reef:draw(canvas,tank)
  local c,now=tank.config,tank.time
  -- The image loader keys out RGB565 zero; clear the canvas so those pixels stay black.
  lv_canvas_fill_bg(canvas,0x000000,255)
  -- Packaged backdrops omit their first 85 black rows. Imports are full height.
  local background_y=c.reef_bg==8 and 0 or 85
  lv_canvas_draw_img(canvas,0,background_y,self.cache[self:background(c)])
  -- Small moving caustic highlights over the sand and stone.
  if c.reef_light>0 then
    for i=1,11 do
      local x=floor((i*73+sin(now*.53+i)*9)%320)
      local y=floor(154+(i*31)%75+sin(now*.74+i)*2)
      local strength=floor((12+7*sin(now*.9+i))*c.reef_light)
      lv_canvas_draw_line(canvas,x,y,x+8+i%9,y-1,0xF9EDD1,strength,1)
    end
  end
  for _,b in ipairs(tank.bubbles) do
    local x,y=floor(b.x+0.5),floor(b.y+0.5)
    lv_canvas_draw_arc(canvas,x,y,b.r,0,360,0xB5DEE1,130,1)
    if b.r>1 then lv_canvas_draw_line(canvas,x-1,y-1,x,y-2,0xF4FFFF,200,1) end
  end
  for _,f in ipairs(tank.fish) do
    local x,y=f.x,f.y
    if c.fishing==1 and tank.angling then x,y=tank.angling:position(f,now) end
    lv_canvas_draw_img(canvas,floor(x-f.species.half_width+0.5),
      floor(y-f.species.half_height+0.5),self.cache[sprite_key(f)])
  end
  local rod=tank.angling
  if rod and rod.phase=="lift" then
    local f=rod.fish
    local w,h=math.floor(f.species.half_width),math.floor(f.species.half_height)
    lv_canvas_draw_img(canvas,floor(rod.air_x-w+.5),floor(rod.air_y-h+.5),self.cache[sprite_key(f)],
      {zoom=floor(rod.scale*256+.5),pivot={x=w,y=h},antialias=true})
  end
  for _,p in ipairs(tank.food) do
    local x,y,r=floor(p.x+.5),floor(p.y+.5),p.radius
    lv_canvas_draw_arc(canvas,x,y,r,0,360,0x8B4F2B,255,r)
    lv_canvas_draw_line(canvas,x-1,y-1,x+1,y-1,0xE4BF7D,255,1)
  end
end
return Reef
