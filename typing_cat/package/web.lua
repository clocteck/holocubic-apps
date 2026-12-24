-- Routes belong to the currently running foreground app.
return function(dir,initial)
local path=dir.."settings.json"
local function decode(s,limit)
  if type(s)~="string" or #s>limit then return end
  local ok,value=pcall(sjson.decode,s)
  if ok and type(value)=="table" then return value end
end
local ranges={skin={1,14},fur={-1,0xffffff},eye={-1,0xffffff},eyeR={-1,0xffffff},
              bg={0,0xffffff},accent={0,0xffffff},labels={0,1},mouse={-1,0xffffff},
              pattern={0,4},hat={0,4},glasses={0,3},neck={0,4},keyboard={0,4},desk={0,2}}
local function config(o,base)
  if type(o)~="table" then return end
  local c={}
  for k,r in pairs(ranges) do
    local n=o[k]
    if n==nil then n=base[k] end
    if type(n)~="number" or n%1~=0 or n<r[1] or n>r[2] then return end
    c[k]=math.floor(n)
  end
  c.name=o.name
  if c.name==nil then c.name=base.name end
  if type(c.name)~="string" or c.name:find("[%z\1-\31\127]") then return end
  local _,count=c.name:gsub("[^\128-\191]","")
  if count>6 or #c.name>24 then return end
  return c
end
-- Old flat settings still load. Background and key visibility follow the device.
local saved=decode(file.getcontents(path),8192) or {}
local profiles=type(saved.profiles)=="table" and saved.profiles or {}
local function profile(n) return "cat"..math.floor(n) end
local active=profiles[profile(saved.skin or 1)] or saved
if active.eyeR==nil then active.eyeR=active.eye end
local web={current=config(active,initial) or initial}
local routes={}
local revision=0
local token=tostring(millis()).."-"..tostring(tmr.now())
local base=app.route_base()
local function route(method,name,func)
  local url=base.."/"..name
  local err=httpd.dynamic(method,url,func)
  assert(not err,tostring(err))
  routes[#routes+1]={method,url}
end
local function json(data,status)
  return {status=status or "200 OK",type="application/json; charset=utf-8",
          headers={["Cache-Control"]="no-store"},body=sjson.encode(data)}
end
function web.change(changes)
  local n=changes.skin or web.current.skin
  local switch=n~=web.current.skin
  local c=config(changes,switch and (profiles[profile(n)] or initial) or web.current)
  if not c then return false end
  if switch then c.bg,c.labels=web.current.bg,web.current.labels end
  local changed=false
  for k in pairs(initial) do
    if c[k]~=web.current[k] then changed=true end
  end
  if not changed then return true end
  local key=profile(n)
  local previous=profiles[key]
  profiles[profile(web.current.skin)]=web.current
  profiles[key]=c
  if not file.putcontents(path,sjson.encode({skin=n,profiles=profiles})) then
    profiles[key]=previous
    return false
  end
  web.apply(c)
  web.current=c
  revision=revision+1
  return true
end
function web.start(status,runDemo)
  local function state()
    return json({config=web.current,link=status(),token=token,revision=revision})
  end
  local function action(req)
    local raw=""
    while #raw<768 do
      local chunk=req.getbody()
      if not chunk or #chunk==0 then break end
      raw=raw..chunk
    end
    local doc=decode(raw,768)
    if not doc or doc.token~=token then return json({error="expired"},"403 Forbidden") end
    if doc.demo==1 then runDemo();return state() end
    if doc.revision~=revision then return json({error="conflict"},"409 Conflict") end
    local c=doc.config
    if doc.skin~=nil then
      if type(doc.skin)~="number" or doc.skin%1~=0 or doc.skin<1 or doc.skin>14 then return json({error="invalid"},"400 Bad Request") end
      c={skin=math.floor(doc.skin)}
    else
      c=config(c,web.current)
      if not c or c.skin~=web.current.skin then return json({error="invalid"},"400 Bad Request") end
    end
    if not web.change(c) then return json({error="storage"},"500 Internal Server Error") end
    return state()
  end
  httpd.start({webroot=dir,auto_index=httpd.INDEX_NONE,max_handlers=64})
  local function asset(url,name,mime)
    route(httpd.GET,url,function()
      return {type=mime,status="200 OK",headers={["Cache-Control"]="no-store"},
              body=assert(file.getcontents(dir..name))}
    end)
  end
  asset("","control.html","text/html; charset=utf-8")
  asset("wardrobe.png","wardrobe.png","image/png")
  asset("wardrobe.json","wardrobe.json","application/json")
  route(httpd.GET,"state",state)
  route(httpd.POST,"settings",action)
end
function web.close()
  for _,r in ipairs(routes) do httpd.unregister(r[1],r[2]) end
end
return web
end
