local Motion = {}
Motion.__index = Motion

local POSES = {-16,-12,-8,-5,-2.6,0,2.6,5,8,12,16}
local PERIOD, CACHE_BYTES = 125, 144*1024
local SLICE_BYTES, MAX_BLITS, BUDGET_MS = 4096, 4, 9
local function clamp(value, low, high) return math.max(low,math.min(value,high)) end
local function closest(angle)
  for i=1,#POSES-1 do
    if angle < (POSES[i]+POSES[i+1])*.5 then return i end
  end
  return #POSES
end

local function read_exact(fd, count)
  local parts = {}
  while count>0 do
    local s=fd:read(math.min(count,8192))
    assert(s and #s>0,'short wind asset')
    parts[#parts+1]=s; count=count-#s
  end
  if #parts==1 then return parts[1] end
  return table.concat(parts)
end

local function open_bank(self)
  local name=string.format('%s/assets/wind/%02d.wnd',self.base,self.stage)
  local fd=assert(file.open(name,'r'),'missing wind asset '..name)
  self.fd=fd
  local header=read_exact(fd,6)
  local count,poses=header:byte(5,6)
  assert(header:sub(1,4)=='WND2' and count>0 and count<=64 and poses==#POSES,'invalid wind header')
  local entries=read_exact(fd,count*9)
  local offset=6+count*9
  self.parts={}
  for i=1,count do
    local x,y,w,h,driver=string.unpack('<I2I2I2I2B',entries,(i-1)*9+1)
    assert(w>0 and h>0 and x+w<=320 and y+h<=240 and w*h*4<=CACHE_BYTES,'invalid wind bounds')
    self.parts[i]={x=x,y=y,w=w,h=h,bytes=w*h*2,offset=offset,phase=(driver+1)*.93,last=0}
    offset=offset+w*h*2*poses
  end
end

function Motion.new(base,clock)
  return setmetatable({base=base,clock=clock or millis,cache={},cache_bytes=0,
    draws=0,reads=0,physics_frames=0,sd_reads=0,budget_yields=0,angle=0,speed=0,wind_time=0},Motion)
end

function Motion:hide()
  if not self.canvas and not self.stage and not self.fd then return end
  if self.fd then pcall(self.fd.close,self.fd) end
  self.fd,self.parts,self.canvas,self.stage,self.last_ms=nil,nil,nil,nil,nil
  self.cache,self.cache_bytes,self.angle,self.speed,self.wind_time={},0,0,0,0
  self.job,self.disk_cursor,self.draw_cursor,self.paint_first,self.accum=nil,1,1,false,0
end
Motion.close=Motion.hide

local function disable(self,err)
  local canvas,stage=self.canvas,self.stage
  self:hide()
  self.canvas,self.stage,self.last_error=canvas,stage,tostring(err)
  return false
end

function Motion:show(canvas,stage)
  if self.canvas==canvas and self.stage==stage then return self.fd~=nil end
  self:hide()
  self.canvas,self.stage,self.last_error=canvas,stage,nil
  self.disk_cursor,self.draw_cursor,self.accum=1,1,0
  if not canvas or stage<19 or stage>30 then return false end
  local ok,err=pcall(open_bank,self)
  if not ok then return disable(self,err) end
  return true
end

local function offset(part,pose)
  return part.offset+(pose-1)*part.bytes
end

local function reserve(self,bytes)
  while self.cache_bytes+bytes>CACHE_BYTES do
    local key,old
    for pos,item in pairs(self.cache) do
      if not item.ready and (not old or item.used<old.used) then key,old=pos,item end
    end
    assert(old,'wind cache full')
    self.cache_bytes=self.cache_bytes-#old.data
    self.cache[key]=nil
  end
end

local function release_ready(part)
  if part.ready then part.ready.ready=nil;part.ready=nil end
end

local function plan(self,lateral,elapsed)
  -- 原始 pitch 向右为负。弹簧受力随倾角改变，回正时保留角速度。
  local target=clamp(-lateral*.70,-14.8,14.8)
  self.wind_time=(self.wind_time+elapsed/1000)%(40*math.pi)
  elapsed=math.min(elapsed/1000,.25)
  local steps=math.max(1,math.ceil(elapsed/.025))
  local dt=elapsed/steps
  for _=1,steps do
    self.speed=self.speed+(36*(target-self.angle)-4.9*self.speed)*dt
    self.angle=self.angle+self.speed*dt
  end
  local t=self.wind_time
  for _,part in ipairs(self.parts) do
    local breeze=2.1*math.sin(t*2+part.phase)+.65*math.sin(t*3.15+part.phase*.8)
    part.wanted=closest(self.angle+breeze)
    if part.wanted==part.last then release_ready(part) end
  end
  self.physics_frames=self.physics_frames+1
end

local function expired(self,started)
  return self.clock and ((self.clock()-started)&0x7fffffff)>=BUDGET_MS
end

local function begin_read(self)
  local parts=self.parts
  for _=1,#parts do
    local p=parts[self.disk_cursor]
    self.disk_cursor=self.disk_cursor%#parts+1
    if p.wanted~=p.last and not p.ready then
      local pos=offset(p,p.wanted)
      if not self.cache[pos] then
        -- 多块合并瞬间也要容得下原块和合并结果；常用微风姿态照常留在 LRU。
        reserve(self,2*p.bytes)
        assert(self.fd:seek('set',pos)==pos,'wind asset seek failed')
        self.job={part=p,pose=p.wanted,pos=pos,chunks={},bytes=0}
        return true
      end
    end
  end
  return false
end

local function read_slice(self,started)
  if not self.job then
    if not begin_read(self) then return false end
    if expired(self,started) then return true end
  end
  local job=self.job
  local count=math.min(SLICE_BYTES,job.part.bytes-job.bytes)
  local chunk=self.fd:read(count)
  assert(chunk and #chunk>0 and #chunk<=count,'short wind asset')
  self.sd_reads=self.sd_reads+1
  job.chunks[#job.chunks+1]=chunk;job.bytes=job.bytes+#chunk
  if job.bytes==job.part.bytes then
    local data=#job.chunks==1 and chunk or table.concat(job.chunks)
    local entry={data=data,pose=job.pose,used=self.serial}
    self.cache[job.pos]=entry;self.cache_bytes=self.cache_bytes+job.bytes
    -- 若读取期间又产生新姿态，旧姿态仍可先显示一次，避免冷图块持续挨饿。
    if job.part.wanted~=job.part.last then entry.ready=true;job.part.ready=entry end
    self.job=nil;self.reads=self.reads+1
  end
  return true
end

local function paint(self,started)
  local painted=0
  local parts=self.parts
  for _=1,#parts do
    local p=parts[self.draw_cursor]
    self.draw_cursor=self.draw_cursor%#parts+1
    if p.wanted~=p.last then
      local entry=self.cache[offset(p,p.wanted)] or p.ready
      if entry then
        local result,err=lv_canvas_blit_rgb565(self.canvas,p.x,p.y,p.w,p.h,entry.data)
        if result==false or (result==nil and err~=nil) then error(err or 'wind blit failed') end
        p.last,entry.used=entry.pose,self.serial
        release_ready(p)
        painted=painted+1;self.draws=self.draws+1
        if painted>=MAX_BLITS or expired(self,started) then break end
      end
    end
  end
  return painted>0
end

local function step(self,now,lateral)
  local started=self.clock and self.clock() or 0
  local elapsed=self.last_ms and ((now-self.last_ms)&0x7fffffff) or PERIOD
  self.last_ms=now
  self.accum=self.accum+elapsed
  local physics=self.accum>=PERIOD
  if physics then
    -- 保留不足一步的余量，50ms 主循环能稳定地产生每秒 8 个物理目标。
    local span=self.accum-self.accum%PERIOD
    self.accum=self.accum-span
    plan(self,lateral,span)
  end
  self.serial=(self.serial or 0)+1
  -- 读盘和绘制各自轮转。一次原生调用耗尽预算就把另一类工作留给下一轮。
  -- 每次主循环最多一个 4 KiB 读取、一次 seek 和四次已缓存的局部 blit。
  local first=self.paint_first and paint or read_slice
  local second=self.paint_first and read_slice or paint
  local worked=first(self,started)
  if expired(self,started) then
    self.paint_first=not self.paint_first;self.budget_yields=self.budget_yields+1
  else
    worked=second(self,started) or worked
    self.paint_first=not self.paint_first
  end
  return physics or worked
end

function Motion:tick(now,lateral)
  if not self.fd then return false end
  local ok,worked=pcall(step,self,now,tonumber(lateral) or 0)
  if not ok then return disable(self,worked) end
  return worked
end

return Motion
