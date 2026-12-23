-- SPDX-License-Identifier: GPL-3.0-only
local Web = {}
Web.__index = Web

local function decode(raw)
  if type(raw) == "string" and #raw <= 2048 then
    local ok, value = pcall(sjson.decode, raw)
    if ok and type(value) == "table" then return value end
  end
end

-- Read only on web requests. A failed read during a settings update keeps the last language.
local function system_language(previous)
  local ok,settings=pcall(function()
    return sjson.decode(file.getcontents("/sd/apps/settings.json"))
  end)
  if not ok or type(settings)~="table" then return previous or "zh-CN" end
  local tag=tostring(settings.language or settings.locale or settings.lang or ""):lower():gsub("_","-")
  local prefix,region=tag:match("^([^-]*)%-?([^-]*)")
  if prefix=="zh" then
    if region=="tw" or region=="hant" or region=="hk" or region=="mo" then return "zh-TW" end
    return "zh-CN"
  end
  if prefix=="ja" or prefix=="de" then return prefix end
  return tag=="" and "zh-CN" or "en"
end

function Web.new(directory, aquarium)
  local self = setmetatable({directory=directory, aquarium=aquarium, routes={}, slots={},
    config=aquarium.defaults, revision=0, base=app.route_base(), token=tostring(tmr.now()).."-"..math.random(0x7fffffff)}, Web)
  -- Write alternate slots. An interrupted SD write leaves the previous settings available.
  for slot = 0, 1 do
    local saved = decode(file.getcontents(self:path(slot)))
    local config = saved and aquarium.saved_config(saved.config)
    self.slots[slot]=config
    if config and type(saved.revision) == "number" and saved.revision % 2 == slot
       and saved.revision > self.revision then
      self.revision, self.config = saved.revision, config
    end
  end
  return self
end

function Web:path(slot)
  return self.directory .. "/settings." .. slot .. ".json"
end

local function response(body, status)
  return {status=status or "200 OK", type="application/json; charset=utf-8",
    headers={["Cache-Control"]="no-store"}, body=sjson.encode(body)}
end

function Web:register(method, suffix, handler)
  local path = self.base .. suffix
  local err = httpd.dynamic(method, path, handler)
  assert(not err, tostring(err))
  self.routes[#self.routes + 1] = {method, path}
end

-- Drop replaced user artwork only when neither recoverable SD settings slot references it.
function Web:record_slot(slot,config)
  local old=self.slots[slot]
  self.slots[slot]=config
  if not old then return end
  for _,key in ipairs({"fish_image","bg_image"}) do
    local id=old[key]
    if id and id>0 and config[key]~=id and (not self.slots[1-slot] or self.slots[1-slot][key]~=id) then
      local dir=self.directory.."/espresso/"
      if key=="bg_image" then
        file.remove(dir..string.format("userbg%d.bmp",id))
      else
        for _,side in ipairs({"l","r"}) do
          for pose=0,9 do file.remove(dir..string.format("user%d%s%d.bmp",id,side,pose)) end
        end
      end
    end
  end
end

function Web:save(c)
  local revision=self.revision+1
  if not file.putcontents(self:path(revision%2),sjson.encode({revision=revision,config=c})) then
    return false
  end
  self.config,self.revision=c,revision
  self:record_slot(revision%2,c)
  return true
end

-- Apply the physical gesture through the same revisioned settings slots as the page.
function Web:toggle_fishing(tank,mic)
  local c={}
  for k,v in pairs(self.config) do c[k]=v end
  c.fishing=1-c.fishing
  if not self:save(c) then self.notice={error="modeUnsaved"};return end
  tank:configure(c)
  mic:set(c.fishing==1 and 0 or c.sound)
  self.notice=nil
end

local function asset(dir,start,size)
  local fd=assert(file.open(dir.."/neon.pack","r"))
  local chunks={}
  if fd:seek("set",start)==start then
    while size>0 do
      local part=fd:read(math.min(4096,size))
      if not part or #part==0 then break end
      chunks[#chunks+1]=part
      size=size-#part
    end
  end
  fd:close()
  assert(size==0,"incomplete neon asset")
  return table.concat(chunks)
end
function Web:start(tank, mic, get_reef, frames)
  local function state()
    local sleeping,hungry,growth=0,0,0
    local fish_count=#tank.fish
    if tank.config.growth==1 or tank.config.sleep==1 then
      for _,f in ipairs(tank.fish) do
        if f.sleeping then sleeping=sleeping+1 end
        if f.satiety and f.satiety<self.aquarium.hunger_threshold then hungry=hungry+1 end
        growth=growth+(f.growth or 0)
      end
    end
    self.language=system_language(self.language)
    return {version="1.3.36", language=self.language, fps=frames.fps, frames=frames.count, period=frames.period,
      swim_backend=tank.config.style==4 and (tank.swim_advance and "C" or "Lua") or nil,
      asset_dir=self.directory.."/espresso", random_bg=tank.reef and tank.reef.random_bg, notice=self.notice, config=self.config, revision=self.revision, token=self.token, mic=mic.state,
      rms=math.floor(mic.rms + 0.5), feeds=tank.feeds, last_feed=tank.last_feed,
      reef_presets=self.aquarium.reef_presets,
      fish=fish_count, eaten=tank.eaten, food=#tank.food, bubbles=#tank.bubbles,
      births=tank.births or 0, deaths=tank.deaths or 0,
      breed_limit=tank.breed_limit, eggs=#tank.eggs,
      growth_avg=fish_count>0 and math.floor(growth/fish_count+.5) or 0, hungry=hungry, sleeping=sleeping,
      play_dead=tank.play_dead == true,
      caught=tank.angling and tank.angling.count or 0}
  end
  httpd.start({webroot=self.directory, auto_index=httpd.INDEX_NONE, max_handlers=64})
  self:register(httpd.GET, "/", function()
    return {type="text/html; charset=utf-8", status="200 OK", headers={["Cache-Control"]="no-store"},
      body=assert(file.getcontents(self.directory .. "/control.html"))}
  end)
  self:register(httpd.GET, "/scenes.png", function()
    return {type="image/png",status="200 OK",body=assert(file.getcontents(self.directory.."/espresso/scenes.png"))}
  end)
  self:register(httpd.GET, "/fish-picker.png", function()
    return {type="image/png",status="200 OK",body=assert(file.getcontents(self.directory.."/espresso/fish-picker.png"))}
  end)
  self:register(httpd.GET, "/chibi-choices.png", function()
    return {type="image/png",status="200 OK",body=assert(file.getcontents(self.directory.."/chibi/choices.png"))}
  end)
  self:register(httpd.GET, "/line-choices.png", function()
    return {type="image/png",status="200 OK",body=assert(file.getcontents(self.directory.."/line/choices.png"))}
  end)
  local function script(name)
    self:register(httpd.GET, "/"..name, function()
      return {type="application/javascript; charset=utf-8", status="200 OK", headers={["Cache-Control"]="no-store"},
        body=assert(file.getcontents(self.directory.."/"..name))}
    end)
  end
  script("labels.js")
  script("espresso-ui.js")
  self:register(httpd.GET, "/neon-choices.png", function()
    return {type="image/png",body=asset(self.directory,1719155,18116)}
  end)
  self:register(httpd.GET, "/neon-garden.png", function()
    return {type="image/png",status="200 OK",body=asset(self.directory,1737271,7075)}
  end)
  self:register(httpd.GET, "/buddies.png", function()
    return {type="image/png",body=asset(self.directory,1744346,9475)}
  end)
  self:register(httpd.GET, "/reef-life.png", function()
    return {type="image/png",body=asset(self.directory,1753821,3761)}
  end)
  self:register(httpd.POST, "/feed", function(req)
    local doc=decode(req.getbody())
    if not doc or doc.token~=self.token then return response({error="expired"},"403 Forbidden") end
    return response({fed=tank:feed(tank.time,"manual")})
  end)
  self:register(httpd.GET, "/state", function() return response(state()) end)
  self:register(httpd.POST, "/settings", function(req)
    local doc = decode(req.getbody())
    -- Keep newer options when an older settings page saves a change.
    if doc and type(doc.config)=="table" then
      for _,key in ipairs({"neon_fps","spongebob","patrick","buddy_catch_pct","growth","breeding","mortality","sleep","play_dead","temper"}) do
        if doc.config[key]==nil then doc.config[key]=self.config[key] end
      end
    end
    if not doc or not self.aquarium.valid(doc.config) then return response({error="invalid"}, "400 Bad Request") end
    if doc.token ~= self.token then return response({error="expired"}, "403 Forbidden") end
    if doc.revision ~= self.revision then return response({error="conflict"}, "409 Conflict") end
    self.aquarium.apply_presets(doc.config)
    local reef=self.aquarium.uses_reef(doc.config.style) and get_reef() or tank.reef
    if self.aquarium.uses_reef(doc.config.style) then
      local ready,why=reef:prepare(doc.config)
      if not ready then return response(why,"422 Unprocessable Entity") end
    end
    if not self:save(doc.config) then
      if reef then reef:trim(self.config) end
      return response({error="storage"}, "500 Internal Server Error")
    end
    tank.reef=reef
    tank:configure(doc.config)
    mic:set(doc.config.fishing==1 and 0 or doc.config.sound)
    if reef then reef:trim(doc.config) end
    self.notice=nil
    return response(state())
  end)
end

function Web:close()
  for _, route in ipairs(self.routes) do pcall(httpd.unregister, route[1], route[2]) end
  self.routes = {}
end

return Web
