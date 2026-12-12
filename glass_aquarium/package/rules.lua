local Rules = {
  MAX_PETS=10, MAX_STAGE=2, GRASS_UNLOCK_ROUNDS=7, FEEDS_PER_DAY=10, THEME="neon",
}
local MAX_PETS, MAX_STAGE = Rules.MAX_PETS, Rules.MAX_STAGE
local LEGACY_FOOD_MAX = 6
local STARTER_COUNT = 5
-- Validation runs before migration, so all previously written skins stay loadable.
local stored_themes = {shallow=true,crystal=true,neon=true}
local practice_goals = {[0]=3,[1]=5,[2]=0}

local function draw_id(state,rng)
  local unavailable, available = {}, {}
  for _,pet in ipairs(state.pets) do unavailable[pet.id]=true end
  for _,id in ipairs(state.pending and state.pending.ids or {}) do unavailable[id]=true end
  for _,id in ipairs(state.egg_queue or {}) do unavailable[id]=true end
  for id=1,MAX_PETS do
    if not unavailable[id] then available[#available+1]=id end
  end
  return available[math.floor(rng()*#available)+1]
end

function Rules.new(rng)
  local state={
    version=2,pets={},decor={},theme=Rules.THEME,grass=0,egg_queue={},
    pending={kind="first",ids={}},
  }
  for i=1,STARTER_COUNT do state.pending.ids[i]=draw_id(state,rng) end
  return state
end

function Rules.migrate(state)
  if state.version==2 then
    if state.theme==Rules.THEME then return state end
    local updated={}
    for field,value in pairs(state) do updated[field]=value end
    updated.theme=Rules.THEME
    return updated
  end
  local updated = {
    version=2,pets={},decor=state.decor,theme=Rules.THEME,
    grass=math.min(Rules.GRASS_UNLOCK_ROUNDS,state.rounds),
    tide_visitors=state.tide_visitors,egg_queue={},
  }
  for _,pet in ipairs(state.pets) do
    updated.pets[#updated.pets+1]={id=pet.id,stage=pet.stage,food=0,practice=0}
  end
  if state.pending then
    updated.pending={kind=state.pending.starter and "first" or "earned",ids={state.pending.id}}
  end
  return updated
end

function Rules.hatch(state,rng)
  local clutch = state.pending
  if not clutch then return end
  state.pending=nil
  for _,id in ipairs(clutch.ids) do
    state.pets[#state.pets+1]={id=id,stage=0,food=0,practice=0}
  end
  if clutch.kind=="first" and #clutch.ids==1 then
    state.pending={kind="pair",ids={draw_id(state,rng)}}
    state.pending.ids[2]=draw_id(state,rng)
  elseif clutch.kind=="earned" then
    state.grass=math.min(Rules.GRASS_UNLOCK_ROUNDS,state.grass+1)
    local next_egg=table.remove(state.egg_queue or {},1)
    if next_egg then state.pending={kind="earned",ids={next_egg}} end
  end
  return clutch
end

function Rules.feed_remaining(state,day)
  local daily=state.daily
  if not daily then return Rules.FEEDS_PER_DAY end
  if day and daily.day and day>daily.day then
    return Rules.FEEDS_PER_DAY-(daily.offline or 0)
  end
  return Rules.FEEDS_PER_DAY-daily.used
end

function Rules.reconcile_feed_day(state,day)
  local daily=state.daily
  if not daily or not day or (daily.day and day<daily.day) or
     (daily.day==day and not daily.offline) then return false end
  if daily.day and day>daily.day then
    daily.used=daily.offline or 0
    if daily.egg~="offline" then daily.egg=nil end
  end
  -- Treat a meal and its offline reward as a single transaction on clock recovery.
  if daily.egg=="offline" then daily.egg=day end
  daily.day,daily.offline=day,nil
  return true
end

local function reserve_egg(state,rng)
  local id=draw_id(state,rng)
  if not id then return end
  if not state.pending then
    state.pending={kind="earned",ids={id}}
  else
    state.egg_queue=state.egg_queue or {}
    table.insert(state.egg_queue,id)
  end
  return true
end

function Rules.reserve_feed(state,day,rng)
  if Rules.feed_remaining(state,day)<=0 then return false end
  state.daily=state.daily or {used=0}
  Rules.reconcile_feed_day(state,day)
  local daily=state.daily
  local dated=day and day==daily.day
  daily.used=daily.used+1
  if not dated then daily.offline=(daily.offline or 0)+1 end
  if daily.used==Rules.FEEDS_PER_DAY and not daily.egg and reserve_egg(state,rng) then
    daily.egg=dated and day or "offline"
  end
  return true
end

function Rules.practice(state,id)
  for _,pet in ipairs(state.pets) do
    if pet.id==id then
      local goal=practice_goals[pet.stage]
      if goal==0 then return {id=id,stage=pet.stage,points=0,goal=0,maxed=true} end
      local points=pet.practice+1
      local evolved=points==goal
      if evolved then
        pet.stage,pet.practice=pet.stage+1,0
        state.notice={kind="evolve",id=id,stage=pet.stage}
      else
        pet.practice=points
      end
      return {id=id,stage=pet.stage,points=points,goal=goal,evolved=evolved,maxed=false}
    end
  end
end

local function integer(n,low,high)
  return type(n)=="number" and n%1==0 and n>=low and n<=high
end

local function valid_legacy(s,ids,decor_seen)
  if not integer(s.rounds,0,2147483647) or
     (s.theme~=nil and s.theme~="night" and not stored_themes[s.theme]) then return false end
  if s.pending then
    local p=s.pending
    if type(p)~="table" or not integer(p.id,1,MAX_PETS) or ids[p.id] or #s.pets>=MAX_PETS or
       type(p.starter)~="boolean" or p.starter~=(#s.pets==0) then return false end
  elseif #s.pets==0 then return false end
  if s.daily then
    local f=s.daily
    if type(f)~="table" or type(f.day)~="string" or type(f.fed)~="table" or type(f.rolled)~="boolean" then return false end
  end
  if s.active then
    local a=s.active
    if type(a)~="table" or not integer(a.duration,900,5400) or a.duration%300~=0 or
       not integer(a.remaining,0,a.duration) or s.notice then return false end
    if (a.ends_at==nil)~=(a.checkpoint_at==nil) then return false end
    if a.ends_at and (not integer(a.checkpoint_at,1,2^53) or
       not integer(a.ends_at,a.checkpoint_at,2^53)) then return false end
  end
  local n=s.notice
  if not n then return true end
  if type(n)~="table" then return false end
  if n.kind=="decor" then return decor_seen[n.id]==true end
  if n.kind=="adopt" then return ids[n.id]==0 and n.stage==0 end
  if n.kind=="evolve" then return integer(n.stage,1,MAX_STAGE) and ids[n.id]==n.stage end
  return n.kind=="focus"
end

local function valid_clutch(s,ids)
  local pending=s.pending
  if pending==nil then return #s.pets>0 and (s.egg_queue==nil or #s.egg_queue==0) end
  if type(pending)~="table" or type(pending.ids)~="table" then return false end
  local count=#pending.ids
  if pending.kind=="first" then
    if #s.pets~=0 or (count~=1 and count~=STARTER_COUNT) then return false end
  elseif pending.kind=="pair" then
    if #s.pets~=1 or count~=2 then return false end
  elseif pending.kind=="earned" then
    if #s.pets==0 or count~=1 then return false end
  else
    return false
  end
  for _,id in ipairs(pending.ids) do
    if not integer(id,1,MAX_PETS) or ids[id] then return false end
    ids[id]=true
  end
  if s.egg_queue~=nil then
    if #s.pets+count+#s.egg_queue>MAX_PETS or (#s.egg_queue>0 and pending.kind~="earned") then return false end
    for _,id in ipairs(s.egg_queue) do
      if not integer(id,1,MAX_PETS) or ids[id] then return false end
      ids[id]=true
    end
  end
  return #s.pets+count<=MAX_PETS
end

local function valid_aquarium(s,ids)
  if not stored_themes[s.theme] or not integer(s.grass,0,Rules.GRASS_UNLOCK_ROUNDS) or
     s.active~=nil or (s.egg_queue~=nil and type(s.egg_queue)~="table") then return false end
  if s.daily~=nil then
    local d=s.daily
    if type(d)~="table" or not integer(d.used,0,Rules.FEEDS_PER_DAY) or
       (d.offline~=nil and not integer(d.offline,1,d.used)) or
       (d.day~=nil and (type(d.day)~="string" or not d.day:match("^%d%d%d%d%-%d%d%-%d%d$"))) or
       (d.egg~=nil and d.egg~=d.day and (d.egg~="offline" or not d.offline)) then return false end
  end
  local n=s.notice
  if n~=nil and (type(n)~="table" or n.kind~="evolve" or
     not integer(n.stage,1,MAX_STAGE) or ids[n.id]~=n.stage) then return false end
  return valid_clutch(s,ids)
end

function Rules.valid(s)
  if type(s)~="table" or (s.version~=1 and s.version~=2) or
     type(s.pets)~="table" or type(s.decor)~="table" or #s.pets>MAX_PETS or #s.decor>4 then return false end
  if s.tide_visitors~=nil and not integer(s.tide_visitors,0,7) then return false end
  local ids,decor_seen={},{}
  for _,pet in ipairs(s.pets) do
    if type(pet)~="table" or not integer(pet.id,1,MAX_PETS) or ids[pet.id] or
       not integer(pet.stage,0,MAX_STAGE) then return false end
    if s.version==1 then
      if pet.growth~=pet.stage then return false end
    elseif not integer(pet.food,0,LEGACY_FOOD_MAX) or
          not integer(pet.practice,0,math.max(0,practice_goals[pet.stage]-1)) then
      return false
    end
    ids[pet.id]=pet.stage
  end
  for _,id in ipairs(s.decor) do
    if not integer(id,1,4) or decor_seen[id] then return false end
    decor_seen[id]=true
  end
  if s.version==1 then return valid_legacy(s,ids,decor_seen) end
  return valid_aquarium(s,ids)
end

return Rules
