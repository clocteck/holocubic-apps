local Dino = {}
Dino.__index = Dino

local FULL = {full_rewrite = true}
local WATER = {5, 6, 7, 7, 8}

local function exact(fd, n)
  local parts = {}
  while n > 0 do
    local chunk = fd:read(math.min(8192, n))
    assert(chunk and #chunk > 0, "Short gardener sprite record")
    parts[#parts + 1] = chunk
    n = n - #chunk
  end
  return #parts == 1 and parts[1] or table.concat(parts)
end

local function read_art(fd)
  local header = exact(fd, 127)
  assert(header:sub(1, 4) == "DNO2" and header:byte(7) == 8, "Invalid gardener sprite sheet")
  local w, h = header:byte(5, 6)
  assert(w > 0 and w <= 100 and h > 0 and h <= 72, "Invalid gardener size")
  local art = {w=w, h=h, anchors=header:sub(8), frames={}}
  for index = 1, 8 do art.frames[index] = exact(fd, w*h*2) end
  return art
end

local function read_friend(fd)
  local header=exact(fd,6)
  assert(header:sub(1,4)=="FLW1", "Invalid garden companion sheet")
  local w,h=header:byte(5,6)
  assert(w==30 and h==34, "Invalid garden companion size")
  return {w=w,h=h,exact(fd,w*h*2),exact(fd,w*h*2)}
end

local function check(value, reason)
  if value == false or (value == nil and reason) then error(tostring(reason or "Gardener display failed"), 0) end
end

function Dino.new(root, base)
  local fd = assert(file.open(base:gsub("/+$", "") .. "/assets/gardener.dat", "r"), "Missing gardener sprite sheet")
  local ok, art = pcall(read_art, fd)
  fd:close()
  if not ok then error(art, 0) end
  local friend_fd=assert(file.open(base:gsub("/+$","").."/assets/garden_friend.dat","r"),"Missing garden companion")
  local loaded,friend=pcall(read_friend,friend_fd)
  friend_fd:close()
  if not loaded then error(friend,0) end
  local id = assert(lv_canvas_create(root, art.w, art.h, LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED))
  assert(id ~= 0, "Cannot allocate gardener canvas")
  lv_obj_add_flag(id, LV_OBJ_FLAG_HIDDEN)
  return setmetatable({id=id, root=root, art=art, friend=friend, visible=false, offset=0}, Dino)
end

-- 园丁原画的脚底锚点为 (33,61)。两张局部变体从已在内存的原姿势生成，
-- 只包含精灵和表情出现的区域，离开苗圃后释放。载入与互动均无需额外访问 SD。
local PATCH_X,PATCH_Y,PATCH_W,PATCH_H=10,0,54,63
local function variant(self,style)
  self.variants=self.variants or {}
  if self.variants[style] then return self.variants[style] end
  local mirrored=style=="left"
  local source=self.art.frames[mirrored and 4 or 2]
  local width=self.art.w
  local blank=string.rep("\0",2*PATCH_W)
  local rows={}
  for y=PATCH_Y,PATCH_Y+PATCH_H-1 do
    local sy=mirrored and y or math.floor(61+(y-61)/.89+.5)
    local sx=mirrored and (66-PATCH_X-PATCH_W+1) or PATCH_X
    if sy<0 or sy>=self.art.h then rows[#rows+1]=blank
    else
      local pos=2*(sy*width+sx)+1
      local row=source:sub(pos,pos+2*PATCH_W-1)
      -- 先逆序整行，再恢复每个 RGB565 像素内部的字节顺序。
      if mirrored then row=row:reverse():gsub("(.)(.)","%2%1") end
      rows[#rows+1]=row
    end
  end
  local data=table.concat(rows);self.variants[style]=data
  return data
end

-- 小爱心是几行固定的 UI 像素，粉色填充、暖色轮廓和一个亮点。
local inks={['.']=0,o=0xA288,p=0xFBCE,l=0xFF33}
local function heart(rows)
  local bytes={}
  for _,row in ipairs(rows) do
    for i=1,#row do bytes[#bytes+1]=string.pack("<I2",inks[row:sub(i,i)]) end
  end
  return {w=#rows[1],h=#rows,data=table.concat(bytes)}
end
local SMALL=heart({".o.o.","opopo",".opo.","..o.."})
local LARGE=heart({".oo..oo.","olpooppo","oppppppo",".oppppo.","..oppo..","...oo..."})
local HEARTS={{SMALL,44,12},{LARGE,44,6},{SMALL,47,2}}

local function draw_pose(self,index,style,effect)
  if style then
    check(lv_canvas_blit_rgb565(self.id,PATCH_X,PATCH_Y,PATCH_W,PATCH_H,variant(self,style)))
  else
    check(lv_canvas_blit_rgb565(self.id,0,0,self.art.w,self.art.h,self.art.frames[index],FULL))
  end
  if effect then
    local step=HEARTS[effect];local mark=step[1]
    check(lv_canvas_blit_rgb565(self.id,step[2],step[3],mark.w,mark.h,mark.data))
  end
end

function Dino:pose(index,style,effect)
  if self.current==index and self.style==style and self.effect==effect then return end
  check(lv_canvas_frame_begin(self.id))
  local ok,reason=pcall(draw_pose,self,index,style,effect)
  local ended,result,end_reason=pcall(lv_canvas_frame_end,self.id)
  if not ended then error(result,0) end
  check(result,end_reason)
  if not ok then error(reason,0) end
  self.current,self.style,self.effect=index,style,effect
end

function Dino:place(offset,water,lift)
  local x=(water and self.water_x or self.base_x)+offset
  local y=(water and self.water_y or self.base_y)+(lift or 0)
  if self.x==x and self.y==y then return end
  lv_obj_set_pos(self.id,x,y)
  self.x,self.y=x,y
end

-- 花朵与恐龙共享脚底基准，独立的极小画布使两者可相向跑动而无需重画背景。
function Dino:place_friend(index,offset,lift,opacity)
  local f=self.friend
  if not index then
    if f.visible then lv_obj_add_flag(f.id,LV_OBJ_FLAG_HIDDEN);f.visible=false end
    return
  end
  if not f.id then
    if f.error then return end
    local ok,id,why=pcall(lv_canvas_create,self.root,f.w,f.h,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
    if not ok or not id or id==0 then f.error=tostring(why or id or "companion canvas");return end
    f.id=id
    lv_obj_add_flag(f.id,LV_OBJ_FLAG_HIDDEN)
  end
  if f.pose~=index then
    check(lv_canvas_frame_begin(f.id))
    local ok,result,why=pcall(lv_canvas_blit_rgb565,f.id,0,0,f.w,f.h,f[index],FULL)
    check(lv_canvas_frame_end(f.id))
    if not ok then error(result,0) end
    check(result,why)
    f.pose=index
  end
  local x=self.base_x+33+offset-math.floor(f.w/2)
  local y=self.base_y+61-f.h+(lift or 0)
  if f.x~=x or f.y~=y then lv_obj_set_pos(f.id,x,y);f.x,f.y=x,y end
  opacity=opacity or 255
  if lv_obj_set_style_img_opa and f.opacity~=opacity then
    lv_obj_set_style_img_opa(f.id,opacity,0)
    f.opacity=opacity
  end
  if not f.visible then lv_obj_clear_flag(f.id,LV_OBJ_FLAG_HIDDEN);f.visible=true end
end

local function release_friend(self)
  local f=self.friend
  if f and f.id then
    lv_obj_del(f.id)
    f.id,f.pose,f.visible,f.x,f.y,f.opacity=nil,nil,false,nil,nil,nil
  end
  if f then f.error=nil end
end

function Dino:show(stage)
  if not self.id then return end
  stage = math.max(1, math.min(30, math.floor(stage or 1)))
  if self.stage ~= stage then
    self.stage = stage
    self.base_x, self.base_y, self.water_x, self.water_y = self.art.anchors:byte(stage*4-3, stage*4)
    self.offset = 0
    self:place(0)
  end
  if not self.visible then
    self:pose(stage == 1 and 3 or 1)
    self.visible_at = nil
    lv_obj_clear_flag(self.id, LV_OBJ_FLAG_HIDDEN)
    self.visible = true
  end
end

local function idle_pose(ms, stage)
  local phase = ms % 12800
  if (phase >= 1300 and phase < 1500) or (phase >= 7900 and phase < 8100) then return 2 end
  if stage == 1 and (phase < 6500 or phase >= 11200) then return 3 end
  if stage <= 12 and phase >= 3800 and phase < 5300 then return 3 end
  if phase >= 9500 and phase < 11200 then return 4 end
  return 1
end

-- 每个节点给出结束毫秒、原姿、水平偏移、垂直偏移和表情。脚底随点头轻压，
-- 左右转向先屈身再跳到对侧；整个动作结束后才回到原来的园丁待机节奏。
local PAT={
  {120,2,0,1,"pat"},{250,2,0,1,"pat",1},{430,2,0,0,"pat",2},
  {610,4,0,-3,nil,2},{780,2,0,0,nil,3},{940,1,0,0}
}
local HOP={
  {100,1,0,1},{190,4,2,-2},{335,4,6,-7},{460,4,8,-3},
  {565,4,8,1},{705,4,7,-1},{810,4,6,0}
}
-- 先转向再用原画中收起和伸出的爪子交替挥手；准备出发时捧起种子小跳。
local WAVE={
  {110,2,0,1,"pat"},{225,4,-2,-1,"left"},{355,4,0,-3},{465,1,0,-1},
  {605,4,0,-3},{710,1,0,-1},{845,4,0,-2},{990,2,0,0}
}
local PREP={
  {110,3,0,1},{205,3,-1,2},{320,4,2,-5},{445,4,4,-2},{605,3,3,0},{740,3,1,0}
}
-- 左侧的小花闻声跳近；右侧的小花被逗得闭眼连跳。数值为落脚横距及纵向抬升。
local CALL={
  {100,1,-67,0,100},{190,1,-57,-3,195},{335,1,-47,-7},{460,1,-39,-1},
  {565,1,-33,-4},{705,2,-30,0},{900,2,-30,-2},{1160,1,-37,0},{1370,1,-49,-3,115}
}
local PLAY={
  {100,1,38,0,110},{190,1,35,-2,200},{335,2,32,-5},{460,2,31,0},
  {565,2,34,-6},{705,2,37,-1},{900,1,34,-3},{1160,2,38,0},{1370,1,46,-3,115}
}
local actions={pet=PAT,look_left=HOP,look_right=HOP,wave=WAVE,prepare=PREP}

function Dino:react(event,now)
  if not self.visible or not self.id then return false end
  if not actions[event] then return false end
  if self.reaction==event and self.reaction_at==now then return false end
  if self.reaction=="prepare" and event~="prepare" then return false end
  if event=="prepare" then release_friend(self) else self:place_friend(nil) end
  self.reaction,self.reaction_at=event,now
  self.look_until,self.next_move=nil,nil
  return true
end

local function animate(self,now)
  local event=self.reaction
  if not event then return false end
  local age=now-self.reaction_at
  local frames=actions[event]
  if event=="prepare" then age=age%740 end
  local side=event=="look_left" and -1 or 1
  local friend_frames=event=="look_left" and CALL or (event=="look_right" and PLAY)
  local friend_shown=false
  if friend_frames then
    for _,f in ipairs(friend_frames) do
      if age<f[1] then self:place_friend(f[2],f[3],f[4],f[5]);friend_shown=true;break end
    end
    if not friend_shown then self:place_friend(nil) end
  end
  for _,f in ipairs(frames) do
    if age<f[1] then
      local style=f[5]
      if side<0 and f[2]==4 then style="left" end
      self:place(side*f[3],false,f[4]);self:pose(f[2],style,f[6])
      return true
    end
  end
  if friend_shown then
    self:place(0)
    self:pose(4,side<0 and "left" or nil)
    return true
  end
  self.reaction,self.reaction_at=nil,nil
  self.next_move=nil
  return false
end

function Dino:tick(now_ms, lateral, mode, water_step)
  if not self.visible or not self.id then return end
  if mode == "water" then
    self:place_friend(nil)
    self.reaction,self.reaction_at,self.look_until=nil,nil,nil
    self.offset = 0
    self:place(0, true)
    self:pose(WATER[math.max(1, math.min(5, math.floor(water_step or 1)))])
  elseif mode == "garden" then
    self.visible_at = self.visible_at or now_ms
    if animate(self,now_ms) then return end
    local tilt = type(lateral) == "number" and lateral or 0
    if math.abs(tilt)>13 then
      self.look_side=tilt<0 and -1 or 1;self.look_until=now_ms+320
    elseif self.stage>=15 and math.abs(tilt)>=6 then
      self.look_side=self.look_side or 1;self.look_until=now_ms+320
    end
    local looking=self.look_until and self.look_until>now_ms
    self:pose(looking and 4 or idle_pose(now_ms-self.visible_at,self.stage),
      looking and self.look_side==-1 and "left" or nil)
    -- Quantized tilt keeps tiny sensor fluctuations from invalidating the overlay.
    if not self.next_move or now_ms >= self.next_move then
      local target = tilt < -10 and -6 or (tilt > 10 and 4 or 0)
      self:place(target)
      self.offset, self.next_move = target, now_ms + 180
    end
  end
end

function Dino:hide()
  if self.visible and self.id then
    lv_obj_add_flag(self.id, LV_OBJ_FLAG_HIDDEN)
    self.visible = false
    release_friend(self)
    self.next_move,self.look_until,self.look_side=nil,nil,nil
    self.reaction,self.reaction_at,self.variants=nil,nil,nil
  end
end

function Dino:close()
  release_friend(self)
  self.friend=nil
  if self.id then lv_obj_del(self.id) end
  self.id,self.art,self.visible,self.variants=nil,nil,false,nil
  self.reaction,self.reaction_at=nil,nil
end

return Dino
