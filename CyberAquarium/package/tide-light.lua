-- SPDX-License-Identifier: GPL-3.0-only
-- Tide Light. Each glyph is built from one or more open monoline paths.
-- The drawing grid is 54 x 158; digits have a 72 unit advance.
local glyphs={
 ["0"]={{27,0,{44,0,54,11,54,29},54,129,{54,147,44,158,27,158},{10,158,0,147,0,129},0,29,{0,11,10,0,27,0}}},
 ["1"]={{3,24,31,0,31,158},{6,158,54,158}},
 ["2"]={{0,29,{0,10,10,0,27,0},{44,0,54,10,54,29},54,39,{54,54,47,63,36,75},17,96,{4,110,0,119,0,136},0,158,54,158}},
 ["3"]={{0,25,{1,9,11,0,27,0},{43,0,54,10,54,28},54,48,{54,66,44,77,27,77},16,77},
        {27,77,{44,77,54,88,54,106},54,130,{54,148,44,158,27,158},{11,158,1,149,0,132}}},
 ["4"]={{37,0,0,103,54,103},{44,58,44,158}},
 ["5"]={{53,0,3,0,1,76,{7,69,16,66,26,66},{43,66,54,77,54,95},54,129,{54,147,44,158,27,158},{10,158,0,147,0,130}}},
 ["6"]={{53,24,{52,9,43,0,27,0},{10,0,0,11,0,30},0,129,{0,147,10,158,27,158},{44,158,54,147,54,129},54,98,{54,81,44,70,27,70},{10,70,0,81,0,98}}},
 ["7"]={{0,0,54,0,54,9,12,158}},
 ["8"]={{27,76,{10,76,1,66,1,49},1,27,{1,10,11,0,27,0},{43,0,53,10,53,27},53,49,{53,66,44,76,27,76},{10,76,0,87,0,104},0,130,{0,148,10,158,27,158},{44,158,54,148,54,130},54,104,{54,87,44,76,27,76}}},
 ["9"]={{1,134,{2,149,11,158,27,158},{44,158,54,147,54,128},54,29,{54,11,44,0,27,0},{10,0,0,11,0,29},0,60,{0,77,10,88,27,88},{44,88,54,77,54,60}}},
 ["-"]={{6,79,48,79}},
 [":"]={}
}
for _,y in ipairs({56,102}) do
  local r={}
  for i=0,12 do
    local a=math.pi*i/6
    r[#r+1]=4*math.cos(a)
    r[#r+1]=y+4*math.sin(a)
  end
  table.insert(glyphs[":"],r)
end

-- Sample long lines too, so the underwater portion can bend.
local function sample(path)
  local out={path[1],path[2]}
  local i=3
  while i<=#path do
    local x,y=out[#out-1],out[#out]
    local c=path[i]
    if type(c)=="table" then
      for j=1,10 do
        local t=j/10
        local u=1-t
        out[#out+1]=u^3*x+3*u*u*t*c[1]+3*u*t*t*c[3]+t^3*c[5]
        out[#out+1]=u^3*y+3*u*u*t*c[2]+3*u*t*t*c[4]+t^3*c[6]
      end
      i=i+1
    else
      local dx,dy=path[i]-x,path[i+1]-y
      local steps=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy)/5))
      for j=1,steps do
        out[#out+1]=x+dx*j/steps
        out[#out+1]=y+dy*j/steps
      end
      i=i+2
    end
  end
  return out
end
for _,paths in pairs(glyphs) do
  for i,path in ipairs(paths) do paths[i]=sample(path) end
end

local floor,sin=math.floor,math.sin
local edge={color=0x084965,width=5,opa=24}
local core={color=0x66C8DC,width=3,opa=71}
local shine={color=0xA0F1FB,width=3,opa=37}
local xs={16,88,160,178,250}
local pts,light,lit,surface={},{},{},{}
local function draw(canvas,tank,clock,wet)
  local t=tank.time
  -- Sample the moving waterline once per 8px instead of once per vertex.
  -- Reserve the air above the water. Keep one baseline as the tank tilts.
  local top=78
  if wet then
    for i=0,40 do
      surface[i]=tank:surface(i*8)
      top=math.max(top,surface[i]+11)
    end
  end
  local scale=(199-top)/158
  for slot=1,5 do
    local left=xs[slot]
    for _,path in ipairs(glyphs[clock:sub(slot,slot)] or {}) do
      local n=0
      local function flush()
        if n>=4 then lv_canvas_draw_line(canvas,light,n//2,shine) end
        n=0
      end
      for i=1,#path,2 do
        local x,y=left+path[i],top+path[i+1]*scale
        if wet then
          lit[i]=false
          local index=floor(x/8)
          local depth=y-surface[index]-(x/8-index)*(surface[index+1]-surface[index])
          if depth>0 then
            local f=math.min(1,depth*.16)
            local a=sin(.102*y+.026*x-1.75*t)
            local b=sin(.188*y-.039*x+2.45*t)
            lit[i]=a+.7*b>.77
            x=x+f*(2.2*a+1.05*b)
            y=y+f*(1.25*sin(.061*x+.088*y-1.05*t)+.6*b)
          end
        end
        pts[i],pts[i+1]=floor(x+.5),floor(y+.5)
      end
      lv_canvas_draw_line(canvas,pts,#path//2,edge)
      lv_canvas_draw_line(canvas,pts,#path//2,core)
      if wet then
        for i=1,#path,2 do
          local x,y=pts[i],pts[i+1]
          if lit[i] then
            light[n+1],light[n+2]=x,y
            n=n+2
          else flush() end
        end
        flush()
      end
    end
  end
end
return {draw=draw,glyphs=glyphs}
