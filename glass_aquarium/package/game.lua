local Game = {}
Game.__index = Game
Game.EVOLUTION_REVEAL = 3.55

local WRITE_RETRY = 1.5
local FIRST_REVEAL, HATCH_DURATION = 1.8, 2.7

local function clone(value)
  if type(value)~="table" then return value end
  local copy={}
  for k,v in pairs(value) do copy[k]=clone(v) end
  return copy
end

function Game:scene_at(scene,now)
  self.scene,self.since=scene,now
  self.hatch_at=nil
  if scene=="watch" and self.state.pending then
    self.hatch_at=now+(self.state.pending.kind=="pair" and .75 or .55)
  end
end

function Game.new(env,now)
  local self=setmetatable({env=env,entries={},fed_points={},retry_at=now},Game)
  local state=env.store:load()
  self.state=state and env.rules.migrate(state) or env.rules.new(env.rng)
  if self.state~=state and not env.store:save(self.state) then self.save_error=true end
  if self.state.notice then
    self:scene_at("reward",now)
  elseif self.state.pending and self.state.pending.kind=="first" then
    self:scene_at("egg",now)
  else
    self:scene_at("watch",now)
  end
  return self
end

function Game:commit(candidate)
  if not self.env.store:save(candidate) then
    self.save_error=true
    return false
  end
  self.state,self.save_error=candidate,false
  return true
end

function Game:theme()
  return self.state.theme
end

local function complete_hatch(self,now)
  if now<self.retry_at then return end
  if not self.hatching_state then
    local candidate=clone(self.state)
    local clutch=self.env.rules.hatch(candidate,self.env.rng)
    self.hatching_state={candidate=candidate,clutch=clutch}
  end
  local outcome=self.hatching_state
  local previous_grass=self.state.grass
  if not self:commit(outcome.candidate) then
    self.retry_at=now+WRITE_RETRY
    return
  end
  self.hatching_state=nil
  self.entries={}
  local ids=outcome.clutch.ids
  for i,id in ipairs(ids) do
    local x,y,face=self.env.tank.hatch_anchor(#ids,i)
    self.entries[i]={id=id,x=x+face*32,y=y-11,face=face,at=now,large=false}
  end
  if self.state.grass>previous_grass then
    self.plant_entry={round=self.state.grass,at=now}
  end
  self:scene_at("watch",now)
end

function Game:feed_remaining(now)
  if not now then return self.env.rules.feed_remaining(self.state,self.env.day()) end
  if now>=(self.feed_display_at or 0) then
    self.feed_display_day,self.feed_display_at=self.env.day(),now+1
  end
  return self.env.rules.feed_remaining(self.state,self.feed_display_day)
end

local function sync_feed_day(self,now,day)
  local daily=self.state.daily
  if not daily or (daily.day and not daily.offline) then return end
  self.recovered_day=self.recovered_day or day
  if not self.recovered_day or now<(self.day_retry_at or 0) then return end
  local candidate=clone(self.state)
  if not self.env.rules.reconcile_feed_day(candidate,self.recovered_day) then
    self.recovered_day=nil
    return
  end
  if self:commit(candidate) then
    self.recovered_day,self.day_retry_at=nil,nil
  else
    self.day_retry_at=now+WRITE_RETRY
  end
end

function Game:feed(now,x,side)
  if self.scene~="watch" or self.state.pending or self.feeding or
     #self.state.pets==0 then return false end
  local day=self.env.day()
  self.feed_display_day,self.feed_display_at=day,now+1
  local candidate=clone(self.state)
  if not self.env.rules.reserve_feed(candidate,day,self.env.rng) then
    sync_feed_day(self,now,day)
    self.feed_full_at=now
    return false
  end
  if not self:commit(candidate) then return false end
  self.feeding,self.feed_request,self.feed_full_at=now,{x=x or 160,side=side},nil
  return true
end

function Game:finish_feed(fed_ids,now)
  if not self.feeding then return end
  self.feeding,self.feed_request=nil,nil
  local ate={}
  for _,id in ipairs(fed_ids) do ate[id]=true end
  for _,pet in ipairs(self.state.pets) do
    if ate[pet.id] then self.fed_points[pet.id]={at=now,value=1} end
  end
  if self.state.pending then self.hatch_at=now+.55 end
end

function Game:knock(now)
  if self.scene=="tide" and not self.tide.caught_at then
    self.tide=nil
    self:scene_at("watch",now)
    return true
  end
  if self.scene=="reward" then return self:act("back",now) end
  return false
end

local function commit_training(self,now)
  local tide=self.tide
  if not tide.caught or tide.training or now<(self.practice_retry_at or 0) then return end
  local candidate=clone(self.state)
  local training=assert(self.env.rules.practice(candidate,tide.caught.id))
  if not training.maxed and not self:commit(candidate) then
    self.practice_retry_at=now+WRITE_RETRY
    return
  end
  self.practice_retry_at=nil
  tide.training=training
end

function Game:update_tide(now,dt,lateral,roll)
  if self.scene~="tide" then return end
  local tide=self.tide
  tide:update(now,dt,lateral,roll)
  commit_training(self,now)
  if tide.result=="miss" or (tide.result=="caught" and tide.training) then
    self:scene_at("tide_result",now)
  end
end

function Game:tick(now)
  if self.entries[1] and now-self.entries[1].at>1.2 then self.entries={} end
  local daily=self.state.daily
  if self.scene=="watch" and daily and (not daily.day or daily.offline) and
     now>=(self.next_day_check or 0) then
    self.next_day_check=now+1
    sync_feed_day(self,now,self.env.day())
  end
  if self.scene=="egg" and now-self.since>=FIRST_REVEAL then
    self:scene_at("hatching",now)
  elseif self.scene=="watch" and self.hatch_at and now>=self.hatch_at and not self.feeding then
    self:scene_at("hatching",now)
  elseif self.scene=="hatching" and now-self.since>=HATCH_DURATION then
    complete_hatch(self,now)
  end
end

function Game:act(action,now)
  local scene=self.scene
  if scene=="watch" and action=="confirm" and not self.feeding and
     (not self.state.pending or self.state.pending.kind=="earned") then
    local pets=self.state.pets
    local index=self.next_tide_index or 1
    self.next_tide_index=index%#pets+1
    self.tide=self.env.tide.new(pets,now,index)
    self:scene_at("tide",now)
  elseif scene=="tide" and action=="confirm" then
    self.tide:scoop(now)
    commit_training(self,now)
  elseif scene=="tide_result" and action=="confirm" then
    self.tide=nil
    self:scene_at(self.state.notice and "reward" or "watch",now)
  elseif scene=="reward" and (action=="confirm" or action=="back") then
    if action=="confirm" and now-self.since<Game.EVOLUTION_REVEAL then
      self.since=now-Game.EVOLUTION_REVEAL-.01
      return
    end
    local notice=self.state.notice
    local candidate=clone(self.state)
    candidate.notice=nil
    if self:commit(candidate) then
      self.entry={id=notice.id,x=160,y=94,at=now,large=true}
      self:scene_at("watch",now)
    end
  end
end

return Game
