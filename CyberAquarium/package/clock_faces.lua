-- SPDX-License-Identifier: GPL-3.0-only
-- Only the selected face and the glyphs actually in use stay in memory.
local M={}
local floor,sin=math.floor,math.sin
local offsets={10,80,153,176,246}
local widths={64,64,14,64,64}
local pad={}
for i=0,16 do pad[i]=string.rep("\0",2*i) end
local function load(directory,face,overlay)
  if face<2 then
    return dofile(directory..(face==0 and "/tide-light.lua" or "/tide.lua"))
  end
  local prefix=overlay and "/font/overlay" or "/font/face"
  local data=assert(file.getcontents(directory..prefix..face..".bin"))
  local packed,pos={},1
  for char in ("0123456789-:"):gmatch(".") do
    local a,b=data:byte(pos,pos+1)
    local len=a+256*b
    packed[char]=data:sub(pos+2,pos+1+len)
    pos=pos+2+len
  end
  return {packed=packed,cache={},slots={},batch={},opts={byte_order="little"}}
end

local function glyphs(face,clock)
  local cache={}
  for i=1,5 do
    local ch=clock:sub(i,i)
    local data=cache[ch] or face.cache[ch]
    if not data then
      local raw=assert(zlib.inflate(face.packed[ch]))
      local stride=widths[i]*2
      assert(#raw==stride*106)
      data={}
      for y=0,105 do data[y]=raw:sub(1+y*stride,(y+1)*stride) end
    end
    cache[ch],face.slots[i]=data,data
  end
  face.cache,face.clock=cache,clock
end

local opacity={[2]=92,[3]=79,[4]=61,[5]=82,[6]=71}
function M.prepare(sky,index,style)
  index=floor(index)
  local overlay=style~=nil and style~=1 and index>=2
  if overlay and not sky.layer then
    local id=lv_canvas_create(lv_scr_act(),320,106,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
    if id and id>0 then
      lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
      sky.layer={canvas_id=id}
    end
  elseif not overlay and sky.layer then
    lv_obj_del(sky.layer.canvas_id)
    sky.layer=nil
  end
  local face=sky.face
  if not face or face.index~=index or face.overlay~=overlay then
    local ok,result=pcall(load,sky.dir,index,overlay)
    face=ok and result or {}
    face.index,face.overlay=index,overlay
    if overlay then face.blend={opa=opacity[index]} end
    sky.face=face
  end
  if face.packed and face.clock~=sky.view.clock then
    if not pcall(glyphs,face,sky.view.clock) then face.packed=nil end
  end
  sky.view.face=(face.packed or face.draw) and (not overlay or sky.layer) and index or -1
end

local function digits(canvas,tank)
  local sky=tank.sky
  local face=sky.face
  if face.draw then return face.draw(canvas,tank,sky.view.clock,true) end
  if not face.packed then return end
  local target=canvas
  if face.overlay then
    target=sky.layer.canvas_id
    lv_canvas_frame_begin(target)
  end
  local crest=0
  for x=0,320,8 do crest=math.max(crest,tank:surface(x)) end
  local top=math.max(83,math.ceil(crest+11))
  local rows=(189-top)//2
  local t=tank.time
  local a,b=t*1.75,t*2.45
  -- Stage 12 rows at a time. Sending an entire glyph to LVGL for every
  -- two-row slice is expensive even when only its offset changes.
  local batch=face.batch
  local n,start=0,0
  for j=0,rows-1 do
    local y=top+2*j
    local row=floor(j*53/rows)*2
    local cursor=0
    for i=1,5 do
      local x=offsets[i]
      local dx=floor(.5+1.8*sin(.102*y+x*.026-a)+.7*sin(.188*y-x*.039+b))
      local gap=pad[x+dx-cursor]
      local data=face.slots[i]
      batch[n+1],batch[n+2]=gap,data[row]
      batch[n+12],batch[n+13]=gap,data[row+1]
      n=n+2
      cursor=x+dx+widths[i]
    end
    batch[n+1],batch[n+12]=pad[320-cursor],pad[320-cursor]
    n=n+12
    if j-start==5 or j==rows-1 then
      local bytes=table.concat(batch,"",1,n)
      lv_canvas_blit_rgb565(target,0,(face.overlay and 0 or top)+start*2,320,(j-start+1)*2,bytes,face.opts)
      n,start=0,j+1
    end
  end
  if face.overlay then
    if rows<53 then lv_canvas_draw_rect(target,0,rows*2,320,106-2*rows,0,255) end
    lv_canvas_frame_end(target)
    lv_canvas_draw_img(canvas,0,top,sky.layer,face.blend)
  end
end

function M.draw(canvas,tank)
  local sky=tank.sky
  local ready=sky.view.face~=-1
  if ready then digits(canvas,tank) end
  if sky.draw then sky:draw(canvas,ready and tank or nil) end
end
return M
