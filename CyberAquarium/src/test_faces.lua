-- SPDX-License-Identifier: GPL-3.0-only
-- Run from repository root with Lua 5.3 and zlib.inflate.
if not zlib then
  local lib=require("zlib")
  zlib={inflate=function(data) return lib.inflate()(data) end}
end
local dir="CyberAquarium/package"
local A=dofile(dir.."/aquarium.lua")
local F=dofile(dir.."/clock_faces.lua")
local config={}
for k,v in pairs(A.defaults) do config[k]=v end
config.clock_face=nil
assert(A.saved_config(config).clock_face==1)
config.clock_face=7
assert(not A.valid(config))
local t=A.new()
local sky={dir=dir,view={}}
t.sky=sky
file={getcontents=function(path)
  local f=assert(io.open(path,"rb"))
  local bytes=f:read("*a")
  f:close()
  return bytes
end}
local calls=0
function lv_canvas_blit_rgb565(canvas,x,y,w,h,raw,opt)
  assert(#raw==w*h*2 and w==320 and h<=12)
  assert(x>=0 and x+w<=320 and y>=t:surface(x)+5 and y+h<=200)
  calls=calls+1
end
function lv_canvas_draw_line(c,p,n,style)
  assert(n>=2 and style.opa<128)
  calls=calls+1
end
for index=0,6 do
  for minute=0,1439,13 do
    sky.view.clock=string.format("%02d:%02d",minute//60,minute%60)
    t.time=minute*.12;t.flow_x=math.sin(minute*.03);t.slosh=math.cos(minute*.1)*22
    F.prepare(sky,index)
    assert(sky.view.face==index)
    calls=0
    F.draw(1,t)
    assert(calls>0)
  end
end
print("PASS all 7 fonts, migration, rendering, offsets and waterline")
local layers,images=0,0
function lv_scr_act()return 1 end
function lv_canvas_create(_,w,h)assert(w==320 and h==106);layers=layers+1;return 2 end
function lv_obj_add_flag()end
function lv_obj_del(id)assert(id==2);layers=layers-1 end
function lv_canvas_frame_begin(id)assert(id==2)end
lv_canvas_frame_end=lv_canvas_frame_begin
function lv_canvas_draw_rect()end
function lv_canvas_blit_rgb565(id,x,y,w,h,raw)
  assert(id==2 and y>=0 and y+h<=106 and #raw==w*h*2)
end
function lv_canvas_draw_img(id,x,y,src,opts)
  assert(id==1 and src.canvas_id==2 and opts.opa>0 and opts.opa<128)
  images=images+1
end
for style=2,4 do
  t.config.style=style
  for i=0,6 do
    F.prepare(sky,i,style)
    F.draw(1,t)
    assert(sky.view.face==i)
  end
end
F.prepare(sky,5,1)
assert(layers==0 and images==15)
print("PASS overlay alpha, canvas bounds and layer release")
