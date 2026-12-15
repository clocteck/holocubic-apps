-- SPDX-License-Identifier: GPL-3.0-only
local Fishing={}
Fishing.__index=Fishing
local function clamp(v) return math.max(0,math.min(1,v)) end
local function mix(a,b,t) return a+(b-a)*t end
local function ease(t) return t*t*(3-2*t) end
local difficulty={
  {window=.56, first_wait=2.05, wait=1.8, interest=.69},
  {window=1, first_wait=.4, wait=1.35, interest=.85},
  {window=1.5, first_wait=0, wait=1, interest=1}
}
local flight_time,respawn_delay=1.05,15
local butt_x,butt_y=-5,48
local standard_rod=160
local function rest_tip(length)
  return butt_x+122*length/standard_rod,butt_y-39*length/standard_rod
end
local function counter_x(count) return 300-#tostring(count)*8 end

function Fishing.new()
  local x,y=rest_tip(standard_rod)
  return setmetatable({phase="idle",count=0,x=x,y=y+6,rod_length=standard_rod,swing=0,swing_speed=0,hidden_stock={}},Fishing)
end

function Fishing:reset()
  self.phase,self.fish,self.last_visitor,self.air_x,self.air_y="idle",nil,nil,nil,nil
end

function Fishing:switch_style(tank,old_style,new_style)
  local away={}
  for _,f in ipairs(tank.stock or {}) do if f.respawn_at then away[#away+1]=f end end
  self.hidden_stock[old_style]=away
  local restore=self.hidden_stock[new_style] or {}
  self.hidden_stock[new_style]=nil
  self.has_absences=#restore>0
  return restore
end

function Fishing:configure(tank,previous,c)
  if c.fishing==0 then self.swing,self.swing_speed=0,0 end
  local cancel=c.fishing==0 or not previous or previous.style~=c.style
  if self.fish then
    local found=false
    for _,f in ipairs(tank.stock) do if f==self.fish then found=true;break end end
    cancel=cancel or not found
  end
  if cancel then
    if self.phase=="lift" then self.count=self.count+1;self.fish.respawn_at=tank.time+respawn_delay end
    self:reset()
  end
end

function Fishing:tug(now)
  if self.phase~="hooked" then return 0 end
  local t=now-self.bitten
  if t>=0 and t<.20 then return 7*math.sin(math.pi*t/.20) end
  if t>=.23 and t<.47 then return 5*math.sin(math.pi*(t-.23)/.24) end
  return 0
end

local function visible_nose(f)
  local facing=f.turn_step and f.turn_step/3 or f.facing
  return facing*(f.id=="jelly" and 0 or f.species.mouth or f.species.half_width-3)
end

-- The line acts like a damped pendulum. Tilt sets its resting angle;
-- the same acceleration impulse that carries loose pellets sets it swinging.
function Fishing:swing_step(tank,dt)
  local target=math.max(-.62,math.min(.62,.34*tank.flow_x+.0034*tank.kick_x))
  local steps=math.max(1,math.ceil(dt*60))
  local h=dt/steps
  for i=1,steps do
    self.swing_speed=self.swing_speed+((target-self.swing)*68-8*self.swing_speed)*h
    self.swing=self.swing+self.swing_speed*h
  end
end

-- Screen-space rod geometry. The butt stays at the left edge; the same tip
-- drives the last rod segment, guide ring and the start of the fishing line.
function Fishing:tip(tank,now)
  local rest_x,rest_y=rest_tip(self.rod_length)
  if self.phase=="idle" then return rest_x,rest_y,5 end
  local y=math.max(8,math.min(47,tank:surface(butt_x+self.rod_length)-14))
  local x=butt_x+math.sqrt(self.rod_length^2-(butt_y-y)^2)
  local age=math.max(0,now-self.started)
  if self.phase=="cast" then
    local backswing_y=math.max(2,rest_y-5)
    if age<.15 then
      local p=ease(age/.15)
      return mix(self.cast_from_x,rest_x-10,p),mix(self.cast_from_y,backswing_y,p),5+2*p
    end
    local p=clamp((age-.15)/.56)
    local flex=math.sin(math.pi*p)
    return mix(rest_x-10,x,ease(p)),mix(backswing_y,y,ease(p))+7*flex,7+7*flex
  elseif self.phase=="lift" or self.phase=="retrieve" then
    local p=ease(clamp(age/.38))
    return mix(self.tip_from_x,rest_x,p),mix(self.tip_from_y,rest_y,p),mix(self.bend_from,5,p)+7*math.sin(math.pi*p)
  end
  return x,y+.6*self:tug(now),7
end

function Fishing:press(tank,now)
  if tank.config.fishing~=1 then return end
  tank.last_interaction = now
  if self.phase=="idle" then
    self.cast_from_x,self.cast_from_y=rest_tip(self.rod_length)
    self.rod_length=math.random(130,185)
    self.line_length=math.random(75,155)
    self.x,self.y=self.cast_from_x+6*math.sin(self.swing),self.cast_from_y+6*math.cos(self.swing)
    self.phase,self.started="cast",now
    self.bait_wet=false
  elseif (self.phase=="hooked" or self.phase=="empty") and self.fish and now>=self.bitten and now<=self.deadline then
    self.tip_from_x,self.tip_from_y,self.bend_from=self:tip(tank,now)
    self.from_x,self.from_y=self:position(self.fish,now)
    self.phase,self.started="lift",now
    self.air_x,self.air_y=self.from_x,self.from_y
    self.exit_y=tank:surface(self.x)
    self.peak_y=math.max(self.fish.species.half_height+1,self.exit_y-self.fish.species.half_height-9)
    self.scale=1
    self.fish.respawn_at=now+flight_time+respawn_delay
    self.has_absences=true
    for i,f in ipairs(tank.fish) do
      if f==self.fish then table.remove(tank.fish,i);break end
    end
  elseif self.phase~="lift" and self.phase~="retrieve" then
    self.tip_from_x,self.tip_from_y,self.bend_from=self:tip(tank,now)
    self.from_x=self.x
    self.with_bait=self.phase~="empty" and self.phase~="hooked"
    self.phase,self.started,self.from_y,self.fish="retrieve",now,self.y,nil
  end
end

function Fishing:restock(tank,now)
  self.has_absences=false
  for i,old in ipairs(tank.stock) do
    if old.respawn_at and now>=old.respawn_at then
      local side=math.random(2)==1 and 1 or -1
      local kind=old.species
      local depth=math.min(tank.bottom-kind.half_height-3,math.max(tank:surface(160)+kind.half_height+8,old.home_depth+math.random(-12,12)))
      local f={id=old.id,species=kind,breed=old.breed,group=old.group,image=old.image,poses=old.poses,color=old.color,
        x=side==1 and -kind.half_width-3 or 320+kind.half_width+3,y=depth,home_depth=depth,home_x=old.home_x,depth=depth,
        direction=side,facing=side,entering=side,speed=old.cruise_speed,cruise_speed=old.cruise_speed,vx=side*32,vy=0,
        turn_step=old.turn_step and side*3,phase=math.random()*6.28,swim_phase=math.random()*6.28,
        next_course=now+4,next_bite=now,spark=0,
        growth=old.growth,satiety=old.satiety,starve_for=old.starve_for,scale=old.scale,
        temper=old.temper,sleeping=false,sleep_until=0,next_sleep=now+math.random(25,90),
        death_at=old.death_at,next_dash=old.next_dash,dash_until=0,dash_dir=side,
        bonk=0,next_bonk=old.next_bonk}
      tank.stock[i]=f;tank.fish[#tank.fish+1]=f
    elseif old.respawn_at then self.has_absences=true end
  end
end

local function visit_bait(self,tank,now)
  local best=math.huge
  for _,f in ipairs(tank.fish) do
    if not f.entering and not f.sleeping and not tank.play_dead then
      local dx=math.abs(self.x-f.x)-(f.id=="jelly" and 0 or f.species.mouth or f.species.half_width-3)
      local dy=self.y-f.y-(f.species.mouth_y or 0)
      local score=math.sqrt(dx*dx+dy*dy)+math.random()*36
      if f==self.last_visitor then score=score+48 end
      if score<best then best,self.fish=score,f end
    end
  end
  if self.fish then
    self.side=self.fish.x<self.x and 1 or -1
    self.give_up=now+math.max(2.8,math.min(6,best/38+2))
  end
end

function Fishing:advance(tank,now,dt)
  self:swing_step(tank,dt)
  local phase=self.phase
  local dx,dy=math.sin(self.swing),math.cos(self.swing)
  local tip_x,tip_y=self:tip(tank,now)
  if phase=="idle" then self.x,self.y=tip_x+6*dx,tip_y+6*dy;return end
  local length=self.line_length
  local tier=difficulty[tank.config.difficulty]
  if phase=="cast" then
    local t=clamp((now-self.started-.12)/.70)
    length=mix(6,length,ease(t))
    self.x=tip_x+9*math.sin(math.pi*t)+dx*length
    self.y=tip_y+dy*length
    if tank.neon_water and not self.bait_wet and self.y>=tank:surface(self.x) then
      self.bait_wet=true
      tank:disturb_surface(self.x,38)
    end
    if t==1 then self.phase,self.visit="wait",now+tier.first_wait+tier.wait*math.random(7,17)/10 end
  elseif phase=="wait" or phase=="hooked" or phase=="empty" then
    local tug=self:tug(now)
    self.x=tip_x+dx*length-(self.side or 0)*tug*.42
    self.y=tip_y+dy*length+tug
    if phase=="empty" then return end
    if phase=="hooked" and now>self.deadline then self.phase="empty";return end
    if phase=="wait" and self.fish and now>=self.give_up then
      self.last_visitor,self.fish,self.visit=self.fish,nil,now+.35*tier.wait
    end
    if phase=="wait" and not self.fish and now>=self.visit and #tank.fish>0 then
      visit_bait(self,tank,now)
    end
    if self.fish then self.fish.target,self.fish.bite_side=self,self.side end
  elseif phase=="retrieve" then
    local t=clamp((now-self.started)/.38)
    self.x,self.y=mix(self.from_x,tip_x+6*dx,ease(t)),mix(self.from_y,tip_y+6*dy,ease(t))
    if t==1 then self:reset() end
  elseif phase=="lift" then
    local t=now-self.started
    local crest_x=self.from_x-13
    if t<.48 then
      local u=1-(1-clamp(t/.48))^2
      self.air_x,self.air_y=mix(self.from_x,crest_x,u),mix(self.from_y,self.peak_y,u)
    else
      local u=clamp((t-.48)/(flight_time-.48))
      self.air_x=mix(crest_x,counter_x(self.count),ease(u))
      self.air_y=mix(self.peak_y,10,ease(u))-5*math.sin(math.pi*u)
      self.scale=mix(1,.12,ease(u))
      if u>=1 then
        self.count=self.count+1
        self.fish.respawn_at=now+respawn_delay
        self:reset();return
      end
    end
    if not self.splash_at and self.air_y<=self.exit_y then
      self.splash_at,self.splash_x,self.splash_y=now,self.air_x,self.exit_y
      if tank.neon_water then tank:disturb_surface(self.air_x,-48) end
    end
  end
end

function Fishing:contact(tank,now,mouth_offset)
  if self.phase~="wait" or not self.fish then return end
  -- Also let a passing fish take the bait if its visible mouth reaches it.
  local closest,dist=nil,8*8
  for _,f in ipairs(tank.fish) do
    if not f.sleeping and not tank.play_dead then
    local facing=f.turn_step and f.turn_step/3 or f.facing
    local dx=f.x+facing*mouth_offset(f)-self.x
    local dy=f.y+(f.species.mouth_y or 0)-self.y
    local d=dx*dx+dy*dy
    if not f.entering and d<=dist then closest,dist=f,d end
    end
  end
  if not closest then return end
  local tier=difficulty[tank.config.difficulty]
  if math.random()<(.77+.05*tank.config.hunger)*tier.interest then
    self.fish,self.side=closest,closest.facing
    self.phase,self.bitten,self.deadline="hooked",now,now+tier.window
    self.splash_at=nil
  else
    self.last_visitor,self.fish,self.visit=closest,nil,now+tier.wait*math.random(7,15)/10
  end
end

function Fishing:position(f,now)
  if self.phase=="lift" and self.fish==f then return self.air_x,self.air_y end
  if self.phase=="hooked" and self.fish==f and now then
    local tug=self:tug(now)
    local follow=ease(clamp((now-self.bitten)/.09))
    return mix(f.x,self.x-visible_nose(f)+self.side*.45*tug,follow),mix(f.y,self.y-1-(f.species.mouth_y or 0),follow)
  end
  return f.x,f.y
end

local function line(canvas,x1,y1,x2,y2,color,opacity,width)
  lv_canvas_draw_line(canvas,math.floor(x1+.5),math.floor(y1+.5),math.floor(x2+.5),math.floor(y2+.5),color,opacity,width or 1)
end
local function ring(canvas,x,y,r,color,opacity,width)
  lv_canvas_draw_arc(canvas,math.floor(x+.5),math.floor(y+.5),r,0,360,color,opacity,width)
end

local function draw_string(canvas,tx,ty,lx,ly,bow)
  if math.abs(bow)<.6 then line(canvas,tx,ty,lx,ly,0xB9DBDD,205);return end
  local points={}
  for i=0,4 do
    local t=i/4
    points[2*i+1]=math.floor(mix(tx,lx,t)+4*t*(1-t)*bow+.5)
    points[2*i+2]=math.floor(mix(ty,ly,t)+.5)
  end
  lv_canvas_draw_line(canvas,points,5,{color=0xB9DBDD,opa=205,width=1})
end

-- Two mouthfuls, using warm crumbs against a cool outline on either backdrop.
local crumbs={{13,-9,2},{-9,-8,1},{15,4,2},{-11,5,1},{4,10,1}}
local function draw_bite(canvas,style,x,y,side,age)
  for burst=0,1 do
    local t=(age-burst*.23)/.42
    if t>=0 and t<1 then
      local fade=math.floor(242*(1-t*t))
      local spread=.24+.9*t
      for i,v in ipairs(crumbs) do
        local px=x+side*(v[1]*spread+2*burst)
        local py=y+v[2]*spread+6*t*t
        ring(canvas,px,py,v[3],i%2==0 and 0xE8A052 or 0xFFDE8B,fade,v[3])
      end
      if style~=1 then
        -- Small bubbles escape the mouth behind the cloud of food.
        ring(canvas,x-side*(6+5*t),y-5-14*t,2,0xDBF8FF,fade,1)
        ring(canvas,x+side*(5+3*t),y-5-10*t,1,0xAAE2EF,fade,1)
      else
        local r=math.floor(7+5*t)
        for _,start in ipairs({28,207}) do
          lv_canvas_draw_arc(canvas,math.floor(x+.5),math.floor(y+.5),r,start,start+51,0x83E2F2,fade,1)
        end
      end
    end
  end
end

function Fishing:draw(canvas,tank)
  local phase=self.phase
  local tx,ty,bend=self:tip(tank,tank.time)
  if tank.config.style~=1 then
    local last=tank:surface(0)
    for sx=16,320,16 do
      local y=tank:surface(sx);line(canvas,sx-16,last,sx,y,0x8BCBCD,122);last=y
    end
  end
  local function pole(t)
    return mix(butt_x,tx,t),mix(butt_y,ty,t)-4*bend*t*(1-t)
  end
  local px,py=pole(0)
  for i=1,9 do
    local sx,sy=pole(i/9)
    line(canvas,px,py,sx,sy,i<=1 and 0xB38052 or i<=4 and 0xC5A074 or 0xE7D4AF,255,i==1 and 4 or i<=4 and 2 or 1)
    px,py=sx,sy
  end
  local rx,ry=pole(.10)
  ring(canvas,rx,ry+3,3,0x8DA7B0,255,1)
  ring(canvas,tx,ty,1,0xDACBAD,255,1)
  local lx,ly=self.x,self.y
  if phase=="idle" then lx,ly=tx+6*math.sin(self.swing),ty+6*math.cos(self.swing) end
  if phase=="lift" then
    local age=tank.time-self.started
    local mouth=visible_nose(self.fish)
    if age<.48 then lx,ly=self.air_x+mouth,self.air_y
    else
      local u=ease(clamp((age-.48)/.22))
      lx,ly=mix(self.from_x-13+mouth,tx,u),mix(self.peak_y,ty+5,u)
    end
  end
  local tug=self:tug(tank.time)
  local bow=phase=="lift" and 0 or (ly-ty)*(.14*self.swing+.038*self.swing_speed)*(1-.09*tug)
  draw_string(canvas,tx,ty,lx,ly,math.max(-12,math.min(12,bow)))
  if phase=="idle" or phase=="cast" or phase=="wait" or phase=="hooked" or (phase=="retrieve" and self.with_bait) then
    local radius=5-math.floor(tug/3.5)
    ring(canvas,lx,ly,radius,0xD79450,255,radius)
    ring(canvas,lx,ly,radius-1,0xA56533,255,2)
    line(canvas,lx-2,ly-1,lx+1,ly-radius+2,0xFFE3A1,255)
    if phase=="hooked" then
      draw_bite(canvas,tank.config.style,lx,ly,self.side,tank.time-self.bitten)
    end
  end

  if phase=="lift" and self.splash_at then
    local t=tank.time-self.splash_at
    if t>=0 and t<.44 then
      for i,v in ipairs({-32,-16,7,22,35}) do
        local rise=-(34+(i*11)%20)*t+105*t*t
        if rise<1 then
          local dx,dy=self.splash_x+v*t,self.splash_y+rise
          line(canvas,dx,dy,dx+v*.025,dy-1,0xB9F2FF,math.floor(235*(1-t/.48)))
        end
      end
    end
  end
  local count=tostring(self.count)
  local left=314-#count*8-20
  lv_canvas_draw_line(canvas,{left,10,left+4,7,left+9,7,left+13,10,left+9,13,left+4,13,left,10},7,{color=0xB5E3E4,width=1})
  lv_canvas_draw_line(canvas,{left+1,10,left-3,7,left-3,13,left+1,10},4,{color=0xB5E3E4,width=1})
  line(canvas,left+9,9,left+10,9,0xFFF0BD,255)
  lv_canvas_draw_text(canvas,left+17,2,320-left-17,count,{font_size=14,color=0xDCF2ED})
end
return Fishing
