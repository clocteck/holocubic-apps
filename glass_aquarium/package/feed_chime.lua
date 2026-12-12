local FeedChime = {}
FeedChime.__index = FeedChime

local PORT, RATE = 0, 16000
local BLOCK_BYTES, LOOKAHEAD, DRAIN_TAIL = 640, .071, .035
local NOTES = {left={784,659}, right={880,1175}}
local floor, min, max, sin, pi = math.floor, math.min, math.max, math.sin, math.pi

function FeedChime.new(audio)
  local available = audio and audio.start and audio.write and audio.stop
    and audio.MODE_MASTER and audio.MODE_TX and audio.CHANNEL_ONLY_LEFT and audio.FORMAT_I2S
  return setmetatable({audio=available and audio or nil, cache={}},FeedChime)
end

local function volume()
  if sys and sys.getvolume then
    local ok, value = pcall(sys.getvolume)
    if ok and type(value)=="number" and value>=0 and value<=100 then return floor(value) end
  end
  return 25
end

local function strike(t, frequency, duration)
  if t<0 or t>=duration then return 0 end
  local phase = 2*pi*frequency*t
  local decay = 1-t/duration
  local envelope = min(1,t/.004)*decay*decay
  return envelope*(sin(phase)+.15*decay*sin(2*phase))
end

local function render(notes, level)
  local blocks, samples = {}, {}
  for i=0,floor(RATE*.184)-1 do
    local t = i/RATE
    local value = strike(t,notes[1],.092)+.82*strike(t-.064,notes[2],.120)
    samples[#samples+1] = string.pack("<i2",floor(value*90*level+.5))
    if #samples==BLOCK_BYTES//2 then
      blocks[#blocks+1],samples=table.concat(samples),{}
    end
  end
  blocks[#blocks+1] = table.concat(samples)
  return table.concat(blocks)
end

function FeedChime:close()
  if self.running then
    self.running = false
    pcall(self.audio.stop,PORT)
  end
  self.pcm = nil
end

function FeedChime:poll(now)
  if not self.running then return false end
  if now>=self.deadline then
    self:close()
    return false
  end
  if self.cursor>#self.pcm and now>=self.queued_until+DRAIN_TAIL then
    self:close()
    return false
  end
  -- Keep the queue below the configured DMA capacity. The Lua API exposes no
  -- write timeout, so the assets are short and each call hands over only 20 ms.
  local until_next = max(self.queued_until,now)
  for _=1,4 do
    if self.cursor>#self.pcm or until_next>=now+LOOKAHEAD then break end
    local block = self.pcm:sub(self.cursor,self.cursor+BLOCK_BYTES-1)
    local ok, result, reason = pcall(self.audio.write,PORT,block)
    if not ok or result==false or (result==nil and reason~=nil) then
      self:close()
      return false
    end
    self.cursor = self.cursor+#block
    until_next = until_next+#block/(RATE*2)
    self.queued_until = until_next
  end
  return true
end

function FeedChime:play(side,now)
  if side==-1 then side="left" elseif side==1 then side="right" end
  local audio, notes = self.audio,NOTES[side]
  if self.running or not audio or not notes then return false end
  local level = volume()
  if level==0 then return false end
  if self.level~=level then
    self.level,self.cache=level,{}
  end
  local pcm = self.cache[side]
  if not pcm then
    pcm = render(notes,level)
    self.cache[side]=pcm
  end
  local ok, result, reason = pcall(audio.start,PORT,{
    mode=audio.MODE_MASTER | audio.MODE_TX, rate=RATE, bits=16,
    channel=audio.CHANNEL_ONLY_LEFT, format=audio.FORMAT_I2S,
    buffer_count=4, buffer_len=512, data_out_pin=48,
  })
  if not ok or result==false or (result==nil and reason~=nil) then return false end
  self.running,self.pcm,self.cursor=true,pcm,1
  self.queued_until,self.deadline=now,now+.65
  return self:poll(now)
end

return FeedChime
