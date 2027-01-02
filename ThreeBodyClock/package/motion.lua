-- Firmware events give calibrated pitch / roll. Read raw rates separately:
-- in this firmware the rate fields of the event itself are placeholders.
local Motion={}
Motion.__index=Motion
local abs,sqrt=math.abs,math.sqrt
local function clamp(x,limit) return math.max(-limit,math.min(limit,x)) end
local function angle(x) return (x+180)%360-180 end
local function dead(x,limit)
  if abs(x)<=limit then return 0 end
  return x+(x>0 and -limit or limit)
end
function Motion.new()
  return setmetatable({x=0,y=0,spin=0,heading=0,samples=0,events=0,age=10,
    bias=0,biasCount=0,roll=0,pitch=0,refRoll=0,refPitch=0},Motion)
end
function Motion:center()
  self.refRoll,self.refPitch=self.roll,self.pitch
  self.heading=0
end
function Motion:tilt(roll,pitch)
  if type(roll)~='number' or type(pitch)~='number' or
     not (abs(roll)<=360 and abs(pitch)<=360) then return end
  self.roll,self.pitch=roll,pitch
  if self.events==0 then self.refRoll,self.refPitch=roll,pitch end
  self.events=self.events+1
end
function Motion:raw(ax,ay,az,gx,gy,gz,ms,seq)
  if not ax or seq==self.seq or not ms then return end
  local dt=self.ms and ((ms-self.ms)&0x7fffffff)*.001 or 0
  self.seq,self.ms=seq,ms
  self.age=0
  self.samples=self.samples+1
  local norm=sqrt(ax*1.0*ax+ay*1.0*ay+az*1.0*az)
  if norm>3200 and norm<5000 then
    -- Vertical expressed in sensor coordinates, independent of PCB mounting.
    local w=self.vx and .24 or 1
    self.vx=(self.vx or 0)*(1-w)+ax/norm*w
    self.vy=(self.vy or 0)*(1-w)+ay/norm*w
    self.vz=(self.vz or 0)*(1-w)+az/norm*w
  end
  if not self.vx or dt<=0 or dt>.22 then return end
  local rate=(gx*self.vx+gy*self.vy+gz*self.vz)/64
  local speed=sqrt(gx*1.0*gx+gy*1.0*gy+gz*1.0*gz)/64
  if speed<3 and (self.biasCount<10 or abs(rate-self.bias)<.65) then
    self.biasCount=self.biasCount+1
    self.bias=self.bias+(rate-self.bias)/math.min(70,self.biasCount)
  end
  local omega=rate-self.bias
  if abs(omega)>1.05 then
    self.heading=angle(self.heading+omega*dt)
  end
end
function Motion:update(dt,gain)
  self.age=self.age+dt
  if imu and imu.raw then self:raw(imu.raw()) end
  local pitch=dead(angle(self.pitch-self.refPitch),.55)
  local roll=dead(angle(self.roll-self.refRoll),.55)
  local a=1-math.exp(-dt/.085)
  local x=clamp(-pitch*.027*gain,1.16)
  if gain>0 then x=x-self.heading*math.pi/180 end
  local delta=(x-self.x+math.pi)%(2*math.pi)-math.pi
  self.x=(self.x+a*delta+math.pi)%(2*math.pi)-math.pi
  self.y=self.y+a*(clamp(roll*.023*gain,.98)-self.y)
  self.spin=self.spin+a*(clamp(-pitch*.005*gain,.22)-self.spin)
end
return Motion
