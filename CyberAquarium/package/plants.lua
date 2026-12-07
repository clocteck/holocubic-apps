-- SPDX-License-Identifier: GPL-3.0-only
-- Each pair is x and height above the root on a 32-unit grid.
local shapes={
  kelp={
    {0x497F67,0,0,-3,5,-7,9,-10,16,-9,21,-6,17,-5,11,-2,5},
    {0x78B18D,-9,21,-8,15,-4,9},
    {0x548E72,0,0,2,7,6,14,10,18,11,24,7,21,3,16,2,10},
    {0x8CB78B,11,24,8,19,5,16},
    {0x609F80,0,0,-1,9,0,15,2,21,2,26,0,32,-2,28,-2,23,0,18},
    {0x9CC7A2,0,32,0,28,1,24}
  },
  pennywort={
    {0x537D66,0,0,-3,6,-8,12,-9,17},
    {0x6C987A,0,0,1,8,4,15,9,21},
    {0x62967B,0,0,-1,7,0,16,-1,24,0,29},
    {0x82B593,-9,15,-13,16,-14,18,-12,20,-8,21,-5,19,-5,17,-7,16,-9,15},
    {0x4F7965,-9,16,-10,18,-12,19},{0x779F7F,-10,17,-8,18,-6,18},
    {0xA0C6A1,9,19,5,20,4,22,6,24,10,25,13,23,14,21,12,20,9,19},
    {0x638B70,9,20,9,22,12,23},
    {0xA9D2AC,0,26,-5,27,-7,29,-5,31,-1,32,3,32,6,30,6,28,3,27,0,26},
    {0x719E83,0,27,-3,29,-5,30},{0x80A68A,0,27,1,29,4,30},{0x5B8B72,0,27,-1,29,0,31}
  },
  feather={
    {0x4A8678,0,0,-1,7,-1,14,1,22,0,32},
    {0x4D8B7B,-1,6,-5,7,-9,12,-12,14},{0x579885,-1,8,4,9,8,13,11,16},
    {0x64A891,-1,11,-5,13,-9,17,-10,20},{0x72B69A,-1,13,4,14,8,19,10,21},
    {0x71B39A,0,16,-5,18,-8,23},{0x80C2A7,0,18,4,20,7,24,8,26},
    {0x8CCAB0,1,21,-3,23,-6,27},{0x92CEAD,1,23,4,25,6,29},
    {0xA4D6B7,1,26,-2,28,-3,31},{0xB6DEC5,1,28,2,30,2,32},
    {0x619B84,-7,10,-9,10,-11,11},{0x6BA98D,6,11,9,12,11,13},
    {0x79B59B,-6,15,-9,15,-11,16},{0x80BEA2,6,17,9,18,11,19},
    {0x86BFA6,-4,18,-7,19,-9,21},{0x9ACFB2,5,22,8,23}
  }
}
local styles={}
local neon_leaves={}
for _,paths in pairs(shapes) do
  for _,path in ipairs(paths) do styles[path[1]]={color=path[1],width=1} end
end
for _,path in ipairs(shapes.pennywort) do
  local green=(path[1]>>8)&255
  neon_leaves[path[1]]={color=((green//2)<<16)|(math.min(255,green+48)<<8)|green,width=1}
end
local leaf_glow={color=0x1F5B46,width=3}
local points={}
return function(canvas,kind,x,base_y,height,lean,neon_leaves_on)
  for _,path in ipairs(shapes[kind]) do
    local n=0
    for i=2,#path,2 do
      local t=path[i+1]/32
      points[n+1]=math.floor(x+path[i]+lean*t*t+0.5)
      points[n+2]=math.floor(base_y-height*t+0.5)
      n=n+2
    end
    if neon_leaves_on then lv_canvas_draw_line(canvas,points,n//2,leaf_glow) end
    lv_canvas_draw_line(canvas,points,n//2,(neon_leaves_on and neon_leaves or styles)[path[1]])
  end
end
