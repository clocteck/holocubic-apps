local Chime = {}
Chime.__index = Chime

local RATE, DURATION_MS = 16000, 5000
local BLOCK_MS, LOOKAHEAD_BLOCKS = 20, 3
local BLOCK = RATE * BLOCK_MS // 1000
local TOTAL = RATE * DURATION_MS // 1000

function Chime.new(base)
  return setmetatable({path=base.."/audio/finish.ulaw", running=false, status="idle"}, Chime)
end

local function master_volume()
  if sys and sys.getvolume then
    local ok, level = pcall(sys.getvolume)
    if ok and type(level) == "number" and level >= 0 and level <= 100 then
      return math.floor(level)
    end
  end
  return 25
end

-- G.711 μ-law 每字节一个采样。仅在音量变化时重建 256 项映射，
-- 每个短块由字符串库直接解码为应用一次主音量的 16 位小端 PCM。
local function gain_table(level)
  local lut = {}
  for byte = 0, 255 do
    local value = 255 - byte
    local magnitude = ((((value & 15) << 3) + 132) << ((value >> 4) & 7)) - 132
    local scaled = (magnitude * level + 50) // 100
    if value & 128 ~= 0 then scaled = -scaled end
    lut[string.char(byte)] = string.pack("<i2", scaled)
  end
  return lut
end

-- 原生 I²S 接口允许成功时无返回值，失败也可能返回 nil, err。
local function checked(result, reason)
  if result == false or (result == nil and reason ~= nil) then
    error(reason or "firmware call failed", 0)
  end
end

function Chime:stop(reason)
  local timer, fd, owned = self.timer, self.fd, self.running
  self.timer, self.fd, self.running, self.lut = nil, nil, false, nil
  if timer then pcall(timer.unregister, timer) end
  if owned then pcall(i2s.stop, 0) end
  if fd then pcall(fd.close, fd) end
  if reason or timer or fd or owned then self.status = reason or "stopped" end
end

local function pump(self)
  local elapsed = (millis() - self.started_at) & 0x7fffffff
  if elapsed >= DURATION_MS then self:stop("finished"); return end
  if elapsed >= self.volume_check_ms then
    self.volume_check_ms = elapsed + 200
    local level = master_volume()
    if level == 0 then self:stop("muted"); return end
    if level ~= self.level then self.level, self.lut = level, gain_table(level) end
  end

  -- 回调延迟超过已排队音频时跳过过期采样，防止积压或延长五秒铃声。
  local due = (elapsed // BLOCK_MS) * BLOCK
  if self.cursor < due then
    assert(self.fd:seek("set", due) == due, "audio seek failed")
    self.skipped_samples = self.skipped_samples + due - self.cursor
    self.cursor = due
  end
  local count = math.min(TOTAL, due + LOOKAHEAD_BLOCKS * BLOCK) - self.cursor
  if count <= 0 then return end
  local encoded = self.fd:read(count)
  assert(encoded and #encoded == count, "incomplete audio asset")
  for pos = 1, count, BLOCK do
    local pcm = encoded:sub(pos, pos + BLOCK - 1):gsub(".", self.lut)
    checked(i2s.write(0, pcm))
    self.cursor = self.cursor + #pcm // 2
  end
end

local function begin(self, level)
  self.started_at = millis()
  self.fd = assert(file.open(self.path, "r"), "missing audio asset")
  self.lut, self.level, self.volume_check_ms = gain_table(level), level, 200
  self.cursor, self.skipped_samples = 0, 0
  checked(i2s.start(0, {
    mode=i2s.MODE_MASTER | i2s.MODE_TX, rate=RATE, bits=16,
    format=i2s.FORMAT_I2S, channel=i2s.CHANNEL_ONLY_LEFT,
    buffer_count=4, buffer_len=512, data_out_pin=48,
  }))
  self.running, self.status = true, "playing"
  local timer = assert(tmr.create(), "audio timer unavailable")
  self.timer = timer
  checked(timer:alarm(BLOCK_MS, tmr.ALARM_AUTO, function()
    if self.timer ~= timer then return end
    local ok, err = pcall(pump, self)
    if not ok then self:stop(tostring(err)) end
  end))
  pump(self)
end

function Chime:start()
  if self.running then return true end
  local level = master_volume()
  if level == 0 then self.status = "muted"; return false, self.status end
  local ok, err = pcall(begin, self, level)
  if not ok then self:stop(tostring(err)) end
  return self.running, self.status
end

return Chime
