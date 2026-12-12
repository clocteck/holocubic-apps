local Water = {}
Water.__index = Water

local sin, exp, sqrt = math.sin, math.exp, math.sqrt
local abs, floor, min, max = math.abs, math.floor, math.min, math.max
local TAU = math.pi*2
local MAX_PARTICLES = 27
local roots = {{14,217},{35,219},{145,221},{278,217},{305,222}}
local guide = {
  {tail=16, lift=2, tint=0xE17DBA, glow=.58},
  {tail=16, lift=1, tint=0xD9F587, glow=1},
  {tail=16, lift=7, tint=0xF4B684, glow=.32},
  {tail=17, lift=3, tint=0xC7AAFF, glow=.72},
  {tail=16, lift=3, tint=0x9BF3BF, glow=.43},
  {tail=10, lift=8, tint=0xFFC67C, glow=.56},
  {tail=13, lift=1, tint=0xE5DB6A, glow=.48},
  {tail=9, lift=12, tint=0xB7AAFF, glow=.84},
  {tail=17, lift=3, tint=0x85DDFD, glow=.8},
  {tail=11, lift=8, tint=0xF587AB, glow=.49},
}
local neon_tints = {
  0xFF75C7, 0xE5FF62, 0xFFA65E, 0xB5A1FF, 0x67FFB1,
  0xFFBD67, 0xFFEA71, 0xA5A6FF, 0x60E5FF, 0xFF7FAD,
}

local function dim(color, amount)
  local r = floor(((color >> 16) & 255)*amount)
  local g = floor(((color >> 8) & 255)*amount)
  local b = floor((color & 255)*amount)
  return (r << 16) | (g << 8) | b
end

function Water.new()
  return setmetatable({particles={}, rising={}, vent=0}, Water)
end

local function emit(self, p)
  local particles = self.particles
  if #particles == MAX_PARTICLES then
    local oldest_wake
    for i, particle in ipairs(particles) do
      if not particle.bubble then oldest_wake=i; break end
    end
    if not oldest_wake and not p.bubble then return end
    table.remove(particles,oldest_wake or 1)
  end
  particles[#particles+1] = p
end

local function step_particles(particles,now,dt,flow)
  for i=#particles,1,-1 do
    local p = particles[i]
    local age = now-p.at
    if age >= p.life or p.x < 4 or p.x > 315 or p.y > 229 or p.y <= 15 then
      table.remove(particles,i)
    elseif p.fish and age<p.follow then
      local blend=1-exp(-dt*12)
      local target_x=p.fish.x+p.fish.face*p.offset+flow*age*14
      local target_y=p.fish.y-(p.fish.bob or 0)+p.lift-age*(p.trail and 12 or 21)
      p.x=p.x+(target_x-p.x)*blend
      p.y=p.y+(target_y-p.y)*blend
      p.vx=p.fish.vx*.32
    else
      p.fish=nil
      p.x = p.x+(p.vx+flow*(p.bubble and 55 or 28)+sin(age*5+p.phase)*p.wobble)*dt
      if p.bubble then
        -- Bubbles drift up the glass once the current carries them against a wall.
        p.x=min(314,max(5,p.x))
      end
      p.y = p.y+p.vy*dt
      p.vx = p.vx*exp(-dt*(p.bubble and 1.5 or 2.4))
    end
  end
end

function Water:step(now, dt, flow)
  step_particles(self.particles,now,dt,flow)
  step_particles(self.rising,now,dt,flow)
end

function Water:ambient(now, decor, population)
  population=population or 1
  if population<1 or #self.rising>=(population+2)//3 then return end
  if now<(self.vent_at or 0) then return end
  self.vent=self.vent+1
  local vent=self.vent
  local source=roots[(vent-1)%#roots+1]
  if vent%4==0 or vent%5==0 then
    for _,id in ipairs(decor or {}) do
      if vent%4==0 and id==4 then source={196,216}; break end
      if vent%5==0 and id==3 then source={63,215}; break end
    end
  end
  local radius=1+(vent+1)%4
  self.rising[#self.rising+1]={
    x=source[1]+sin(vent*1.55)*5+3,y=source[2]-4,
    vx=sin(vent*.77+1)*6,vy=-(30+radius*5),
    at=now,life=3.15+(vent%5)*.23,phase=vent*.88+1,
    size=radius+1,wobble=3+radius*.85,bubble=true,plant=true,
  }
  self.vent_at=now+9.8-population*.84+(vent%5)*.12
end

local function fish_bubbles(self,fish,id,theme,now,mouth,count)
  for i=1,count do
    local offset=(mouth and theme.tail*.83 or -theme.tail)-(i-1)*4
    local lift=mouth and -4+i or theme.lift+i
    emit(self,{x=fish.x+fish.face*offset,y=fish.y-(fish.bob or 0)+lift,vx=fish.vx*.2,vy=-29-i*6,
      at=now,life=1.95+i*.32,phase=id+i+now,bubble=true,size=(i+id)%3+2,wobble=3.2,
      fish=fish,offset=offset,lift=lift,follow=(mouth and .24 or .47)+(i-1)*.06,trail=not mouth})
  end
end

function Water:swim(fish, id, stage, now, population)
  population=population or 1
  local theme = guide[id]
  local speed = sqrt(fish.vx^2+fish.vy^2)
  fish.stroke = fish.stroke or id*.17%1

  if speed > 7.5 and abs(fish.turn) > .68 and now >= (fish.next_wake or 0) then
    local kick = min(1, speed/59)
    local tail = theme.tail*(.92+stage*.19)
    local tint = theme.glow + stage*.13
    local py = fish.y+theme.lift-sin(fish.stroke*TAU)*2
    emit(self,{x=fish.x-fish.face*tail,y=py,vx=-fish.face*(6+kick*17)-fish.vx*.12,
      vy=-fish.vy*.17, at=now,life=.59+tint*.47+kick*.26,phase=id+now*4,
      face=fish.face, id=id, color=theme.tint, light=tint*(.15+kick*.61),
      size=2+kick*12, slope=-fish.vy*.09,wobble=2.8})
    fish.next_wake = now+.47-kick*.26
  end

  local fresh_bite = fish.bite and fish.bite ~= fish.bubbled_bite
  local strong_stroke = speed>25+(10-population)*1.35 and (fish.kick or 1)>.48 and
                       now>=(fish.next_bubble or id*.23)
  if not fish.next_spit or now-fish.next_spit>3 then
    fish.next_spit=now+.42+id*.24
  end
  if fresh_bite or now>=fish.next_spit then
    fish_bubbles(self,fish,id,theme,now,true,fresh_bite and population>=3 and 2 or 1)
    fish.next_spit=now+5.35-population*.31+(id%4)*.34
  end
  if strong_stroke and not fresh_bite then fish_bubbles(self,fish,id,theme,now,false,1) end
  if fresh_bite or strong_stroke then
    fish.bubbled_bite, fish.next_bubble = fish.bite, now+3.0-population*.14+id*.07
  end
end

function Water:clear()
  self.particles,self.rising,self.vent_at = {},{},nil
end

local function draw_light_wake(g,p,fade,theme)
  local bright = p.light*fade^2
  if bright <= .11 then return end
  local x,y,side = p.x,p.y,p.face
  local length = 1+floor(min(1,bright)*3)
  if theme=="neon" then
    local tint = neon_tints[p.id]
    g:rect(x-(side>0 and length-1 or 0),y,length,1,dim(tint,min(1,bright+.22)))
    if bright>.24 then
      local rim = max(1,length-1)
      g:rect(x-side-(side>0 and rim-1 or 0),y+1,rim,1,dim(tint,bright*.46))
    end
  else
    length=min(3,length)
    g:rect(x-(side>0 and length-1 or 0),y,length,1,dim(0x9FDCF3,min(.62,bright*.66)))
    if p.id%4==0 and bright>.43 then
      g:rect(x-side*(length+1),y-1,1,1,dim(0xCEBFFF,bright*.53))
    end
  end
end

local function draw_particles(particles,g,now,color,theme)
  for _, p in ipairs(particles) do
    local age = now-p.at
    local fade = max(0,1-age/p.life)
    if p.bubble then
      local shine = min(1,age*7)*min(1,fade*2.55)
      local c = dim(color,shine*(p.plant and .74 or .93))
      local x, y, size = p.x, p.y, p.size
      g:rect(x,y-1,size,1,c)
      g:rect(x-1,y,1,size,c)
      g:rect(x+size,y+1,1,max(1,size-1),c)
      g:rect(x,y+size,size,1,dim(color,shine*.45))
      if shine > .22 then g:rect(x,y-1,1,1,dim(0xD6F8FC,shine)) end
    elseif theme=="neon" or theme=="crystal" then
      draw_light_wake(g,p,fade,theme)
    else
      local x, y = p.x, p.y
      local length = max(2,floor(p.size*(.65+age*.60)))
      local bright = p.light*fade^1.4
      local side = p.face
      local leading = x-(side>0 and length or 0)
      g:rect(leading,y,length,1,dim(0x91D2CB,fade*.49))
      if bright > .11 then
        local back = x-side*(length+2)
        local tail = max(1,floor(length*.46))
        g:rect(back-(side>0 and tail or 0),y+p.slope+sin(p.phase+age*5)*2,
          tail,1,dim(p.color,bright*.72))
        g:rect(leading,y+1,length,1,dim(p.color,bright*.29))
        if bright > .24 then
          local core = max(2,floor(length*.51))
          g:rect(x-(side>0 and core or 0),y,core,1,dim(p.color,min(1,bright*1.3)))
          g:rect(x-side*3,y-1,2,1,dim(p.color,bright*.48))
        end
      end
    end
  end
end

function Water:draw(g,now,theme)
  local color=theme=="crystal" and 0x9BDCFC or theme=="neon" and 0x50F5DD or 0x74E2DB
  draw_particles(self.rising,g,now,color,theme)
  draw_particles(self.particles,g,now,color,theme)
end

return Water
