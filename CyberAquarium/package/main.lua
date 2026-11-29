-- SPDX-License-Identifier: GPL-3.0-only
local current = assert(app.current(), "Cyber Aquarium requires the Cubic app launcher")
local directory = assert(current.entry:match("^(.*)/[^/]+$"), "Cannot find app directory")
local Aquarium = dofile(directory .. "/aquarium.lua")
local web = dofile(directory .. "/web.lua").new(directory, Aquarium)
local mic,reef
local function get_reef()
  if not reef then reef=dofile(directory .. "/espresso.lua").new(directory) end
  return reef
end
local tank = Aquarium.new(web.config,web.config.style==2 and get_reef() or nil)
local interval = 33 -- Both styles target 30 fps.
local frames = {count=0, fps=0, period=interval}

local root = lv_scr_act()
lv_obj_clean(root)
lv_obj_set_style_bg_color(root, 0x000000, 0)
lv_obj_set_style_bg_opa(root, 255, 0)
lv_obj_clear_flag(root, LV_OBJ_FLAG_SCROLLABLE)

local canvas = assert(lv_canvas_create(root, 320, 240, LV_IMG_CF_TRUE_COLOR))
lv_obj_set_pos(canvas, 0, 0)
local font,xtail_font,plume_font
local descriptors, xtail_descriptors, plume_descriptors = {}, {}, {}
local function draw(x, y, text, color, cache, face)
  cache = cache or descriptors
  local dsc = cache[color]
  if not dsc then
    dsc = { font_handle = face or font, color = color }
    cache[color] = dsc
  end
  x = math.floor(x + 0.5)
  lv_canvas_draw_text(canvas, x, math.floor(y + 0.5), 320 - x, text, dsc)
end

local function circle(x, y, radius, color, width)
  lv_canvas_draw_arc(canvas, math.floor(x + 0.5), math.floor(y + 0.5), radius, 0, 360, color, 255, width or 1)
end

local water = {"---", "---", "--~", "~~~", "~--", "---"}
local surface_group_width = Aquarium.glyph_width * 3
local surface_groups = math.floor((tank.right - tank.left) / surface_group_width)
local surface_start = (tank.left + tank.right - surface_groups * surface_group_width) / 2


local stem_style = {color = 0x56996A, width = 2}

local function kelp_blade(x, height, phase, direction)
  x = math.floor(x + 0.5)
  local y = tank.bottom - 2
  local bend = math.sin(tank.time * 1.8 + phase) * 4 + tank.flow_x * 3 + direction * 2
  local lower_x = math.floor(x + bend * 0.2 + 0.5)
  local upper_x = math.floor(x + bend * 0.55 + 0.5)
  local lower_y = y - math.floor(height * 0.36)
  local upper_y = y - math.floor(height * 0.67)
  local tip_x = math.floor(x + bend + 0.5)
  lv_canvas_draw_line(canvas, {x, y, lower_x, lower_y, upper_x, upper_y, tip_x, y - height}, 4, stem_style)
  lv_canvas_draw_line(canvas, lower_x, lower_y, lower_x - direction * 6, lower_y - 6, 0x427C56, 255, 2)
  lv_canvas_draw_line(canvas, upper_x, upper_y, upper_x + direction * 5, upper_y - 5, 0x75AC7D, 255, 2)
end

local pennywort_stem = {color=0x527F64, width=1}
local leaf_colors = {0x528D72, 0x73AB86, 0x5E9B7A}

local function pennywort(plant, index)
  local tip_x, tip_y = tank:plant_tip(plant, index)
  local base_x = math.floor(plant.x+0.5)
  local base_y = tank.bottom-2
  local lean = tip_x-plant.x
  -- Three umbrella-shaped, veined leaves grow on their own curved stalks.
  for j=1,3 do
    local side = j-2
    local radius = side==0 and 6 or 4
    local x = math.floor(tip_x + 10*side + 0.5)
    local y = math.floor(tip_y + radius + (side==0 and 0 or 9+side*2) + 0.5)
    local mid_x = math.floor(base_x+side*6+lean*0.35+0.5)
    local mid_y = math.floor((base_y+y)*0.5)
    lv_canvas_draw_line(canvas,{base_x+side,base_y,mid_x,mid_y,x,y+1},3,pennywort_stem)
    circle(x,y,radius,0x294F41,radius)
    circle(x,y,radius,leaf_colors[j])
    lv_canvas_draw_line(canvas,x,y+1,x-2,y-radius+2,0x709E7B,255,1)
    lv_canvas_draw_line(canvas,x,y+1,x+radius-2,y-1,0x709E7B,255,1)
  end
end

local crab_style = {color=0xF28A78, width=1}
local function crab(index, now)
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

local function draw_fish(fish, now)
  local kind = fish.species
  local facing_right = fish.facing > 0
  local frames = facing_right and kind.right or kind.left
  local left = fish.x - kind.half_width
  local top = fish.y - kind.half_height
  if kind.wave then
    local body = frames[1][1]
    for column = 1, #body do
      local dy = math.sin(now * 5.6 + fish.phase + (column - 1) * 0.85) * 1.5
      draw(left + (column - 1) * 8, top + dy, body:sub(column, column), fish.color)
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
          draw(left + (column - 1) * kind.advance, fish.y - 14.5 + (row - 1) * kind.row_height + dy,
            ch, color, xtail_descriptors, xtail_font)
        end
      end
    end
  else
    local frame = frames[1 + math.floor(now * 5 + fish.phase) % #frames]
    local compact = fish.id == "plume"
    for row, letters in ipairs(frame) do
      draw(left, top + (row - 1) * kind.row_height, letters, fish.color,
        compact and plume_descriptors or descriptors, compact and plume_font or font)
    end
  end
end

local function render(first)
  local now = tank.time
  if tank.config.style==2 and (first or reef.pending) then
    local ready,why=reef:prepare_frame(tank,first)
    if not ready then
      local fallback={}
      for k,v in pairs(web.config) do fallback[k]=v end
      fallback.style=1
      web.config,web.notice=fallback,why
      tank:configure(fallback)
      reef:trim()
    end
  end
  if tank.config.style==1 then
    if not font then font=assert(lv_font_load(directory .. "/aquarium-ascii.bin")) end
    if tank.config.x_tail>0 and not xtail_font then xtail_font=assert(lv_font_load(directory .. "/x-tail.bin")) end
    if tank.config.plume>0 and not plume_font then plume_font=assert(lv_font_load(directory .. "/plume-small.bin")) end
  end
  lv_canvas_frame_begin(canvas)
  if tank.config.style==2 then
    reef:draw(canvas,tank)
    lv_canvas_frame_end(canvas)
    return
  end
  lv_canvas_fill_bg(canvas, 0x000000, 255)

  for i = 0, surface_groups - 1 do
    local x = surface_start + i * surface_group_width
    local sample_x = tank.left + (tank.right - tank.left) * i / (surface_groups - 1)
    local y = tank:surface(sample_x)
    local glyph = water[1 + (i + math.floor(now * 3)) % #water]
    draw(x, y - 8, glyph, 0x2ABFDE)
  end
  for _, b in ipairs(tank.bubbles) do
    circle(b.x, b.y, b.r, 0x469CFF)
  end

  for i, plant in ipairs(tank.plants) do
    if plant.round_leaf then
      pennywort(plant, i)
    else
      kelp_blade(plant.x - 4, plant.height, i * 1.3, -1)
      kelp_blade(plant.x + 4, plant.height - 9, i * 1.3 + 0.9, 1)
    end
  end

  for i = 1, tank.config.crabs do crab(i, now) end

  for _, fish in ipairs(tank.fish) do
    draw_fish(fish, now)
    if fish.spark > now then
      draw(fish.spark_x-4, fish.spark_y-10, "*", 0xFFECA2)
    end
  end
  for _, pellet in ipairs(tank.food) do
    circle(pellet.x, pellet.y, pellet.radius, 0xFFDC40, 2)
  end

  lv_canvas_frame_end(canvas)
end

local timer
local stopped = false
local function stop()
  if stopped then return end
  stopped = true
  mic:stop()
  web:close()
  if timer then
    timer:unregister()
    timer = nil
  end
  app.on("imu", nil)
  lv_obj_del(canvas)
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
  local elapsed = ((now_ms - last_ms) & 0x7fffffff) / 1000
  local dt = math.min(elapsed, 0.16)
  last_ms = now_ms
  local now = tank.time + elapsed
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
mic:set(web.config.sound)
web:start(tank,mic,get_reef,frames)
app.on("imu", function(_, roll, pitch)
  tank:orient(roll, pitch)
end)
timer = tmr.create()
last_ms=millis()
sample_start=last_ms
timer:alarm(interval, tmr.ALARM_AUTO, function()
  local ok, err = pcall(tick)
  if not ok then
    print("Cyber Aquarium: " .. tostring(err))
    pcall(stop)
    app.exit()
  end
end)
