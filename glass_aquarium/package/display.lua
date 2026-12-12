local Display = {}
Display.__index = Display
local WIDTH, HEIGHT = 320, 240
local CACHE_BUDGET = 576 * 1024
local HANDLE_OVERHEAD = 128
local READ_RETRY_FRAMES = 25
local COMMAND_POOL_LIMIT = 256
local FULL_REWRITE = {full_rewrite=true}

local function asset_path(self, name)
  if not self.sharded then return self.path .. "/assets/" .. name end
  local bucket = 0
  for i = 1, #name do bucket = (bucket * 31 + name:byte(i)) % 64 end
  return self.path .. ("/sprites/%02x/"):format(bucket) .. name
end

local function read_background(path)
  if not file.open then return file.getcontents(path) end
  local fd = assert(file.open(path, "r"), "Missing aquarium background: "..path)
  local parts = {}
  local ok, result = pcall(function()
    local remaining = WIDTH * HEIGHT * 2
    while remaining > 0 do
      local chunk = fd:read(math.min(remaining, 16384))
      if not chunk or #chunk == 0 then break end
      parts[#parts+1], remaining = chunk, remaining - #chunk
    end
    return table.concat(parts)
  end)
  fd:close()
  if not ok then error(result) end
  return result
end

function Display.new(root, path, manifest)
  assert(lv_canvas_blit_rgb565 and lv_img_load_bmp565 and lv_img_free_handle and
    lv_canvas_draw_img, "Firmware needs RGB565 canvas and bitmap APIs")
  local self = setmetatable({path=path, manifest=manifest,
    used=0, cached={}, failed={}, frame=0, commands={}, command_pool={},
    sharded=file.getcontents(path .. "/asset_layout") == "shards-v1"}, Display)
  self.canvas = assert(lv_canvas_create(root, WIDTH, HEIGHT, LV_IMG_CF_TRUE_COLOR))
  lv_obj_set_pos(self.canvas, 0, 0)
  return self
end

local function release(self, id, entry)
  lv_img_free_handle(entry.source.handle)
  self.cached[id] = nil
  self.used = self.used - entry.bytes
end

local function evict(self)
  local key, entry
  for k, v in pairs(self.cached) do
    if v.frame ~= self.frame and (not entry or v.frame < entry.frame) then key, entry = k, v end
  end
  if not entry then return false end
  release(self, key, entry)
  return true
end

local function load_bitmap(path)
  local ok, handle = pcall(lv_img_load_bmp565, path)
  if ok and handle and (type(handle) ~= "number" or handle > 0) then return handle end
end

function Display:bitmap(id)
  local entry = self.cached[id]
  if entry then entry.frame = self.frame; return entry end
  if self.frame < (self.failed[id] or 0) then return end
  local size = assert(self.manifest[id], "Unknown bitmap: " .. id)
  local bytes = size[1] * size[2] * 2 + HANDLE_OVERHEAD
  if bytes > CACHE_BUDGET then return end
  while self.used + bytes > CACHE_BUDGET do
    if not evict(self) then return end
  end
  local path = asset_path(self, id .. ".bmp")
  local handle = load_bitmap(path)
  if not handle then
    local used = self.used
    local target = math.max(0, used - math.max(bytes, 32 * 1024))
    while self.used > target and evict(self) do end
    if self.used < used then handle = load_bitmap(path) end
    if not handle then
      self.failed[id] = self.frame + READ_RETRY_FRAMES
      return
    end
  end
  -- Firmware 1.213 reuses a temporary descriptor for canvas_id sources.
  -- Draw from the stable BMP handle for the lifetime of this cache entry.
  entry = {frame=self.frame, bytes=bytes, source={handle=handle}}
  self.cached[id], self.used = entry, self.used + bytes
  self.failed[id] = nil
  return entry
end

local function previous_pose(self, id, w, h)
  local prefix = id:match("^(.-p%d+_%d+_[lr])[0-3]$")
  if not prefix then return end
  local previous
  for frame=0,3 do
    local candidate = prefix .. frame
    local entry = self.cached[candidate]
    if entry and (not previous or entry.frame > previous.frame) then
      local size = self.manifest[candidate]
      if size[1] == w and size[2] == h then previous = entry end
    end
  end
  return previous
end

function Display:size(id)
  local size = assert(self.manifest[id], "Unknown bitmap: " .. id)
  return size[1], size[2]
end

local function clear_commands(self)
  local commands = self.commands
  for i=#commands,1,-1 do
    commands[i].source = nil
    commands[i] = nil
  end
end

local function release_look(self, look)
  local prefix = look .. "_"
  local tide = "_" .. look
  for id,entry in pairs(self.cached) do
    if id:sub(1, #prefix) == prefix or (look=="shallow" and id:match("^p%d+_")) or
        (id:sub(1,5)=="tide_" and id:find(tide,1,true)) then
      release(self, id, entry)
    end
  end
end

function Display:begin(look)
  clear_commands(self)
  self.frame = self.frame + 1
  if look ~= self.look then
    if self.look then
      release_look(self, self.look)
      self.bg = nil
      if collectgarbage then pcall(collectgarbage, "collect") end
    end
    self.look, self.failed, self.background_retry = look, {}, 0
  end
  if not self.bg and self.frame >= self.background_retry then
    local ok, bg = pcall(read_background, asset_path(self, "tank_"..look..".rgb565"))
    if ok and type(bg) == "string" and #bg == WIDTH * HEIGHT * 2 then
      self.bg = bg
    else
      self.background_retry = self.frame + READ_RETRY_FRAMES
    end
  end
end

local function paint(self)
  if self.bg then
    lv_canvas_blit_rgb565(self.canvas, 0, 0, WIDTH, HEIGHT, self.bg, FULL_REWRITE)
  else
    lv_canvas_draw_rect(self.canvas, 0, 0, WIDTH, HEIGHT, 0, 255)
  end
  for _, command in ipairs(self.commands) do
    if command.source then
      local style = command.style
      lv_canvas_draw_img(self.canvas, command.x, command.y, command.source,
        style and style.opa and style or nil)
    else
      lv_canvas_draw_rect(self.canvas, command.x, command.y, command.w, command.h, command.color, 255)
    end
  end
end

function Display:done()
  local opened, err = pcall(lv_canvas_frame_begin, self.canvas)
  if not opened then self.draw_error = err; return false end
  local drawn, draw_err = pcall(paint, self)
  local ended, end_err = pcall(lv_canvas_frame_end, self.canvas)
  self.draw_error = not drawn and draw_err or not ended and end_err or nil
  return drawn and ended
end

local function next_command(self)
  local index = #self.commands + 1
  local command = self.command_pool[index]
  if not command then
    command = {}
    if index <= COMMAND_POOL_LIMIT then self.command_pool[index] = command end
  end
  self.commands[index] = command
  return command
end

function Display:image(id, x, y, opacity)
  local w, h = self:size(id)
  x, y = math.floor(x+.5), math.floor(y+.5)
  if x >= WIDTH or y >= HEIGHT or x+w <= 0 or y+h <= 0 or (opacity and opacity <= 0) then return end
  local previous, previous_frame
  if not self.cached[id] then
    previous = previous_pose(self, id, w, h)
    if previous then
      previous_frame, previous.frame = previous.frame, self.frame
    end
  end
  local image = self:bitmap(id)
  if image and previous then previous.frame = previous_frame end
  image = image or previous
  if not image then return end
  local command = next_command(self)
  command.x, command.y, command.source = x, y, image.source
  if opacity and not command.style then command.style = {} end
  if command.style then command.style.opa = opacity and math.floor(opacity) end
end

function Display:center(id, x, y, opacity)
  local w, h = self:size(id)
  self:image(id, x-w/2, y-h/2, opacity)
end

function Display:rect(x, y, w, h, color)
  x, y = math.floor(x+.5), math.floor(y+.5)
  if x < 0 then w, x = w+x, 0 end
  if y < 0 then h, y = h+y, 0 end
  w, h = math.min(w, WIDTH-x), math.min(h, HEIGHT-y)
  if w > 0 and h > 0 then
    local command = next_command(self)
    command.x, command.y, command.w, command.h, command.color = x, y, w, h, color
  end
end

function Display:close()
  clear_commands(self)
  for id, entry in pairs(self.cached) do release(self, id, entry) end
  self.bg, self.failed, self.command_pool = nil, {}, {}
  if self.canvas then lv_obj_del(self.canvas); self.canvas = nil end
end

return Display
