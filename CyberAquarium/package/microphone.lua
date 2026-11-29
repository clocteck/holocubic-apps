-- SPDX-License-Identifier: GPL-3.0-only
-- I2S supplies little-endian 32-bit words. The high 16 bits contain the signal.
local Mic = {}
Mic.__index = Mic
local thresholds = {1100, 440, 160}

function Mic.new()
  return setmetatable({level=0, state="off", rms=0, tail="", armed=false}, Mic)
end

function Mic:stop()
  if self.running then pcall(i2s.stop, 0) end
  self.running, self.state, self.tail, self.rms = false, "off", "", 0
end

function Mic:set(level)
  if level == self.level then return end
  self:stop()
  self.level, self.retry_at = level, 0
end

function Mic:window(rms, now, tank)
  self.rms = rms
  if now < self.warm_until then
    self.floor = self.floor * 0.8 + rms * 0.2
    return
  end
  local high = math.max(thresholds[self.level], self.floor*3.2 + 45)
  if rms < high * 0.55 then
    self.armed = true
    self.floor = self.floor * 0.97 + rms * 0.03
  elseif self.armed and rms >= high then
    self.armed = false
    tank:feed(now, "sound")
  end
end

function Mic:poll(now, tank)
  if self.level == 0 then return end
  if not self.running then
    if now < self.retry_at then return end
    self.retry_at = now + 5
    if not (i2s and i2s.start and i2s.read and i2s.stop) then self.state = "unavailable"; return end
    local ok = pcall(i2s.start, 0, {
      mode=i2s.MODE_MASTER | i2s.MODE_RX, rate=8000, bits=32,
      channel=i2s.CHANNEL_ONLY_LEFT, format=i2s.FORMAT_I2S, buffer_count=4, buffer_len=128
    })
    if not ok then self.state = "busy"; return end
    self.running, self.state, self.floor, self.warm_until = true, "listening", 0, now + 0.45
    self.armed = false
  end
  -- Nonblocking DMA read. Use 16 ms windows so a clap survives averaging.
  local ok, chunk = pcall(i2s.read, 0, 2048, 0)
  if not ok then
    self:stop()
    self.state, self.retry_at = "unavailable", now + 5
    return
  end
  if not chunk or #chunk == 0 then return end
  local data = self.tail .. chunk
  local pos = 1
  while pos + 511 <= #data do
    -- The device Lua uses 32-bit integers; a loud window can exceed their sum range.
    local total, power = 0, 0.0
    for i = pos + 2, pos + 510, 4 do
      local lo, hi = data:byte(i, i + 1)
      local sample = lo + (hi < 128 and hi or hi - 256) * 256
      total, power = total + sample, power + sample*sample
    end
    local mean = total / 128
    self:window(math.sqrt(math.max(0, power / 128 - mean*mean)), now, tank)
    pos = pos + 512
  end
  self.tail = data:sub(pos)
end

return Mic
