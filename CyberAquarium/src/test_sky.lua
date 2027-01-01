-- SPDX-License-Identifier: GPL-3.0-only
-- Run from the repository root with Lua 5.3.
local dir="CyberAquarium/package/"
local A=dofile(dir.."aquarium.lua")
local cfg={}
for k,v in pairs(A.defaults) do cfg[k]=v end
assert(cfg.sky==0 and cfg.clock_face==1)
cfg.sky,cfg.clock_face=nil,nil
local upgraded=assert(A.saved_config(cfg))
assert(upgraded.sky==0 and upgraded.clock_face==1)
cfg.clock_face=1
cfg.sky=2
assert(not A.valid(cfg))
local prefs={weather_address="New York",language="zh-CN",temperature_unit="C",timezone="EST5EDT"}
local calls,draws={},{}
local cache
file={getcontents=function(path) if path:find("weather-cache",1,true) then return cache end; return prefs end,putcontents=function(path,v)cache=v end}
sjson={encode=function(c)return c end,decode=function(v)
  if type(v)=="table" then return v end
  if v=="city" then return {code=200,location={{id="ABC",name="纽约"}}} end
  if v=="weather" then return {code="200",now={temp="0",text="小雪"}} end
  error("bad response")
end}
zlib={gunzip=function(s)return s:sub(3) end}
local today={year=2026,mon=12,day=31,hour=0,min=4}
time={getlocal=function()return today end,settimezone=function(z)assert(z==prefs.timezone)end}
http={cubicserver={get=function(path,headers,cb) calls[#calls+1]={path,cb} end}}
local font_path
function lv_font_load(path)
  local name=assert(path:match("^/sd/apps/Tank2/font/(.+)$"))
  assert(io.open(dir.."font/"..name,"rb")):close()
  font_path=name
  return 42
end
function lv_font_free(f) assert(f==42) end
function lv_canvas_draw_text(canvas,x,y,w,text,style) draws[#draws+1]=text end
local s=dofile(dir.."sky.lua").new("/sd/apps/Tank2")
s:update(0)
assert(calls[1][1]:find("cities?location=New%20York&",1,true))
calls[1][2](200,"city")
assert(calls[2][1]:find("now?location=ABC&unit=m&lang=zh",1,true))
calls[2][2](200,"\31\139weather")
s:update(2)
local reload=dofile(dir.."sky.lua").new("/sd/apps/Tank2")
reload:update(0)
assert(reload.view.weather=="cached" and reload.view.detail:find("纽约") and #calls==2)
reload:close()
s:draw(1)
assert(draws[2]=="00:04" and draws[4]=="2026年12月31日   星期四" and draws[6]=="纽约   小雪  0°C")
today={year=2027,mon=1,day=1,hour=0,min=4}
s:update(3)
assert(s.view.date=="2027年1月1日   星期五")
today={year=2024,mon=2,day=29,hour=0,min=4}
s:update(5)
assert(s.view.date=="2024年2月29日   星期四")
local rows={}
local draw=lv_canvas_draw_text
lv_canvas_draw_text=function(c,x,y,w,text)rows[text]=y end
for style=1,4 do
  for h=8,92,4 do
    rows={}
    s:draw(1,{waterline=h,config={style=style,fishing=h%3},neon_water=style==4,surface=function()return h end})
    assert(rows[s.view.date]==5 and rows[s.view.detail]==35)
  end
end
lv_canvas_draw_text=draw
prefs.temperature_unit,prefs.time_format="F","12"
s:update(16)
assert(#calls==2 and s.view.clock=="12:04 AM" and s.view.detail:find("32°F"))
s:update(901)
assert(#calls==3)
prefs.weather_address="London"
s:update(920)
assert(not s.view.detail:find("纽约") and calls[4][1]:find("London"))
calls[3][2](200,"weather")
s:update(1011)
calls[4][2](200,"city")
assert(#calls==4 and not s.temp)
prefs.weather_location_address,prefs.weather_city_lang,prefs.weather_city,prefs.weather_location_id="London","zh-CN","伦敦","ABC123"
s:update(1030)
assert(calls[5][1]:find("location=ABC123"))
calls[5][2](200,"broken")
s:update(1091)
assert(#calls==6 and not s.temp)
s:close()
calls[6][2](200,"weather")
assert(not s.temp)
-- A matching cache is valid for less than one hour only.
prefs.weather_address="New York"
prefs.weather_location_address=nil
local Sky=dofile(dir.."sky.lua")
local epoch=1800000000
time.get=function()return epoch end
cache.at=epoch-3599
local retry=Sky.new("/sd/apps/Tank2")
retry:update(0)
assert(retry.view.detail:find("32°F"))
retry:update(1)
assert(not retry.view.detail:find("32°F"))
retry:close()
local count=#calls
prefs.weather_address=""
for tag,expected in pairs({
  ["zh-CN"]="星期四",["zh-TW"]="星期四",ja="木曜日",
  en="Thursday",de="Donnerstag",unknown="Thursday"
}) do
  prefs.language=tag
  local clock=Sky.new("/sd/apps/Tank2")
  clock:update(0)
  local subset=({["zh-CN"]="zh_cn",["zh-TW"]="zh_tw",ja="ja"})[tag] or "latin"
  assert(font_path=="weather_ui_"..subset.."_16.bin")
  assert(clock.view.date:find(expected) and clock.view.detail=="")
  clock:close()
end
assert(#calls==count)
print("PASS location, cached ID, gzip, clock, units, location change, timeout, retry and close")

local tide=dofile(dir.."tide.lua")
local tank={time=1,surface=function(_,x) return 60+math.sin(x/70)*20 end}
local lines=0
function lv_canvas_draw_line(canvas,p,n,style)
  assert(n>1 and style.opa<=71)
  for i=1,n*2,2 do
    assert(p[i]>=0 and p[i]<320 and p[i+1]>tank:surface(p[i])+5 and p[i+1]<=202)
  end
  lines=lines+1
end
for _,clock in ipairs({"01:23","14:56","17:89","--:--","12:08 PM"}) do
  lines=0
  tide.draw(1,tank,clock,true)
  assert(lines>=6)
end
print("PASS Tide digits, colon, unsynced clock, bounds and opacity")
