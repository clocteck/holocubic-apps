local Gesture = {}
Gesture.__index = Gesture

local CENTER_MS = 65
local MAX_GAP_MS = 240
local LOST_INPUT_MS = 900

function Gesture.new()
  return setmetatable({armed=false, actions={}, times={}, count=0, first=1}, Gesture)
end

function Gesture:reset(mode, since)
  self.mode, self.since, self.armed = mode, since, false
  self.last, self.neutral, self.candidate = nil, nil, nil
  for i = 1, 4 do self.actions[i], self.times[i] = nil, nil end
  self.first, self.count = 1, 0
end

-- 只接收独立的 IMU 采样。向后为负 roll，向右为负 pitch。
-- 以主轴相对另一轴的幅度区分自然斜握与接近 45 度的模糊动作。
local function direction(roll, pitch, mode)
  local fore, side = math.abs(roll), math.abs(pitch)
  if roll <= -14 and fore >= 1.25 * side then
    if mode == "garden" then return "wave" end
    if mode == "running" then return "back" end
  end
  if mode == "garden" and roll >= 17 and fore >= 1.35 * side then return "pet" end
  if side >= 16 and side >= 1.55 * fore then
    if mode == "setup" then return pitch < 0 and "right" or "left" end
    if mode == "garden" then return pitch < 0 and "look_right" or "look_left" end
  end
end

function Gesture:sample(roll, pitch, at, mode)
  if mode == true then mode = "setup" end
  if self.mode ~= mode then self:reset(mode) end
  if (self.since and at < self.since) or (self.last and at <= self.last) then return end
  if self.last and at-self.last > MAX_GAP_MS then
    -- 断流时间不能算作持续倾斜。已经触发的方向仍须回正才能再次使用。
    self.candidate = nil
    if at-self.last > LOST_INPUT_MS then self.armed,self.neutral=false,nil end
  end
  self.last = at
  if self.neutral and at-self.neutral >= CENTER_MS then self.armed = true end
  if math.abs(roll) <= 10 and math.abs(pitch) <= 10 then
    self.neutral = self.neutral or at
    self.candidate = nil
    return
  end

  self.neutral = nil
  local dir = direction(roll, pitch, mode)
  if not dir then self.candidate = nil; return end
  if not self.armed then return end

  if self.candidate ~= dir then self.candidate, self.began = dir, at end
  local dwell
  if dir == "back" or dir == "wave" then dwell = roll <= -22 and 0 or 55
  elseif dir == "pet" then dwell = roll >= 26 and 55 or 140
  else dwell = math.abs(pitch) >= 22 and 55 or 140 end
  if at-self.began < dwell then return end
  self.armed = false
  return dir
end
-- 最多暂存四个已确认的动作；昂贵的画面、音频和存储操作由主循环处理。
function Gesture:record(roll, pitch, at, mode)
  local action = self:sample(roll, pitch, at, mode)
  if action and self.count < 4 then
    local index = (self.first + self.count - 1) % 4 + 1
    self.actions[index], self.times[index] = action, at
    self.count = self.count + 1
  end
end

function Gesture:pop()
  if self.count == 0 then return end
  local index = self.first
  local action, at = self.actions[index], self.times[index]
  self.actions[index], self.times[index] = nil, nil
  self.first, self.count = index % 4 + 1, self.count - 1
  return action, at
end
return Gesture
