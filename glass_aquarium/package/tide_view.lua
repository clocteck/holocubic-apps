local TideView = {}
local abs, min, max = math.abs, math.min, math.max
local sin, cos, pi, floor, sqrt = math.sin, math.cos, math.pi, math.floor, math.sqrt

local inks = {
  shallow={dim=0x386F68, water=0x6EC2AE, bright=0xA8FFE0},
  crystal={dim=0x416184, water=0x88BFE4, bright=0xE1F8FF},
  neon={dim=0x405887, water=0x539EBA, bright=0x7BFBEF},
}
local gold=0xFFF2AE
local SETTLE, TOP, LOWER, OPEN = .16, .50, .71, 1.10
local SWIM_OUT = .46

function TideView.shell(g,game,now,theme)
  local mask=game.state.tide_visitors or 0
  if mask==0 then return end
  g:center("tide_shell_"..theme,214,211)
  for i=1,3 do
    if mask & (1 << (i-1)) ~= 0 then
      g:center("tide_petal_"..theme.."_"..i,214,211)
    end
  end
end

local function prefix(theme,fish)
  return (theme=="shallow" and "" or theme.."_").."p"..fish.id.."_"..fish.stage.."_"
end

local function fish_draw(g,theme,fish,time,x,y)
  local suffix=(fish.face<0 and "l" or "r")..floor(time*7)%4
  g:center(prefix(theme,fish)..suffix,x,y)
end

local function current(g,net,ink)
  local vx,vy=net.net_velocity,net.net_vertical_velocity or 0
  local speed=sqrt(vx*vx+vy*vy)
  if speed<15 then return end
  local dx,dy=vx/speed,vy/speed
  local length=3+floor(min(1,speed/148)*5)
  local horizontal=abs(vx)>=abs(vy)
  for i=1,3 do
    local spread=(i-2)*6
    local x=net.net_x-dx*(32+i*4)-dy*spread
    local y=net.net_y-dy*(28+i*3)+dx*spread
    g:rect(x,y,horizontal and length or 1,horizontal and 1 or length,i==1 and ink.water or ink.dim)
  end
end

local function aim(g,fish,now)
  local width=fish.stage==2 and 27 or 23
  local height=fish.stage==2 and 15 or 12
  local blink=sin(now*11)>.08 and gold or 0xD6B760
  for _,side in ipairs({-1,1}) do
    for _,vertical in ipairs({-1,1}) do
      local x=fish.x+side*width
      local y=fish.y+vertical*height
      g:rect(x+(side<0 and 0 or -3),y,4,1,blink)
      g:rect(x,y+(vertical<0 and 0 or -3),1,4,blink)
    end
  end
end

local function net_body(g,x,y)
  g:center("tide_net_body",x,y+14)
end

local function net_rim(g,x,y,lit)
  g:center(lit and "tide_net_hot" or "tide_net_idle",x,y+14)
end

local function ease(age,from,to)
  local progress=min(1,max(0,(age-from)/(to-from)))
  return progress*progress*(3-2*progress)
end

local function lift(age)
  return 26*(ease(age,SETTLE,TOP)-ease(age,LOWER,OPEN))
end

local function ringlets(g,x,y,age,ink)
  local strength=min(1,age/.12)
  for i=0,7 do
    local angle=i*pi/4
    local radius=22+strength*9+(i%2)*2
    g:rect(x+cos(angle)*radius,y+sin(angle)*radius*.35,2,1,
      strength>.7 and ink.dim or ink.water)
  end
end

local function draining_water(g,x,rest_y,age,ink)
  for i=1,4 do
    local start=.29+(i-1)*.082
    local elapsed=age-start
    if elapsed>=0 and elapsed<.44 then
      local y=rest_y-lift(start)+4+elapsed*(19+elapsed*86)
      local side=i%2==0 and 1 or -1
      local px=x+side*(19+i+elapsed*8)
      g:rect(px,y,1,elapsed<.22 and 2 or 1,elapsed<.28 and ink.bright or ink.dim)
    end
  end
end

local function release(g,theme,t,now,ink)
  local fish=t.caught
  local age=max(0,now-t.caught_at)
  local net_y=t.net_y-lift(age)
  local opening=age>=OPEN
  net_body(g,t.net_x,net_y)
  if opening then
    net_rim(g,t.net_x,net_y,false)
    local exit=min(1,(age-OPEN)/SWIM_OUT)
    if exit<1 then
      local x=t.net_x+fish.face*65*exit^1.36
      local y=net_y+15-24*ease(exit,0,.53)+5*exit
      fish_draw(g,theme,fish,now,x,y)
    end
  else
    local tuck=ease(age,0,SETTLE)
    local x=t.net_x+(fish.x-t.net_x)*(1-tuck)
    local y=net_y+15+(fish.y-t.net_y-15)*(1-tuck)
    fish_draw(g,theme,fish,t.caught_at,x,y)
    g:center("tide_net_mesh",t.net_x,net_y+14,210*tuck)
    net_rim(g,t.net_x,net_y,true)
  end
  draining_water(g,t.net_x,t.net_y,age,ink)
  if age<.19 then
    ringlets(g,t.net_x,t.net_y,age,ink)
  elseif age>=1.02 and age<1.23 then
    ringlets(g,t.net_x,t.net_y+3,age-1.02,ink)
  end
  return opening
end

local function play(g,game,now,theme,ink)
  local t=game.tide
  g:center("tide_title",160,25)
  if t.caught_at then
    local opening=release(g,theme,t,now,ink)
    g:center("tide_caption_plate",160,215,230)
    g:center(opening and "tide_release" or "tide_caught",160,215)
    return
  end
  local seconds=min(20,max(0,math.ceil(t.deadline-now)))
  g:center("tide_time_"..seconds,266,26)
  g:center("tide_lifts_"..t.attempts_left,61,26)
  local age=t.scoop_at and now-t.scoop_at or 1
  local bounced=age<.4
  local net_y=t.net_y-(bounced and sin(age/.4*pi)*16 or 0)
  current(g,t,ink)
  net_body(g,t.net_x,net_y)
  for _,fish in ipairs(t.fish) do fish_draw(g,theme,fish,now,fish.x,fish.y) end
  net_rim(g,t.net_x,net_y,t.target~=nil)
  if t.target then aim(g,t.target,now) end
  local hint=bounced and "tide_whiff" or t.target and "tide_raise" or "tide_move"
  g:center("tide_caption_plate",160,215,230)
  g:center(hint,160,215)
  g:center("knock_back",278,228)
end

local function practice(g,training,ink)
  if training.maxed then
    g:center("tide_maxed",160,176)
    return
  end
  g:center(training.evolved and "tide_advance" or "tide_practice",160,162)
  local pitch,width=17,12
  local x=160-((training.goal-1)*pitch+width)/2
  for i=1,training.goal do
    g:rect(x+(i-1)*pitch,177,width,3,i<=training.points and gold or ink.dim)
  end
  g:center("tide_score_"..training.points.."_"..training.goal,160,193)
end

local function result(g,game,theme,ink)
  local t=game.tide
  if t.result=="caught" then
    local fish=t.caught
    g:center("tide_caught",160,29)
    g:center(prefix(theme,fish).."hero",160,85)
    g:center("name"..fish.id.."_"..fish.stage,160,144)
    if t.training then practice(g,t.training,ink) end
  else
    g:center("tide_missed",160,49)
    net_body(g,160,105)
    net_rim(g,160,105,false)
    g:center("tide_again",160,174)
  end
  g:rect(105,210,110,1,ink.dim)
  g:center(t.training and t.training.evolved and "tide_evolve_home" or "home_back",160,226)
end

function TideView.draw(g,game,now,theme)
  local ink=inks[theme]
  if game.scene=="tide_result" then result(g,game,theme,ink)
  else play(g,game,now,theme,ink) end
end

return TideView
