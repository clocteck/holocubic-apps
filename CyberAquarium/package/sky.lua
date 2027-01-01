-- SPDX-License-Identifier: GPL-3.0-only
-- All file and network work happens outside the canvas frame.
local Sky={}
Sky.__index=Sky
local center=LV_TEXT_ALIGN_CENTER or 1
local clock_style={font_size=28,align=center,color=0xC1F4FF,opa=218}
local clock_shadow={font_size=28,align=center,color=0x001322,opa=185}
local fonts={zh="_zh_cn",["zh-hant"]="_zh_tw",ja="_ja",de="_latin",en="_latin"}

local function trim(s) return tostring(s or ""):match("^%s*(.-)%s*$") end
local function encode(s)
  return (s:gsub("([^%w%-%._~])",function(c) return string.format("%%%02X",c:byte()) end))
end
local function language(tag)
  tag=trim(tag):lower():gsub("_","-")
  if tag:match("^zh%-tw") or tag:match("^zh%-hant") or tag:match("^zh%-hk") or tag:match("^zh%-mo") then return "zh-hant" end
  if tag=="" or tag:match("^zh") then return "zh" end
  return fonts[tag:sub(1,2)] and tag:sub(1,2) or "en"
end

-- Bound the line on the 320px canvas, keeping complete UTF-8 glyphs.
local function shorten(s,width)
  local used,out=0,""
  for c in trim(s):gsub("%s+"," "):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    used=used+(#c==1 and 10 or 16)
    if used>width then return out..".." end
    out=out..c
  end
  return out
end

-- Compute the weekday from the local calendar, independent of the firmware's
-- wday convention and without converting local midnight back through UTC.
local month_offsets={0,3,2,5,0,3,5,1,4,6,2,4}
local zh_days={"日","一","二","三","四","五","六"}
local ja_days={"日","月","火","水","木","金","土"}
local en_days={"Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"}
local de_days={"Sonntag","Montag","Dienstag","Mittwoch","Donnerstag","Freitag","Samstag"}
local function calendar(t,lang)
  local y,m,d=tonumber(t.year),tonumber(t.mon or t.month),tonumber(t.day)
  if not y or not month_offsets[m] or not d or d<1 or d>31 then return "" end
  local a=m<3 and y-1 or y
  local day=(a+a//4-a//100+a//400+month_offsets[m]+d)%7+1
  if lang=="de" then return string.format("%02d.%02d.%04d   %s",d,m,y,de_days[day]) end
  if lang=="en" then return string.format("%04d-%02d-%02d   %s",y,m,d,en_days[day]) end
  local weekday=lang=="ja" and ja_days[day].."曜日" or "星期"..zh_days[day]
  return string.format("%04d年%d月%d日   %s",y,m,d,weekday)
end

function Sky.new(dir)
  return setmetatable({dir=dir,view={clock="--:--",date="",detail=""},next_tick=0,read_at=0,
    refresh_at=0,generation=0,style={align=center,color=0x7CE4EA,opa=226,font_size=16},
    date_style={align=center,color=0xC1F4FF,opa=220,font_size=16},
    shadow={align=center,color=0x001322,opa=200,font_size=16}},Sky)
end

function Sky:close()
  self.generation=self.generation+1
  if self.layer then lv_obj_del(self.layer.canvas_id);self.layer=nil end
  if self.font then lv_font_free(self.font);self.font=nil end
end

local function epoch()
  local ok,t=pcall(function() return time and time.get and time.get() or os.time() end)
  if ok and type(t)=="number" and t>1704067200 then return t end
end

function Sky:load_cache()
  local now=epoch()
  if not now or self.address=="" then return end
  local ok,c=pcall(function() return sjson.decode(file.getcontents(self.dir.."/weather-cache.json")) end)
  if not ok or type(c)~="table" or c.address~=self.address or c.lang~=self.lang
    or (self.cached~="" and c.id~=self.cached) or not tonumber(c.temp) or not tonumber(c.at) then return end
  local age=now-tonumber(c.at)
  if age<0 or age>=3600 then return end
  self.city,self.temp,self.condition=trim(c.city),tonumber(c.temp),trim(c.text)
  self.updated=self.now-age
  self.refresh_at=self.now+math.max(0,900-age)
  self.view.weather="cached"
end

function Sky:settings()
  local ok,d=pcall(function() return sjson.decode(file.getcontents("/sd/apps/settings.json")) end)
  if not ok or type(d)~="table" then return end
  self.twelve=tostring(d.time_format)=="12"
  self.unit=d.temperature_unit=="F" and "F" or "C"
  if time and time.settimezone and d.timezone and d.timezone~=self.zone then
    self.zone=d.timezone
    pcall(time.settimezone,self.zone)
  end
  local lang=language(d.language or d.locale or d.lang)
  local address=trim(d.weather_address or d.weatherAddress)
  local cached=address~="" and trim(d.weather_location_address or d.weather_location_raw)==address
  local id=cached and trim(d.weather_location_id) or ""
  if self.lang==lang and self.address==address and self.cached==id then return end
  if self.lang~=lang then
    if self.font then lv_font_free(self.font) end
    local loaded,font=pcall(lv_font_load,self.dir.."/font/weather_ui"..fonts[lang].."_16.bin")
    self.font=loaded and font or nil
    self.style.font_handle,self.shadow.font_handle,self.date_style.font_handle=self.font,self.font,self.font
  end
  self.lang,self.address,self.cached=lang,address,id
  self.generation=self.generation+1
  self.deadline,self.temp,self.condition,self.updated=nil,nil,nil,nil
  self.refresh_at=0
  self.city=cached and language(d.weather_city_lang)==lang and trim(d.weather_city) or ""
  self.id=id~="" and self.city~="" and id or nil
  if self.city=="" then self.city=address end
  self.view.weather=nil
  self:load_cache()
end

local function decode(body)
  if type(body)~="string" then return end
  if body:sub(1,2)=="\31\139" then body=zlib.gunzip(body) end
  return sjson.decode(body)
end

function Sky:refresh()
  self.refresh_at=self.now+60
  if not (http and http.cubicserver and http.cubicserver.get) then return end
  self.generation=self.generation+1
  local generation=self.generation
  local function get(path,done)
    self.deadline=self.now+90
    self.view.weather="requesting"
    local ok=pcall(http.cubicserver.get,path,"Accept-Encoding: gzip\r\n",function(status,body)
      if generation~=self.generation then return end
      self.deadline=nil
      if tonumber(status)~=200 then self.view.weather="HTTP "..tostring(status);return end
      local valid,data=pcall(decode,body)
      if not valid or type(data)~="table" then self.view.weather="decode";return end
      if tostring(data.code)~="200" then self.view.weather="API "..tostring(data.code);return end
      self.view.weather="incomplete"
      done(data)
    end)
    if not ok then self.deadline=nil;self.view.weather="unavailable" end
  end
  local function weather()
    get("/v1/weather/now?location="..encode(self.id).."&unit=m&lang="..self.lang,function(d)
      local n=d.now
      if type(n)~="table" or not tonumber(n.temp) then return end
      self.view.weather="ok"
      self.temp,self.condition=tonumber(n.temp),trim(n.text)
      self.updated,self.refresh_at=self.now,self.now+900
      local at=epoch()
      if at then
        pcall(function()
          file.putcontents(self.dir.."/weather-cache.json",sjson.encode({at=at,address=self.address,
            lang=self.lang,id=self.id,city=self.city,temp=self.temp,text=self.condition}))
        end)
      end
    end)
  end
  if self.id then weather();return end
  local query=self.cached~="" and self.cached or self.address
  get("/v1/weather/cities?location="..encode(query).."&number=1&lang="..self.lang,function(d)
    local list=d.locations or d.location
    local first=type(list)=="table" and list[1]
    if type(first)~="table" or trim(first.id)=="" then return end
    self.id=trim(first.id)
    if trim(first.name)~="" then self.city=trim(first.name) end
    weather()
  end)
end

function Sky:update(now)
  if now<self.next_tick then return end
  self.now,self.next_tick=now,now+1
  if now>=self.read_at then self.read_at=now+15;self:settings() end
  local ok,t=pcall(function()
    if time and time.getlocal then return time.getlocal() end
    return os.date("*t")
  end)
  if ok and type(t)=="table" and (tonumber(t.year) or 0)>=2024 then
    self.view.date=calendar(t,self.lang)
    local h,m=t.hour,t.min
    local period=self.twelve and (h<12 and " AM" or " PM") or ""
    self.view.clock=string.format("%02d:%02d",self.twelve and (h+11)%12+1 or h,m)..period
  elseif not self.sync and time and time.initntp then
    self.sync=true
    pcall(time.initntp,"ntp.aliyun.com")
  end
  if self.deadline and now>=self.deadline then
    self.deadline=nil
    self.refresh_at=now+15
    self.view.weather="timeout"
    self.generation=self.generation+1
  end
  if self.address and self.address~="" and not self.deadline and now>=self.refresh_at then self:refresh() end
  local detail=shorten(self.city,110)
  if self.temp and now-self.updated<3600 then
    local temp=self.unit=="F" and (self.temp*1.8+32) or self.temp
    detail=detail.."   "..shorten(self.condition,100).."  "..math.floor(temp+.5).."°"..self.unit
  elseif detail~="" then detail=detail.."   --" end
  self.view.detail=detail
  local period=self.view.clock:match(" ([AP]M)$")
  self.line_detail=period and (period.."   "..detail) or detail
  self.view.font=self.font~=nil
end

function Sky:draw(canvas,tank)
  local large=tank~=nil
  local v=self.view
  v.tide=large==true
  if not large then
    lv_canvas_draw_text(canvas,9,3,304,v.clock,clock_shadow)
    lv_canvas_draw_text(canvas,8,2,304,v.clock,clock_style)
  end
  local text=large and self.line_detail or v.detail
  -- Only digit strokes refract. Keep both captions in screen coordinates.
  local y=35
  if v.date~="" then
    local date_y=large and 5 or 35
    lv_canvas_draw_text(canvas,9,date_y+1,304,v.date,self.shadow)
    lv_canvas_draw_text(canvas,8,date_y,304,v.date,self.date_style)
    if not large then y=y+23 end
  end
  if text~="" then
    lv_canvas_draw_text(canvas,9,y+1,304,text,self.shadow)
    lv_canvas_draw_text(canvas,8,y,304,text,self.style)
  end
end
return Sky
