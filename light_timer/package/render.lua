local R = {}
R.__index = R

local THEMES = {"sunset", "shore", "moon", "abyss", "bloom", "neon", "crystal"}
local TITLES = {2, 3, 4, 5, 6, 43, 44}
local W, H = 320, 240
local STRIP_ROWS = 8
local STRIP_BYTES = W * STRIP_ROWS * 2
local FRAME_BYTES = W * H * 2
local GLYPH_W, GLYPH_H = 59, 90
local GLOW_W, GLOW_H = 66, 96
local NORMAL_X = {20, 87, 154, 174, 241}
local COMPACT_X = {20, 75, 129, 183, 199, 254}
local FULL = {full_rewrite = true}

local function checked(value, reason)
  if value == false or (value == nil and reason ~= nil) then
    error(tostring(reason or "Native display operation failed"), 0)
  end
  return value
end

local function checked_id(value, reason)
  assert(value and value ~= 0, tostring(reason or "Missing native display object"))
  return value
end

local function with_file(path, fn, ...)
  local fd = assert(file.open(path, "r"), "Missing timer art: " .. path)
  local ok, data = pcall(fn, fd, ...)
  fd:close()
  if not ok then error(data, 0) end
  return data
end

local function read_exact(fd, n)
  if n == 0 then return "" end
  local part = fd:read(math.min(n, 8192))
  assert(part and #part > 0, "Short timer art record")
  if #part == n then return part end
  local chunks = {part}
  n = n - #part
  while n > 0 do
    part = fd:read(math.min(n, 8192))
    assert(part and #part > 0, "Short timer art record")
    chunks[#chunks + 1] = part
    n = n - #part
  end
  return table.concat(chunks)
end

local function uint32(data, start)
  local a, b, c, d = data:byte(start, start + 3)
  return a + b * 256 + c * 65536 + d * 16777216
end

local function read_entry(fd, record)
  assert(fd:seek("set", (record - 1) * 4))
  local index = read_exact(fd, 8)
  local first, last = uint32(index, 1), uint32(index, 5)
  assert(last > first and last - first <= W * H * 2, "Invalid timer art index")
  assert(fd:seek("set", first))
  return read_exact(fd, last - first)
end

local function shape_bank(offset, count, length, tile_bytes)
  assert(count>0, "Empty timer font")
  return {shape={}, count=count, tile_bytes=tile_bytes, tables_at=offset+1+length*11, size=length*tile_bytes}
end

local function shape_group(length, first)
  return math.min(11-first, math.max(1, STRIP_BYTES//length))
end

local function store_shapes(bank, first, length, bytes)
  for j=0,#bytes//length-1 do bank.shape[first+j]=bytes:sub(j*length+1,(j+1)*length) end
end

local function read_shape(fd, offset, length, tile_bytes)
  assert(fd:seek("set",offset))
  local bank=shape_bank(offset,read_exact(fd,1):byte(),length,tile_bytes)
  local first=0
  while first<11 do
    local group=shape_group(length,first)
    store_shapes(bank,first,length,read_exact(fd,group*length))
    first=first+group
  end
  return bank
end

local function store_palette(bank, palette)
  local tiles,stride={},bank.tile_bytes
  for i=0,bank.count-1 do tiles[string.char(i)]=palette:sub(i*stride+1,(i+1)*stride) end
  bank.tiles,bank.cached_value,bank.pixels=tiles,nil,nil
end

local function read_palette(fd, bank, scene)
  local bytes=bank.count*bank.tile_bytes
  assert(fd:seek("set",bank.tables_at+scene*bytes))
  store_palette(bank,read_exact(fd,bytes))
end

local function read_font(fd, compact, scene, font, glow)
  if not font then
    local offsets = read_exact(fd, 8)
    local first = uint32(offsets, 1)
    assert(first == 8 or first == 16, "Unknown timer font format")
    local pos = compact and 5 or 1
    local core = uint32(offsets, pos)
    local halo
    if first == 16 and glow then halo = uint32(read_exact(fd, 8), pos) end
    font = read_shape(fd, core, GLYPH_W * GLYPH_H / 10, 20)
    if halo then font.halo = read_shape(fd, halo, GLOW_W * GLOW_H / 6, 12) end
  end
  read_palette(fd, font, scene)
  if font.halo then read_palette(fd, font.halo, scene) end
  return font
end

local function glyph_pixels(bank, value)
  if bank.cached_value ~= value then
    bank.pixels = nil
    bank.pixels = bank.shape[value]:gsub(".", bank.tiles)
    assert(#bank.pixels == bank.size, "Invalid timer glyph")
    bank.cached_value = value
  end
  return bank.pixels
end

local function render_frame(id, draw, ...)
  checked(lv_canvas_frame_begin(id))
  local ok, reason = pcall(draw, id, ...)
  local ended, result, end_reason = pcall(lv_canvas_frame_end, id)
  if not ok then error(reason, 0) end
  if not ended then error(result, 0) end
  checked(result, end_reason)
end

local function blit(id, w, h, bytes)
  assert(#bytes == w * h * 2, "Invalid timer overlay")
  checked(lv_canvas_blit_rgb565(id, 0, 0, w, h, bytes, FULL))
end

local function register(self, id)
  id = checked_id(id)
  self.objects[#self.objects + 1] = id
  return id
end

local function overlay(self, x, y, w, h)
  local id = register(self, lv_canvas_create(self.root, w, h, LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED))
  lv_obj_set_pos(id, x, y)
  lv_obj_add_flag(id, LV_OBJ_FLAG_HIDDEN)
  return {id = id, w = w, h = h}
end

local function set_visible(layer, shown)
  if shown == (layer.shown or false) then return end
  if shown then lv_obj_clear_flag(layer.id, LV_OBJ_FLAG_HIDDEN)
  else lv_obj_add_flag(layer.id, LV_OBJ_FLAG_HIDDEN) end
  layer.shown = shown
end

local function open_view(self)
  self.background = register(self, lv_canvas_create(self.root, W, H, LV_IMG_CF_TRUE_COLOR))
  lv_obj_set_pos(self.background, 0, 0)
  local Dino = dofile(self.base .. "/dino.lua")
  self.dino = Dino.new(self.root, self.base)
  self.clock = {}
  self.title = overlay(self, 12, 11, 108, 22)
  self.stage = overlay(self, 220, 11, 88, 22)
  self.hint = overlay(self, 77, 206, 166, 22)
end

local function release_clock(self)
  if self.clock_start then
    for i = #self.objects, self.clock_start + 1, -1 do lv_obj_del(self.objects[i]); self.objects[i] = nil end
    self.clock, self.halos, self.clock_start, self.glow_error = {}, nil, nil, nil
  end
  self.font, self.font_theme, self.seconds, self.font_scene = nil, nil, nil, nil
end

local function start_clock(self, slots)
  self.clock_start=#self.objects
  local glow=not not (lv_obj_set_style_blend_mode and LV_BLEND_MODE_ADDITIVE)
  if glow then self.halos={} end
  return {slot=1, first=1, slots=slots, halo=glow, glow=glow}
end

local function add_clock_layer(self,state)
  local i=state.slot
  if state.halo then
    local layer=overlay(self,0,72,GLOW_W,GLOW_H)
    checked(lv_obj_set_style_blend_mode(layer.id,LV_BLEND_MODE_ADDITIVE,0))
    self.halos[i]=layer
  else self.clock[i]=overlay(self,0,75,GLYPH_W,GLYPH_H) end
  state.slot=i+1
  if i<state.slots then return false end
  if not state.halo then return true end
  state.slot,state.halo=state.first,false
  return false
end

local function advance_clock(self,state)
  local ok,done=pcall(add_clock_layer,self,state)
  if ok then return done end
  local glow=state.glow
  release_clock(self)
  if not glow then error(done,0) end
  self.glow_error=tostring(done)
  self.clock_start=#self.objects
  state.first,state.slot,state.halo,state.glow=1,1,false,false
  return false
end

local function ensure_clock(self, slots)
  if #self.clock>=slots then return end
  local state
  if self.clock[1] then
    -- The sixth slot is the rightmost digit and never overlaps an earlier illuminated core.
    -- Reuse the five existing native surfaces while crossing into a three-digit duration.
    local glow=self.halos~=nil
    state={slot=slots,first=slots,slots=slots,halo=glow,glow=glow}
  else
    state=start_clock(self,slots)
  end
  while not advance_clock(self,state) do end
end

function R.new(root, base)
  base = base:gsub("/+$", "")
  local self = setmetatable({root = root, base = base, assets = base .. "/assets/", objects = {}}, R)
  local ok, reason = pcall(open_view, self)
  if not ok then self:close(); error(reason, 0) end
  return self
end

local function draw_strips(canvas, fd, height)
  for y = 0, height - STRIP_ROWS, STRIP_ROWS do
    local pixels = read_exact(fd, STRIP_BYTES)
    checked(lv_canvas_blit_rgb565(canvas, 0, y, W, STRIP_ROWS, pixels))
  end
end

local function paint_frame(fd, canvas, frame, panels)
  local offset = frame * FRAME_BYTES
  assert(fd:seek("set", offset) == offset, "Cannot seek background frame")
  if panels then
    for _, p in ipairs(panels) do render_frame(p.id, draw_strips, fd, p.h) end
  else render_frame(canvas, draw_strips, fd, H) end
end

local function dispose_panels(panels)
  if not panels then return end
  if panels.group then set_visible(panels.group,false) end
  for _, p in ipairs(panels) do lv_obj_del(p.id) end
  if panels.group then lv_obj_del(panels.group.id) end
end

function R:change_scene(garden, theme, stage)
  if garden then
    if self.garden_frame ~= stage then
      self.garden_frame = nil
      if not self.focus_panels then self.scene_kind, self.scene_stage = nil, nil end
      -- A changed garden is painted beneath the still-visible focus scene.
      with_file(self.assets .. "garden.rgb", paint_frame, self.background, stage-1)
      self.garden_frame = stage
    end
    dispose_panels(self.focus_panels)
    self.focus_panels, self.setup_labels = nil, nil
    self.scene_kind, self.scene_stage = 0, stage
    return
  end
  if self.scene_kind == theme and self.scene_stage == stage then return end
  self.scene_kind, self.scene_stage = nil, nil
  if not self.focus_panels then self.garden_frame = nil end
  with_file(self.assets .. THEMES[theme] .. ".rgb", paint_frame, self.background, stage, self.focus_panels)
  self.scene_kind, self.scene_stage = theme, stage
end

function R:label(layer, record)
  if record then
    if layer.record ~= record then
      local home_label = record == 41 or record == 42
      local bytes = home_label and layer.home_pixels or (self.setup_labels and self.setup_labels[record])
      bytes = bytes or with_file(self.assets .. "labels.dat", read_entry, record)
      if home_label then layer.home_pixels = bytes end
      render_frame(layer.id, blit, layer.w, layer.h, bytes)
      layer.record = record
    end
    set_visible(layer, true)
  else
    set_visible(layer, false)
  end
end

function R:digit(slot, value, changed_font, staged_font)
  local font = staged_font or self.font
  local layer = self.clock[slot]
  local halo = self.halos and self.halos[slot]
  if changed_font or layer.value ~= value then
    layer.value = nil
    if halo and font.halo then
      render_frame(halo.id, blit, halo.w, halo.h, glyph_pixels(font.halo, value))
    end
    render_frame(layer.id, blit, layer.w, layer.h, glyph_pixels(font, value))
    layer.value = value
  end
  if not staged_font then
    if halo then set_visible(halo, font.halo ~= nil) end
    set_visible(layer, true)
  end
end

function R:time(theme, seconds, scene)
  if self.font_theme == theme and self.seconds == seconds and self.font_scene == scene then return end
  local minutes = math.floor(seconds / 60)
  local compact = minutes >= 100
  ensure_clock(self,compact and #COMPACT_X or #NORMAL_X)
  local changed_layout = self.font_theme ~= theme or self.compact ~= compact
  local changed_font = changed_layout or self.font_scene ~= scene
  self.seconds = nil
  if changed_font then
    self.font_theme, self.font_scene = nil, nil
    if changed_layout then self.font = nil end
    self.font = with_file(self.assets .. THEMES[theme] .. ".led", read_font, compact, scene, self.font, self.halos ~= nil)
  end
  if changed_layout then
    local xs = compact and COMPACT_X or NORMAL_X
    for i, x in ipairs(xs) do
      lv_obj_set_pos(self.clock[i].id, x, 75)
      if self.halos then lv_obj_set_pos(self.halos[i].id, x - 3, 72) end
    end
    if not compact and self.clock[6] then
      set_visible(self.clock[6], false)
      if self.halos then set_visible(self.halos[6], false) end
    end
  end
  local i = 1
  if compact then
    self:digit(i, math.floor(minutes / 100) % 10, changed_font)
    i = i + 1
  end
  self:digit(i, math.floor(minutes / 10) % 10, changed_font)
  self:digit(i + 1, minutes % 10, changed_font)
  self:digit(i + 2, 10, changed_font)
  self:digit(i + 3, math.floor(seconds % 60 / 10), changed_font)
  self:digit(i + 4, seconds % 10, changed_font)
  self.font_theme, self.compact, self.seconds, self.font_scene = theme, compact, seconds, scene
end

local function close_input(job)
  if job.fd then job.fd:close(); job.fd=nil end
end

local function job_file(job, path)
  close_input(job)
  local fd = assert(file.open(path, "r"), "Missing timer art: "..path)
  job.fd = fd
  return fd
end

-- One physical read per step, including drivers that return short records.
-- Keep short chunks in small batches; a 1-byte reader cannot grow an unbounded pointer list.
local function read_piece(job, length, offset)
  local part=job.partial
  if not part and offset then assert(job.fd:seek("set",offset)==offset,"Cannot seek setup asset") end
  local received=part and part.received or 0
  local requested=math.min(STRIP_BYTES,length-received)
  local bytes=job.fd:read(requested)
  assert(bytes and #bytes>0 and #bytes<=requested,"Short timer art record")
  if not part and #bytes==length then return bytes end
  if not part then part={received=0,short={},blocks={}};job.partial=part end
  part.short[#part.short+1]=bytes
  part.received=received+#bytes
  if #part.short>=32 or part.received==length then
    part.blocks[#part.blocks+1]=table.concat(part.short)
    part.short={}
  end
  if part.received==length then
    job.partial=nil
    return #part.blocks==1 and part.blocks[1] or table.concat(part.blocks)
  end
end

local function prepare_group(self, panels)
  if not (lv_obj_create and lv_obj_remove_style_all and lv_obj_set_size) then return end
  local id=checked_id(lv_obj_create(self.background))
  panels.group={id=id}
  lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
  lv_obj_remove_style_all(id)
  lv_obj_set_pos(id,0,0)
  lv_obj_set_size(id,W,H)
  if LV_OBJ_FLAG_SCROLLABLE then lv_obj_clear_flag(id,LV_OBJ_FLAG_SCROLLABLE) end
end

local function new_panel(self, panels, y, height)
  local parent=panels.group and panels.group.id or self.background
  local ok,id = pcall(lv_canvas_create,parent,W,height,LV_IMG_CF_TRUE_COLOR)
  if not ok or not id or id == 0 then
    height = STRIP_ROWS
    panels.height = STRIP_ROWS
    id = checked_id(lv_canvas_create(parent, W, height, LV_IMG_CF_TRUE_COLOR))
  end
  local panel = {id=id, y=y, h=height}
  panels[#panels+1] = panel
  if not panels.group then lv_obj_add_flag(id, LV_OBJ_FLAG_HIDDEN) end
  lv_obj_set_pos(id, 0, y)
  return panel
end

local function write_strip(id, y, bytes)
  checked(lv_canvas_blit_rgb565(id, 0, y, W, STRIP_ROWS, bytes))
end

local stages={}

function stages.background(self,job)
  if not job.fd then
    prepare_group(self,job.panels)
    job_file(job,self.assets..THEMES[job.theme]..".rgb")
  end
  local y=job.y
  local panel=job.panel
  if not panel or y==panel.y+panel.h then
    panel=new_panel(self,job.panels,y,math.min(job.panels.height or 24,H-y))
    job.panel=panel
  end
  local bytes=read_piece(job,STRIP_BYTES)
  if not bytes then return end
  render_frame(panel.id,write_strip,y-panel.y,bytes)
  job.y=y+STRIP_ROWS
  if job.y==H then
    close_input(job)
    job.clock=start_clock(self,job.compact and #COMPACT_X or #NORMAL_X)
    job.step=stages.clock
  end
end

function stages.clock(self,job)
  if advance_clock(self,job.clock) then
    job.clock=nil
    job.step=stages.font_header
  end
end

function stages.font_header(self,job)
  if not job.fd then job_file(job,self.assets..THEMES[job.theme]..".led") end
  local bytes=read_piece(job,8)
  if not bytes then return end
  local version=uint32(bytes,1)
  assert(version==8 or version==16,"Unknown timer font format")
  job.position=job.compact and 5 or 1
  job.offset=uint32(bytes,job.position)
  job.step=version==16 and self.halos and stages.halo_header or stages.bank_header
end

function stages.halo_header(self,job)
  local bytes=read_piece(job,8)
  if bytes then
    job.halo_offset=uint32(bytes,job.position)
    job.step=stages.bank_header
  end
end

function stages.bank_header(self,job)
  local bytes=read_piece(job,1,job.offset)
  if not bytes then return end
  local halo=job.font~=nil
  job.length=halo and GLOW_W*GLOW_H//6 or GLYPH_W*GLYPH_H//10
  job.bank=shape_bank(job.offset,bytes:byte(),job.length,halo and 12 or 20)
  if halo then job.font.halo=job.bank else job.font=job.bank end
  job.first,job.step=0,stages.shapes
end

function stages.shapes(self,job)
  local group=shape_group(job.length,job.first)
  local bytes=read_piece(job,group*job.length)
  if not bytes then return end
  store_shapes(job.bank,job.first,job.length,bytes)
  job.first=job.first+group
  if job.first==11 then job.step=stages.palette end
end

function stages.palette(self,job)
  local bank=job.bank
  local bytes=read_piece(job,bank.count*bank.tile_bytes,bank.tables_at)
  if not bytes then return end
  store_palette(bank,bytes)
  if job.halo_offset then
    job.offset,job.halo_offset,job.step=job.halo_offset,nil,stages.bank_header
  else
    close_input(job)
    job.codes=string.format("%02d:%02d",job.seconds//60,job.seconds%60)
    job.slot,job.step=1,stages.digit
  end
end

function stages.digit(self,job)
  local i=job.slot
  local xs=job.compact and COMPACT_X or NORMAL_X
  local x=xs[i]
  lv_obj_set_pos(self.clock[i].id,x,75)
  if self.halos then lv_obj_set_pos(self.halos[i].id,x-3,72) end
  self:digit(i,tonumber(job.codes:sub(i,i)) or 10,true,job.font)
  if i<#xs then job.slot=i+1
  else job.labels,job.record,job.step={},39,stages.label_index end
end

function stages.label_index(self,job)
  if not job.fd then job_file(job,self.assets.."labels.dat") end
  local bytes=read_piece(job,8,(job.record-1)*4)
  if not bytes then return end
  local offset=uint32(bytes,1)
  local size=uint32(bytes,5)-offset
  local layer=job.record==39 and self.hint or self.title
  assert(size==layer.w*layer.h*2,"Invalid setup label size")
  job.label_offset,job.label_size,job.step=offset,size,stages.label_data
end

function stages.label_data(self,job)
  local bytes=read_piece(job,job.label_size,job.label_offset)
  if not bytes then return end
  job.labels[job.record]=bytes
  if job.record==39 then job.record,job.step=TITLES[job.theme],stages.label_index
  else close_input(job);job.ready=true end
end

function R:cancel_setup()
  local job = self.setup_job
  if not job then return end
  self.setup_job = nil
  close_input(job)
  dispose_panels(job.panels)
  release_clock(self)
end

function R:prepare_setup(theme, seconds)
  if self.setup_job and self.setup_job.theme==theme and self.setup_job.seconds==seconds then return true end
  self:cancel_setup()
  if not self.background or self.scene_kind~=0 then return false end
  theme=math.max(1,math.min(#THEMES,math.floor(theme or 1)))
  seconds=math.max(0,math.min(59999,math.floor(seconds or 0)))
  self.setup_job={theme=theme,seconds=seconds,compact=seconds>=6000,panels={},y=0,step=stages.background}
  return true
end

function R:advance_setup()
  local job=self.setup_job
  if not job then return false end
  if job.ready then return true end
  local started=millis and millis() or 0
  for _=1,5 do
    local ok,reason=pcall(job.step,self,job)
    if not ok then self:cancel_setup();return nil,reason end
    if job.ready then return true end
    if millis and ((millis()-started)&0x7fffffff)>=15 then break end
  end
  return false
end

local function claim_setup(self,job)
  self.setup_job=nil
  self.focus_panels,self.setup_labels=job.panels,job.labels
  if job.panels.group then set_visible(job.panels.group,true)
  else for _,panel in ipairs(job.panels) do set_visible(panel,true) end end
  for i=1,(job.compact and 6 or 5) do
    set_visible(self.clock[i],true)
    if self.halos then set_visible(self.halos[i],job.font.halo~=nil) end
  end
  self.font,self.font_theme,self.seconds,self.compact,self.font_scene=job.font,job.theme,job.seconds,job.compact,0
  self.scene_kind,self.scene_stage=job.theme,0
end

function R:update(mode, theme, remaining_seconds, progress, garden_stage, watering_step)
  if not self.background then return end
  theme = math.max(1, math.min(#THEMES, math.floor(theme or 1)))
  local garden = mode == "garden" or mode == "water"
  local stage = math.max(1, math.min(30, math.floor(garden_stage or 1)))
  local scene = math.floor(math.max(0, math.min(1, progress or 0)) * 36)
  if mode == "setup" then scene = 0 end
  if mode == "ringing" or mode == "done" then scene = 36 end

  local pending = self.setup_job
  if pending and (mode=="setup" or mode=="running") then
    if not pending.ready or pending.theme~=theme then return false end
    claim_setup(self,pending)
  elseif pending then self:cancel_setup() end
  if not garden then self.dino:hide() end
  self:change_scene(garden, theme, garden and stage or scene)
  if garden then
    release_clock(self)
    self.dino:show(stage)
  end

  local title, hint
  if mode == "garden" then title, hint = 41, 42
  elseif mode == "water" then title = 8
  elseif mode == "setup" then hint = 39
  elseif mode == "running" then title = TITLES[theme]
  elseif mode == "ringing" then title, hint = 7, 40
  elseif mode == "done" then title = 7 end
  self:label(self.title, title)
  self:label(self.stage, garden and 8 + stage)
  local hint_y = garden and 214 or 206
  if self.hint.y ~= hint_y then
    lv_obj_set_pos(self.hint.id, 77, hint_y)
    self.hint.y = hint_y
  end
  self:label(self.hint, hint)
  if not garden then
    self:time(theme, math.max(0, math.min(59999, math.floor(remaining_seconds or 0))), scene)
  end
end

function R:close()
  self:cancel_setup()
  dispose_panels(self.focus_panels)
  self.focus_panels,self.setup_labels=nil,nil
  if self.dino then self.dino:close(); self.dino = nil end
  for i = #self.objects, 1, -1 do
    lv_obj_del(self.objects[i])
    self.objects[i] = nil
  end
  if self.title then self.title.home_pixels = nil end
  if self.hint then self.hint.home_pixels = nil end
  self.font, self.background = nil, nil
end

return R
