local Breath = {}
Breath.__index = Breath

local PORT, RATE = 0, 8000
local WINDOW, WINDOW_BYTES, READ_BYTES, READS_PER_POLL = 128, 512, 2048, 4
local WARM_UP, QUIET_TO_ARM, QUIET_TO_FINISH = 18, 7, 5
local MIN_PUFF, MAX_PUFF, COOLDOWN = 6, 53, 1.35

local function clear_puff(self)
  self.duration, self.noise, self.voiced, self.gap = 0, 0, 0, 0
end

function Breath.new(audio, options)
  local available = audio and audio.start and audio.read and audio.stop
    and audio.MODE_MASTER and audio.MODE_RX and audio.CHANNEL_ONLY_LEFT and audio.FORMAT_I2S
  local self = setmetatable({
    audio=available and audio or nil, state=available and "idle" or "unavailable",
    minimum=options and options.min_rms or 96, detected=0, rms=0, threshold=0, floor=0,
    peak_rms=0, max_puff_windows=0, last_result="none",
    next_start=0, next_trigger=0, samples={}, tail="",
  }, Breath)
  clear_puff(self)
  return self
end

local function start(self, now)
  local audio = self.audio
  self.next_start = now + 5
  -- At 8 kHz this DMA queue holds 384 ms, including a slow rendering frame.
  local ok, result, reason = pcall(audio.start, PORT, {
    mode=audio.MODE_MASTER | audio.MODE_RX, rate=RATE, bits=32,
    channel=audio.CHANNEL_ONLY_LEFT, format=audio.FORMAT_I2S,
    buffer_count=8, buffer_len=384,
  })
  if not ok or result==false or (result==nil and reason~=nil) then
    self.state = "busy"
    return false
  end
  self.running, self.state, self.warm_left = true, "warming", WARM_UP
  self.armed, self.quiet, self.floor, self.dc, self.low, self.tail = false, 0, 0, 0, 0, ""
  self.last_read = nil
  clear_puff(self)
  return true
end

local function release(self)
  if self.running then
    self.running = false
    pcall(self.audio.stop, PORT)
  end
  self.tail, self.samples = "", {}
end

-- A puff is locally turbulent. Voice and motor hum tend to repeat a waveform.
-- Sparse correlation checks run only for sufficiently loud, broadband windows.
local function periodic(samples)
  for lag=14,78,2 do
    local dot, first, second = 0.0, 0.0, 0.0
    for i=lag+1,WINDOW,3 do
      local a, b = samples[i], samples[i-lag]
      dot,first,second=dot+a*b,first+a*a,second+b*b
    end
    if dot>0 and dot*dot > .69*first*second then return true end
  end
  return false
end

local function features(self, bytes, offset)
  local energy, lows, edges, previous = 0.0, 0.0, 0.0, nil
  local dc, low = self.dc, self.low
  for i=1,WINDOW do
    -- I2S supplies little-endian 32-bit words with the signal in the high half.
    local lo, hi = bytes:byte(offset + 2, offset + 3)
    local raw = lo + (hi<128 and hi or hi-256)*256
    local signal = raw-dc
    dc,low=dc+signal*.045,low+(signal-low)*.29
    energy,lows=energy+signal*signal,lows+low*low
    if previous then
      local edge = signal-previous
      edges = edges+edge*edge
    end
    self.samples[i],previous=signal,signal
    offset=offset+4
  end
  self.dc,self.low=dc,low
  return math.sqrt(energy/WINDOW), lows, edges, energy
end

local function observe(self, bytes, offset, now)
  local rms, lows, edges, energy = features(self,bytes,offset)
  self.rms,self.peak_rms = rms,math.max(rms,self.peak_rms)
  if self.warm_left>0 then
    self.warm_left = self.warm_left-1
    self.floor = self.floor*.87+rms*.13
    return false
  end
  self.state = "listening"
  -- Gentle breaths can be quiet, but still need to rise above the room noise.
  local high = math.max(self.minimum,self.floor*2.4+28)
  self.threshold = high
  if rms<high*.56 then
    self.quiet = self.quiet+1
    self.floor = self.floor*.96+rms*.04
    if self.duration>0 then
      self.gap = self.gap+1
      if self.gap>=QUIET_TO_FINISH then
        local detected = self.noise>=MIN_PUFF and self.voiced<=math.max(2,self.noise//4)
        self.last_result=detected and "detected" or (self.noise<MIN_PUFF and "too_short" or "voiced")
        clear_puff(self)
        if detected then
          self.next_trigger,self.detected = now+COOLDOWN,self.detected+1
          return true
        end
      end
    end
    if self.quiet>=QUIET_TO_ARM and now>=self.next_trigger then self.armed=true end
    return false
  end

  self.quiet=0
  if self.duration==0 and (not self.armed or rms<high) then return false end
  self.armed=false
  self.duration = self.duration+self.gap+1
  self.gap = 0
  if rms>=high then
    -- Blowing directly across the microphone has more bass than airborne noise.
    if lows>=energy*.17 and edges>=energy*.006 and edges<=energy*1.76
        and not periodic(self.samples) then
      self.noise = self.noise+1
      self.max_puff_windows = math.max(self.max_puff_windows,self.noise)
    else
      self.voiced = self.voiced+1
    end
  end
  if self.duration>MAX_PUFF or self.voiced>5 or (self.voiced>3 and self.noise==0) then
    self.last_result = self.duration>MAX_PUFF and "too_long" or "voiced"
    clear_puff(self)
  end
  return false
end

function Breath:poll(now)
  if not self.audio or self.closed then return false end
  if not self.running and (now<self.next_start or not start(self,now)) then return false end
  local detected = false
  for _=1,READS_PER_POLL do
    local ok, chunk = pcall(self.audio.read, PORT, READ_BYTES, 0)
    if not ok then
      release(self)
      self.state,self.next_start="unavailable",now+5
      return detected
    end
    if type(chunk)~="string" or #chunk==0 then break end
    if self.last_read and now-self.last_read>.65 then
      self.armed,self.quiet,self.tail = false,0,""
      clear_puff(self)
    end
    self.last_read=now
    local bytes = self.tail .. chunk:sub(1,READ_BYTES)
    local offset = 1
    while offset+WINDOW_BYTES-1<=#bytes do
      if observe(self,bytes,offset,now) then detected=true end
      offset=offset+WINDOW_BYTES
    end
    self.tail=bytes:sub(offset)
    if #chunk<READ_BYTES then break end
  end
  return detected
end

function Breath:status()
  return {
    state=self.state, rms=self.rms, threshold=self.threshold, detected=self.detected,
    armed=self.armed or false, puff_windows=self.noise, peak_rms=self.peak_rms,
    max_puff_windows=self.max_puff_windows, last_result=self.last_result,
  }
end

function Breath:close()
  self.closed,self.state=true,"closed"
  release(self)
end

return Breath
