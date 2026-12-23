-- SPDX-License-Identifier: GPL-3.0-only
-- Aquarium Espresso artwork is licensed separately; see espresso/LICENSE.txt.
local Reef = {}
Reef.__index = Reef
local sin, floor = math.sin, math.floor
local kinds = {}
-- Swim box, home depth, cruise speed, tail frequency in Hz, mouth height.
for id,v in ipairs({
  {32,16,62,28,1.85},{46,30,83,20,1.4,-2},{38,24,122,18,1.2},{40,24,196,12,1.2},
  {36,16,204,7,.7},{40,22,45,20,1.35},{44,20,118,20,1.4},{52,32,102,15,1.1},
  {37,19,130,13,.95},{40,24,104,18,1.3},{44,19,57,21,1.55},{48,25,180,14,1.25},
  {36,20,115,19,1.45},{48,28,98,17,1.1}
}) do
  kinds[id]={half_width=v[1]/2,half_height=v[2]/2,depth=v[3],speed=v[4],hz=v[5],mouth_y=v[6]}
end
-- Keep saved slots 14 (custom) and 15 (empty) intact.
local cowfish=16
kinds[cowfish]={half_width=30,half_height=15,depth=135,speed=12,hz=.92,mouth=23,mouth_y=4}
for i,v in ipairs({
  {56,44,114,15,1.0,4},  -- oranda
  {68,30,145,22,1.1,3},  -- koi
  {60,48,82,12,.82,-2},  -- betta
  {48,46,110,13,.86,-7}, -- angelfish
  {52,46,132,13,.88,3},  -- discus
  {38,18,60,32,1.9},     -- zebra danio
  {42,26,95,18,1.3,-2},  -- dalmatian molly
  {60,38,143,16,1.0,3},  -- oscar
  {54,36,115,15,1.1,3}   -- blood parrot
}) do
  kinds[cowfish+i]={half_width=v[1]/2,half_height=v[2]/2,depth=v[3],speed=v[4],hz=v[5],mouth_y=v[6]}
end
local chibi_base=25
-- Pixel swim boxes match src/build_chibi.py. Each species has its own beat.
local chibi={
  {36,28,110,19,7.2},{40,32,169,13,5.1},{43,31,73,26,6.2},{34,32,130,6,3.4},
  {63,37,184,13,3.9},{54,34,146,17,5.4},{61,40,119,15,4.0},{64,34,90,28,8.0}
}
for i,v in ipairs(chibi) do
  kinds[chibi_base+i]={half_width=v[1]/2,half_height=v[2]/2,depth=v[3],speed=v[4],beat=v[5],
    mouth=i==4 and 0 or nil}
end
local swim_poses=13
local poses=swim_poses+3
local right,left={},{}
for pose=0,poses-1 do
  right[pose],left[pose]="r"..pose,"l"..pose
end
local function group_count(c) return c.style==3 and #chibi or 6 end
local function first_pose(image,group)
  return image..(group%2==1 and "r0" or "l0")
end
local function members(c,group)
  return c[(c.style==3 and "chibi" or "reef_count")..group]
end
-- Fixed neon school followed by the five assignable places in the upstream sketch.
local main_pool={2,6,8,9,10,11,13,cowfish,17,18,19,20,21,24,25}
local pools={{1,6,8,9,10,11,12,13,5,22,23},main_pool,main_pool,{3,7,20,21,23},{4,12,18,24}}
local function pick(t) return t[math.random(#t)] end

function Reef.new(dir)
  local self=setmetatable({dir=dir,cache={},packs={},choices={},tiles={},random_bg=math.random(2,7)},Reef)
  for i,pool in ipairs(pools) do self.choices[i]=pick(pool) end
  return self
end

function Reef:species(c, group)
  if c.style==3 then return chibi_base+group end
  if group==1 then return 1 end
  local value=c["reef_slot"..(group-1)]
  return value==0 and self.choices[group-1] or math.tointeger(value)
end

local function prefix(c,id)
  if c.style==3 then return "q"..(id-chibi_base) end
  return id==14 and string.format("user%d",c.fish_image) or ("f"..id)
end

function Reef:background(c)
  if c.style==3 then return string.format("qbed%d",c.chibi_plants) end
  if c.style~=2 then return nil end
  if c.reef_bg==8 then return string.format("userbg%d",c.bg_image) end
  return string.format("bg%d",c.reef_bg==0 and self.random_bg or c.reef_bg)
end

function Reef:pose_count(c,id)
  if id~=14 then return swim_poses+3 end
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
  if c.style==2 or c.style==3 then
    local bg=self:background(c)
    if bg then files[bg]=true end
    for group=1,group_count(c) do
      local id=self:species(c,group)
      if members(c,group)>0 and kinds[id] then
        local key=prefix(c,id)
        if first_only and id~=14 then
          files[first_pose(key,group)]=true
        else
          for _,side in ipairs({"l","r"}) do
            local last=self:pose_count(c,id)-1
            -- Packed species share a straight-on pose between directions.
            if id~=14 and side=="l" then last=last-1 end
            for pose=0,last do files[key..side..pose]=true end
          end
        end
      end
    end
  end
  return files
end

-- Warm-up alternates species. Keep only the compressed streams until all
-- requested snapshots are ready, so each SD file is opened once.
function Reef:read_pose(path,kind,index)
  local w,h=kind.half_width*2,kind.half_height*2
  local pack=self.packs[path]
  if not pack then
    pack=file.getcontents(path)
    if not pack or #pack<8+4*(poses+1) or pack:sub(1,8)~="AQF2"..string.char(w,h,poses,0)
       or string.unpack("<I4",pack,9+poses*4)~=#pack then return nil end
    self.packs[path]=pack
  end
  local first,last=string.unpack("<I4I4",pack,9+index*4)
  if first>=last or last>#pack then return nil end
  local pixels=zlib.inflate(pack:sub(first+1,last))
  if pixels and #pixels==w*h*2 then return pixels end
end

function Reef:load_bitmap(key)
  local folder=key:sub(1,1)=="q" and "/chibi/" or "/espresso/"
  local prefix,id,side,pose=key:match("^([fq])(%d+)([lr])(%d+)$")
  if prefix then
    local pixel=prefix=="q"
    local kind=kinds[tonumber(id)+(pixel and chibi_base or 0)]
    local path=self.dir..folder..prefix..id..".pak"
    local data=self:read_pose(path,kind,tonumber(pose))
    if not data then return false,{error="readFrame",asset=key} end
    local frame=self:make_pose(kind,data,side=="l")
    if not frame then return false,{error="prepareFrame",asset=key} end
    self.cache[key]=frame
    return true
  end
  local ok,h=pcall(lv_img_load_bmp565,self.dir..folder..key..".bmp")
  if not ok or type(h)~="number" or h<=0 then return false, {error="loadAsset",asset=key} end
  self.cache[key]={handle=h}
  return true
end

local function release_source(source)
  if type(source)=="table" then lv_img_free_handle(source.handle) end
end

-- Show a complete first frame before warming additional built-in poses.
function Reef:prepare(c)
  local added={}
  local missing={}
  for key in pairs(self:required(c,true)) do
    if not self.cache[key] then missing[#missing+1]=key end
  end
  table.sort(missing)
  for _,key in ipairs(missing) do
    local ok,why=self:load_bitmap(key)
    if not ok then
      for _,k in ipairs(added) do release_source(self.cache[k]);self.cache[k]=nil end
      self.packs={}
      return false,why
    end
    added[#added+1]=key
  end
  return true
end

function Reef:trim(c)
  self.scene=c and self:background(c)
  if not c or c.style==1 or c.style==4 then self:trim_tiles() end
  local keep=c and self:required(c) or {}
  local discard={}
  for key,source in pairs(self.cache) do
    if keep[key] then keep[key]=nil
    elseif c then
      -- Firmware 1.213 does not invalidate the LVGL decoder cache when
      -- freeing a snapshot handle. Keep drawn pose descriptors alive until exit.
      if not source.drawn then discard[key]=true end
    else release_source(source); self.cache[key]=nil end
  end
  self.pending=next(keep) and keep or nil
  if not self.pending then self.packs={} end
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

local schooling={[1]=true,[7]=true,[22]=true}
local abs,min,max,cos=math.abs,math.min,math.max,math.cos
-- Pick a clear starting lane once, before the first frame is drawn. Keep a
-- school in a staggered formation and give large solitary fish room to turn.
local function place(tank,c,fish,kind,x,y,side)
  local left,right=tank.left+kind.half_width+9,tank.right-kind.half_width-9
  if side>0 then right=right-2*kind.speed else left=left+2*kind.speed end
  local top=(c.fishing==1 and 65 or 24)+kind.half_height
  local bottom=tank.bottom-kind.half_height-4
  local bx,by,best
  for i=0,22 do
    local px=i==0 and max(left,min(right,x)) or left+(x+79*i)%(right-left)
    local py=max(top,min(bottom,y+((i*23+48)%97-48)))
    local score=abs(py-y)+.16*abs(px-x)
    for _,f in ipairs(fish) do
      local dx=kind.half_width+f.species.half_width+8-abs(f.x-px)
      local dy=kind.half_height+f.species.half_height+5-abs(f.y-py)
      if dx>0 and dy>0 then score=score+12*min(dx,dy) end
    end
    if not best or score<best then bx,by,best=px,py,score end
    if score==0 then break end
  end
  return bx,by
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
          local x,y
          local home=kind.depth+math.random(-13,13)
          if c.style==2 then
            x=56+(group*107+member*97+120)%208
            if schooling[id] then
              x=160+(member-(n+1)/2)*27
              home=kind.depth+(member%2==0 and 11 or -11)+math.random(-3,3)
            end
            x,y=place(tank,c,fish,kind,x,home,side)
          else
            x=max(tank.left+kind.half_width,min(tank.right-kind.half_width,
              35+((group*71+member*23)%252)))
            y=home
          end
          f={id=key, species=kind, breed=id, group=group, x=x,y=y,
            depth=home, home_depth=home, direction=side, facing=side, vx=side*kind.speed, vy=0,
            speed=kind.speed,cruise_speed=kind.speed,phase=math.random()*6.28,
            next_course=tank.time+math.random(2,7), spark=0, next_bite=0,
            turn_step=3*side,swim_phase=math.random()*2*math.pi}
        end
        if schooling[id] then f.offset=(member-(n+1)/2)*27 end
        f.image=prefix(c,id)
        f.poses=self:pose_count(c,id)
        fish[#fish+1]=f
      end
    end
  end
  tank.fish=fish
end

function Reef:refresh(tank,c)
  for _,f in ipairs(tank.fish) do
    if f.breed then
      f.image=prefix(c,f.breed)
      f.poses=self:pose_count(c,f.breed)
    end
  end
end

function Reef:school(tank,now)
  local fish=tank.fish
  for _,f in ipairs(fish) do
    f.avoid,f.spacing=0,0
    if schooling[f.breed] then
      -- Follow the velocity of a shared moving centre. Correct drift gently
      -- instead of reversing whenever the target passes an individual.
      local phase=now*f.cruise_speed/81+(f.group-1)*math.pi+.12*sin(f.phase)
      local centre=160+78*sin(phase)+(f.offset or 0)
      local vx=f.cruise_speed*cos(phase)+.78*(centre-f.x)
      if abs(vx)>2 then f.direction=vx>0 and 1 or -1 end
      f.speed=min(abs(vx),f.cruise_speed*1.5)
      f.depth=f.home_depth+sin(phase*1.6)*10
    else
      if now>=f.next_course then
        f.next_course=now+math.random(32,82)/10
        f.speed=f.cruise_speed*math.random(72,122)/100
        f.depth=f.home_depth+math.random(-18,18)
        if math.random()<.22 and abs(f.x-160)<75 then f.direction=-f.direction end
      end
      local margin=f.species.half_width+7+abs(f.vx)*.39
      if f.x<tank.left+margin then f.direction=1
      elseif f.x>tank.right-margin then f.direction=-1 end
    end
  end
  -- Give approaching fish a vertical lead. No positional shoves when two
  -- swimmers cross or the tank is crowded; the existing inertia filters it.
  for i=1,#fish-1 do
    local a=fish[i]
    local ax,ay,avx=a.x,a.y,a.vx
    local width,height=a.species.half_width+6,a.species.half_height+4
    for j=i+1,#fish do
      local b=fish[j]
      local dy=b.y-ay
      local room=height+b.species.half_height-abs(dy)
      if room>0 then
        local dx=b.x-ax
        local ahead=dx+(b.vx-avx)*.58
        local gap=width+b.species.half_width-min(abs(dx),abs(ahead))
        if gap>0 then
          local lift=min(gap,room,24)*(dy<0 and -2.6 or 2.6)
          a.avoid,b.avoid=a.avoid-lift,b.avoid+lift
          if a.direction==b.direction then
            local spread=min(gap,room)*(dx<0 and -.6 or .6)
            a.spacing,b.spacing=a.spacing-spread,b.spacing+spread
          end
        end
      end
    end
  end
end

function Reef:velocity(tank,f,now)
  local pace=now*(.95+.27*f.species.hz)+f.phase
  local speed=f.speed*(.93+.23*sin(pace)+.11*sin(pace*2.3))
  local vy=(f.depth+sin(pace*.53)*7-f.y)*.65+max(-40,min(40,f.avoid))
  if f.direction~=f.facing or abs(f.turn_step)<3 then
    vy=vy+(f.y>116 and -10 or 10)
  end
  local spacing=max(-speed*.6,min(speed*.6,f.spacing))
  return speed*f.direction+spacing+f.cruise_speed*tank.flow_x*.68,vy+tank.flow_y*40
end

function Reef:animate(tank,dt)
  for _,f in ipairs(tank.fish) do
    local speed=math.abs(f.vx)+0.35*math.abs(f.vy)
    local beat
    if f.species.hz then
      local effort=min(1.6,speed/f.cruise_speed)
      beat=2*math.pi*f.species.hz*(.34+.66*effort+.07*sin(f.phase))
    else
      beat=f.species.beat+min(speed,70)*.055
    end
    f.swim_phase=(f.swim_phase+dt*beat)%(2*math.pi)
    -- Small fish pivot in six frames. Let the slower species bank for up
    -- to 0.4 s, traversing the same poses even when the frame rate dips.
    local delta=3*f.facing-f.turn_step
    if delta==0 then f.turn_time=nil
    else
      local slow=f.species.hz and f.cruise_speed<=16 and not f.target
      if slow then f.turn_time=(f.turn_time or 0)+dt end
      if not slow or f.turn_time>=1/15 then
        f.turn_step=f.turn_step+(delta>0 and 1 or -1)
        f.turn_time=slow and f.turn_time%(1/15) or nil
      end
    end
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
            y=f.y+(f.species.mouth_y or 0)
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
  local side=f.turn_step>=0 and right or left
  local pose
  if f.poses==poses then
    local yaw=abs(f.turn_step)
    pose=yaw==3 and floor(f.swim_phase*swim_poses/(2*math.pi)+.5)%swim_poses or swim_poses+2-yaw
  elseif f.poses==3 then
    local stroke=sin(f.swim_phase)
    pose=stroke>0.38 and 1 or stroke< -0.38 and 2 or 0
  elseif math.abs(f.turn_step)<=1 then pose=9
  elseif math.abs(f.turn_step)==2 then pose=8
  else pose=floor(f.swim_phase*8/(2*math.pi)+0.5)%8 end
  return f.image..side[pose]
end

function Reef:sprite_source(f)
  local key=sprite_key(f)
  if self.cache[key] then f.display_key=key
  elseif not self.cache[f.display_key] then f.display_key=first_pose(f.image,f.group) end
  local source=self.cache[f.display_key]
  if source.snapshot then source.drawn=true end
  return source
end

function Reef:trim_tiles()
  for size,id in pairs(self.tiles) do
    lv_obj_del(id)
    self.tiles[size]=nil
  end
end

local rewrite={full_rewrite=true}
local mirrored={full_rewrite=true,byte_order="be"}
function Reef:make_pose(kind,pixels,left)
  local w,h=kind.half_width*2,kind.half_height*2
  if left then
    -- Row reversal also reverses each RGB565 byte pair. Let the native
    -- big-endian blitter swap the pair back instead of looping over pixels.
    local rows,stride={},w*2
    for i=1,#pixels,stride do rows[#rows+1]=pixels:sub(i,i+stride-1):reverse() end
    pixels=table.concat(rows)
  end
  local size=w*256+h
  local id=self.tiles[size]
  if not id then
    id=lv_canvas_create(lv_scr_act(),w,h,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
    if not id or id<=0 then return nil end
    lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
    self.tiles[size]=id
  end
  lv_canvas_frame_begin(id)
  lv_canvas_blit_rgb565(id,0,0,w,h,pixels,left and mirrored or rewrite)
  lv_canvas_frame_end(id)
  -- Canvas-to-canvas draws use a temporary image descriptor in firmware 1.213.
  -- LVGL caches that address across fish. Give each pose a stable descriptor.
  local handle=lv_snapshot_take(id,LV_IMG_CF_TRUE_COLOR_ALPHA)
  if not handle or handle<=0 then return nil end
  return {handle=handle,snapshot=true}
end

function Reef:warm_pose(tank)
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
  if not next(self.pending) then self.pending=nil;self.packs={};self:trim_tiles() end
  return true
end

function Reef:prepare_frame(tank,first)
  if first then
    local ok,why=self:prepare(tank.config)
    if not ok then return false,why end
    self:trim(tank.config)
  elseif self.pending then return self:warm_pose(tank) end
  return true
end

local scene_top={bg2=114,bg3=127,bg4=106,bg5=98,bg6=99,bg7=85,qbed2=181,qbed4=181,qbed6=181}
function Reef:draw(canvas,tank)
  local c,now=tank.config,tank.time
  -- The image loader keys out RGB565 zero; clear the canvas so those pixels stay black.
  lv_canvas_fill_bg(canvas,0x000000,255)
  local bg=self.scene
  if bg then
    lv_canvas_draw_img(canvas,0,scene_top[bg] or 0,self.cache[bg])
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
    if not f.belly_up then
      local x,y=f.x,f.y
      if c.fishing==1 and tank.angling then x,y=tank.angling:position(f,now) end
      local w,h=f.species.half_width,f.species.half_height
      local options
      if f.scale and f.scale<1 then
        options={zoom=floor(256*f.scale+.5),pivot={x=floor(w),y=floor(h)},antialias=true}
      end
      lv_canvas_draw_img(canvas,floor(x-w+.5),floor(y-h+.5),self:sprite_source(f),options)
    end
  end
  local rod=tank.angling
  if rod and rod.phase=="lift" then
    local f=rod.fish
    local w,h=math.floor(f.species.half_width),math.floor(f.species.half_height)
    local scale=rod.scale*(f.scale or 1)
    lv_canvas_draw_img(canvas,floor(rod.air_x-w+.5),floor(rod.air_y-h+.5),self:sprite_source(f),
      {zoom=floor(scale*256+.5),pivot={x=w,y=h},antialias=true})
  end
  for _,p in ipairs(tank.food) do
    local x,y,r=floor(p.x+.5),floor(p.y+.5),p.radius
    lv_canvas_draw_arc(canvas,x,y,r,0,360,0x8B4F2B,255,r)
    lv_canvas_draw_line(canvas,x-1,y-1,x+1,y-1,0xE4BF7D,255,1)
  end
end
return Reef
