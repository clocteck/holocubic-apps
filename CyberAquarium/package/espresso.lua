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
-- Pixel swim boxes match src/build_chibi.py. Each species has its own beat.
local chibi={
  {36,28,110,19,7.2},{40,32,169,13,5.1},{43,31,73,26,6.2},{34,32,130,6,3.4},
  {63,37,184,13,3.9},{54,34,146,17,5.4},{61,40,119,15,4.0},{64,34,90,28,8.0}
}
for i,v in ipairs(chibi) do
  kinds[15+i]={half_width=v[1]/2,half_height=v[2]/2,depth=v[3],speed=v[4],beat=v[5],
    mouth=i==4 and 0 or nil}
end
local swim_poses=13
local function group_count(c) return c.style==3 and #chibi or 6 end
local function first_pose(image,group)
  return image..(group%2==1 and "r0" or "l0")
end
local function members(c,group)
  return c[(c.style==3 and "chibi" or "reef_count")..group]
end
-- Fixed neon school followed by the five assignable places in the upstream sketch.
local pools={{1,6,8,9,10,11,12,13,5},{2,6,8,9,10,11,13},{2,6,8,9,10,11,13},{3,7},{4,12}}
local function pick(t) return t[math.random(#t)] end

function Reef.new(dir)
  local self=setmetatable({dir=dir,cache={},choices={},tiles={},draw_epoch=0,random_bg=math.random(2,7)},Reef)
  for i,pool in ipairs(pools) do self.choices[i]=pick(pool) end
  return self
end

function Reef:species(c, group)
  if c.style==3 then return 15+group end
  if group==1 then return 1 end
  local value=c["reef_slot"..(group-1)]
  return value==0 and self.choices[group-1] or math.tointeger(value)
end

local function prefix(c,id)
  if c.style==3 then return "q"..(id-15) end
  return id==14 and string.format("user%d",c.fish_image) or ("f"..id)
end

function Reef:background(c)
  if c.style==3 then return string.format("qbed%d",c.chibi_plants) end
  if c.style~=2 then return nil end
  if c.reef_bg==8 then return string.format("userbg%d",c.bg_image) end
  return string.format("bg%d",c.reef_bg==0 and self.random_bg or c.reef_bg)
end

function Reef:pose_count(c,id)
  if c.style==3 then return swim_poses+3 end
  if id~=14 then return 10 end
  -- Custom fish imported with 0.3.0/0.3.1 have three poses. They remain usable.
  if self.custom_id~=c.fish_image then
    self.custom_id=c.fish_image
    local last=self.dir.."/espresso/"..prefix(c,id).."r9.bmp"
    self.custom_poses=file.exists(last) and 10 or 3
  end
  return self.custom_poses
end

function Reef:required(c,first_only)
  local files={}
  if c.style~=1 then
    local bg=self:background(c)
    if bg then files[bg]=true end
    for group=1,group_count(c) do
      local id=self:species(c,group)
      if members(c,group)>0 and kinds[id] then
        local key=prefix(c,id)
        if c.style==3 and first_only then
          files[first_pose(key,group)]=true
        else
          for _,side in ipairs({"l","r"}) do
            local last=self:pose_count(c,id)-1
            -- The symmetric straight-on chibi pose is shared by both directions.
            if c.style==3 and side=="l" then last=last-1 end
            for pose=0,last do files[key..side..pose]=true end
          end
        end
      end
    end
  end
  return files
end

function Reef:close_pack()
  if self.pack then self.pack:close();self.pack=nil end
  self.pack_path=nil
end

-- Each species has one seekable file. Keep at most one descriptor open and
-- retain only requested poses, so the first screen does not read whole packs.
function Reef:read_pose(path,kind,poses,count,index)
  local w,h=kind.half_width*2,kind.half_height*2
  local bytes=w*h*2
  if self.pack_path~=path then
    self:close_pack()
    local fd=file.open(path,"r")
    if not fd then return nil end
    if fd:read(8)~="AQF1"..string.char(w,h,poses,count) or fd:seek("end",0)~=8+bytes*count then
      fd:close();return nil
    end
    self.pack,self.pack_path=fd,path
  end
  local offset=8+index*bytes
  if self.pack:seek("set",offset)==offset then
    local data=self.pack:read(bytes)
    if data and #data==bytes then return data end
  end
  self:close_pack()
  return nil
end

function Reef:load_bitmap(key)
  local folder=key:sub(1,1)=="q" and "/chibi/" or "/espresso/"
  local prefix,id,side,pose=key:match("^([fq])(%d+)([lr])(%d+)$")
  if prefix then
    local pixel=prefix=="q"
    local poses=pixel and swim_poses+3 or 10
    local count=poses*2-(pixel and 1 or 0)
    local kind=kinds[tonumber(id)+(pixel and 15 or 0)]
    local index=tonumber(pose)+(side=="l" and poses or 0)
    local path=self.dir..folder..prefix..id..".pak"
    local data=self:read_pose(path,kind,poses,count,index)
    if not data then return false,"无法读取鱼的动作帧 "..key end
    self.cache[key]=data
    return true
  end
  local ok,h=pcall(lv_img_load_bmp565,self.dir..folder..key..".bmp")
  if not ok or type(h)~="number" or h<=0 then return false, "无法载入鱼缸素材 "..key end
  self.cache[key]={handle=h}
  return true
end

local function release_source(source)
  if type(source)=="table" then lv_img_free_handle(source.handle) end
end

-- The Q tank needs just the planted strip and one visible pose of each stocked kind.
function Reef:prepare(c)
  local added={}
  local missing={}
  for key in pairs(self:required(c,true)) do
    if not self.cache[key] then missing[#missing+1]=key end
  end
  table.sort(missing) -- consecutive poses share a single open species pack
  for _,key in ipairs(missing) do
    local ok,why=self:load_bitmap(key)
    if not ok then
      for _,k in ipairs(added) do release_source(self.cache[k]);self.cache[k]=nil end
      self:close_pack()
      return false,why
    end
    added[#added+1]=key
  end
  return true
end

function Reef:trim(c)
  self:close_pack()
  if not c or c.style==1 then self:trim_tiles() end
  local keep=c and self:required(c) or {}
  local discard={}
  for key,source in pairs(self.cache) do
    if keep[key] then keep[key]=nil
    elseif c then discard[key]=true
    else release_source(source); self.cache[key]=nil end
  end
  self.pending=next(keep) and keep or nil
  self.discard=next(discard) and discard or nil
end

-- Each native handle release is synchronous too. Retain the handles until
-- the render loop can release them, or reuse them on a quick switch back.
function Reef:release_unused()
  local key=next(self.discard)
  release_source(self.cache[key])
  self.cache[key],self.discard[key]=nil,nil
  if not next(self.discard) then self.discard=nil end
end

function Reef:stock(tank,c)
  local previous={}
  for _,fish in ipairs(tank.fish) do previous[fish.id]=fish end
  local fish={}
  for group=1,group_count(c) do
    local n=members(c,group)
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
    f.swim_phase=(f.swim_phase+dt*((f.species.beat or 4.6)+math.min(speed,70)*0.055))%(2*math.pi)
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
            x=f.x+(f.turn_step/3)*(f.species.mouth or f.species.half_width-3)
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
  if f.poses==swim_poses+3 then
    local yaw=math.abs(f.turn_step)
    if yaw==0 then return f.image.."r"..(swim_poses+2) end
    pose=yaw==3 and floor(f.swim_phase*swim_poses/(2*math.pi)+.5)%swim_poses or swim_poses+2-yaw
  elseif f.poses==3 then
    local stroke=sin(f.swim_phase)
    pose=stroke>0.38 and 1 or stroke< -0.38 and 2 or 0
  elseif math.abs(f.turn_step)<=1 then pose=9
  elseif math.abs(f.turn_step)==2 then pose=8
  else pose=floor(f.swim_phase*8/(2*math.pi)+0.5)%8 end
  return f.image..side..pose
end

function Reef:sprite_source(f)
  local key=sprite_key(f)
  if self.cache[key] then
    f.display_key=key
    return self.cache[key]
  end
  return self.cache[f.display_key] or self.cache[first_pose(f.image,f.group)]
end

function Reef:trim_tiles(epoch)
  for fish,tile in pairs(self.tiles) do
    if tile.epoch~=epoch then
      lv_obj_del(tile.canvas_id)
      self.tiles[fish],fish.frame=nil,nil
    end
  end
end

local rewrite={full_rewrite=true}
function Reef:stage_fish(f)
  local source=self:sprite_source(f)
  if type(source)=="table" then -- imported fish use the original BMP handle
    f.frame=source
    return true
  end
  if not source then return nil end
  local tile=self.tiles[f]
  local w,h=f.species.half_width*2,f.species.half_height*2
  if not tile then
    local id=lv_canvas_create(lv_scr_act(),w,h,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
    if not id or id<=0 then return nil end
    lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
    tile={canvas_id=id}
    self.tiles[f]=tile
  end
  tile.epoch=self.draw_epoch
  if tile.pixels~=source then
    lv_canvas_frame_begin(tile.canvas_id)
    lv_canvas_blit_rgb565(tile.canvas_id,0,0,w,h,source,rewrite)
    lv_canvas_frame_end(tile.canvas_id)
    tile.pixels=source
  end
  f.frame=tile
  return true
end

-- Commit the small keyed canvases before opening the main canvas frame.
-- Fish of the same species can show different poses, including the lifted catch.
function Reef:stage_fish_frames(tank)
  self.draw_epoch=self.draw_epoch+1
  for _,f in ipairs(tank.fish) do
    if not self:stage_fish(f) then return false,"无法准备鱼的画面" end
  end
  local rod=tank.angling
  if rod and rod.phase=="lift" then
    if not self:stage_fish(rod.fish) then return false,"无法准备钓获画面" end
  end
  self:trim_tiles(self.draw_epoch)
  return true
end

function Reef:warm_chibi(tank)
  local key
  local rod=tank.angling
  if rod and rod.phase=="lift" then key=sprite_key(rod.fish) end
  if not self.pending[key] then
    local n=#tank.fish
    for i=1,n do
      local j=((self.warm_cursor or 0)+i-1)%n+1
      key=sprite_key(tank.fish[j])
      if self.pending[key] then self.warm_cursor=j;break end
    end
  end
  if not self.pending[key] then key=next(self.pending) end
  local ok,why=self:load_bitmap(key)
  if not ok then return false,why end
  self.pending[key]=nil
  if not next(self.pending) then self.pending=nil;self:close_pack() end
  return true
end

-- Load the exact poses needed for this frame. Warm one additional pose on
-- frames that required no reads, until the entire selected stock is cached.
function Reef:prepare_frame(tank,first)
  if tank.config.style==3 then
    if first then
      local ok,why=self:prepare(tank.config)
      if not ok then return false,why end
      self:trim(tank.config)
    elseif self.pending then return self:warm_chibi(tank) end
    return true
  end
  if first then
    self.pending=self:required(tank.config)
    local bg=self:background(tank.config)
    if bg then
      local ok,why=self:load_bitmap(bg)
      if not ok then return false,why end
      self.pending[bg]=nil
    end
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
  if not key then self.pending=nil;self:close_pack()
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
  local bg=self:background(c)
  if bg then
    local y=c.style==3 and 120 or (c.reef_bg==8 and 0 or 85)
    lv_canvas_draw_img(canvas,0,y,self.cache[bg])
  end
  -- Small moving caustic highlights over the sand and stone.
  if c.style==2 and c.reef_light>0 then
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
      floor(y-f.species.half_height+0.5),f.frame)
  end
  local rod=tank.angling
  if rod and rod.phase=="lift" then
    local f=rod.fish
    local w,h=math.floor(f.species.half_width),math.floor(f.species.half_height)
    lv_canvas_draw_img(canvas,floor(rod.air_x-w+.5),floor(rod.air_y-h+.5),f.frame,
      {zoom=floor(rod.scale*256+.5),pivot={x=w,y=h},antialias=true})
  end
  for _,p in ipairs(tank.food) do
    local x,y,r=floor(p.x+.5),floor(p.y+.5),p.radius
    lv_canvas_draw_arc(canvas,x,y,r,0,360,0x8B4F2B,255,r)
    lv_canvas_draw_line(canvas,x-1,y-1,x+1,y-1,0xE4BF7D,255,1)
  end
end
return Reef
