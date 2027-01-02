-- RGB565 atlas blits for static text, a persistent sky canvas and three
-- additive radiance maps. Positions are computed in orbit.lua.
local R={}
local round=function(x) return math.floor(x+.5) end
local colors={0xFFB366,0x72CAFF,0xFFE6CD}
local order='0123456789-:'
local small='0123456789-.APM'
local function font(dir,name,chars,w,h)
  local bytes=assert(file.getcontents(dir..'/'..name..'.bin'))
  assert(#bytes==#chars*w*h*2)
  local tiles={}
  for i=1,#chars do tiles[chars:sub(i,i)]=bytes:sub((i-1)*w*h*2+1,i*w*h*2) end
  return tiles
end
local blit={byte_order='little'}
local function canvas(root,w,h,y,fmt)
  local id=assert(lv_canvas_create(root,w,h,fmt or LV_IMG_CF_TRUE_COLOR))
  assert(id>0)
  lv_obj_set_pos(id,0,y)
  return id
end
function R.new(dir,root)
  local r={sky=assert(file.getcontents(dir..'/sky.bin')),stars={},paths={},halo={},styles={}}
  assert(#r.sky==310*232*2)
  r.large=font(dir,'time',order,34,56)
  r.small=font(dir,'date',small,8,12)
  r.board=canvas(root,320,240,0)
  r.add=lv_obj_set_style_blend_mode~=nil and LV_BLEND_MODE_ADDITIVE~=nil
  if r.add and lv_obj_set_style_transform_zoom and lv_obj_set_style_transform_pivot_x
       and lv_obj_set_style_transform_pivot_y then r.zoom={} end
  r.alpha={}
  for i=1,3 do
    if r.add then
      for layer=0,1 do
        local side=layer==0 and 97 or 29
        local tile=canvas(root,side,side,0)
        local name=layer==0 and 'sun' or 'core'
        local data=assert(file.getcontents(dir..'/'..name..i..'.bin'))
        assert(#data==side*side*2)
        lv_canvas_blit_rgb565(tile,0,0,side,side,data,blit)
        lv_obj_set_style_blend_mode(tile,LV_BLEND_MODE_ADDITIVE,0)
        if r.zoom then
          lv_obj_set_style_transform_pivot_x(tile,side//2,0)
          lv_obj_set_style_transform_pivot_y(tile,side//2,0)
        end
        r.stars[i+layer*3]=tile
      end
    end
    r.styles[i]={}
    for part=1,8 do
      local fade=((9-part)/8)^1.45
      r.styles[i][part]={{color=colors[i],width=5,opa=round(28*fade)},
                         {color=colors[i],width=1,opa=round(187*fade)}}
    end
  end
  -- The clock is a fixed, keyed foreground plane. The only opaque
  -- pixels are the thin glyphs and their one-pixel contrast rims.
  r.clock=canvas(root,320,84,156,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
  if lv_obj_set_style_img_opa then lv_obj_set_style_img_opa(r.clock,235,0) end
  return r
end
local slots={66,108,143,178,220}
function R.time(r,clock,date,suffix)
  local id=r.clock
  lv_canvas_frame_begin(id)
  lv_canvas_fill_bg(id,0,255)
  for i=1,5 do
    lv_canvas_blit_rgb565(id,slots[i],0,34,56,r.large[clock:sub(i,i)],blit)
  end
  local caption=date..suffix
  local x=160-(#caption*12-4)//2
  for i=1,#caption do
    local tile=r.small[caption:sub(i,i)]
    if tile then lv_canvas_blit_rgb565(id,x,62,8,12,tile,blit) end
    x=x+12
  end
  lv_canvas_frame_end(id)
end
local function sprite(r,k,x,y,half,scale,opacity)
  local tile=r.stars[k]
  local zoom=round(256*scale)
  if r.zoom and r.zoom[k]~=zoom then
    lv_obj_set_style_transform_zoom(tile,zoom,0)
    r.zoom[k]=zoom
  end
  opacity=round(opacity)
  if r.alpha[k]~=opacity and lv_obj_set_style_img_opa then
    lv_obj_set_style_img_opa(tile,opacity,0)
    r.alpha[k]=opacity
  end
  lv_obj_set_pos(tile,x-half,y-half)
end

local radii={6.4,5.9,5.6}
local function place(r,k,points,x,y)
  local mag=points[k].mag
  local scale=mag*mag
  local vis=1
  for j=1,3 do
    local p=points[j]
    if p.mag>mag then
      local dx,dy=x-p[1],y-p[2]
      local dist=math.sqrt(dx*dx+dy*dy)
      local front,back=p.mag*p.mag*radii[j],scale*radii[k]
      vis=vis*math.max(0,math.min(1,(dist+back-front)/(2*back)))
    end
  end
  sprite(r,k,x,y,48,.72+.28*mag,math.min(245,186*mag)*(.55+.45*vis))
  sprite(r,k+3,x,y,14,scale,math.min(255,218*mag)*vis)
end

function R.frame(r,points,trail,motion)
  local id=r.board
  lv_canvas_frame_begin(id)
  local dx=motion and round(-5*math.sin(motion.x)) or 0
  local dy=motion and round(4*motion.y) or 0
  lv_canvas_fill_bg(id,0,255)
  lv_canvas_blit_rgb565(id,5+dx,4+dy,310,232,r.sky,blit)
  for k=1,3 do
    local pts=points[k]
    for part=trail,1,-1 do
      local n=0
      for j=1,18,2 do
        local idx=(part-1)*16+j
        local x,y=round(pts[idx]),round(pts[idx+1])
        if n==0 or x~=r.paths[n-1] or y~=r.paths[n] then
          r.paths[n+1],r.paths[n+2]=x,y
          n=n+2
        end
      end
      if n>=4 then
        local style=r.styles[k][part]
        local intensity=((trail-part+1)/trail)^1.45*pts[-part]
        style[1].opa=round(28*intensity)
        style[2].opa=math.min(240,round(180*intensity))
        lv_canvas_draw_line(id,r.paths,n//2,style[1])
        lv_canvas_draw_line(id,r.paths,n//2,style[2])
      end
    end
    local x,y=round(pts[1]),round(pts[2])
    if r.add then
      place(r,k,points,x,y)
    else
      for radius=28,7,-3 do
        lv_canvas_draw_arc(id,x,y,radius,0,360,colors[k],round(1680/(radius-4)),3)
      end
      lv_canvas_draw_arc(id,x,y,6,0,360,0xFFF7E8,255,6)
    end
  end
  lv_canvas_frame_end(id)
end
return R
