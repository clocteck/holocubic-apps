-- SPDX-License-Identifier: GPL-3.0-only
-- Two rims around a tapered lens. Coordinates use a 70 x 94 grid.
local glyphs={
 ["0"]={
   {35,0,{56,9,68,24,68,47},{68,70,56,85,35,94},{14,85,2,70,2,47},{2,24,14,9,35,0}},
   {35,14,{49,23,54,33,54,47},{54,61,49,71,35,80},{21,71,16,61,16,47},{16,33,21,23,35,14}}},
 ["1"]={
   {7,28,39,0,46,6,46,80,64,80,64,94,6,94,6,80,31,80,31,26,16,39,7,28}},
 ["2"]={
   {3,23,{16,-10,67,-7,67,25},{67,52,24,58,19,80},68,80,61,94,1,94},
   {1,94,{1,52,52,46,52,26},{52,10,26,9,15,31},3,23}},
 ["3"]={
   {3,13,{17,2,36,0,63,0},63,11,39,39,{79,42,80,92,34,94},{19,94,8,87,1,78}},
   {1,78,12,69,{32,92,64,76,51,59},{47,53,36,51,19,52},19,40,42,15,{29,15,21,18,11,25},3,13}},
 ["4"]={
   {31,0,46,0,17,57,43,57,43,32,57,24,57,57,69,57,69,70,57,70,57,94,43,94,43,70,1,70,1,58,31,0}},
 ["5"]={
   {67,0,59,14,23,14,20,34,{44,25,68,40,68,63},{68,91,30,106,1,81}},
   {1,81,10,70,{32,89,53,79,53,63},{53,45,31,41,14,54},4,50,10,0,67,0}},
 ["6"]={
   {46,0,58,9,{45,17,30,27,22,40},{44,29,68,43,68,64},{68,82,53,94,35,94},
    {15,94,2,79,2,60},{2,34,23,13,46,0}},
   {17,59,{34,41,53,51,53,64},{53,84,17,90,17,59}}},
 ["7"]={
   {1,0,69,0,69,11,{39,39,33,67,33,94},17,94,{17,62,27,36,48,14},9,14,1,0},
   {13,47,51,47}},
 ["8"]={
   {35,0,{64,4,77,28,51,45},{80,61,71,88,35,94},{-1,88,-10,61,19,45},{-7,28,6,4,35,0}},
   {35,14,{52,18,55,29,35,38},{15,29,18,18,35,14}},
   {35,52,{59,62,59,75,35,80},{11,75,11,62,35,52}}},
 ["9"]={},
 ["-"]={{9,41,61,41,54,53,2,53,9,41}},
 [":"]={}
}
for _,y in ipairs({31,63}) do
  table.insert(glyphs[":"],{0,y-6,5,y,0,y+6,-5,y,0,y-6})
end
-- Sample long lines too, so the underwater portion can bend.
local function sample(path)
  local out={path[1],path[2]}
  local i=3
  while i<=#path do
    local x,y=out[#out-1],out[#out]
    local c=path[i]
    if type(c)=="table" then
      for j=1,7 do
        local t=j/7
        local u=1-t
        out[#out+1]=u^3*x+3*u*u*t*c[1]+3*u*t*t*c[3]+t^3*c[5]
        out[#out+1]=u^3*y+3*u*u*t*c[2]+3*u*t*t*c[4]+t^3*c[6]
      end
      i=i+1
    else
      local dx,dy=path[i]-x,path[i+1]-y
      local steps=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy)/7))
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

for _,path in ipairs(glyphs["6"]) do
  local r={}
  for i=1,#path,2 do r[i],r[i+1]=70-path[i],94-path[i+1] end
  table.insert(glyphs["9"],r)
end

-- A small sine table keeps the cost of refraction independent of the FPU.
local floor=math.floor
local waves={}
for i=0,255 do waves[i]=math.sin(i*math.pi/128) end
local function sin(a) return waves[floor(a*40.743665+.5) & 255] end
local core={color=0x66C8DC,width=5,opa=68}
local shine={color=0xA0F1FB,width=5,opa=31}
local xs={12,84,160,178,250}
local pts,light,lit,surface={},{},{},{}
local function draw(canvas,tank,clock,wet)
  local t=tank.time
  -- Sample the moving waterline once per 8px instead of once per vertex.
  -- Reserve the air above the water. Keep one baseline as the tank tilts.
  local top=88
  if wet then
    for i=0,40 do
      surface[i]=tank:surface(i*8)
      top=math.max(top,surface[i]+11)
    end
  end
  local scale=(183-top)/94
  for slot=1,5 do
    local left=xs[slot]
    for _,path in ipairs(glyphs[clock:sub(slot,slot)] or {}) do
      local n=0
      local function flush()
        if n>=4 then lv_canvas_draw_line(canvas,light,n//2,shine) end
        n=0
      end
      for i=1,#path,2 do
        local x,y=left+path[i]*.83,top+path[i+1]*scale
        if wet then
          lit[i]=false
          local index=floor(x/8)
          local depth=y-surface[index]-(x/8-index)*(surface[index+1]-surface[index])
          if depth>0 then
            local f=math.min(1,depth*.16)
            local a=sin(.102*y+.026*x-1.75*t)
            local b=sin(.188*y-.039*x+2.45*t)
            lit[i]=a+.7*b>.77
            x=x+f*(1.6*a+.63*b)
            y=y+f*(1.05*sin(.061*x+.088*y-1.05*t)+.6*b)
          end
        end
        pts[i],pts[i+1]=floor(x+.5),floor(y+.5)
      end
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
