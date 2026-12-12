local Scenes = {}
Scenes.__index = Scenes
local floor, sin, cos, pi = math.floor, math.sin, math.cos, math.pi
local abs, exp = math.abs, math.exp
local min, max = math.min, math.max
local aqua, rail, gold = 0x81EBF3, 0x28445B, 0xFFD98C
local leap_dip, leap_crest, leap_splash, leap_swim, leap_end = .18,.52,.92,1.16,1.58
local feed_colors={
  left={body=0xFFBF66,light=0xFFF1B5},
  right={body=0x6DEAC5,light=0xD5FFF6},
  neutral={body=gold,light=0xFFF0B8},
}
local homes = {
  {88,106,21},{157,65,23},{242,171,19},{233,111,23},{109,171,18},
  {55,146,11},{155,124,18},{254,65,11},{65,57,24},{170,182,16},
}
local speeds = {.62,.85,.51,.44,.43,.48,.55,.33,.96,.50}
local discovery = {69,79,57,72,60,55,61,53,81,57}
local bottom = 212
local favorites = {1,4,2,4,3,3,1,2,4,2}
local decor = {{118,212},{254,211},{63,210},{196,212}}

local bite_lifts={2,3,7,4,1,4,2,6,2,6}
local mouths = {13,16,14,15,16,10,13,4,17,9}
local muzzle_y = {0,0,-3,-1,0,-5,1,4,0,-3}
-- Stroke tempo, resting thrust, kick strength, power stroke length and body lift.
local strokes = {
  {1.12,.84,.40,.62,1.2}, {1.02,.53,1.03,.39,.8},
  {.80,.49,1.04,.33,2.6}, {.64,.72,.67,.56,1.8},
  {.89,.81,.39,.64,1.0}, {1.29,.90,.27,.74,1.9},
  {.76,.61,.91,.40,1.1}, {.60,.47,1.11,.46,3.4},
  {1.34,.92,.22,.75,.55}, {.69,.50,1.13,.36,2.1},
}
local feeding_styles = {
  {speed=88,  arc=-14, notice=.16, pause=1.16, color=0xF8AFDC},
  {speed=112, arc=-3,  notice=.12, pause=1.03, color=0xD5EE8B},
  {speed=86,  arc=11,  notice=.19, pause=1.28, color=0xFFC081},
  {speed=83,  arc=-12, notice=.24, pause=1.18, color=0xC7B5FF},
  {speed=90,  arc=14,  notice=.21, pause=1.22, color=0xA7E9A5},
  {speed=78,  arc=-4,  notice=.23, pause=1.19, color=0xFFD393},
  {speed=93,  arc=-8,  notice=.18, pause=1.07, color=0xF3EC9C},
  {speed=75,  arc=4,   notice=.25, pause=1.29, color=0xCDC7FF},
  {speed=111, arc=-9,  notice=.12, pause=1.02, color=0x94DFFF},
  {speed=84,  arc=10,  notice=.20, pause=1.23, color=0xFFABAB},
}

local function clamp(n, low, high)
  return min(high, max(low, n))
end

local function glow(color, strength)
  local r=floor(((color>>16)&255)*strength)
  local g=floor(((color>>8)&255)*strength)
  local b=floor((color&255)*strength)
  return (r<<16)|(g<<8)|b
end

local function pet_position(id, t)
  local h = homes[id]
  local wave = t * speeds[id] + id * 1.7
  local x, y = h[1] + sin(wave)*h[3], h[2] + cos(wave*.8+id)*6
  local beat = (t+id*.43)%2.7/2.7
  x = x + sin(t*.37+id*2.13)*10
  y = y + sin(t*.61+id*1.47)*(id==3 and 4 or 9)
  if id == 2 then x = x + 7*sin(wave*2)*cos(wave) end
  if id == 3 and beat > .20 and beat < .67 then
    y = y - sin(pi*(beat-.20)/.47)^2*13
  end
  if id == 4 then y = y + sin(wave)*7 end
  if id == 5 then x = x + sin(wave)^2*7 end
  if id == 6 or id == 8 then y = y + 9*sin(t*1.31+id)^3 end
  if id == 9 then x = x + 13*sin(wave*.81)^3 end
  if id == 10 then y = y - 9*sin(pi*beat)^4 end
  return x,y
end

local function habitat_goal(state,id,now,x,y)
  local cycle=(now+id*3.9)%23
  if cycle<12 or cycle>18 then return x,y end
  for _, item in ipairs(state.decor or {}) do
    if item==favorites[id] then
      local anchor=decor[item]
      local f=sin(pi*(cycle-12)/6)^2*.76
      local dx=clamp(anchor[1]+(id%2==0 and 22 or -20),35,282)
      local dy=anchor[2]-(id==4 and 48 or 31)
      return x+(dx-x)*f,y+(dy-y)*f
    end
  end
  return x,y
end

function Scenes.new(Water,seed,tank,TideView)
  local motions={}
  local function sort_layers(left,right)
    local left_y=motions[left.id] and motions[left.id].y or 0
    local right_y=motions[right.id] and motions[right.id].y or 0
    if left_y==right_y then return left.id<right.id end
    return left_y<right_y
  end
  return setmetatable({pellets={}, motions=motions, layers={}, sort_layers=sort_layers, fed={}, water=0,
    effects=Water.new(), tank=tank, tide_view=TideView,
    random_seed=seed or floor(math.random()*65520)+1}, Scenes)
end

local function random(self)
  -- Keep visual randomness independent of the persisted reward rolls.
  self.random_seed=(self.random_seed*41+13849)%65521
  return self.random_seed/65521
end

local function clear_feed(self)
  self.pellets,self.fed,self.drop_at,self.meeting,self.last_bite={},{},nil,nil,nil
  for _, motion in pairs(self.motions) do motion.target = nil end
end

function Scenes:end_feed(game, now)
  local fed = {}
  for id in pairs(self.fed) do fed[#fed+1] = id end
  clear_feed(self)
  self.feed_notice_at=now
  game:finish_feed(fed, now)
end

local function add_pellets(self, now, tap, count)
  self.drop_at=now
  local outlets=count>=8 and {24,69,114,160,206,251,296} or {33,96,160,224,287}
  local side=tap.side
  local colors=feed_colors[side] or feed_colors.neutral
  local lo,hi=9,311
  if side=="left" then hi=152 elseif side=="right" then lo=168 end
  for i=#outlets,2,-1 do
    local j=floor(random(self)*i)+1
    outlets[i],outlets[j]=outlets[j],outlets[i]
  end
  local bias=side and 0 or clamp((tap.x-160)*.16,-21,21)
  local delay=0
  for _, center in ipairs(outlets) do
    if #self.pellets>=15 then table.remove(self.pellets,1).retired=true end
    local y=13+random(self)*6
    local spacing=side and 23 or 39
    local x=clamp(lo+(hi-lo)*(center-9)/302+bias+(random(self)-.5)*spacing,lo,hi)
    local size=floor(random(self)*2)+2
    self.pellets[#self.pellets+1]={
      x=x,y=y,size=size,colors=colors,
      surface_x=x,surface_y=y,
      vx=(random(self)-.5)*12,vy=24+random(self)*17,
      sink=45+random(self)*14,drag=.61+random(self)*.46,
      visible=now+delay,batch=now,phase=random(self)*pi*2,
    }
    delay=delay+.10+random(self)*.15
  end
end

local function glide_pellets(self, now, dt, lateral)
  local current=clamp(lateral/16,-1,1)
  local response=abs(current)>abs(self.water) and 4.5 or 2.45
  self.water=self.water+(current-self.water)*(1-exp(-dt*response))
  local visible=0
  for i=#self.pellets,1,-1 do
    local p=self.pellets[i]
    if (p.eaten and now-p.eaten>.67) or (p.settled and now-p.settled>.95) or now-p.visible>6.5 then
      p.retired=true
      table.remove(self.pellets,i)
    elseif not p.eaten and not p.settled and now>=p.visible then
      local eddy=sin(now*1.62+p.phase)*4
      local toward=self.water*105*p.drag+eddy
      p.vx=p.vx+(toward-p.vx)*(1-exp(-dt*(2.6+p.drag)))
      p.vy=min(p.sink,p.vy+dt*12)
      p.x=clamp(p.x+dt*p.vx,6,314)
      p.y=min(bottom,p.y+dt*p.vy)
      if p.y>=bottom then p.settled=now; p.owner=nil end
      if not p.settled and p.y>=39 then visible=visible+1 end
    elseif p.settled then
      p.x=clamp(p.x+self.water*37*p.drag*dt,6,314)
    end
  end
  return visible
end

local function assign_food(self, pets, now, available)
  if available==0 then return end
  -- Match the closest pair first and keep that target through water-current changes.
  for _=1,min(#pets,available) do
    local best_f, best_p, best_id, best_d
    for _, pet in ipairs(pets) do
      local f=self.motions[pet.id]
      if not f.target and now>=(f.rest_until or 0) and now>=(f.seek_after or 0) then
        for _, p in ipairs(self.pellets) do
          if not p.eaten and not p.settled and not p.owner and now>=p.visible and p.y>=39 then
            local dx,dy=p.x-f.x,p.y-f.y
            local d=dx*dx+dy*dy*1.16
            if d<discovery[pet.id]^2 and (not best_d or d<best_d) then
              best_f,best_p,best_id,best_d=f,p,pet.id,d
            end
          end
        end
      end
    end
    if not best_p then return end
    best_p.owner=best_id
    best_f.target,best_f.noticed,best_f.wait=best_p,now,random(self)*.15
    best_f.approach=best_p.x>=best_f.x and 1 or -1
  end
end

local function take_bite(self, f, p, id, now)
  p.eaten=now
  self.fed[id]=true
  local style=feeding_styles[id]
  f.bite,f.rest_until,f.target=now,now+style.pause,nil
  f.retreat_x=clamp(f.x-22*f.approach,23,297)
  f.retreat_y=clamp(f.y+(id==3 and 13 or 8),47,199)
  local before=self.last_bite
  if before and before.id~=id and before.batch==p.batch and before.face~=f.approach and
     now-before.at<.78 and (before.x-p.x)^2+(before.y-p.y)^2<42^2 then
    self.meeting={x=(before.x+p.x)/2,y=(before.y+p.y)/2,at=now}
  end
  self.last_bite={x=p.x,y=p.y,id=id,at=now,face=f.approach,batch=p.batch}
end

local function swim_clearance(motions, fish, id)
  local lift=0
  for other_id, other in pairs(motions) do
    if other_id~=id then
      local dx,dy=abs(fish.x-other.x),fish.y-other.y
      if dx<53 and abs(dy)<30 then
        local direction=(dy>0 or (dy==0 and id>other_id)) and 1 or -1
        lift=lift+direction*(1-dx/53)*(1-abs(dy)/30)*19
      end
    end
  end
  return clamp(lift,-16,16)
end

local function stroke(f,id,dt)
  local pattern=strokes[id]
  local pace=math.sqrt(f.vx*f.vx+f.vy*f.vy)
  f.stroke=((f.stroke or id*.17)+dt*(pattern[1]+min(pace,80)*.018))%1
  local p=f.stroke
  local kick=p<pattern[4] and sin(pi*p/pattern[4])^2 or 0
  f.kick=kick
  f.thrust=pattern[2]+pattern[3]*kick
  f.bob=sin(p*pi*2)*pattern[5]
end

local function move_pet(self, state, f, id, stage, now, dt)
  stroke(f,id,dt)
  local tx,ty=habitat_goal(state,id,now,pet_position(id,now))
  local style=feeding_styles[id]
  local scale=.92+stage*.19
  local muzzle,mouth_y=mouths[id]*scale,muzzle_y[id]*scale
  local p, cap = f.target,36
  if p and (p.x-f.x)^2+(p.y-f.y)^2>(discovery[id]+36)^2 then
    p.owner,f.target,f.seek_after=nil,nil,now+.45
    p=nil
  end
  local notice=style.notice+(f.wait or 0)
  if p then
    local offset=p.x-f.x
    if abs(offset)>30 then f.approach=offset>0 and 1 or -1 end
    if now-f.noticed<notice then
      -- Briefly brake and look before leaving the swimming path.
      tx,ty,cap=f.x,f.y,0
    else
      tx=p.x-muzzle*f.approach
      local arc=clamp((abs(tx-f.x)-12)/48,0,1)
      ty=p.y-mouth_y+style.arc*arc
      cap=style.speed
    end
  else
    if f.rest_until and now<f.rest_until then tx,ty,cap=f.retreat_x,f.retreat_y,35 end
    local bank=self.water>0 and 242 or 78
    local gather=abs(self.water)^1.15
    local low_side=bank+(tx-160)*.32
    tx=clamp(tx+(low_side-tx)*gather,25,295)
    ty=ty+self.water*(tx-160)*.11
    cap=cap+49*gather
  end
  if not p or (cap>0 and abs(p.x-f.x)>34) then
    ty=clamp(ty+swim_clearance(self.motions,f,id)*(p and .42 or 1),31,205)
  end
  local thrust=p and (.88+.12*f.kick) or f.thrust
  local eased=1-exp(-dt*(p and 6 or (2.8+f.kick*2.3)))
  local vx=clamp((tx-f.x)*3.6*thrust,-cap,cap)
  local vy=clamp((ty-f.y)*3.6*(.74+.26*thrust),-cap,cap)
  f.vx,f.vy=f.vx+(vx-f.vx)*eased,f.vy+(vy-f.vy)*eased
  f.x,f.y=f.x+f.vx*dt,f.y+f.vy*dt
  if p and (now-f.noticed<notice or abs(tx-f.x)<12) then f.want=f.approach
  elseif abs(f.vx)>4 then f.want=f.vx>0 and 1 or -1 end
  f.turn=f.turn+clamp(f.want-f.turn,-dt*5.5,dt*5.5)
  if abs(f.turn)>.10 then f.face=f.turn>0 and 1 or -1 end
  if p and now-f.noticed>=notice and abs(f.x+f.approach*muzzle-p.x)<=12 and abs(f.y+mouth_y-p.y)<=11 then
    take_bite(self,f,p,id,now)
  end
end

local function track_leaf_light(self, state, now)
  if not self.tank then return end
  local side=abs(self.water)>.40 and (self.water<0 and -1 or 1) or 0
  local bank=side~=0 and side~=self.lit_side
  self.lit_side=side
  if not bank and now<(self.next_leaf_light or 0) then return end

  local picked,nearest,fallback,fallback_distance
  for i,plant in ipairs(self.tank.plants) do
    local x,y=plant.x+12,plant.y+9
    local edge=x<118 and -1 or x>202 and 1 or 0
    if edge~=0 and (side==0 or side==edge) and (plant.unlock or 0)<=(state.grass or 0) then
      for _,pet in ipairs(state.pets) do
        local fish=self.motions[pet.id]
        local distance=(x-fish.x)^2+(y-fish.y)^2
        if distance<36^2 and (not nearest or distance<nearest) then
          picked,nearest=i,distance
        end
      end
      local distance=abs(x-(160+side*93))
      if bank and (not fallback_distance or distance<fallback_distance) then
        fallback,fallback_distance=i,distance
      end
    end
  end
  local index=picked or fallback
  if index then
    self.leaf_light={index=index,at=now}
    self.next_leaf_light=now+(side~=0 and 1.15 or 2.60)
  else
    self.next_leaf_light=now+.28
  end
end

local function find_entry(game, id)
  if game.entry and game.entry.id==id then return game.entry end
  if game.entries then
    for _, entry in ipairs(game.entries) do
      if entry.id==id then return entry end
    end
  end
end

function Scenes:blow(game, now)
  if game.scene~="watch" or (game.state.pending and not game.feeding) or
     now<(self.next_leap or 0) then return false end

  local id, nearest
  for _,pet in ipairs(game.state.pets) do
    local f=self.motions[pet.id]
    if f and not (f.large_entry and f.entered_at and now-f.entered_at<.36) then
      local distance=(f.x-160)^2+(f.y-112)^2
      if not nearest or distance<nearest or (distance==nearest and pet.id<id) then
        id,nearest=pet.id,distance
      end
    end
  end
  if not id then return false end

  local f=self.motions[id]
  if f.target then f.target.owner,f.target=nil,nil end
  f.seek_after=max(f.seek_after or 0,now+leap_swim)
  local direction=f.x>160 and -1 or 1
  local land=clamp(f.x+direction*58,43,277)
  self.leap={id=id,at=now,x=f.x,y=f.y,direction=direction,land=land,
    surface=clamp(f.y-10,59,82),top=clamp(f.y-25,29,35)}
  self.next_leap=now+2.4
  return true
end

local function leap_position(leap, age)
  local direction=leap.direction
  if age<leap_dip then
    local p=clamp(age/leap_dip,0,1)
    return leap.x-direction*4*p,leap.y+7*p*p
  end
  if age<leap_splash then
    local p=(age-leap_dip)/(leap_splash-leap_dip)
    local u=clamp(age<leap_crest and (leap_crest-age)/(leap_crest-leap_dip) or
      (age-leap_crest)/(leap_splash-leap_crest),0,1)
    local base=age<leap_crest and leap.y+7 or leap.surface
    local x=leap.x-direction*4+(leap.land-leap.x+direction*4)*p
    return x,leap.top+(base-leap.top)*u*u
  end
  local p=clamp((age-leap_splash)/(leap_swim-leap_splash),0,1)
  local drift=1-(1-p)^2
  return leap.land+direction*10*drift,leap.surface+15*drift
end

local function move_leap(motion, leap, age, dt)
  local x,y=leap_position(leap,age)
  if dt>0 then
    motion.vx,motion.vy=clamp((x-motion.x)/dt,-76,76),clamp((y-motion.y)/dt,-60,60)
  end
  motion.x,motion.y=x,y
  motion.stroke=(age*5+.15)%1
  motion.bob=0
  if age<leap_dip then
    motion.turn=motion.turn+clamp(leap.direction-motion.turn,-dt*11,dt*11)
  else
    motion.turn=leap.direction
  end
  if abs(motion.turn)>.10 then motion.face=motion.turn>0 and 1 or -1 end
  motion.want=leap.direction
end

local function in_scoop(tide,id)
  if not tide or not tide.fish then return false end
  for _,fish in ipairs(tide.fish) do
    if fish.id==id then return true end
  end
  return false
end

function Scenes:update(game, now, dt, lateral)
  local scene=game.scene
  local hatch=scene=="egg" or scene=="hatching"
  local leap=self.leap
  local leap_age=leap and now-leap.at
  if leap and (scene~="watch" or (game.state.pending and not game.feeding) or leap_age>=leap_end) then
    self.leap=nil
    leap=nil
  end
  if scene~="watch" and scene~="tide" and scene~="tide_result" and not hatch then
    if self.drop_at then clear_feed(self) end
    self.splash,self.leaf_light,self.next_leaf_light,self.lit_side=nil,nil,nil,nil
    self.water=0
    if #self.effects.particles>0 or #self.effects.rising>0 then self.effects:clear() end
    return
  end
  local pets=game.state.pets
  if scene~="watch" and self.drop_at then clear_feed(self) end
  if scene=="watch" and game.feed_request then
    self.splash={x=clamp(game.feed_request.x,0,319),at=now,side=game.feed_request.side}
    add_pellets(self,now,game.feed_request,#pets)
    game.feed_request=nil
  end
  local available=glide_pellets(self,now,dt,(scene=="tide_result" or hatch) and 0 or lateral)
  self.effects:step(now,dt,self.water)
  self.effects:ambient(now,game.state.decor,#pets)
  for _, a in ipairs(pets) do
    local f=self.motions[a.id]
    local entry=find_entry(game,a.id)
    if not f or (entry and f.entered_at~=entry.at) then
      local x,y=pet_position(a.id,now)
      if entry then x,y=entry.x,entry.y end
      local face=homes[a.id][1]>=x and 1 or -1
      if entry and entry~=game.entry then face=entry.face or (x<160 and -1 or 1) end
      f={x=x,y=y,vx=0,vy=0,turn=face,face=face,want=face,
         entered_at=entry and entry.at,large_entry=entry and entry.large}
      self.motions[a.id]=f
    end
    if f.target and (f.target.retired or f.target.eaten or f.target.settled) then
      f.target=nil; f.seek_after=now+.23
    end
  end
  assign_food(self,pets,now,available)
  for _, a in ipairs(pets) do
    local motion=self.motions[a.id]
    if leap and a.id==leap.id and leap_age<=leap_swim then
      move_leap(motion,leap,leap_age,dt)
    else
      move_pet(self,game.state,motion,a.id,a.stage,now,dt)
      if not in_scoop(game.tide,a.id) then self.effects:swim(motion,a.id,a.stage,now,#pets) end
    end
  end
  if scene=="watch" then track_leaf_light(self,game.state,now) end
  if game.entry and now-game.entry.at>1.2 then game.entry=nil end
  if game.decor_entry and now-game.decor_entry.at>1.4 then game.decor_entry=nil end
  if game.plant_entry and now-game.plant_entry.at>1.2 then game.plant_entry=nil end
  if game.feeding and self.drop_at and
     (now-self.drop_at>=7.25 or (now-self.drop_at>=3 and #self.pellets==0)) then
    self:end_feed(game,now)
  end
end

local function dot_ring(g, x, y, radius, color)
  for i = 0, 7 do
    local a = i * pi/4
    g:rect(x+cos(a)*radius, y+sin(a)*radius*.56, 2, 1, color)
  end
end

local function surface_ripple(g, x, y, radius, color)
  for i=0,17 do
    local a=pi*i/9
    local px=x+cos(a)*radius
    local py=y+sin(a)*radius*.27
    g:rect(px-1,py,3,1,color)
  end
end

local function leap_water(g, leap, now)
  local age=now-leap.at
  if age<leap_dip+.10 then
    local p=clamp(age/(leap_dip+.10),0,1)
    surface_ripple(g,leap.x,leap.surface,5+19*p,glow(aqua,.70*(1-p)))
  end

  -- A transient pixel arch lights up around the crest, behind the partner.
  local gold_light=clamp((age-.25)/.18,0,1)*clamp((.90-age)/.24,0,1)
  if gold_light>.03 then
    local center=leap_position(leap,leap_crest)
    local base=leap.surface-9
    for i=0,20 do
      local a=pi*i/20
      local x=center+cos(a)*26
      local y=base-sin(a)*(base-leap.top+13)
      local tile=i%4==0
      g:rect(x,y,tile and 4 or 2,tile and 2 or 1,glow(gold,gold_light*(.68+.25*sin(a))))
    end
    for side=-1,1,2 do
      g:rect(center+side*26,base+2,1,5,glow(gold,gold_light*.50))
      g:rect(center+side*26-3,base+8,7,1,glow(gold,gold_light*.48))
    end
    local star=gold_light*clamp(1-abs(age-leap_crest)/.18,0,1)
    if star>.06 then
      local x,y=center+leap.direction*20,leap.top-4
      g:rect(x-3,y,7,1,glow(0xFFF2BA,star))
      g:rect(x,y-3,1,7,glow(0xFFF2BA,star))
    end
  end

  if age>leap_dip+.05 and age<leap_splash then
    for i=1,8 do
      local previous=age-.027*i
      if previous>leap_dip then
        local x,y=leap_position(leap,previous)
        if y<leap.surface+24 then
          local dx=-leap.direction*(15+i*.8)
          local dy=10+sin(i*2.2)*2.5
          g:rect(x+dx,y+dy,i<3 and 3 or 2,1,glow(aqua,(9-i)/12))
        end
      end
    end
  elseif age>=leap_splash then
    local p=clamp((age-leap_splash)/(leap_end-leap_splash),0,1)
    local fade=(1-p)^1.35
    surface_ripple(g,leap.land,leap.surface,8+32*p,glow(aqua,.86*fade))
    if p>.16 then surface_ripple(g,leap.land,leap.surface,2+22*p,glow(aqua,.48*fade)) end
    if p<.70 then
      for i=1,10 do
        local side=i%2==0 and 1 or -1
        local height=sin(pi*p/.70)*(10+3*(i%5))
        local x=leap.land+side*(5+i*1.8+(10+i)*p)
        g:rect(x,leap.surface-height,2,i%3==0 and 3 or 2,glow(aqua,.94*fade))
      end
    end
  end
end

local function draw_splash(g,splash,now,theme)
  if not splash then return end
  local age=now-splash.at
  if age>=.48 then return end
  local fade=(1-age/.48)^1.4
  local radius=4+38*age
  local accent=theme=="crystal" and 0xB8DFFF or theme=="neon" and 0x69F8DF or 0x95DCC3
  if splash.side then accent=(feed_colors[splash.side] or feed_colors.neutral).light end
  dot_ring(g,splash.x,17,radius,glow(accent,fade*.82))
  if age<.13 then
    g:rect(splash.x-2,13-age*26,1,2,glow(accent,1-age/.13))
    g:rect(splash.x+3,15-age*23,1,1,glow(accent,1-age/.13))
  end
end

local function ambiance(g,t)
  for i=1,2 do
    local x=34+i*49+sin(t*.60+i)*8
    local y=218-(t*(7+i*.7)+i*46)%183
    g:rect(x,y,2,1,0x4E9C86)
    if i%2==0 then g:rect(x+1,y-1,1,1,0x326358) end
  end
end

local function heading(g,title,detail)
  g:rect(28,55,4,4,aqua)
  g:image(title,39,49)
  if detail then g:image(detail,292-g:size(detail),49) end
end

local function evolution_footer(g,label)
  g:rect(28,185,264,1,rail)
  g:center(label,160,207)
end

local function sway(now, phase, current)
  return floor(clamp(2.5+sin(now*1.24+phase)*1.65+current*1.9,0,4.99))
end

local function plant_sprite(plant, i, theme, now, current, compact)
  local frame=sway(now*(i%2==0 and .84 or 1),i*1.69,current)
  if compact then frame=min(4,floor((frame+1)/2)*2) end
  return theme.."_front_"..plant.name..frame,plant.x-4,plant.y
end

local function plants(g, tank, state, theme, now, current, rear, muted, entry)
  local compact=#state.pets>=8
  for i,plant in ipairs(tank.plants) do
    local unlock=plant.unlock or 0
    if plant.rear==rear and unlock<=(state.grass or 0) then
      local name,x,y=plant_sprite(plant,i,theme,now,current,compact)
      local grow=entry and unlock==entry.round and clamp((now-entry.at)/.65,0,1) or 1
      local opacity=plant.opacity*(muted and .68 or 1)*grow
      g:image(name,x,y+(1-grow)*7,opacity)
    end
  end
end

local function decoration_sprite(tank,theme,id,now,water)
  local anchor=tank.props[id]
  local x,y=anchor[1],anchor[2]
  local name=theme.."_d"..id
  if id==2 or id==3 then
    name=name.."_"..sway(now*(id==2 and .67 or .91),id,water)
    x=x-4
  end
  return name,x,y
end

local function placements(g, tank, theme, state, now, water, arrival, muted)
  for _, id in ipairs(state.decor or {}) do
    local name,x,y=decoration_sprite(tank,theme,id,now,water)
    local age=arrival and arrival.id==id and now-arrival.at
    if age then y=y-26*(1-clamp(age/.84,0,1))^2 end
    g:image(name,x,y,muted and 200 or 255)
  end
end

local light_colors={shallow=0x92D9BE,crystal=0xB9DFFD,neon=0x58EAD4}

local function material_light(g,theme,x,y,level,side)
  if level<.10 then return end
  local core=glow(light_colors[theme],level)
  if theme=="crystal" then
    g:rect(x-1,y-3,2,6,core)
    g:rect(x-3,y-1,6,2,glow(0xF0FBFF,level))
    g:rect(x+side*5,y+2,2,2,glow(0x779FC5,level*.7))
  elseif theme=="neon" then
    g:rect(x-1,y,4,2,core)
    g:rect(x-side*5,y+2,3,1,glow(0x46A8D7,level*.72))
    g:rect(x-side*8,y+3,2,1,glow(0xE875DE,level*.76))
  else
    g:rect(x-1,y,3,1,core)
    g:rect(x+side*2,y-1,2,1,glow(0xC2E9C6,level*.9))
    g:rect(x+side*4,y-2,1,1,glow(0x82B694,level*.65))
  end
end

local function light_point(g,name,x,y)
  local w,h=g:size(name)
  return clamp(x+w*.5,4,315),y+h*.35
end

local function arrival_light(g,theme,from,x,y,age,bend)
  if age<0 or age>=1.2 then return end
  local start_x=from and from.x or 160
  local start_y=from and from.y+15 or 159
  local fade=min(1,age*8)*clamp((1.2-age)/.42,0,1)
  local time=age/.76
  for i=0,4 do
    local step=time-i*.068
    local level=fade*(1-i*.17)
    if step>=0 and step<1 and level>=.10 then
      local px=start_x+(x-start_x)*step
      local py=start_y+(y-start_y)*step+sin(pi*step)*bend
      g:rect(px,py,i==0 and 2 or 1,1,glow(light_colors[theme],level))
    end
  end
  if age>=.72 then
    local flash=fade*min(1,(age-.72)*13)
    material_light(g,theme,x,y,flash,x<160 and -1 or 1)
  end
end

function Scenes:habitat_lights(g,game,now,theme)
  local grass=game.plant_entry
  local decor=game.decor_entry
  if grass then
    local origin=game.entry or (game.entries and game.entries[1])
    for i,plant in ipairs(self.tank.plants) do
      if plant.unlock==grass.round then
        local x,y=light_point(g,plant_sprite(plant,i,theme,now,self.water))
        arrival_light(g,theme,origin,x,y,now-grass.at,10)
      end
    end
  end
  if decor then
    local x,y=light_point(g,decoration_sprite(self.tank,theme,decor.id,now,self.water))
    arrival_light(g,theme,game.entry,x,y,now-decor.at,-8)
  end
  local light=self.leaf_light
  if light and not grass and not decor then
    local age=now-light.at
    if age>=.56 then return end
    local plant=self.tank.plants[light.index]
    local x,y=light_point(g,plant_sprite(plant,light.index,theme,now,self.water))
    local level=.76*sin(pi*age/.56)
    local side=x<160 and -1 or 1
    material_light(g,theme,x+side*age*8,y-age*6,level,side)
  end
end

local function pet_prefix(theme,id,stage)
  return (theme=="shallow" and "" or theme.."_").."p"..id.."_"..stage.."_"
end

function Scenes:draw_food(g, now)
  local drawn_rings=0
  for _, p in ipairs(self.pellets) do
    local colors=p.colors or feed_colors.neutral
    if not p.eaten and now>=p.visible then
      if p.settled then
        local age=now-p.settled
        g:rect(p.x,bottom,p.size,1,glow(colors.body,age<.4 and .68 or .36))
      else
        local age=now-p.visible
        if age<.23 then
          local radius=3+25*age
          local sparkle=glow(colors.light,(1-age/.23)*.85)
          g:rect(p.surface_x-radius,p.surface_y,2,1,sparkle)
          g:rect(p.surface_x+radius,p.surface_y,2,1,sparkle)
          g:rect(p.surface_x-1,p.surface_y+radius*.26,3,1,sparkle)
        end
        g:rect(p.x,p.y,p.size,p.size,colors.body)
        g:rect(p.x,p.y,max(1,p.size-1),1,colors.light)
        if age>=.27 and abs(p.vx)>23 and p.size==3 then
          local trail=p.vx>0 and -1 or 1
          g:rect(p.x+trail*5,p.y-4,1,1,glow(colors.body,.41))
        end
      end
    elseif p.eaten and drawn_rings<3 then
      drawn_rings=drawn_rings+1
      dot_ring(g,p.x,p.y,2+(now-p.eaten)*15,glow(colors.light,.85))
    end
  end
  if self.meeting and now-self.meeting.at<.8 then
    local m=self.meeting
    local age=now-m.at
    dot_ring(g,m.x,m.y-age*5,6+age*23,0xD0F0C4)
    dot_ring(g,m.x,m.y+2,3+age*12,0x83BCA4)
  end
end

local function bite_sparks(g, f, id, stage, age)
  if age>=.58 then return end
  local c=feeding_styles[id].color
  local q=age/.58
  local mouth=f.x+f.face*mouths[id]*(.92+stage*.19)
  if id==1 then
    g:rect(f.x-f.face*(29+q*9),f.y+3,2,1,c)
    g:rect(f.x-f.face*(32+q*11),f.y-3,2,1,c)
  elseif id==2 then
    for i=1,3 do g:rect(f.x-f.face*(28+i*5+q*8),f.y+(i%2)*3,2,1,c) end
  elseif id==3 then
    g:rect(mouth-2,f.y-11-q*12,2,2,c)
    g:rect(mouth+3,f.y-9-q*15,2,2,0xE9EBC2)
  elseif id==4 then
    g:rect(f.x-24-q*8,f.y+7,3,1,c)
    g:rect(f.x+22+q*8,f.y+7,3,1,c)
  else
    g:rect(mouth+f.face*q*8,f.y-5-q*13,2,2,c)
  end
end

local function happy_stars(g, f, id, stage, age)
  if age<.05 or age>=.94 then return end
  local tint=feeding_styles[id].color
  for i=0,1 do
    local q=(age-.05-i*.15)/.72
    if q>=0 and q<1 then
      local side=(i==0 and 1 or -1)*f.face
      local x=f.x+side*(11+13*q)
      local y=f.y-(18+stage*2)-q*(20-i*4)
      local life=min(1,(1-q)*2.7)
      local size=i==0 and (q<.65 and 3 or 2) or 2
      local color=glow(i==0 and 0xFFF7CC or tint,life)
      g:rect(x-size,y,1+size*2,1,color)
      g:rect(x,y-size,1,1+size*2,color)
      if i==0 and q>.12 then g:rect(x-side*5,y+6,2,1,glow(tint,life*.75)) end
    end
  end
end

local function feed_points(g,theme,fish,points,now)
  if not points then return end
  local age=now-points.at
  if age<0 or age>=.8 then return end
  local color=glow(light_colors[theme],clamp((.8-age)/.32,0,1))
  local y=min(fish.y+19-age*4,213)
  g:rect(fish.x-2,y,5,1,color)
  g:rect(fish.x,y-2,1,5,color)
  g:rect(fish.x+7,y-3,2,1,color)
end

local function aquarium_footer(g,game,now,last_feed)
  local feed_hint=game.feeding or (last_feed and now-last_feed<1.35) or
      (game.feed_full_at and now-game.feed_full_at<1.35)
  if feed_hint and game.feed_remaining then
    local remaining=clamp(game:feed_remaining(now),0,10)
    g:center("feed_left_"..remaining,160,229)
  elseif not game.state.pending or game.state.pending.kind=="earned" then
    g:center("home_fish",160,231)
  end
end

function Scenes:watch(g,game,now,theme,quiet)
  local state=game.state
  local tide_result=game.scene=="tide_result"
  local tide=quiet and game.tide
  plants(g,self.tank,state,theme,now,self.water,true,quiet,game.plant_entry)
  placements(g,self.tank,theme,state,now,self.water,game.decor_entry,quiet)
  if self.tide_view and self.tide_view.shell and not tide_result then
    self.tide_view.shell(g,game,now,theme)
  end
  self.effects:draw(g,now,theme)
  if not quiet then
    self:habitat_lights(g,game,now,theme)
    draw_splash(g,self.splash,now,theme)
    if self.leap then leap_water(g,self.leap,now) end
    if game.feeding then self:draw_food(g,now) end
  end
  local layers=self.layers
  local count=#state.pets
  for i,pet in ipairs(state.pets) do layers[i]=pet end
  for i=count+1,#layers do layers[i]=nil end
  table.sort(layers,self.sort_layers)
  for _, a in ipairs(layers) do
    local f=self.motions[a.id]
    if f and not in_scoop(tide,a.id) then
      local prefix=pet_prefix(theme,a.id,a.stage)
      local direction=f.face<0 and "l" or "r"
      local width=abs(f.turn)
      -- At a full tank, two alternating swim poses keep all ten sets in memory.
      local phase=#state.pets>=8 and floor(f.stroke*2)*2 or floor(f.stroke*4)%4
      local frame=width<.36 and "t2" or width<.72 and "t1" or tostring(phase)
      local age=f.bite and now-f.bite or 1
      local lift=(age<.48 and sin(age/.48*pi)^2*bite_lifts[a.id] or 0)+(f.bob or 0)
      local depth=(226+29*clamp((f.y-59)/112,0,1))*(tide_result and .36 or quiet and .66 or 1)
      local entering=f.entered_at and now-f.entered_at
      if f.large_entry and entering and entering<.34 then
        local blend=clamp((entering-.08)/.26,0,1)
        g:center(prefix.."entry",f.x,f.y-lift,depth*(1-blend))
        g:center(prefix..direction..frame,f.x,f.y-lift,depth*blend)
      else
        g:center(prefix..direction..frame,f.x,f.y-lift,depth)
      end
      if entering and entering<.65 then
        local radius=4+entering*23
        dot_ring(g,f.x-f.face*20,f.y+9,radius,0x79B8A7)
      end
      bite_sparks(g,f,a.id,a.stage,age)
      if not quiet then happy_stars(g,f,a.id,a.stage,age) end
      if not quiet and game.fed_points then feed_points(g,theme,f,game.fed_points[a.id],now) end
    end
  end
  plants(g,self.tank,state,theme,now,self.water,false,quiet,game.plant_entry)
  if not quiet then aquarium_footer(g,game,now,self.feed_notice_at) end
end

local function hatch_egg(g,theme,id,x,y,face,now,age)
  local accent=light_colors[theme]
  if age<.92 then
    local quake=clamp((age-.16)*6,0,1)
    local wide=quake>0 and sin(age*25)>0
    g:center(wide and "egg_wide" or "egg",x+face*sin(age*24)*quake*3,y+sin(now*2)*1.5)
    if age>.30 then dot_ring(g,x,y,19+age*12,glow(accent,.70)) end
    return
  end
  local opening=clamp((age-.92)/1.45,0,1)
  local depart=opening^1.2
  g:center("membrane",x-face*5,y+opening*8,255*(1-opening)^1.35)
  local frame=floor(now*7)%4
  local sprite=pet_prefix(theme,id,0)..(face<0 and "l" or "r")..frame
  g:center(sprite,x+face*32*depart,y-11*depart+7*sin(pi*depart),255*min(1,opening*3.5))
  if opening<.78 then
    dot_ring(g,x,y,22+16*opening,glow(accent,.80*(1-opening)))
  end
end

local function egg_screen(g,game,now,theme, tank)
  local pending=game.state.pending
  if not pending then return end
  local age=game.scene=="hatching" and now-game.since or 0
  local count=#pending.ids
  for i,id in ipairs(pending.ids) do
    local x,y,face=tank.hatch_anchor(count,i)
    local delay=count==2 and (i-1)*.12 or 0
    hatch_egg(g,theme,id,x,y,face,now,age-delay)
  end
end

local function orbit(g,y,age,color)
  local charge=clamp(age/1.58,0,1)
  local radius=33+60*(1-charge)^1.35
  local fade=min(1,age*4)*clamp((1.87-age)/.30,0,1)
  for i=1,19 do
    local angle=i*2*pi/19+age*(1.85+age*.72)
    local x=160+cos(angle)*radius
    local py=y+sin(angle)*radius*.53
    local light=(.32+.55*(.5+.5*sin(angle*2.1+age*4)))*fade
    local size=i%4==0 and 3 or 2
    g:rect(x,py,size,size,glow(i%4==0 and 0xBDF8F4 or color,light))
  end
end

local function release(g,id,y,age,color)
  local outward=clamp((age-1.64)/1.75,0,1)
  if outward<=0 or outward>=1 then return end
  local fade=(1-outward)^1.45
  local radius=28+84*(1-(1-outward)^2)
  for i=1,23 do
    local angle=i*2*pi/23+id*.34
    local drift=(i%3-1)*14*outward
    local x=160+cos(angle)*(radius+drift)
    local py=y+sin(angle)*(radius+drift)*.48
    g:rect(x,py,i%3==0 and 2 or 1,i%5==0 and 2 or 1,glow(color,fade))
    if i%5==0 and fade>.18 then
      g:rect(x-2,py+1,5,1,glow(0xC8F2F1,fade*.73))
      g:rect(x,py-1,1,4,glow(0xC8F2F1,fade*.73))
    end
  end
end

local function evolution(g,game,id,target,age,theme)
  local done=age>=game.EVOLUTION_REVEAL
  local after=age>=1.64
  local stage=after and target or target-1
  local charge=clamp(age/1.59,0,1)
  local lift=after and 9*sin(pi*clamp((age-1.64)/1.7,0,1)) or 7*charge
  local y=102-lift
  local color=feeding_styles[id].color
  local prefix=pet_prefix(theme,id,stage)
  heading(g,done and "evolved" or "growing","tier_"..stage)

  if age<1.87 then orbit(g,y,age,color) end
  release(g,id,y,age,color)
  g:center(prefix.."hero",160,y)
  local flash=clamp(1-abs(age-1.68)/.39,0,1)
  if flash>0 then g:center(prefix.."flash",160,y,255*flash^.73) end
  g:center("name"..id.."_"..stage,160,163)
  evolution_footer(g,done and "home_back" or "home_skip")
end

local clock_glyphs = {[45]="clock_digit_dash"}
for digit=0,9 do clock_glyphs[48+digit]="clock_digit_"..digit end
local clock_columns = {123,139,168,184}

local function draw_clock(g, digits)
  g:image("clock_frame",114,7)
  for i,x in ipairs(clock_columns) do
    g:image(clock_glyphs[digits:byte(i)],x,12)
  end
end

function Scenes:draw(g,game,now,clock)
  local scene=game.scene
  local theme="neon"
  g:begin(theme)
  local tide=scene=="tide" or scene=="tide_result"
  local hatch=scene=="egg" or scene=="hatching"
  if scene=="watch" or tide or hatch then
    ambiance(g,now)
    if clock and scene=="watch" then draw_clock(g,clock) end
    self:watch(g,game,now,theme,tide or hatch)
    if tide and self.tide_view then self.tide_view.draw(g,game,now,theme) end
    if hatch then egg_screen(g,game,now,theme,self.tank) end
  elseif scene=="reward" then
    local notice=game.state.notice
    if notice and notice.kind=="evolve" then
      evolution(g,game,notice.id,notice.stage,now-game.since,theme)
    end
  end
  if game.save_error then
    g:rect(65,219,190,20,0x33263A)
    g:center("save_error",160,229)
  end
  g:done()
end

return Scenes
