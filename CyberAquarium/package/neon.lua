-- Original illuminated glass aquarium for the 320 x 240 RGB565 canvas.
local M = {}
local swim_rates={snail=1.2,large=2.8,plume=2.6,x_tail=3.2,seahorse=2}
local function line(canvas, points, color, width)
  lv_canvas_draw_line(canvas, points, #points//2, {color=color, width=width})
end

-- Each path continues from a fork in the stem. Tips carry a small white-pink bud.
local coral_branches={
  {0,0,0,8,-2,15,-6,21,-8,29},{-2,15,3,21,5,31},
  {-3,17,-8,21,-13,23,-15,27},{-8,21,-10,27,-11,31},
  {2,20,8,23,12,28},{8,23,14,24,16,26},{-1,12,4,17,8,19,10,22}
}
local function coral(canvas,p,bottom,sway)
  local points={}
  for _,branch in ipairs(coral_branches) do
    for i=1,#branch,2 do
      local t=branch[i+1]/32
      points[i]=math.floor(p.x+branch[i]+sway*t*t+.5)
      points[i+1]=math.floor(bottom-p.height*t+.5)
    end
    local n=#branch
    lv_canvas_draw_line(canvas,points,n//2,{color=0x792958,width=3})
    lv_canvas_draw_line(canvas,points,n//2,{color=0xFF71BB,width=1})
    local tip={points[n-1],points[n],points[n-1]+1,points[n]}
    line(canvas,tip,0xFFA4CB,3)
    line(canvas,tip,0xFFF1FF,1)
  end
end

function M.plant(canvas, p, bottom, sway, draw_leaves)
  if p.kind=="coral" then coral(canvas,p,bottom,sway);return end
  if p.kind=="pennywort" then
    draw_leaves(canvas,p.kind,p.x,bottom,p.height,sway,true)
    return
  end
  local pts, back = {}, {}
  local kelp = p.kind=="kelp"
  local color = kelp and 0x56F6A8 or 0x62E6CE
  local halo = kelp and 0x20634C or 0x24554E
  for step=0,10 do
    local t=step/10
    local x=p.x+sway*t+math.sin(t*7)*2.4*t
    local y=math.floor(bottom-t*p.height+.5)
    pts[#pts+1]=math.floor(x+.5)
    pts[#pts+1]=y
    back[#back+1]=math.floor(x+4*math.sin(t*math.pi)+.5)
    back[#back+1]=y
  end
  line(canvas,pts,halo,3)
  line(canvas,pts,color,1)
  if kelp then
    line(canvas,back,color,1)
    return
  end
  for i=3,9 do
    local x,y=pts[2*i-1],pts[2*i]
    for side=-1,1,2 do
      local extent=(11-i)*.9+2
      local tx,ty=math.floor(x+extent*side),y-6
      line(canvas,{x,y,x+side*3,y-1,tx,ty},color,1)
    end
  end
end

function M.new(dir)
  local cache = {}
  local draw_water=(function()
-- Six-pixel spans share rasterized rows. Only small rectangles along the
-- surface are uploaded, including when the tank is tilted.
return function()
  local floor,ceil=math.floor,math.ceil
  local palette={}
  for q=0,14 do
    local d=q/4
    local core=math.exp(-1.9*d*d)
    local glow=math.exp(-.43*d*d)
    local r=floor(139*core+21*glow+.5)
    local g=floor(143*core+68*glow+.5)
    local b=floor(78*core+177*glow+.5)
    palette[q]=string.pack("<I2",(r//8)*2048+(g//4)*32+b//8)
  end
  local function native_water()
    local paint=viper.compile_c([[
      int32_t water(uint16_t *dst, uint16_t *line, uint16_t *colors, int32_t start, int32_t count, int32_t top, int32_t rows) {
        int32_t i=0;
        int32_t j=0;
        int32_t x=0;
        int32_t p=0;
        int32_t a=0;
        int32_t step=0;
        int32_t d=0;
        int32_t k=0;
        for (i=0;i<rows;i++) {
          for (j=start;j<start+count;j++) {
            a=line[j];
            step=a-line[j+1];
            d=(top+i)*24-a*6;
            for (x=0;x<6;x++) {
              k=d;
              if (k<0) { k=0-k; }
              if (k>86) { k=87; }
              dst[p]=colors[k];
              p++;
              d=d+step;
            }
          }
        }
        return p;
      }
    ]])
    local line,colors,out=viper.buf(52*2),viper.buf(88*2),viper.buf(54*64*2)
    for k=0,87 do colors:set16(k,string.unpack("<I2",palette[(k+3)//6] or "\0\0")) end
    return function(canvas,heights)
      for i=1,52 do line:set16(i-1,floor(heights[i]*4+.5)) end
      for start=0,50,9 do
        local count=math.min(9,51-start)
        local low,high=960,0
        for j=start,start+count do
          local q=line:get16(j)
          if q<low then low=q end
          if q>high then high=q end
        end
        local top=math.max(5,low//4-3)
        local rows=(high+3)//4+4-top
        if rows>64 then return false end
        local size=paint(out,line,colors,start,count,top,rows)
        lv_canvas_blit_rgb565(canvas,7+start*6,top,count*6,rows,out:to_string(0,2*size))
      end
      return true
    end
  end
  local ok,fast=pcall(native_water)
  local spans={}
  local black=string.rep("\0",12)
  local function span(frac,slope)
    local key=slope*4+frac
    local tile=spans[key]
    if tile then return tile end
    tile={lo=floor(math.min(frac,frac+slope)/4)-3,hi=ceil(math.max(frac,frac+slope)/4)+3}
    for y=tile.lo,tile.hi do
      local pixels={}
      for x=0,5 do
        local d=math.abs(y*4-frac-slope*x/6)
        pixels[x+1]=palette[floor(d+.5)] or "\0\0"
      end
      tile[y]=table.concat(pixels)
    end
    spans[key]=tile
    return tile
  end
  local tiles,bases,parts,rows,points={},{},{},{},{}
  return function(canvas,heights)
    if ok and fast(canvas,heights) then return end
    if not lv_canvas_blit_rgb565 then
      for i,y in ipairs(heights) do points[2*i-1],points[2*i]=7+(i-1)*6,floor(y+.5) end
      for _,d in ipairs({{color=0x193567,width=5},{color=0x426FBE,width=3},{color=0xA0D3FF,width=1}}) do
        lv_canvas_draw_line(canvas,points,#heights,d)
      end
      return
    end
    for start=1,#heights-1,9 do
      local count=math.min(9,#heights-start)
      local lo,hi=240,0
      local a=floor(heights[start]*4+.5)
      for j=1,count do
        local b=floor(heights[start+j]*4+.5)
        local tile=span(a%4,b-a)
        local base=a//4
        bases[j],tiles[j]=base,tile
        lo,hi=math.min(lo,base+tile.lo),math.max(hi,base+tile.hi)
        a=b
      end
      lo=math.max(5,lo)
      for y=lo,hi do
        for j=1,count do parts[j]=tiles[j][y-bases[j]] or black end
        rows[y-lo+1]=table.concat(parts,"",1,count)
      end
      local h=hi-lo+1
      lv_canvas_blit_rgb565(canvas,7+(start-1)*6,lo,count*6,h,table.concat(rows,"",1,h))
    end
  end
end

end)()()
  local glass
  local lamp_calm=1
  local draw_leaves=dofile(dir.."/plants.lua")
  local renderer={}
  -- Read compressed device pixels directly. PNG decoding through LVGL can stall
  -- a frame on SD access even for an eleven-pixel bubble.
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
  local poses=asset(dir,0,145711)
  local sprite_index=(function()
return {
  ["blue_dart-edge"]={1,10,16},
  ["blue_dart-l-bank1"]={2,21,16},
  ["blue_dart-l-bank2"]={3,14,16},
  ["blue_dart-l0"]={4,27,16},
  ["blue_dart-l1"]={5,27,16},
  ["blue_dart-l2"]={6,27,16},
  ["blue_dart-l3"]={7,27,16},
  ["blue_dart-l4"]={8,27,16},
  ["blue_dart-l5"]={9,27,16},
  ["blue_dart-r-bank1"]={10,21,16},
  ["blue_dart-r-bank2"]={11,14,16},
  ["blue_dart-r0"]={12,27,16},
  ["blue_dart-r1"]={13,27,16},
  ["blue_dart-r2"]={14,27,16},
  ["blue_dart-r3"]={15,27,16},
  ["blue_dart-r4"]={16,27,16},
  ["blue_dart-r5"]={17,27,16},
  ["bubble-cap2-0"]={18,13,13},
  ["bubble-cap2-1"]={19,13,13},
  ["bubble-cap2-2"]={20,13,13},
  ["bubble-cap3-0"]={21,13,13},
  ["bubble-cap3-1"]={22,13,13},
  ["bubble-cap3-2"]={23,13,13},
  ["bubble-cap4-0"]={24,13,13},
  ["bubble-cap4-1"]={25,13,13},
  ["bubble-cap4-2"]={26,13,13},
  ["bubble-fade0"]={27,5,5},
  ["bubble-fade1"]={28,5,5},
  ["bubble-fade2"]={29,5,5},
  ["bubble-pop0"]={30,29,29},
  ["bubble-pop1"]={31,29,29},
  ["bubble-pop2"]={32,29,29},
  ["bubble-pop3"]={33,29,29},
  ["bubble-pop4"]={34,29,29},
  ["bubble-pop5"]={35,29,29},
  ["bubble-pop6"]={36,29,29},
  ["bubble-pop7"]={37,29,29},
  ["bubble-pop8"]={38,29,29},
  ["bubble-pop9"]={39,29,29},
  ["bubble-rise0-0"]={40,11,11},
  ["bubble-rise0-1"]={41,11,11},
  ["bubble-rise0-2"]={42,11,11},
  ["bubble-rise1-0"]={43,11,11},
  ["bubble-rise1-1"]={44,11,11},
  ["bubble-rise1-2"]={45,11,11},
  ["bubble-rise2-0"]={46,11,11},
  ["bubble-rise2-1"]={47,11,11},
  ["bubble-rise2-2"]={48,11,11},
  ["bubble-rise3-0"]={49,11,11},
  ["bubble-rise3-1"]={50,11,11},
  ["bubble-rise3-2"]={51,11,11},
  ["bubble-rise4-0"]={52,11,11},
  ["bubble-rise4-1"]={53,11,11},
  ["bubble-rise4-2"]={54,11,11},
  ["bubble-rise5-0"]={55,11,11},
  ["bubble-rise5-1"]={56,11,11},
  ["bubble-rise5-2"]={57,11,11},
  ["bubble-rise6-0"]={58,11,11},
  ["bubble-rise6-1"]={59,11,11},
  ["bubble-rise6-2"]={60,11,11},
  ["buddy-jelly0"]={61,15,21},
  ["buddy-jelly1"]={62,15,21},
  ["buddy-jelly2"]={63,15,21},
  ["buddy-jelly3"]={64,15,21},
  ["buddy-tuck1"]={65,12,15},
  ["buddy-tuck2"]={66,10,11},
  ["buddy-tuck3"]={67,8,8},
  ["buddy-tuck4"]={68,6,5},
  ["crab0"]={69,34,19},
  ["crab1"]={70,34,19},
  ["jelly-l0"]={71,29,43},
  ["jelly-l1"]={72,29,43},
  ["jelly-l2"]={73,29,43},
  ["jelly-l3"]={74,29,43},
  ["jelly-l4"]={75,29,43},
  ["jelly-l5"]={76,29,43},
  ["jelly-l6"]={77,29,43},
  ["jelly-l7"]={78,29,43},
  ["jelly-r0"]={79,29,43},
  ["jelly-r1"]={80,29,43},
  ["jelly-r2"]={81,29,43},
  ["jelly-r3"]={82,29,43},
  ["jelly-r4"]={83,29,43},
  ["jelly-r5"]={84,29,43},
  ["jelly-r6"]={85,29,43},
  ["jelly-r7"]={86,29,43},
  ["large-edge"]={87,18,49},
  ["large-l-bank1"]={88,57,49},
  ["large-l-bank2"]={89,37,49},
  ["large-l0"]={90,73,49},
  ["large-l1"]={91,73,49},
  ["large-l2"]={92,73,49},
  ["large-l3"]={93,73,49},
  ["large-l4"]={94,73,49},
  ["large-l5"]={95,73,49},
  ["large-r-bank1"]={96,57,49},
  ["large-r-bank2"]={97,37,49},
  ["large-r0"]={98,73,49},
  ["large-r1"]={99,73,49},
  ["large-r2"]={100,73,49},
  ["large-r3"]={101,73,49},
  ["large-r4"]={102,73,49},
  ["large-r5"]={103,73,49},
  ["lure0"]={104,33,33},
  ["lure1"]={105,33,33},
  ["lure2"]={106,33,33},
  ["lure3"]={107,33,33},
  ["lure4"]={108,33,33},
  ["lure5"]={109,33,33},
  ["lure6"]={110,33,33},
  ["lure7"]={111,33,33},
  ["minnow-edge"]={112,10,19},
  ["minnow-l-bank1"]={113,27,19},
  ["minnow-l-bank2"]={114,18,19},
  ["minnow-l0"]={115,35,19},
  ["minnow-l1"]={116,35,19},
  ["minnow-l2"]={117,35,19},
  ["minnow-l3"]={118,35,19},
  ["minnow-l4"]={119,35,19},
  ["minnow-l5"]={120,35,19},
  ["minnow-r-bank1"]={121,27,19},
  ["minnow-r-bank2"]={122,18,19},
  ["minnow-r0"]={123,35,19},
  ["minnow-r1"]={124,35,19},
  ["minnow-r2"]={125,35,19},
  ["minnow-r3"]={126,35,19},
  ["minnow-r4"]={127,35,19},
  ["minnow-r5"]={128,35,19},
  ["pink_tetra-edge"]={129,10,18},
  ["pink_tetra-l-bank1"]={130,21,18},
  ["pink_tetra-l-bank2"]={131,14,18},
  ["pink_tetra-l0"]={132,27,18},
  ["pink_tetra-l1"]={133,27,18},
  ["pink_tetra-l2"]={134,27,18},
  ["pink_tetra-l3"]={135,27,18},
  ["pink_tetra-l4"]={136,27,18},
  ["pink_tetra-l5"]={137,27,18},
  ["pink_tetra-r-bank1"]={138,21,18},
  ["pink_tetra-r-bank2"]={139,14,18},
  ["pink_tetra-r0"]={140,27,18},
  ["pink_tetra-r1"]={141,27,18},
  ["pink_tetra-r2"]={142,27,18},
  ["pink_tetra-r3"]={143,27,18},
  ["pink_tetra-r4"]={144,27,18},
  ["pink_tetra-r5"]={145,27,18},
  ["plume-edge"]={146,15,37},
  ["plume-l-bank1"]={147,48,37},
  ["plume-l-bank2"]={148,31,37},
  ["plume-l0"]={149,61,37},
  ["plume-l1"]={150,61,37},
  ["plume-l2"]={151,61,37},
  ["plume-l3"]={152,61,37},
  ["plume-l4"]={153,61,37},
  ["plume-l5"]={154,61,37},
  ["plume-r-bank1"]={155,48,37},
  ["plume-r-bank2"]={156,31,37},
  ["plume-r0"]={157,61,37},
  ["plume-r1"]={158,61,37},
  ["plume-r2"]={159,61,37},
  ["plume-r3"]={160,61,37},
  ["plume-r4"]={161,61,37},
  ["plume-r5"]={162,61,37},
  ["seahorse-l0"]={163,25,46},
  ["seahorse-l1"]={164,25,46},
  ["seahorse-r0"]={165,25,46},
  ["seahorse-r1"]={166,25,46},
  ["snail-l0-t-1"]={167,36,36},
  ["snail-l0-t-2"]={168,36,36},
  ["snail-l0-t1"]={169,36,36},
  ["snail-l0-t2"]={170,36,36},
  ["snail-l0"]={171,30,18},
  ["snail-l1-t-1"]={172,36,36},
  ["snail-l1-t-2"]={173,36,36},
  ["snail-l1-t1"]={174,36,36},
  ["snail-l1-t2"]={175,36,36},
  ["snail-l1"]={176,30,18},
  ["snail-r0-t-1"]={177,36,36},
  ["snail-r0-t-2"]={178,36,36},
  ["snail-r0-t1"]={179,36,36},
  ["snail-r0-t2"]={180,36,36},
  ["snail-r0"]={181,30,18},
  ["snail-r1-t-1"]={182,36,36},
  ["snail-r1-t-2"]={183,36,36},
  ["snail-r1-t1"]={184,36,36},
  ["snail-r1-t2"]={185,36,36},
  ["snail-r1"]={186,30,18},
  ["starfish-l0"]={187,24,19},
  ["starfish-l1"]={188,24,19},
  ["starfish-l2"]={189,24,19},
  ["starfish-r0"]={190,24,19},
  ["starfish-r1"]={191,24,19},
  ["starfish-r2"]={192,24,19},
  ["tetra-edge"]={193,10,21},
  ["tetra-l-bank1"]={194,23,21},
  ["tetra-l-bank2"]={195,15,21},
  ["tetra-l0"]={196,30,21},
  ["tetra-l1"]={197,30,21},
  ["tetra-l2"]={198,30,21},
  ["tetra-l3"]={199,30,21},
  ["tetra-l4"]={200,30,21},
  ["tetra-l5"]={201,30,21},
  ["tetra-r-bank1"]={202,23,21},
  ["tetra-r-bank2"]={203,15,21},
  ["tetra-r0"]={204,30,21},
  ["tetra-r1"]={205,30,21},
  ["tetra-r2"]={206,30,21},
  ["tetra-r3"]={207,30,21},
  ["tetra-r4"]={208,30,21},
  ["tetra-r5"]={209,30,21},
  ["x_tail-edge"]={210,10,53},
  ["x_tail-l-bank1"]={211,34,53},
  ["x_tail-l-bank2"]={212,22,53},
  ["x_tail-l0"]={213,43,53},
  ["x_tail-l1"]={214,43,53},
  ["x_tail-l2"]={215,43,53},
  ["x_tail-l3"]={216,43,53},
  ["x_tail-l4"]={217,43,53},
  ["x_tail-l5"]={218,43,53},
  ["x_tail-r-bank1"]={219,34,53},
  ["x_tail-r-bank2"]={220,22,53},
  ["x_tail-r0"]={221,43,53},
  ["x_tail-r1"]={222,43,53},
  ["x_tail-r2"]={223,43,53},
  ["x_tail-r3"]={224,43,53},
  ["x_tail-r4"]={225,43,53},
  ["x_tail-r5"]={226,43,53},
}

end)()
  local offsets={patrick=145711,spongebob=890762}
  local rewrite={full_rewrite=true,byte_order="little"}
  local function paint_pose(id,pack,i,w,h)
    local first,last=string.unpack("<I4I4",pack,1+(i-1)*4)
    local raw=assert(zlib.inflate(pack:sub(first+1,last)))
    assert(#raw==2*w*h,"incomplete neon pose")
    lv_canvas_blit_rgb565(id,0,0,w,h,raw,rewrite)
  end
  local function sprite(key,w,h)
    if not cache[key] then
      local entry=sprite_index and sprite_index[key]
      if entry then
        local id=lv_canvas_create(lv_scr_act(),entry[2],entry[3],LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
        if id and id>0 then
          lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
          lv_canvas_frame_begin(id)
          paint_pose(id,poses,entry[1],entry[2],entry[3])
          lv_canvas_frame_end(id)
          local handle=assert(lv_snapshot_take(id,LV_IMG_CF_TRUE_COLOR_ALPHA))
          lv_obj_del(id)
          cache[key]={handle=handle}
          return cache[key]
        end
      end
      error("missing neon sprite: "..key)
    end
    return cache[key]
  end
  function renderer.bubble(canvas,b,now)
    local key,size
    if b.stage=="rise" then
      local radius=math.min(6,math.max(0,math.floor((b.r-.75)/.375+.5)))
      local sway=math.sin(now*4.6+b.phase)
      local pose=sway<-.4 and 0 or (sway>.4 and 2 or 1)
      key,size="rise"..radius.."-"..pose,11
    elseif b.stage=="cap" then
      local radius=math.min(4,math.max(2,math.floor(b.r+.5)))
      local pose=math.min(2,math.floor(b.age/.07))
      key,size="cap"..radius.."-"..pose,13
    elseif b.stage=="fade" then
      key,size="fade"..math.min(2,math.floor(b.age*15)),5
    else
      key,size="pop"..math.min(9,math.floor(b.age*10/.52)),29
    end
    lv_canvas_draw_img(canvas,math.floor(b.x+.5)-size//2,math.floor(b.y+.5)-size//2,
      sprite("bubble-"..key,size,size))
  end
  function renderer.scene(canvas,tank)
    lamp_calm=1-math.min(.85,tank.slosh/22)
    -- Clear last frame, then draw the static keyed glass and the alpha sprites.
    lv_canvas_fill_bg(canvas,0x000000,255)
    if not glass then
      local raw=assert(zlib.inflate(asset(dir,1716826,2329)))
      local offset=0
      glass={}
      for _,r in ipairs({{0,3,320,2},{0,5,7,205},{313,5,7,205},{0,210,320,30}}) do
        local w,h=r[3],r[4]
        local id=assert(lv_canvas_create(lv_scr_act(),w,h,LV_IMG_CF_TRUE_COLOR))
        lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
        lv_canvas_frame_begin(id)
        lv_canvas_blit_rgb565(id,0,0,w,h,raw:sub(offset+1,offset+2*w*h),rewrite)
        lv_canvas_frame_end(id)
        offset=offset+2*w*h
        glass[#glass+1]={x=r[1],y=r[2],canvas_id=id}
      end
      assert(offset==#raw)
    end
    for _,r in ipairs(glass) do lv_canvas_draw_img(canvas,r.x,r.y,r) end
    draw_water(canvas,tank.neon_water.line)
    for i,p in ipairs(tank.plants) do
      local tip=tank:plant_tip(p,i)
      local bed=222+1.5*math.sin(p.x*.062)+.7*math.sin(p.x*.14)
      M.plant(canvas,p,math.floor(bed+.5),tip-p.x,draw_leaves)
    end
    for _,f in ipairs(tank.floor_stock) do renderer.fish(canvas,f,tank.time,f.x,f.y) end
  end
  -- Each run holds only visible pixels. Draw directly into the tank so intervening
  -- fish, water and glass remain visible through gaps in the net and body.
  local function draw_runs(canvas,x,y,data,opts)
    local pos=1
    while pos<=#data do
      local dx,dy,width=data:byte(pos,pos+2)
      opts.offset=pos+2
      lv_canvas_blit_rgb565(canvas,x+dx,y+dy,width,1,data,opts)
      pos=pos+3+2*width
    end
  end

  local function draw_floor(canvas,key,x,y)
    lv_canvas_draw_img(canvas,x,y,sprite(key))
  end
  function renderer.crab(canvas,index,now)
    local phase=(now*.19+index*.9)%(2*math.pi)
    local stride=math.max(-1,math.min(1,math.sin(phase)*1.45))
    local x=151+(index-1)*30+stride*65
    local pose=math.abs(stride)<1 and math.floor(now*6)%2 or 0
    local bed=222+1.5*math.sin(x*.062)+.7*math.sin(x*.14)
    draw_floor(canvas,"crab"..pose,math.floor(x)-17,math.floor(bed)-15)
  end
  local function pixel(v) return math.floor(v+.5) end
  local clips={}
  local function alpha_canvas(w,h,preferred)
    local format=preferred or LV_IMG_CF_TRUE_COLOR_ALPHA or LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED
    local id=format and lv_canvas_create(lv_scr_act(),w,h,format)
    if id and id>0 then
      lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
      return id
    end
  end
  local function close_clip(clip)
    for _,pose in pairs(clip.idle) do lv_snapshot_free(pose.image.handle) end
    if clip.fd then clip.fd:close() end
  end
  local function read_exact(fd,n)
    local data=fd:read(n)
    if data and #data==n then return data end
    if not data or #data==0 then return nil end
    local parts={data}
    local left=n-#data
    while left>0 do
      local part=fd:read(left)
      if not part or #part==0 then return nil end
      parts[#parts+1]=part
      left=left-#part
    end
    return table.concat(parts)
  end
  local function read_pose(clip,index,side)
    if not clip.fd then clip.fd=file.open(clip.pack_path,"r") end
    local fd=clip.fd
    if not fd then return nil end
    if not clip.offsets then
      if fd:seek("set",clip.base)~=clip.base then return nil end
      local header=read_exact(fd,4)
      if not header then return nil end
      local bytes=string.unpack("<I4",header)
      if bytes<12 or bytes%8~=4 or bytes>65536 then return nil end
      local offsets=read_exact(fd,bytes-4)
      if not offsets then return nil end
      clip.offsets=header..offsets
      clip.frames_per_side=(bytes//4-1)//2
    end
    if index<0 or index>=clip.frames_per_side then return nil end
    local slot=index+(side=="r" and clip.frames_per_side or 0)
    local first,last=string.unpack("<I4I4",clip.offsets,1+slot*4)
    if last<=first or fd:seek("set",clip.base+first)~=clip.base+first then return nil end
    local bytes=read_exact(fd,last-first)
    if bytes then return zlib.inflate(bytes) end
  end
  local function draw_buddy(canvas,tank,a,now)
    local art=a.art
    local clip=clips[a.name]
    if not clip then
      clip={idle={},options={byte_order="little"},pack_path=dir.."/neon.pack",base=offsets[a.name]}
      clips[a.name]=clip
    end
    local side=a.side>0 and "r" or "l"
    local x=pixel(a.x)-(a.side>0 and art.footX or art.w-1-art.footX)
    local y=pixel(a.y)+17-art.footY
    local index=tank.buddy_ai.frame(a,now)-1
    if poses then
      local idle=index==0 or index>=art.last
      local key=side..index
      local pose=clip.idle[key] or clip.last
      if not pose or index~=pose.index or side~=pose.side then
        local ok,runs=pcall(read_pose,clip,index,side)
        if ok and type(runs)=="string" and #runs>0 then
          pose={index=index,side=side,runs=runs}
          -- Only the resting and walking poses recur frequently.
          if idle then
            local tile=alpha_canvas(art.w,art.h,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
            if tile then
              lv_canvas_frame_begin(tile)
              lv_canvas_fill_bg(tile,0,255)
              draw_runs(tile,0,0,runs,clip.options)
              lv_canvas_frame_end(tile)
              local handle=lv_snapshot_take(tile,LV_IMG_CF_TRUE_COLOR_ALPHA)
              lv_obj_del(tile)
              if handle and handle>0 then
                pose.image={handle=handle}
                pose.runs=nil
                clip.idle[key]=pose
              end
            end
          end
        elseif clip.fd then
          clip.fd:close()
          clip.fd=nil
        end
      end
      -- Every tick clears the tank. Even when SD is busy, repaint the last
      -- complete pose at its own facing anchor and retry the new frame next tick.
      if pose then
        clip.last=pose
        x=pixel(a.x)-(pose.side=="r" and art.footX or art.w-1-art.footX)
        if pose.image then lv_canvas_draw_img(canvas,x,y,pose.image)
        else draw_runs(canvas,x,y,pose.runs,clip.options) end
      end
    end
  end
  local tuckSizes={{12,15},{10,11},{8,8},{6,5}}
  local function draw_little_jelly(canvas,f,now)
    local frame=math.floor(now*3.6+f.phase)%4
    local stage=math.floor((f.fold or 0)*4+.5)
    local size=tuckSizes[stage]
    local w,h,key=15,21,"buddy-jelly"..frame
    if size then w,h,key=size[1],size[2],"buddy-tuck"..stage end
    lv_canvas_draw_img(canvas,pixel(f.x)-w//2,pixel(f.y)-h//2,sprite(key,w,h))
  end
  function renderer.buddies(canvas,tank,now)
    for name,clip in pairs(clips) do
      if tank.config[name]==0 then close_clip(clip);clips[name]=nil end
    end
    if not tank.buddy_jellies then return end
    for _,f in ipairs(tank.buddy_jellies) do
      if now>=(f.arrives or 0) and (f.fold or 0)<.7 then draw_little_jelly(canvas,f,now) end
    end
    for _,a in ipairs(tank.buddies) do
      draw_buddy(canvas,tank,a,now)
      -- Once tucked inside the hoop, keep the pink bell visible through the mesh.
      if a.target and (a.target.fold or 0)>=.7 then draw_little_jelly(canvas,a.target,now) end
    end
  end
  function renderer.fish(canvas,f,now,x,y,scale)
    local rate=swim_rates[f.id] or 4.5
    local pose=math.floor(now*rate+f.phase)%2
    if f.id=="jelly" then pose=math.floor((now*.62+f.phase)*8)%8 end
    if f.id=="starfish" then
      local rock=math.sin(now*1.3+f.phase)
      pose=rock<-.4 and 0 or (rock>.4 and 1 or 2)
    end
    local key=f.id..(f.facing>0 and "-r" or "-l")..pose
    local w,h=f.species.half_width,f.species.half_height
    local flip=f.belly_up
    local front=false
    if f.stroke then
      local side=f.face>=0 and "-r" or "-l"
      local view=math.abs(f.face)
      if view<.23 then
        front=true
        key=f.id.."-edge"
        w=math.max(10,math.floor(w/2))/2
      elseif view<.80 then
        local bank=view<.54 and 2 or 1
        key=f.id..side.."-bank"..bank
        w=math.floor(2*w*(bank==2 and .50 or .78)+.5)/2
      else
        key=f.id..side..(math.floor(f.stroke*6+.5)%6)
      end
    end
    if f.id=="snail" and f.tilt and f.tilt~=0 then
      key=key.."-t"..f.tilt
      w,h=18,18
    end
    if flip and not scale then scale=1 end
    local options=scale and {zoom=math.floor(256*scale+.5),pivot={x=math.floor(w),y=math.floor(h)},antialias=true}
    if options and flip then options.angle=1800 end
    local left,top=math.floor(x-w),math.floor(y-h)
    if f.id=="starfish" or f.id=="snail" then
      draw_floor(canvas,key,left,top)
      return
    end
    local src=sprite(key,2*w,2*h)
    if f.id=="large" then
      local t=now+f.phase
      local light=(.5+.5*math.sin(t*2))*lamp_calm
      if f.spark and f.spark>now then light=light+.25 end
      local level=math.max(0,math.min(7,math.floor(light*7+.5)))
      local facing=f.face or f.facing
      local dx=(front and .5 or (facing>=0 and .86 or .14))*(2*w-1)
      local dy=(front and .16 or .25)*(2*h-1)+1
      local zoom=options and options.zoom/256 or 1
      local sign=flip and -1 or 1
      local cx=left+math.floor(w)+(dx-math.floor(w))*zoom*sign
      local cy=top+math.floor(h)+(dy-math.floor(h))*zoom*sign
      local lamp_options=scale and {zoom=options.zoom,pivot={x=16,y=16},antialias=true}
      if lamp_options and flip then lamp_options.angle=1800 end
      lv_canvas_draw_img(canvas,math.floor(cx+.5)-16,math.floor(cy+.5)-16,sprite("lure"..level,33,33),lamp_options)
    end
    -- The antenna and facial strokes must stay in front of their halo.
    lv_canvas_draw_img(canvas,left,top,src,options)
  end
  function renderer.close()
    for _,clip in pairs(clips) do close_clip(clip) end
    for k,src in pairs(cache) do
      if type(src)=="table" then
        if src.handle then lv_snapshot_free(src.handle) else lv_obj_del(src.canvas_id) end
      end
      cache[k]=nil
    end
    if glass then for _,r in ipairs(glass) do lv_obj_del(r.canvas_id) end;glass=nil end
  end
  return renderer
end
return M
