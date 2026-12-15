local Timer={}
Timer.__index=Timer
Timer.DEFAULT_MINUTES=45
Timer.THEME_COUNT=7
Timer.DOUBLE_MS=1600
Timer.RING_MS=5000
Timer.WATER_MS=1600

function Timer.valid(s)
  return type(s)=="table" and type(s.minutes)=="number" and s.minutes%1==0
    and s.minutes>=1 and s.minutes<=120 and type(s.waters)=="number" and s.waters%1==0
    and s.waters>=0 and s.waters<2^52
end
function Timer.new(saved,save,random)
  local state=Timer.valid(saved) and saved or {minutes=Timer.DEFAULT_MINUTES,waters=0}
  return setmetatable({mode="garden",theme=1,state={minutes=state.minutes,waters=state.waters},
    save=save,random=random,dirty=false},Timer)
end
function Timer:flush()
  if not self.dirty then return true end
  if self.save(self.state) then self.dirty=false;return true end
  return false
end
function Timer:stage() return math.min(30,self.state.waters+1) end
function Timer:remaining(now)
  if self.mode=="running" then return math.max(0,math.ceil((self.deadline-now)/1000)) end
  if self.mode=="ringing" then return 0 end
  if self.mode=="setup" then return self.selected*60 end
  return self.state.minutes*60
end
function Timer:progress(now)
  if self.mode=="ringing" then return 1 end
  if self.mode~="running" then return 0 end
  return math.max(0,math.min(1,(now-self.started)/(self.deadline-self.started)))
end
function Timer:finish(now)
  if self.mode~="running" then return end
  self.mode,self.ring_until,self.first_back="ringing",now+self.RING_MS,nil
  self.state.waters=self.state.waters+1
  self.dirty=true
  self:flush()
end
function Timer:water(now)
  self.mode,self.water_at="water",now
end
function Timer:tick(now)
  if self.mode=="running" and now>=self.deadline then self:finish(now)
  elseif self.mode=="ringing" and now>=self.ring_until then self:water(now)
  elseif self.mode=="water" and now-self.water_at>=self.WATER_MS then self.mode="garden" end
end
function Timer:cancel()
  self.mode,self.started,self.deadline,self.first_back,self.selected="garden",nil,nil,nil,nil
end

function Timer:action(action,now)
  if self.mode=="garden" and action=="home" then
    local choice=self.random(self.THEME_COUNT - (self.has_theme and 1 or 0))
    if self.has_theme and choice>=self.theme then choice=choice+1 end
    self.theme,self.has_theme,self.mode=choice,true,"setup"
    self.selected=Timer.DEFAULT_MINUTES
  elseif self.mode=="setup" then
    if action=="home" then
      if self.state.minutes~=self.selected then
        self.state.minutes,self.dirty=self.selected,true
      end
      self.mode="running"
      self.started,self.deadline,self.first_back=now,now+self.selected*60000,nil
      self:flush()
    elseif action=="left" or action=="right" then
      self.selected=math.max(5,math.min(120,self.selected+(action=="right" and 5 or -5)))
    end
  elseif self.mode=="running" then
    if action=="home" then self:cancel()
    elseif action=="back" then
      if self.first_back and now-self.first_back<=self.DOUBLE_MS then self:finish(now)
      else self.first_back=now end
    end
  elseif self.mode=="ringing" and action=="home" then self:water(now) end
end
return Timer
