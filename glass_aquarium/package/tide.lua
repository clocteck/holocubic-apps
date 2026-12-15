local Tide = {}
Tide.__index = Tide

local abs, exp, min, max, sin = math.abs, math.exp, math.min, math.max, math.sin
local WINDOW, LIFT, RELEASE = 20, .40, 1.62
local NET_Y, TOP_Y, BOTTOM_Y = 159, 83, 177
local HORIZONTAL_SPEED, VERTICAL_SPEED = 148, 118
local starts = {76,244,108}
local depths = {154,111,173}
local styles = {
  {speed=37, pulse=5, rate=3.1, rise=6},
  {speed=45, pulse=11, rate=4.5, rise=8},
  {speed=31, pulse=7, rate=2.7, rise=11},
}

local function clamp(value, low, high)
  return min(high,max(low,value))
end

local function lineup(pets,index)
  local available={}
  for _,pet in ipairs(pets) do
    if pet.stage<2 then available[#available+1]=pet end
  end
  if #available==0 then available=pets end

  local fish={}
  for slot=1,min(3,#available) do
    local pet=available[(index+slot-2)%#available+1]
    fish[slot]={
      id=pet.id,stage=pet.stage,x=starts[slot],y=depths[slot],
      face=slot==2 and -1 or 1,style=styles[(pet.id-1)%#styles+1],
    }
  end
  return fish
end

function Tide.new(pets,now,start_index)
  return setmetatable({
    started=now,deadline=now+WINDOW,ready=true,attempts_left=2,
    net_x=160,net_y=NET_Y,net_velocity=0,net_vertical_velocity=0,flow=0,
    fish=lineup(pets,start_index or 1),
  },Tide)
end

local function move_axis(position,speed,dt,angle,maximum,lower,upper)
  local amount=clamp((abs(angle)-4)/14,0,1)^1.16
  local direction=angle<0 and -1 or 1
  local target_speed=direction*amount*maximum
  local time=amount==0 and .069 or .091
  local alpha=1-exp(-dt/time)
  speed=speed+(target_speed-speed)*alpha
  local next_position=position+speed*dt
  local bounded=clamp(next_position,lower,upper)
  if bounded~=next_position then speed=0 end
  return bounded,speed
end

local function move_net(tide,dt,lateral,roll)
  tide.net_x,tide.net_velocity=move_axis(tide.net_x,tide.net_velocity,dt,lateral,HORIZONTAL_SPEED,35,280)
  -- Display coordinates increase downwards, while a positive fore tilt raises the net.
  tide.net_y,tide.net_vertical_velocity=move_axis(tide.net_y,tide.net_vertical_velocity,dt,-roll,VERTICAL_SPEED,TOP_Y,BOTTOM_Y)
  tide.flow=tide.net_velocity/HORIZONTAL_SPEED
end

local function move_fish(tide,now,dt)
  local age=now-tide.started
  for index,fish in ipairs(tide.fish) do
    local style=fish.style
    local beat=age*style.rate+index*1.56
    local swim_speed=style.speed+sin(beat)*style.pulse
    local x=fish.x+fish.face*swim_speed*dt
    if x<32 or x>288 then
      fish.face=-fish.face
      x=clamp(x,32,288)
    end
    fish.x=x
    fish.y=depths[index]+sin(beat*.63)*style.rise
  end
end

local function target_in_net(tide)
  local nearest, distance
  for _,fish in ipairs(tide.fish) do
    local dx,dy=fish.x-tide.net_x,fish.y-tide.net_y
    local offset=(dx/24)^2+(dy/13)^2
    if offset<=1 and (not distance or offset<distance) then
      nearest,distance=fish,offset
    end
  end
  return nearest
end

function Tide:update(now,dt,lateral,roll)
  if self.result then return end
  if self.caught_at then
    if now-self.caught_at>=RELEASE then self.result="caught" end
    return
  end
  local lifting=self.scoop_at and now-self.scoop_at<LIFT
  if not lifting and (now>=self.deadline or self.attempts_left==0) then
    self.result="miss"
    return
  end
  if not lifting then move_net(self,dt,lateral,roll) end
  move_fish(self,now,dt)
  self.target=not lifting and target_in_net(self) or nil
end

function Tide:scoop(now)
  if self.result or self.caught_at or now>=self.deadline or self.attempts_left==0 or
     (self.scoop_at and now-self.scoop_at<LIFT) then return false end

  self.attempts_left=self.attempts_left-1
  self.scoop_at=now
  self.net_velocity,self.net_vertical_velocity=0,0
  self.flow=0
  local fish=self.target
  if fish then
    self.caught_at=now
    self.caught={id=fish.id,stage=fish.stage,x=fish.x,y=fish.y,face=fish.face}
  end
  self.target=nil
  return true
end

return Tide
