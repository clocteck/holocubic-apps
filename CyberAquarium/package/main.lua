-- SPDX-License-Identifier: GPL-3.0-only
local current = assert(app.current(), "Cyber Aquarium requires the Cubic app launcher")
local directory = assert(current.entry:match("^(.*)/[^/]+$"), "Cannot find app directory")
local Aquarium = dofile(directory .. "/aquarium.lua")
local web = dofile(directory .. "/web.lua").new(directory, Aquarium)
local mic,reef
local Faces
local function get_reef()
  if not reef then reef=dofile(directory .. "/espresso.lua").new(directory) end
  return reef
end
local neon
local tank = Aquarium.new(web.config,Aquarium.uses_reef(web.config.style) and get_reef() or nil)
local function open_neon()
  if not tank.buddy_ai then
    tank.buddy_ai=dofile(directory.."/jelly-buddies.lua")
    tank.buddy_ai.configure(tank,tank.config)
  end
  return dofile(directory.."/neon.lua").new(directory)
end
tank.angling=dofile(directory.."/fishing.lua").new()
local function target_fps()
  if tank.config.style==4 then return tank.config.neon_fps end
  return tank.config.style==3 and 25 or 30
end
local function frame_period(target)
  if target==20 then return 50 end
  return target==25 and 40 or 33
end
local frames = {count=0, fps=0, target=target_fps()}
frames.period=frame_period(frames.target)

local root = lv_scr_act()
lv_obj_clean(root)
lv_obj_set_style_bg_color(root, 0x000000, 0)
lv_obj_set_style_bg_opa(root, 255, 0)
lv_obj_clear_flag(root, LV_OBJ_FLAG_SCROLLABLE)

local canvas = assert(lv_canvas_create(root, 320, 240, LV_IMG_CF_TRUE_COLOR))
lv_obj_set_pos(canvas, 0, 0)
local font,xtail_font,plume_font
local descriptors, xtail_descriptors, plume_descriptors = {}, {}, {}
local function draw(x, y, text, color, cache, face, target)
  cache = cache or descriptors
  local dsc = cache[color]
  if not dsc then
    dsc = { font_handle = face or font, color = color }
    cache[color] = dsc
  end
  x = math.floor(x + 0.5)
  lv_canvas_draw_text(target or canvas, x, math.floor(y + 0.5), 320 - x, text, dsc)
end

local function circle(x, y, radius, color, width)
  lv_canvas_draw_arc(canvas, math.floor(x + 0.5), math.floor(y + 0.5), radius, 0, 360, color, 255, width or 1)
end

local water = {"---", "---", "--~", "~~~", "~--", "---"}
local surface_group_width = Aquarium.glyph_width * 3
local surface_groups = math.floor((tank.right - tank.left) / surface_group_width)
local surface_start = (tank.left + tank.right - surface_groups * surface_group_width) / 2


local draw_plant
local jelly_frames={}
local function release_jelly()
  for pose,source in pairs(jelly_frames) do
    lv_img_free_handle(source.handle)
    jelly_frames[pose]=nil
  end
end

local function prepare_line_art(now)
  if tank.config.style~=1 or tank.config.jelly==0 then
    if next(jelly_frames) then release_jelly() end
    return
  end
  local function prepare(fish)
    if fish.id=="jelly" then
      local pose=math.floor((now*2.7+fish.phase)*16/(2*math.pi))%16
      if not jelly_frames[pose] then
        local h=lv_img_load_bmp565(directory.."/line/j"..pose..".bmp")
        assert(h and h>0,"Cannot load jellyfish frame "..pose)
        jelly_frames[pose]={handle=h}
      end
      fish.jelly_frame=jelly_frames[pose]
    end
  end
  for _,f in ipairs(tank.fish) do prepare(f) end
  for _,f in ipairs(tank.dying) do prepare(f) end
end

local crab_style = {color=0xF28A78, width=1}
local function crab(index, now)
  if neon then neon.crab(canvas,index,now);return end
  local phase = now * 0.68 + 2.5 * index
  local x = math.floor(160 + math.sin(phase * 0.29 + index) * 120)
  local y = tank.bottom - 5
  local stride = math.floor(math.sin(phase * 5) * 2 + 0.5)
  local function line(x1,y1,x2,y2)
    lv_canvas_draw_line(canvas, x+x1, y+y1, x+x2, y+y2, crab_style.color, 255, 1)
  end
  lv_canvas_draw_line(canvas, {x-7,y-4,x-5,y-7,x+5,y-7,x+7,y-4,x+4,y,x-4,y,x-7,y-4}, 7, crab_style)
  for d = -1, 1, 2 do
    line(d*3,-7,d*4,-10)
    line(d*6,-5,d*11,-9)
    line(d*11,-9,d*13,-12)
    line(d*11,-9,d*10,-12)
    for j = 1, 3 do
      local knee = d*(7 + j*2)
      line(d*5,-4+j,knee,-3+j)
      line(knee,-3+j,knee+d*2+stride,1+j)
    end
  end
end

local function draw_fish(fish, now, target, x, y)
  local kind = fish.species
  if not x then x,y=tank.angling:position(fish,now) end
  if tank.config.style==4 then
    local scale=not target and fish.scale or nil
    if scale and math.abs(scale-1)<0.001 then scale=nil end
    neon.fish(target or canvas,fish,now,x,y,scale)
    return
  end
  if fish.id=="jelly" then
    lv_canvas_draw_img(target or canvas,math.floor(x-kind.half_width+.5),math.floor(y-kind.half_height+.5),fish.jelly_frame)
    return
  end
  local facing_right = fish.facing > 0
  local frames = facing_right and kind.right or kind.left
  local left = x - kind.half_width
  local top = y - kind.half_height
  if kind.wave then
    local body = frames[1][1]
    for column = 1, #body do
      local dy = math.sin(now * 5.6 + fish.phase + (column - 1) * 0.85) * 1.5
      draw(left + (column - 1) * 8, top + dy, body:sub(column, column), fish.color,nil,nil,target)
    end
  elseif kind.fin_color then
    local stroke = math.sin(now * 5.4 + fish.phase)
    local frame = frames[stroke > 0.15 and 2 or 1]
    for row, letters in ipairs(frame) do
      for column = 1, #letters do
        local ch = letters:sub(column, column)
        if ch ~= " " then
          local tail_column = facing_right and column or #letters - column + 1
          local dy = tail_column == 1 and stroke * 3 or tail_column == 2 and stroke * 1.1 or 0
          local color = (row ~= 2 or tail_column == 1) and kind.fin_color or fish.color
          if ch == "o" then
            color = 0xEAFAFF
            if fish.spark > now then ch = "O" end
          end
          draw(left + (column - 1) * kind.advance, y - 14.5 + (row - 1) * kind.row_height + dy,
            ch, color, xtail_descriptors, xtail_font,target)
        end
      end
    end
  else
    local frame = frames[1 + math.floor(now * 5 + fish.phase) % #frames]
    local compact = fish.id == "plume"
    for row, letters in ipairs(frame) do
      draw(left, top + (row - 1) * kind.row_height, letters, fish.color,
        compact and plume_descriptors or descriptors, compact and plume_font or font,target)
    end
  end
end

-- Cache the actual character-art pose once per catch so every glyph and fin
-- scales together. The keyed off-screen canvas is never shown as a widget.
local catch_canvas,catch_subject
local function prepare_catch(now)
  local r=tank.angling
  if r.phase~="lift" or tank.config.style~=1 then catch_subject=nil;return end
  if catch_subject==r.fish then return end
  if tank.config.style==1 and r.fish.id=="jelly" and not r.fish.jelly_frame then
    if not jelly_frames[0] then
      local h=lv_img_load_bmp565(directory.."/line/j0.bmp")
      assert(h and h>0,"Cannot load jellyfish pose");jelly_frames[0]={handle=h}
    end
    r.fish.jelly_frame=jelly_frames[0]
  end
  if not catch_canvas then
    catch_canvas=assert(lv_canvas_create(root,104,56,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED))
    lv_obj_set_pos(catch_canvas,-110,0)
    lv_obj_add_flag(catch_canvas,LV_OBJ_FLAG_HIDDEN)
  end
  lv_canvas_frame_begin(catch_canvas)
  lv_canvas_fill_bg(catch_canvas,0,255)
  draw_fish(r.fish,now,catch_canvas,52,28)
  lv_canvas_frame_end(catch_canvas)
  catch_subject=r.fish
end

local function draw_line_catch()
  local r=tank.angling
  if r.phase~="lift" then return end
  local scale=r.scale*(r.fish.scale or 1)
  if neon then
    if math.abs(scale-1)<0.001 then scale=nil end
    neon.fish(canvas,r.fish,r.started,r.air_x,r.air_y,scale)
    return
  end
  lv_canvas_draw_img(canvas,math.floor(r.air_x-52+.5),math.floor(r.air_y-28+.5),{canvas_id=catch_canvas},
    {zoom=math.floor(256*scale+.5),pivot={x=52,y=28},antialias=true})
end

-- The firmware supports zoom on draw_img, but rotation requires two canvases.
-- Cache one frozen pose while upside down. Only scaled text fish need animation snapshots.
local poses={}
local scratch,rotated
local function new_tile()
  local tile=assert(lv_canvas_create(root,104,56,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED))
  lv_obj_add_flag(tile,LV_OBJ_FLAG_HIDDEN)
  return tile
end

local function release_poses()
  for f,pose in pairs(poses) do
    lv_snapshot_free(pose.handle)
    poses[f]=nil
  end
  if scratch then lv_obj_del(scratch);scratch=nil end
  if rotated then lv_obj_del(rotated);rotated=nil end
end

local function prepare_poses(now)
  local line=tank.config.style==1 and tank.config.growth==1
  if not line and not tank.play_dead and #tank.dying==0 then
    if scratch then release_poses() end
    return
  end
  local function prepare(f)
    local flip=f.belly_up or false
    if not flip and not (line and f.scale<1) then return end
    local pose=poses[f]
    if pose then
      pose.used=true
      if pose.flip==flip and (flip or (pose.facing==f.facing and now<pose.refresh)) then return end
      lv_snapshot_free(pose.handle)
      poses[f]=nil
    end
    scratch=scratch or new_tile()
    lv_canvas_frame_begin(scratch)
    lv_canvas_fill_bg(scratch,0,255)
    if Aquarium.uses_reef(tank.config.style) then
      local kind=f.species
      lv_canvas_draw_img(scratch,52-math.floor(kind.half_width),28-math.floor(kind.half_height),reef:sprite_source(f))
    else
      draw_fish(f,now,scratch,52,28)
    end
    lv_canvas_frame_end(scratch)
    local source=scratch
    if flip then
      rotated=rotated or new_tile()
      lv_canvas_frame_begin(rotated)
      lv_canvas_fill_bg(rotated,0,255)
      lv_canvas_transform(rotated,scratch,1800,256,0,0,52,28,false)
      lv_canvas_frame_end(rotated)
      source=rotated
    end
    local handle=lv_snapshot_take(source,LV_IMG_CF_TRUE_COLOR_ALPHA)
    if handle then
      poses[f]={handle=handle,used=true,flip=flip,facing=f.facing,refresh=now+0.12}
    end
  end
  for _,f in ipairs(tank.fish) do prepare(f) end
  for _,f in ipairs(tank.dying) do prepare(f) end
  for f,pose in pairs(poses) do
    if pose.used then pose.used=nil
    else lv_snapshot_free(pose.handle);poses[f]=nil end
  end
end

local function draw_pose(f,now)
  local pose=poses[f]
  if not pose then
    if Aquarium.uses_reef(tank.config.style) then
      lv_canvas_draw_img(canvas,math.floor(f.x-f.species.half_width),math.floor(f.y-f.species.half_height),reef:sprite_source(f))
    else draw_fish(f,now) end
    return
  end
  local x,y=tank.angling:position(f,now)
  lv_canvas_draw_img(canvas,math.floor(x-52+.5),math.floor(y-28+.5),pose,
    {zoom=math.floor(256*(f.scale or 1)+.5),pivot={x=52,y=28},antialias=false})
end

local function draw_heart(cx, cy, opacity)
  local pts={cx,cy+4, cx-5,cy-1, cx-5,cy-4, cx-3,cy-6, cx,cy-3,
    cx+3,cy-6, cx+5,cy-4, cx+5,cy-1, cx,cy+4}
  for i=1,#pts do pts[i]=math.floor(pts[i]+0.5) end
  lv_canvas_draw_line(canvas,pts,#pts//2,{color=0xFF5C8A,width=2,opa=opacity})
end

local function draw_fish_state(fish, now)
  if fish.dying then return end
  local kind=fish.species
  local scale=fish.scale or 1
  local x,y=fish.x,fish.y
  if tank.angling then x,y=tank.angling:position(fish,now) end
  local top=y-kind.half_height*scale-13
  if fish.sleeping or tank.play_dead then
    local count=1+math.floor((now*2+(fish.phase or 0))%3)
    local left=math.max(tank.left,math.min(tank.right-26,x+2))
    draw(left, math.max(0,top), string.rep("z",count), 0xBFE8FF)
    return
  end
  local bonk=fish.bonk and now<fish.bonk
  if fish.heart_until and now<fish.heart_until then
    local remain=fish.heart_until-now
    local alpha=math.floor(255*math.min(1,remain/Aquarium.heart_fade))
    if alpha>0 then
      local cx=math.max(tank.left+6,math.min(tank.right-6,x))
      draw_heart(cx,top-(bonk and 16 or 4),alpha)
    end
  end
  if bonk then
    local left=math.max(tank.left,math.min(tank.right-34,x-14))
    draw(left, top, "bonk", 0xFFB347)
  end
end

local function draw_eggs(now)
  for _, egg in ipairs(tank.eggs or {}) do
    local x = math.floor(egg.x + 0.5)
    local y = math.floor(egg.y + 0.5)
    local pulse = 0.5 + 0.5 * math.sin(now * 2.2 + (egg.phase or 0))
    lv_canvas_draw_arc(canvas, x, y, 4, 0, 360, 0xFFCF8A,
      math.floor(70 + 55 * pulse), 1)
    lv_canvas_draw_arc(canvas, x, y, 2, 0, 360, 0xFFE6B5, 235, 2)
    lv_canvas_draw_arc(canvas, x - 1, y - 1, 1, 0, 360, 0xFFF7E6, 255, 1)
  end
end

local function render(first)
  if tank.config.style==4 and not neon then neon=open_neon()
  elseif tank.config.style~=4 and neon then neon.close();neon=nil end
  local now = tank.time
  if reef and reef.discard then reef:release_unused() end
  if Aquarium.uses_reef(tank.config.style) and (first or reef.pending) then
    local ready,why=reef:prepare_frame(tank,first)
    if not ready then
      local fallback={}
      for k,v in pairs(web.config) do fallback[k]=v end
      fallback.style=1
      web.config,web.notice=fallback,why
      tank:configure(fallback)
      reef:trim(fallback)
    end
  end
  prepare_line_art(now)
  if not font and (tank.config.style==1 or tank.config.sleep==1 or tank.config.play_dead==1 or tank.config.temper==1) then
    font=assert(lv_font_load(directory .. "/aquarium-ascii.bin"))
  end
  if tank.config.style==1 then
    if #tank.plants>0 and not draw_plant then draw_plant=dofile(directory.."/plants.lua") end
    if tank.config.x_tail>0 and not xtail_font then xtail_font=assert(lv_font_load(directory .. "/x-tail.bin")) end
    if tank.config.plume>0 and not plume_font then plume_font=assert(lv_font_load(directory .. "/plume-small.bin")) end
  end
  if tank.config.sky==1 then
    if not tank.sky then
      Faces=dofile(directory.."/clock_faces.lua")
      tank.sky=dofile(directory.."/sky.lua").new(directory)
      tank.sky.draw_background=Faces.draw
    end
    tank.sky:update(now)
    Faces.prepare(tank.sky,tank.config.clock_face,tank.config.style)
  elseif tank.sky then
    tank.sky:close()
    tank.sky,Faces=nil,nil
  end
  prepare_poses(now)
  prepare_catch(now)
  lv_canvas_frame_begin(canvas)
  if Aquarium.uses_reef(tank.config.style) then
    reef:draw(canvas,tank)
    if tank.advanced then
      draw_eggs(now)
      for _,f in ipairs(tank.fish) do
        if f.belly_up then draw_pose(f,now) end
        draw_fish_state(f,now)
      end
      for _,f in ipairs(tank.dying) do draw_pose(f,now) end
    end
    if tank.config.fishing==1 then tank.angling:draw(canvas,tank) end
    lv_canvas_frame_end(canvas)
    return
  end
  if neon then neon.scene(canvas,tank) else
  lv_canvas_fill_bg(canvas, 0x000000, 255)
  if tank.sky then tank.sky.draw_background(canvas,tank) end

  for i = 0, surface_groups - 1 do
    local x = surface_start + i * surface_group_width
    local sample_x = tank.left + (tank.right - tank.left) * i / (surface_groups - 1)
    local y = tank:surface(sample_x)
    local glyph = water[1 + (i + math.floor(now * 3)) % #water]
    draw(x, y - 8, glyph, 0x2ABFDE)
  end
  end
  for _, b in ipairs(tank.bubbles) do
    if neon then
      neon.bubble(canvas,b,now)
    else
      circle(b.x, b.y, b.r, 0x469CFF)
    end
  end

  if not neon then
    for i,plant in ipairs(tank.plants) do
      local tip_x=tank:plant_tip(plant,i)
      draw_plant(canvas,plant.kind,plant.x,tank.bottom-2,plant.height,tip_x-plant.x)
    end
  end

  for i = 1, tank.config.crabs do crab(i, now) end

  if #tank.eggs>0 then draw_eggs(now) end
  for _, fish in ipairs(tank.fish) do
    if poses[fish] then draw_pose(fish,now) else draw_fish(fish,now) end
    if fish.spark > now then
      draw(fish.spark_x-4, fish.spark_y-10, "*", 0xFFECA2)
    end
  end
  if tank.advanced then
    for _,fish in ipairs(tank.dying) do draw_pose(fish,now) end
    for _,fish in ipairs(tank.fish) do draw_fish_state(fish,now) end
  end
  if neon then neon.buddies(canvas,tank,now) end
  draw_line_catch()
  for _, pellet in ipairs(tank.food) do
    circle(pellet.x, pellet.y, pellet.radius, 0xFFDC40, 2)
  end

  if tank.config.fishing==1 then tank.angling:draw(canvas,tank) end
  lv_canvas_frame_end(canvas)
end

local timer,input
local stopped = false
local function stop()
  if stopped then return end
  stopped = true
  if input then input:close();input=nil end
  app.set_home_exit(true)
  if neon then neon.close();neon=nil end
  if tank.sky then tank.sky:close() end
  mic:stop()
  web:close()
  if timer then
    timer:unregister()
    timer = nil
  end
  app.on("imu", nil)
  lv_obj_del(canvas)
  if catch_canvas then lv_obj_del(catch_canvas) end
  release_poses()
  release_jelly()
  if reef then reef:trim() end
  if plume_font then lv_font_free(plume_font) end
  if xtail_font then lv_font_free(xtail_font) end
  if font then lv_font_free(font) end
end

local last_ms,sample_start
local sample_count=0
local function tick()
  if app.exiting() then
    stop()
    return
  end
  local now_ms = millis()
  local target=target_fps()
  if target~=frames.target then
    frames.target,frames.fps=target,0
    sample_start,sample_count=now_ms,0
  end
  local period=frame_period(target)
  if period~=frames.period then
    timer:interval(period)
    frames.period=period
  end
  local elapsed = ((now_ms - last_ms) & 0x7fffffff) / 1000
  local dt = math.min(elapsed, 0.16)
  if tank.config.style==4 and not neon then neon=open_neon()
  elseif tank.config.style~=4 and neon then neon.close();neon=nil end
  local now = tank.time + elapsed
  local pad=controller and controller.state and controller.state("ble-main")
  input:pad(pad)
  if stopped then return end
  last_ms = now_ms
  if imu and imu.raw then
    local ax, ay, az, _, _, _, _, seq = imu.raw()
    tank:sample(ax, ay, az, seq, now)
  end
  mic:poll(now, tank)
  tank:step(now, dt, elapsed)
  render()
  frames.count,sample_count=frames.count+1,sample_count+1
  local ms = ((millis()-sample_start) & 0x7fffffff)
  if ms>=3000 then
    frames.fps=math.floor(sample_count*10000/ms+0.5)/10
    sample_start,sample_count=millis(),0
  end
end

render(true)
mic=dofile(directory .. "/microphone.lua").new()
mic:set(web.config.fishing==1 and 0 or web.config.sound)
web:start(tank,mic,get_reef,frames)
timer = tmr.create()
last_ms=millis()
sample_start=last_ms
local function rod(ts)
  local ms=ts or millis()
  local offset=((ms-last_ms+0x40000000)&0x7fffffff)-0x40000000
  tank.angling:press(tank,math.max(0,tank.time+offset/1000))
end
input=dofile(directory.."/fishing_input.lua").new(key,rod,
  function() web:toggle_fishing(tank,mic) end,function() stop();app.exit() end)
app.on("imu", function(_,roll,pitch,gx,gy,gz,ts)
  tank:orient(roll,pitch)
  input:orientation(roll,ts or millis())
end)
assert(app.set_home_exit(false))
timer:alarm(frames.period, tmr.ALARM_AUTO, function()
  local ok, err = pcall(tick)
  if not ok then
    local message="frame "..frames.count..": "..tostring(err)
    pcall(file.putcontents,directory.."/last-error.txt",message)
    print("Cyber Aquarium: "..message)
    pcall(stop)
    app.exit()
  end
end)
