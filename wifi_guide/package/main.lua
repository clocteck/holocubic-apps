local SCREEN_W = 320
local SCREEN_H = 240
local SETTINGS_PATH = "/sd/apps/settings.json"
local SETUP_SSID = "--"
local SETUP_PORTAL = "192.168.18.1"
local DEVICE_HOST = "clocteck-cubic.local"
local APP_DIR = app.current().entry:match("^(.*/)[^/]+$")
local FONT_DIR = APP_DIR .. "font"

local root = lv_scr_act()
lv_obj_clean(root)

local UI = { setup = {}, success = {}, serial = {} }
local STATE = {
  poll_timer = nil,
  font_handles = {},
  language = "en",
  connected = false,
  last_ip = "",
  last_rssi = nil,
  rssi_requesting = false,
  rssi_poll_tick = 0,
  uart_ready = false,
  pending = nil,
  uart_wifi_wait = false,
  uart_wifi_wait_ticks = 0,
  setup_active = false,
  uart_scan_timer = nil,
  uart_connection_timer = nil,
  waiting = nil,
  uart_target_ssid = nil,
  uart_connection_seen = false,
  uart_connection_command_sent = false,
  uart_wifi_events_registered = false,
  screen = "setup",
}

-- UART must be registered before any page/UI initialization.  The setup page
-- is also used while the device has no STA address, so waiting for the page
-- state or a network request before opening UART makes serial provisioning
-- unavailable exactly when it is needed most.
local UART_LINE_HANDLER = nil
local UART_EARLY_BUFFER = {}
local function uart_dispatch_line(data)
  if UART_LINE_HANDLER then
    pcall(UART_LINE_HANDLER, data)
  elseif #UART_EARLY_BUFFER < 8 then
    UART_EARLY_BUFFER[#UART_EARLY_BUFFER + 1] = data
  end
end

local function register_uart_callback()
  if not uart or not uart.setup or not uart.on then
    STATE.uart_ready = false
    return false
  end
  local ok = pcall(function()
    uart.setup(0, 115200, uart.DATABITS_8 or 8, uart.PARITY_NONE or 0, uart.STOPBITS_1 or 1, 0)
    pcall(function() uart.on("data") end)
    uart.on("data", "\n", uart_dispatch_line)
  end)
  STATE.uart_ready = ok
  return ok
end

-- Open the foreground UART channel immediately, before LVGL, fonts, HTTP, or
-- either of the two WiFi pages is built.
register_uart_callback()

local FONT_TITLE = LV_FONT_MONTSERRAT_20
local ssid_font
local FONT_SMALL = LV_FONT_MONTSERRAT_12

local TEXT = {
  en = {
    enter_hint = "Open app: Tap HOME or tilt back for 1s.",
    exit_hint = "Exit app: Press or hold HOME.",
    waiting_title = "Waiting for network",
    hotspot = "WiFi name",
    ip_hint = "On the same WiFi, open the IP in a browser.",
    portal = "SETUP IP",
    step1 = "Join the AP shown above.",
    step2 = "Use your browser to scan\nthe QR code or enter the\nIP address above.",
    scan_setup = "Scan to set up",
    ready_title = "Network connected",
    wifi = "WIFI",
    signal = "Signal",
    ip = "IP",
    domain = "Domain",
    scan_control = "Open controls",
    qr_fallback = "Open the address below",
    unknown_wifi = "Connected WiFi",
    unknown_signal = "-- dBm",
    serial_eyebrow = "USB SERIAL WIFI SETUP",
    serial_title = "PC serial setup",
    serial_desc = "The PC is connected. Select WiFi and send its password in PCAPP",
    serial_step1 = "PC serial connection ready",
    serial_step2 = "Scan WiFi, choose a network and send password",
    serial_waiting = "Serial connected, waiting for PCAPP command",
    serial_wifi = "CURRENT WIFI",
    serial_ip = "IP ADDRESS",
    serial_disconnected = "Not connected",
  },
  zh = {
    enter_hint = "进入应用：短按 HOME 键或向后摇晃 1 秒。",
    exit_hint = "退出应用：短按或长按 HOME 键。",
    waiting_title = "等待网络连接",
    hotspot = "WiFi 名称",
    ip_hint = "同 WiFi 下用浏览器输入 IP 可以打开控制页面。",
    portal = "配网地址",
    step1 = "连接上方设备热点",
    step2 = "用浏览器扫描二维码，\n或在浏览器中输入\n上方 IP 地址进入。",
    scan_setup = "扫码配网",
    ready_title = "网络已连接",
    wifi = "WiFi",
    signal = "信号",
    ip = "IP",
    domain = "域名",
    scan_control = "打开控制页面",
    qr_fallback = "请打开下方地址",
    unknown_wifi = "已连接 WiFi",
    unknown_signal = "-- dBm",
    serial_eyebrow = "USB 串口配网",
    serial_title = "电脑串口配网",
    serial_desc = "电脑已连接设备，请在 PCAPP 中选择 WiFi 并发送密码",
    serial_step1 = "电脑串口已连接",
    serial_step2 = "扫描 WiFi，选择网络并发送密码",
    serial_waiting = "串口连接成功，等待 PCAPP 操作",
    serial_wifi = "当前 WiFi",
    serial_ip = "IP 地址",
    serial_disconnected = "未连接",
  },
}

local function text_or(value, fallback)
  if value == nil or value == "" then return fallback or "" end
  return tostring(value)
end

local function safe_call(fn)
  local ok, value = pcall(fn)
  if ok then return value end
  return nil
end

local UART_PREFIX = "@CUBIC_WIFI/1 "
local show_serial

local function json_escape(value)
  local text = tostring(value or "")
  return text:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", "\\r"):gsub("\n", "\\n")
end

local function json_fallback(value)
  local kind = type(value)
  if kind == "nil" then return "null" end
  if kind == "boolean" then return value and "true" or "false" end
  if kind == "number" then return tostring(value) end
  if kind == "string" then return '"' .. json_escape(value) .. '"' end
  if kind == "table" then
    local parts = {}
    local array = (#value > 0)
    if array then
      for index = 1, #value do parts[#parts + 1] = json_fallback(value[index]) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    for key, item in pairs(value) do
      parts[#parts + 1] = '"' .. json_escape(key) .. '":' .. json_fallback(item)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return '"' .. json_escape(value) .. '"'
end

local function json_encode(value)
  local codec = rawget(_G, "json") or rawget(_G, "sjson")
  if codec and codec.encode then
    local encoded = safe_call(function() return codec.encode(value) end)
    if type(encoded) == "string" then return encoded end
  end
  return json_fallback(value)
end

local function json_decode(raw)
  local codec = rawget(_G, "json") or rawget(_G, "sjson")
  if not codec or not codec.decode or type(raw) ~= "string" then return nil end
  local value = safe_call(function() return codec.decode(raw) end)
  return type(value) == "table" and value or nil
end

-- Each asynchronous operation retains its own transport and token, independent of the visible screen.
local function reply(request, payload)
  if STATE.closed then return end
  payload.id = request.id
  if request.client then return request.client:send(payload) end
  if not uart or not uart.write then return false end
  local raw = json_encode(payload)
  local ok = pcall(function() uart.write(0, UART_PREFIX .. raw .. "\n") end)
  return ok
end

local function http_success(code)
  code = tonumber(code) or 0
  return code >= 200 and code < 300
end

local function safe_set_text(obj, value)
  if not obj then return end
  pcall(function() lv_label_set_text(obj, text_or(value, "")) end)
end

local function safe_set_hidden(obj, hidden)
  if not obj then return end
  pcall(function()
    if hidden then
      lv_obj_add_flag(obj, LV_OBJ_FLAG_HIDDEN)
    else
      lv_obj_clear_flag(obj, LV_OBJ_FLAG_HIDDEN)
    end
  end)
end

local function read_settings()
  if not file or not file.getcontents then return {} end
  local raw = safe_call(function() return file.getcontents(SETTINGS_PATH) end)
  if type(raw) ~= "string" or raw == "" then return {} end
  local codec = rawget(_G, "json") or rawget(_G, "sjson")
  if not codec or not codec.decode then return {} end
  local doc = safe_call(function() return codec.decode(raw) end)
  return type(doc) == "table" and doc or {}
end

-- Only Simplified Chinese is treated as Chinese. Missing, English,
-- Japanese, Traditional Chinese, and unknown values all default to English.
local function selected_language()
  local settings = read_settings()
  local value = tostring(settings.language or settings.locale or settings.lang or "")
  value = value:gsub("_", "-")
  if value == "zh-CN" or value == "zh-Hans" or value:match("^zh%-Hans%-") then
    return "zh"
  end
  return "en"
end

local function style_panel(obj, bg, opa, radius, border_width, border_color, border_opa)
  lv_obj_set_style_bg_color(obj, bg, LV_PART_MAIN)
  lv_obj_set_style_bg_opa(obj, opa or 255, LV_PART_MAIN)
  lv_obj_set_style_radius(obj, radius or 0, LV_PART_MAIN)
  lv_obj_set_style_border_width(obj, border_width or 0, LV_PART_MAIN)
  lv_obj_set_style_border_color(obj, border_color or 0, LV_PART_MAIN)
  lv_obj_set_style_border_opa(obj, border_opa or 0, LV_PART_MAIN)
  lv_obj_set_style_pad_all(obj, 0, LV_PART_MAIN)
end

local function style_text(obj, color, font, align)
  lv_obj_set_style_text_color(obj, color, LV_PART_MAIN)
  lv_obj_set_style_text_opa(obj, 255, LV_PART_MAIN)
  if font then lv_obj_set_style_text_font(obj, font, LV_PART_MAIN) end
  lv_obj_set_style_text_align(obj, align or LV_TEXT_ALIGN_LEFT, LV_PART_MAIN)
end

local function make_panel(parent, x, y, w, h, bg, opa, radius, border_width, border_color, border_opa)
  local obj = lv_obj_create(parent)
  lv_obj_set_pos(obj, x, y)
  lv_obj_set_size(obj, w, h)
  style_panel(obj, bg, opa, radius, border_width, border_color, border_opa)
  return obj
end

local function make_label(parent, x, y, w, h, value, color, font, align)
  local label = lv_label_create(parent)
  lv_obj_set_pos(label, x, y)
  lv_obj_set_size(label, w, h)
  pcall(function() lv_label_set_long_mode(label, LV_LABEL_LONG_CLIP) end)
  style_text(label, color, font, align)
  safe_set_text(label, value)
  return label
end

local function make_divider(parent, y, width)
  return make_panel(parent, 10, y, width or 169, 1, 0x94B5C7, 31, 0, 0, 0, 0)
end

local function stop_timer(name)
  local timer = STATE[name]
  if not timer then return end
  pcall(function() timer:stop() end)
  pcall(function() timer:unregister() end)
  STATE[name] = nil
end

local function load_font(path, fallback)
  if not lv_font_load then return fallback end
  local handle = safe_call(function() return lv_font_load(path) end)
  if type(handle) == "number" and handle > 0 then
    STATE.font_handles[#STATE.font_handles + 1] = handle
    return handle
  end
  return fallback
end

local function release_fonts()
  if lv_font_free then
    for _, handle in ipairs(STATE.font_handles) do
      pcall(function() lv_font_free(handle) end)
    end
  end
  STATE.font_handles = {}
end

local function init_fonts()
  FONT_TITLE = LV_FONT_MONTSERRAT_20
  FONT_SMALL = LV_FONT_MONTSERRAT_12
  ssid_font = nil
  if STATE.language == "zh" then
    FONT_TITLE = load_font(FONT_DIR .. "/18chinese.bin", FONT_TITLE)
    FONT_SMALL = load_font(FONT_DIR .. "/ui_cn_13.bin", FONT_SMALL)
  end
end

-- Only a network name can contain characters outside the fixed UI subset.
local function set_network_text(label, value, ssid, default_font)
  if not label then return end
  if ssid and ssid ~= TEXT[STATE.language].unknown_wifi and ssid:find("[\128-\255]") then
    ssid_font = ssid_font or load_font(FONT_DIR .. "/msyh_cn_13.bin", FONT_SMALL)
    lv_obj_set_style_text_font(label, ssid_font, LV_PART_MAIN)
  elseif ssid_font then
    lv_obj_set_style_text_font(label, default_font or FONT_SMALL, LV_PART_MAIN)
  end
  safe_set_text(label, value)
end

local function looks_like_ip(ip)
  ip = text_or(ip, "")
  return ip ~= "" and ip ~= "0.0.0.0" and ip:match("^%d+%.%d+%.%d+%.%d+$") ~= nil
end

local function wifi_ip()
  local ip = nil
  if wifi and wifi.sta and wifi.sta.getip then
    ip = safe_call(function() return wifi.sta.getip() end)
  end
  if not looks_like_ip(ip) and wifi and wifi.sta and wifi.sta.ip then
    ip = safe_call(function() return wifi.sta.ip() end)
  end
  if not looks_like_ip(ip) and net and net.getifaddr then
    ip = safe_call(function() return net.getifaddr() end)
  end
  return looks_like_ip(ip) and tostring(ip) or ""
end

local function wifi_ap_ip()
  local ip = nil
  if wifi and wifi.ap and wifi.ap.getip then
    ip = safe_call(function() return wifi.ap.getip() end)
  end
  if not looks_like_ip(ip) and wifi and wifi.ap and wifi.ap.ip then
    ip = safe_call(function() return wifi.ap.ip() end)
  end
  return looks_like_ip(ip) and tostring(ip) or ""
end

-- The firmware HTTP server does not reliably accept loopback requests from
-- the foreground Lua runtime. Use the device's STA/AP interface address for
-- calls back into the system API, with loopback only as a final fallback.
local function system_api_base()
  local ip = wifi_ip()
  if looks_like_ip(ip) then return "http://" .. ip end
  ip = wifi_ap_ip()
  if looks_like_ip(ip) then return "http://" .. ip end
  -- On the waiting-for-network page this firmware does not expose the AP
  -- address through wifi.ap.getip(), although the captive portal is already
  -- listening on the fixed setup address.
  return "http://" .. SETUP_PORTAL
end

local function wifi_name()
  if wifi and wifi.sta and wifi.sta.getconfig then
    local cfg = safe_call(function() return wifi.sta.getconfig() end)
    if type(cfg) == "table" and text_or(cfg.ssid, "") ~= "" then
      return tostring(cfg.ssid)
    end
  end
  return TEXT[STATE.language].unknown_wifi
end

local function wifi_rssi()
  if type(STATE.last_rssi) == "number" then
    return STATE.last_rssi
  end
  local value = nil
  if wifi and wifi.sta and wifi.sta.getrssi then
    value = safe_call(function() return wifi.sta.getrssi() end)
  elseif wifi and wifi.sta and wifi.sta.rssi then
    value = safe_call(function() return wifi.sta.rssi() end)
  end
  value = tonumber(value)
  return value and math.floor(value) or nil
end

local function wifi_connected()
  local ip = wifi_ip()
  if ip ~= "" then return true, ip end
  if wifi and wifi.sta and wifi.sta.status then
    local status = safe_call(function() return wifi.sta.status() end)
    if status == "got_ip" or status == "connected" or status == 5 then return true, "" end
  end
  return false, ""
end

local function set_group_visible(group, visible)
  for _, obj in pairs(group) do safe_set_hidden(obj, not visible) end
end

local function xor8(a, b)
  local result = 0
  local place = 1
  a = math.floor(a or 0)
  b = math.floor(b or 0)
  for _ = 1, 8 do
    if (a % 2) ~= (b % 2) then result = result + place end
    a = math.floor(a / 2)
    b = math.floor(b / 2)
    place = place * 2
  end
  return result
end

local function gf_multiply(a, b)
  local result = 0
  while b > 0 do
    if b % 2 == 1 then result = xor8(result, a) end
    b = math.floor(b / 2)
    a = a * 2
    if a >= 256 then a = xor8(a, 0x11D) end
  end
  return result
end

local function reed_solomon_remainder(data, degree)
  local coefficients = {}
  for i = 1, degree do coefficients[i] = 0 end
  coefficients[degree] = 1
  local root_value = 1
  for _ = 1, degree do
    for j = 1, degree do
      coefficients[j] = gf_multiply(coefficients[j], root_value)
      if j < degree then coefficients[j] = xor8(coefficients[j], coefficients[j + 1]) end
    end
    root_value = gf_multiply(root_value, 2)
  end

  local result = {}
  for i = 1, degree do result[i] = 0 end
  for _, value in ipairs(data) do
    local factor = xor8(value, result[1])
    for i = 1, degree - 1 do result[i] = result[i + 1] end
    result[degree] = 0
    for i = 1, degree do
      result[i] = xor8(result[i], gf_multiply(coefficients[i], factor))
    end
  end
  return result
end

local function append_bits(bits, value, count)
  for shift = count - 1, 0, -1 do
    bits[#bits + 1] = math.floor(value / (2 ^ shift)) % 2 == 1
  end
end

-- Offline QR encoder for Version 2-L, byte mode. This version stores up to
-- 32 bytes, enough for an IPv4 control URL such as http://192.168.0.188/.
local function encode_qr_v2_l(text)
  if type(text) ~= "string" or #text > 32 then return nil end
  local bits = {}
  append_bits(bits, 0x4, 4)
  append_bits(bits, #text, 8)
  for i = 1, #text do append_bits(bits, text:byte(i), 8) end

  local data_capacity_bits = 34 * 8
  local terminator = math.min(4, data_capacity_bits - #bits)
  for _ = 1, terminator do bits[#bits + 1] = false end
  while #bits % 8 ~= 0 do bits[#bits + 1] = false end

  local pad = 0
  while #bits < data_capacity_bits do
    append_bits(bits, pad % 2 == 0 and 0xEC or 0x11, 8)
    pad = pad + 1
  end

  local codewords = {}
  for offset = 1, #bits, 8 do
    local value = 0
    for i = 0, 7 do value = value * 2 + (bits[offset + i] and 1 or 0) end
    codewords[#codewords + 1] = value
  end
  local ecc = reed_solomon_remainder(codewords, 10)
  for _, value in ipairs(ecc) do codewords[#codewords + 1] = value end

  local size = 25
  local modules = {}
  local reserved = {}
  for y = 1, size do
    modules[y] = {}
    reserved[y] = {}
  end

  local function set_function(x, y, dark)
    if x < 0 or y < 0 or x >= size or y >= size then return end
    modules[y + 1][x + 1] = dark and true or false
    reserved[y + 1][x + 1] = true
  end

  local function place_finder(left, top)
    for dy = -1, 7 do
      for dx = -1, 7 do
        local in_symbol = dx >= 0 and dx <= 6 and dy >= 0 and dy <= 6
        local outer = in_symbol and (dx == 0 or dx == 6 or dy == 0 or dy == 6)
        local center = dx >= 2 and dx <= 4 and dy >= 2 and dy <= 4
        set_function(left + dx, top + dy, outer or center)
      end
    end
  end

  place_finder(0, 0)
  place_finder(size - 7, 0)
  place_finder(0, size - 7)

  for i = 8, size - 9 do
    set_function(i, 6, i % 2 == 0)
    set_function(6, i, i % 2 == 0)
  end

  for dy = -2, 2 do
    for dx = -2, 2 do
      set_function(18 + dx, 18 + dy, math.max(math.abs(dx), math.abs(dy)) ~= 1)
    end
  end

  -- Error correction level L with mask pattern 0: format bits 0x77C4.
  local format_bits = 0x77C4
  local function format_bit(index)
    return math.floor(format_bits / (2 ^ index)) % 2 == 1
  end
  for i = 0, 5 do set_function(8, i, format_bit(i)) end
  set_function(8, 7, format_bit(6))
  set_function(8, 8, format_bit(7))
  set_function(7, 8, format_bit(8))
  for i = 9, 14 do set_function(14 - i, 8, format_bit(i)) end
  for i = 0, 7 do set_function(size - 1 - i, 8, format_bit(i)) end
  for i = 8, 14 do set_function(8, size - 15 + i, format_bit(i)) end
  set_function(8, size - 8, true)

  local data_bits = {}
  for _, value in ipairs(codewords) do append_bits(data_bits, value, 8) end
  local bit_index = 1
  local right = size - 1
  while right >= 1 do
    if right == 6 then right = 5 end
    -- QR data columns alternate bottom-to-top and top-to-bottom.
    -- For a 25-module symbol the first pair (24, 23) travels upward.
    local upward = (right + 1) % 4 < 2
    for vertical = 0, size - 1 do
      local y = upward and (size - 1 - vertical) or vertical
      for column = 0, 1 do
        local x = right - column
        if not reserved[y + 1][x + 1] then
          local dark = data_bits[bit_index] or false
          bit_index = bit_index + 1
          if (x + y) % 2 == 0 then dark = not dark end
          modules[y + 1][x + 1] = dark
        end
      end
    end
    right = right - 2
  end
  return modules
end

local function draw_qr_canvas(frame, size, modules)
  if not modules or not lv_canvas_create or not lv_canvas_fill_bg or not lv_canvas_draw_rect then return nil end
  local canvas = safe_call(function()
    return lv_canvas_create(frame, size, size, LV_IMG_CF_TRUE_COLOR)
  end)
  if not canvas then return nil end
  lv_obj_set_pos(canvas, 0, 0)
  local began = false
  if lv_canvas_frame_begin then
    began = pcall(function() lv_canvas_frame_begin(canvas) end)
  elseif lv_canvas_begin then
    began = pcall(function() lv_canvas_begin(canvas) end)
  end
  lv_canvas_fill_bg(canvas, 0xFFFFFF, 255)
  local module_size = size >= 88 and 3 or 2
  local symbol_pixels = #modules * module_size
  local origin = math.floor((size - symbol_pixels) / 2)
  for y = 1, #modules do
    for x = 1, #modules do
      if modules[y][x] then
        lv_canvas_draw_rect(canvas, origin + (x - 1) * module_size, origin + (y - 1) * module_size,
          module_size, module_size, 0x000000, 255)
      end
    end
  end
  if began then
    if lv_canvas_frame_end then
      pcall(function() lv_canvas_frame_end(canvas) end)
    elseif lv_canvas_end then
      pcall(function() lv_canvas_end(canvas) end)
    end
  end
  return canvas
end

local function make_qr(parent, x, y, size, target, fallback)
  local frame = make_panel(parent, x, y, size, size, 0xFFFFFF, 255, 5, 0, 0, 0)
  local modules = encode_qr_v2_l(target)
  local canvas = draw_qr_canvas(frame, size, modules)
  if canvas then return frame, canvas end
  local label = make_label(frame, 4, 19, size - 8, 36, fallback, 0x071018, FONT_SMALL, LV_TEXT_ALIGN_CENTER)
  return frame, label
end

local function update_signal_bars(db)
  local level = 0
  if db then
    level = db >= -55 and 4 or db >= -67 and 3 or db >= -75 and 2 or 1
  end
  for index, bar in ipairs(UI.success.signal_bars or {}) do
    lv_obj_set_style_bg_color(bar, index <= level and 0x22D3EE or 0x48606E, LV_PART_MAIN)
  end
end

local function update_success_signal(db)
  if not UI.success or not UI.success.signal then return end
  safe_set_text(UI.success.signal, db and (tostring(db) .. " dBm") or TEXT[STATE.language].unknown_signal)
  update_signal_bars(db)
end

local function update_ap_identity(wifi_state)
  local ssid = wifi_state and wifi_state.ap_ssid or nil
  if (type(ssid) ~= "string" or ssid == "") and wifi and wifi.sta and wifi.sta.getmac then
    -- Firmware uses the base/STA MAC suffix, not the AP MAC (which is +1).
    local mac = safe_call(function() return wifi.sta.getmac() end)
    local hex = type(mac) == "string" and mac:gsub("[^%x]", ""):upper() or ""
    if #hex == 12 then ssid = "clocteck-cubic-" .. hex:sub(-4) end
  end
  if type(ssid) == "string" and ssid ~= "" then
    SETUP_SSID = ssid
    set_network_text(UI.setup.hotspot, ssid, ssid, LV_FONT_MONTSERRAT_12)
  end
end

local function request_system_rssi(force)
  if STATE.rssi_requesting or not http or not http.get then return end
  STATE.rssi_poll_tick = (STATE.rssi_poll_tick or 0) + 1
  if not force and STATE.rssi_poll_tick < 3 then return end
  STATE.rssi_poll_tick = 0

  local ip = wifi_ip()
  if not looks_like_ip(ip) then ip = wifi_ap_ip() end
  if not looks_like_ip(ip) then ip = SETUP_PORTAL end
  if not looks_like_ip(ip) then return end
  STATE.rssi_requesting = true
  local url = "http://" .. ip .. "/api/system/state"
  local started = pcall(function()
    http.get(url, {}, function(code, body)
      STATE.rssi_requesting = false
      if not http_success(code) or type(body) ~= "string" then return end
      local codec = rawget(_G, "json") or rawget(_G, "sjson")
      if not codec or not codec.decode then return end
      local doc = safe_call(function() return codec.decode(body) end)
      local wifi_state = doc and doc.wifi or nil
      update_ap_identity(wifi_state)
      local db = wifi_state and tonumber(wifi_state.sta_rssi) or nil

      -- Match the Web control page: prefer the first scan record with the
      -- connected SSID, then fall back to the actual station-link RSSI.
      local connected_ssid = wifi_state and tostring(wifi_state.sta_ssid or "") or ""
      local scans = wifi_state and wifi_state.scans or nil
      if connected_ssid ~= "" and type(scans) == "table" then
        for _, record in ipairs(scans) do
          if type(record) == "table" and tostring(record.ssid or "") == connected_ssid then
            db = tonumber(record.rssi) or db
            break
          end
        end
      end
      if not db then return end
      STATE.last_rssi = math.floor(db)
      if STATE.screen == "success" then update_success_signal(STATE.last_rssi) end
    end)
  end)
  if not started then STATE.rssi_requesting = false end
end

local function normalize_scan_list(doc)
  local wifi_state = doc and doc.wifi or nil
  local scans = wifi_state and wifi_state.scans or {}
  local result = {}
  if type(scans) ~= "table" then return result end
  for _, record in ipairs(scans) do
    if type(record) == "table" then
      local ssid = text_or(record.ssid, "")
      local channel = tonumber(record.channel)
      if ssid ~= "" and (not channel or channel <= 14) then
        result[#result + 1] = {
          channel = channel,
          ssid = ssid,
          rssi = tonumber(record.rssi) or -127,
          auth = tonumber(record.auth) or 0,
        }
      end
    end
  end
  table.sort(result, function(a, b) return (a.rssi or -127) > (b.rssi or -127) end)
  while #result > 24 do table.remove(result) end
  return result
end

local uart_scan_poll

uart_scan_poll = function(request, attempt)
  if STATE.pending ~= request then return end
  if not http or not http.get then
    STATE.pending = nil
    reply(request, {status = "error", message = "wifi state API unavailable" })
    return
  end
  local ok = pcall(function()
    http.get(system_api_base() .. "/api/system/state", { timeout = 8000 }, function(code, body)
      if STATE.pending ~= request then return end
      if not http_success(code) or type(body) ~= "string" then
        STATE.pending = nil
        reply(request, {status = "error", message = "wifi scan state failed", code = tonumber(code) or 0 })
        return
      end
      local doc = json_decode(body)
      local wifi_state = doc and doc.wifi or {}
      if wifi_state.scan_running and (attempt or 0) < 10 and tmr and tmr.create then
        STATE.uart_scan_timer = tmr.create()
        STATE.uart_scan_timer:alarm(700, tmr.ALARM_SINGLE, function()
          STATE.uart_scan_timer = nil
          uart_scan_poll(request, (attempt or 0) + 1)
        end)
        return
      end
      STATE.pending = nil
      if wifi_state.scan_running then
        reply(request, {status = "error", message = "wifi scan timeout" })
      else
        reply(request, {
          status = "scan_result",
          current_ssid = text_or(wifi_state.sta_ssid, ""),
          networks = normalize_scan_list(doc),
        })
      end
    end)
  end)
  if not ok then
    STATE.pending = nil
    reply(request, {status = "error", message = "wifi state request failed" })
  end
end

local function uart_scan_http(request)
  if STATE.pending then
    reply(request, {status = "busy" })
    return
  end
  if not http or not http.post then
    reply(request, {status = "error", message = "wifi scan API unavailable" })
    return
  end
  STATE.pending = request
  local ok = pcall(function()
    http.post(system_api_base() .. "/api/system/wifi/scan", {
      headers = { ["Content-Type"] = "application/json" },
      timeout = 10000,
    }, "{}", function(code)
      if STATE.pending ~= request then return end
      if not http_success(code) then
        STATE.pending = nil
        reply(request, {status = "error", message = "wifi scan failed", code = tonumber(code) or 0 })
        return
      end
      uart_scan_poll(request, 0)
    end)
  end)
  if not ok then
    STATE.pending = nil
    reply(request, {status = "error", message = "wifi scan request failed" })
  end
end

local function uart_provision_http(request, ssid, password)
  ssid = text_or(ssid, "")
  password = text_or(password, "")
  if ssid == "" or #ssid > 64 or #password > 128 or ssid:find("[\r\n]") or password:find("[\r\n]") then
    reply(request, {status = "error", message = "invalid wifi credentials" })
    return
  end
  if STATE.pending then
    reply(request, {status = "busy" })
    return
  end
  if not http or not http.post then
    reply(request, {status = "error", message = "wifi connect API unavailable" })
    return
  end
  STATE.pending = request
  local body = json_encode({ ssid = ssid, pwd = password })
  local ok = pcall(function()
    http.post(system_api_base() .. "/api/system/wifi/connect", {
      headers = { ["Content-Type"] = "application/json" },
      timeout = 10000,
    }, body, function(code)
      if STATE.pending ~= request then return end
      if http_success(code) then
        STATE.waiting = request
        STATE.uart_wifi_wait = true
        STATE.uart_wifi_wait_ticks = 0
        STATE.uart_wifi_id = request
        STATE.uart_target_ssid = ssid
        STATE.uart_connection_seen = true
        STATE.uart_connection_command_sent = true
        reply(request, {status = "connecting", app = "wifi_guide", ssid = ssid })
      else
        STATE.pending = nil
        reply(request, {status = "error", message = "wifi connect request failed", code = tonumber(code) or 0 })
      end
    end)
  end)
  if not ok then
    STATE.pending = nil
    reply(request, {status = "error", message = "wifi connect request failed" })
  end
end

local function set_serial_status(value, color, ssid)
  if not UI.serial or not UI.serial.status then return end
  set_network_text(UI.serial.status, value, ssid)
  pcall(function() lv_obj_set_style_text_color(UI.serial.status, color or 0x67E8F9, LV_PART_MAIN) end)
end

local function normalize_native_scans(scans)
  local seen = {}
  local result = {}
  if type(scans) ~= "table" then return result end
  local function add(ssid, rssi, auth, channel)
    channel = tonumber(channel)
    if channel and channel > 14 then return end
    ssid = text_or(ssid, "")
    rssi = tonumber(rssi) or -127
    if ssid == "" then return end
    local old = seen[ssid]
    if not old or rssi > old.rssi then
      seen[ssid] = { ssid = ssid, rssi = rssi, auth = tonumber(auth) or 0, channel = channel }
    end
  end
  for key, record in pairs(scans) do
    if type(record) == "table" then
      add(record.ssid or record.SSID or (type(key) == "string" and key or ""),
        record.rssi or record.RSSI, record.auth or record.authmode or record.encryption, record.channel)
    elseif type(key) == "string" then
      local auth, rssi = tostring(record):match("^%s*(-?%d+)%s*,%s*(-?%d+)")
      add(key, rssi, auth)
    end
  end
  for _, item in pairs(seen) do result[#result + 1] = item end
  table.sort(result, function(a, b) return a.rssi > b.rssi end)
  while #result > 32 do table.remove(result) end
  return result
end

local function finish_uart_scan(request, networks)
  if STATE.uart_scan_timer then
    pcall(function() STATE.uart_scan_timer:unregister() end)
    STATE.uart_scan_timer = nil
  end
  if request.scan_format == "items" then
    reply(request, {status = "scan_begin", count = #networks })
    local index = 0
    STATE.uart_scan_timer = tmr.create()
    STATE.uart_scan_timer:alarm(60, tmr.ALARM_AUTO, function(self)
      if STATE.pending ~= request then self:unregister(); return end
      index = index + 1
      if index <= #networks then
        reply(request, {status = "scan_item", index = index, network = networks[index] })
      else
        self:unregister()
        STATE.uart_scan_timer = nil
        STATE.pending = nil
        reply(request, {status = "scan_result", chunked = true, count = #networks })
        set_serial_status((STATE.language == "zh" and "已扫描到 " or "WiFi found: ") .. tostring(#networks), 0x34D399)
      end
    end)
    return
  end
  STATE.pending = nil
  set_serial_status((STATE.language == "zh" and "已扫描到 " or "WiFi found: ") .. tostring(#networks), 0x34D399)
  reply(request, {
    status = "scan_result",
    app = "wifi_guide",
    current_ssid = wifi_name(),
    networks = networks,
  })
end

local function uart_scan(request)
  if STATE.pending then reply(request, {status = "busy" }); return end
  STATE.pending = request
  set_serial_status(STATE.language == "zh" and "正在扫描 WiFi..." or "Scanning WiFi...", 0xFBBF24)

  if wifi and wifi.sta and wifi.sta.scan then
    local started = pcall(function()
      wifi.sta.scan({ hidden = 1, channel = 0 }, function(err, scans)
        if STATE.pending ~= request then return end
        if type(err) == "table" and scans == nil then scans = err; err = nil end
        if err ~= nil then
          STATE.pending = nil
          uart_scan_http(request)
          return
        end
        finish_uart_scan(request, normalize_native_scans(scans))
      end)
    end)
    if started then
      if STATE.pending == request and not STATE.uart_scan_timer and tmr and tmr.create then
        STATE.uart_scan_timer = tmr.create()
        STATE.uart_scan_timer:alarm(12000, tmr.ALARM_SINGLE, function()
          STATE.uart_scan_timer = nil
          if STATE.pending == request then
            STATE.pending = nil
            uart_scan_http(request)
          end
        end)
      end
      return
    end
  end

  if wifi and wifi.sta and wifi.sta.getap then
    local started = pcall(function()
      wifi.sta.getap(function(scans)
        if STATE.pending == request then finish_uart_scan(request, normalize_native_scans(scans)) end
      end)
    end)
    if started then return end
  end

  STATE.pending = nil
  uart_scan_http(request)
end

local DISCONNECT_REASONS = {
  [2] = "authentication expired",
  [15] = "4-way handshake timeout",
  [23] = "802.1X authentication failed",
  [200] = "beacon timeout",
  [201] = "access point not found",
  [202] = "authentication failed",
  [203] = "association failed",
  [204] = "handshake timeout",
}

local PASSWORD_ERROR_REASONS = {
  [15] = true,
  [23] = true,
  [202] = true,
  [204] = true,
}

local function clear_uart_connection()
  if STATE.uart_connection_timer then
    pcall(function() STATE.uart_connection_timer:unregister() end)
    STATE.uart_connection_timer = nil
  end
  STATE.pending = nil
  STATE.waiting = nil
  STATE.uart_wifi_id = nil
  STATE.uart_wifi_wait = false
  STATE.uart_wifi_wait_ticks = 0
  STATE.uart_target_ssid = nil
  STATE.uart_connection_seen = false
  STATE.uart_connection_command_sent = false
end

local function uart_connection_success(ip)
  if not STATE.waiting or not looks_like_ip(ip) then return end
  local request = STATE.waiting
  local ssid = text_or(STATE.uart_target_ssid, "")
  reply(request, {status = "success", app = "wifi_guide", ip = ip, ssid = ssid })
  set_serial_status(STATE.language == "zh" and "配网成功" or "WiFi connected", 0x34D399)
  STATE.setup_active = false
  STATE.mobile = nil
  clear_uart_connection()
end

local function uart_connection_failed(message, reason)
  if not STATE.waiting then return end
  local request = STATE.waiting
  local ssid = text_or(STATE.uart_target_ssid, "")
  local password_error = PASSWORD_ERROR_REASONS[tonumber(reason)] == true
  local response_message = password_error and "wifi password incorrect" or text_or(message, "wifi connect failed")
  reply(request, {
    status = "error",
    app = "wifi_guide",
    message = response_message,
    reason = tonumber(reason),
    ssid = ssid,
  })
  set_serial_status(password_error
      and (STATE.language == "zh" and "WiFi 密码错误" or "WiFi password incorrect")
      or (STATE.language == "zh" and "WiFi 连接失败" or "WiFi connect failed"), 0xFB7185)
  clear_uart_connection()
end

local function register_wifi_events()
  if STATE.uart_wifi_events_registered then return true end
  if not wifi or not wifi.sta or not wifi.sta.on then return false end
  local ok = pcall(function()
    wifi.sta.on("connected", function(_, info)
      if not STATE.waiting or not STATE.uart_connection_command_sent then return end
      local ssid = type(info) == "table" and text_or(info.ssid, "") or ""
      if ssid == "" or ssid == text_or(STATE.uart_target_ssid, "") then
        STATE.uart_connection_seen = true
        set_serial_status(STATE.language == "zh" and "已连接 WiFi，正在获取 IP..." or "WiFi connected, waiting for IP...", 0xFBBF24)
      end
    end)
    wifi.sta.on("got_ip", function(_, info)
      if not STATE.waiting or not STATE.uart_connection_command_sent then return end
      local ip = type(info) == "table" and text_or(info.ip, "") or wifi_ip()
      uart_connection_success(ip)
    end)
    wifi.sta.on("disconnected", function(_, info)
      if not STATE.waiting or not STATE.uart_connection_command_sent then return end
      STATE.uart_connection_seen = true
      local ssid = type(info) == "table" and text_or(info.ssid, "") or ""
      if ssid ~= "" and ssid ~= text_or(STATE.uart_target_ssid, "") then return end
      local reason = type(info) == "table" and tonumber(info.reason) or nil
      local detail = DISCONNECT_REASONS[reason] or "wifi disconnected"
      uart_connection_failed(detail .. (reason and (" (" .. tostring(reason) .. ")") or ""), reason)
    end)
  end)
  STATE.uart_wifi_events_registered = ok
  return ok
end

local function uart_provision(request, ssid, password)
  if request.client and not request.client:secure() then
    reply(request, {status = "pair_required"})
    return
  end
  ssid = text_or(ssid, "")
  password = text_or(password, "")
  if ssid == "" or #ssid > 64 or #password > 128 or ssid:find("[\r\n]") or password:find("[\r\n]") then
    reply(request, {status = "error", message = "invalid wifi credentials" })
    return
  end
  if STATE.pending then reply(request, {status = "busy" }); return end

  if not (wifi and wifi.stop and wifi.start and wifi.mode and wifi.STATION
      and wifi.sta and wifi.sta.config and wifi.sta.connect) then
    uart_provision_http(request, ssid, password)
    return
  end

  STATE.pending = request
  STATE.waiting = request
  STATE.uart_wifi_id = request
  STATE.uart_wifi_wait = true
  STATE.uart_wifi_wait_ticks = 0
  STATE.uart_target_ssid = ssid
  STATE.uart_connection_seen = false
  STATE.uart_connection_command_sent = false
  register_wifi_events()
  set_serial_status((STATE.language == "zh" and "正在连接 " or "Connecting to ") .. ssid .. "...", 0xFBBF24, ssid)

  local function reset_station()
    return pcall(function()
      wifi.stop()
      wifi.mode(wifi.STATION, true)
      wifi.sta.config({
        ssid = ssid,
        pwd = password,
        scan_method = "all",
        sort_by = "rssi",
      }, true)
      wifi.start()
    end)
  end

  local configured = reset_station()
  if not configured then
    uart_connection_failed("native wifi config failed")
    return
  end

  local connect_attempt = 0
  local reset_cycle = 1
  local function connect_now()
    STATE.uart_connection_timer = nil
    if STATE.waiting ~= request then return end
    if request.client and not request.client:secure() then
      clear_uart_connection()
      return
    end
    connect_attempt = connect_attempt + 1
    STATE.uart_connection_command_sent = true
    local ok_connect, connect_error = pcall(function() wifi.sta.connect() end)
    if not ok_connect then
      STATE.uart_connection_command_sent = false
      if connect_attempt < 6 and tmr and tmr.create then
        STATE.uart_connection_timer = tmr.create()
        STATE.uart_connection_timer:alarm(1200, tmr.ALARM_SINGLE, connect_now)
        return
      end
      if reset_cycle < 2 and tmr and tmr.create then
        reset_cycle = reset_cycle + 1
        connect_attempt = 0
        local reset_ok, reset_error = reset_station()
        if not reset_ok then
          uart_connection_failed("native wifi reset failed: " .. tostring(reset_error or "unknown"))
          return
        end
        STATE.uart_connection_timer = tmr.create()
        STATE.uart_connection_timer:alarm(1200, tmr.ALARM_SINGLE, connect_now)
        return
      end
      uart_connection_failed("native wifi connect failed: " .. tostring(connect_error or "unknown"))
      return
    end
    reply(request, {status = "connecting", app = "wifi_guide", ssid = ssid })
  end

  if tmr and tmr.create then
    STATE.uart_connection_timer = tmr.create()
    STATE.uart_connection_timer:alarm(900, tmr.ALARM_SINGLE, connect_now)
  else
    connect_now()
  end
end

local function handle_command(command, client)
  if STATE.closed then return end
  local request = {id = text_or(command.id, ""), client = client}
  local cmd = command.cmd
  if STATE.pending and (STATE.pending.client ~= client or cmd == "scan" or cmd == "provision") then
    reply(request, {status = "busy"})
    return
  end
  if cmd == "hello" or cmd == "scan" or cmd == "provision" then
    STATE.setup_active, STATE.mobile = true, client
    if show_serial then show_serial() end
  end
  if cmd == "hello" then
    if client then client.ready = true end
    reply(request, {status = "ready", app = "wifi_guide",
      encrypted = client and true or nil, device = client and client.name})
  elseif cmd == "scan" then
    if not client then request.scan_format = command.scan_format end
    uart_scan(request)
  elseif cmd == "provision" then
    uart_provision(request, command.ssid, command.pwd)
  elseif cmd == "status" then
    if client and STATE.waiting then
      reply(request, {status = "connecting", ssid = STATE.uart_target_ssid})
    else
      local connected, ip = wifi_connected()
      reply(request, {status = connected and "success" or "idle", ip = ip, ssid = wifi_name()})
    end
  else
    reply(request, {status = "error", message = "unknown command"})
  end
end

local function handle_uart_line(data)
  local line = tostring(data or ""):gsub("[\r\n]+$", "")
  if line:sub(1, #UART_PREFIX) ~= UART_PREFIX then return end
  handle_command(json_decode(line:sub(#UART_PREFIX + 1)) or {})
end

UART_LINE_HANDLER = handle_uart_line
for _, buffered_line in ipairs(UART_EARLY_BUFFER) do
  pcall(handle_uart_line, buffered_line)
end
UART_EARLY_BUFFER = {}

-- Keep the serial command channel alive while the waiting-for-network screen
-- is shown.  The app can be entered from either the launcher or a running
-- app, so re-register the callback whenever we enter the setup screen.
local function setup_uart()
  return register_uart_callback()
end

local function make_caption(parent, x, y, w, h, value)
  local label = make_label(parent, x, y, w, h, value, 0xFFFFFF, FONT_SMALL, LV_TEXT_ALIGN_CENTER)
  pcall(function() lv_obj_set_style_text_letter_space(label, -1, LV_PART_MAIN) end)
  return label
end

local function build_network_header(group, t, success)
  local small = FONT_SMALL
  local accent = success and 0x8CF2C5 or 0x67E8F9
  group.dot = make_panel(root, 12, 18, 8, 8, accent, 255, 4, 0, 0, 0)
  group.title = make_label(root, 28, 10, 280, 26, success and t.ready_title or t.waiting_title, 0xF7FBFF, FONT_TITLE)
  group.network = make_panel(root, 12, 42, 296, 23, 0x000000, 255, 0, 0, 0, 0)
  group.network_line = make_panel(root, 12, 65, 296, 1, 0x263A46, 255, 0, 0, 0, 0)
  group.card = make_panel(root, 12, success and 73 or 81, 180, 110, 0x000000, 255, 0, 0, 0, 0)
  group.qr_card = make_panel(root, 202, success and 69 or 77, 106, 116, 0x000000, 255, 0, 0, 0, 0)
  return small
end

local function build_setup_ui()
  update_ap_identity()
  local t = TEXT[STATE.language]
  local small = build_network_header(UI.setup, t, false)
  local offset = STATE.language == "en" and 74 or 64
  UI.setup.hotspot_label = make_label(UI.setup.network, 0, 3, offset, 18, t.hotspot, 0x91A8B8, small)
  UI.setup.hotspot = make_label(UI.setup.network, offset, 3, 296 - offset, 18, SETUP_SSID, 0x67E8F9, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_LEFT)
  update_ap_identity()
  UI.setup.portal_label = make_label(UI.setup.card, 0, 28, 64, 18, t.portal, 0x879EAF, small)
  UI.setup.portal = make_label(UI.setup.card, 64, 28, 116, 18, SETUP_PORTAL, 0xE6F3FA, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_LEFT)
  UI.setup.divider1 = make_panel(UI.setup.card, 0, 22, 180, 1, 0x23323E, 255, 0, 0, 0, 0)
  UI.setup.step1_badge = make_panel(UI.setup.card, 0, 1, 15, 15, 0x103440, 255, 7, 0, 0, 0)
  UI.setup.step1_number = make_label(UI.setup.step1_badge, 0, 1, 15, 14, "1", 0x67E8F9, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_CENTER)
  UI.setup.step1 = make_label(UI.setup.card, 22, 0, 158, 22, t.step1, 0xB6C7D3, small)
  UI.setup.step2_badge = make_panel(UI.setup.card, 0, 52, 15, 15, 0x103440, 255, 7, 0, 0, 0)
  UI.setup.step2_number = make_label(UI.setup.step2_badge, 0, 1, 15, 14, "2", 0x67E8F9, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_CENTER)
  UI.setup.step2 = make_label(UI.setup.card, 22, 51, 158, 59, t.step2, 0xB6C7D3, small)
  UI.setup.qr_frame, UI.setup.qr = make_qr(UI.setup.qr_card, 0, 0, 96, "http://" .. SETUP_PORTAL .. "/", t.qr_fallback)
  UI.setup.qr_title = make_label(UI.setup.qr_card, 0, 99, 96, 16, t.scan_setup, 0xC2D6E3, small, LV_TEXT_ALIGN_CENTER)
end

local function build_success_ui()
  local t = TEXT[STATE.language]
  local small = build_network_header(UI.success, t, true)
  UI.success.wifi_label = make_label(UI.success.network, 0, 3, 48, 18, t.wifi, 0x91A8B8, small)
  UI.success.wifi = make_label(UI.success.network, 52, 3, 244, 18, t.unknown_wifi, 0x8CF2C5, FONT_SMALL, LV_TEXT_ALIGN_LEFT)
  UI.success.signal_label = make_label(UI.success.card, 0, 8, 48, 18, t.signal, 0x879EAF, small)
  UI.success.signal = make_label(UI.success.card, 92, 8, 88, 18, t.unknown_signal, 0x8CF2C5, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_LEFT)
  UI.success.signal_bars = {}
  local heights = { 4, 7, 10, 12 }
  for i = 1, 4 do
    UI.success.signal_bars[i] = make_panel(UI.success.card, 52 + (i - 1) * 8, 22 - heights[i], 5, heights[i], 0x48606E, 255, 2, 0, 0, 0)
  end
  UI.success.domain_label = make_label(UI.success.card, 0, 42, 52, 18, t.domain, 0x879EAF, small)
  UI.success.domain = make_label(UI.success.card, 52, 42, 128, 18, DEVICE_HOST, 0x8CF2C5, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_LEFT)
  UI.success.ip_label = make_label(UI.success.card, 0, 76, 48, 18, t.ip, 0x879EAF, small)
  UI.success.ip = make_label(UI.success.card, 52, 76, 128, 18, "--", 0xE6F3FA, LV_FONT_MONTSERRAT_12, LV_TEXT_ALIGN_LEFT)
  UI.success.ip_hint = make_label(root, 12, 183, 296, 18, t.ip_hint, 0xA3B4C2, small)
  UI.success.qr_title = make_label(UI.success.qr_card, 0, 97, 96, 16, t.scan_control, 0xC2D6E3, small, LV_TEXT_ALIGN_CENTER)
end

local function build_serial_ui()
  local t = TEXT[STATE.language]
  UI.serial.dot = make_panel(root, 14, 6, 8, 8, 0x22D3EE, 255, 4, 0, 0, 0)
  UI.serial.eyebrow = make_label(root, 28, 3, 260, 14, t.serial_eyebrow, 0x67E8F9, FONT_SMALL)
  UI.serial.title = make_label(root, 14, 19, 292, 28, t.serial_title, 0xF7FBFF, FONT_TITLE)
  UI.serial.description = make_label(root, 14, 44, 292, 28, t.serial_desc, 0x9FB0BE, FONT_SMALL)

  UI.serial.network_card = make_panel(root, 14, 72, 292, 50, 0x0A1922, 255, 10, 1, 0x2D4654, 150)
  UI.serial.wifi_label = make_label(UI.serial.network_card, 10, 5, 82, 16, t.serial_wifi, 0x718695, FONT_SMALL)
  UI.serial.wifi_value = make_label(UI.serial.network_card, 92, 5, 188, 16, t.serial_disconnected, 0x8CECF2, FONT_SMALL, LV_TEXT_ALIGN_RIGHT)
  UI.serial.network_divider = make_divider(UI.serial.network_card, 24, 272)
  UI.serial.ip_label = make_label(UI.serial.network_card, 10, 28, 82, 16, t.serial_ip, 0x718695, FONT_SMALL)
  UI.serial.ip_value = make_label(UI.serial.network_card, 92, 28, 188, 16, t.serial_disconnected, 0x67E8F9, FONT_SMALL, LV_TEXT_ALIGN_RIGHT)

  UI.serial.card = make_panel(root, 14, 126, 292, 53, 0x101820, 255, 10, 1, 0x2D4654, 150)
  UI.serial.step1_badge = make_panel(UI.serial.card, 10, 6, 18, 18, 0x22D3EE, 34, 9, 0, 0, 0)
  UI.serial.step1_number = make_label(UI.serial.step1_badge, 0, 1, 18, 16, "1", 0x67E8F9, FONT_SMALL, LV_TEXT_ALIGN_CENTER)
  UI.serial.step1 = make_label(UI.serial.card, 38, 6, 242, 18, t.serial_step1, 0xE8F4FA, FONT_SMALL)
  UI.serial.step2_badge = make_panel(UI.serial.card, 10, 29, 18, 18, 0x22D3EE, 34, 9, 0, 0, 0)
  UI.serial.step2_number = make_label(UI.serial.step2_badge, 0, 1, 18, 16, "2", 0x67E8F9, FONT_SMALL, LV_TEXT_ALIGN_CENTER)
  UI.serial.step2 = make_label(UI.serial.card, 38, 29, 242, 18, t.serial_step2, 0xE8F4FA, FONT_SMALL)
  UI.serial.status = make_label(root, 14, 182, 292, 18, t.serial_waiting, 0x34D399, FONT_SMALL, LV_TEXT_ALIGN_CENTER)
end

local function update_serial_network_info()
  if not UI.serial then return end
  local connected, ip = wifi_connected()
  local disconnected = TEXT[STATE.language].serial_disconnected
  local ssid = connected and wifi_name() or nil
  set_network_text(UI.serial.wifi_value, ssid or disconnected, ssid)
  safe_set_text(UI.serial.ip_value, connected and looks_like_ip(ip) and ip or disconnected)
end

local function build_ui()
  UI = { setup = {}, success = {}, serial = {} }
  UI.bg = make_panel(root, 0, 0, SCREEN_W, SCREEN_H, 0x000000, 255, 0, 0, 0, 0)
  build_setup_ui()
  build_success_ui()
  build_serial_ui()
  local t = TEXT[STATE.language]
  UI.enter_hint = make_label(root, 12, 202, 296, 18, t.enter_hint, 0xB6C7D3, FONT_SMALL)
  UI.exit_hint = make_label(root, 12, 220, 296, 18, t.exit_hint, 0xB6C7D3, FONT_SMALL)
  UI.ble_dot = make_panel(root, 299, 17, 10, 10, 0x318DFF, 255, 5, 0, 0, 0)
  safe_set_hidden(UI.ble_dot, true)
end

local function show_setup()
  STATE.connected = false
  STATE.screen = "setup"
  update_ap_identity()
  request_system_rssi(true)
  setup_uart()
  set_group_visible(UI.success, false)
  set_group_visible(UI.serial, false)
  set_group_visible(UI.setup, true)
end

local function rebuild_success_qr(ip)
  if UI.success.qr_frame then
    pcall(function() lv_obj_del(UI.success.qr_frame) end)
    UI.success.qr_frame = nil
    UI.success.qr = nil
  end
  local target = "http://" .. ip .. "/"
  UI.success.qr_frame, UI.success.qr = make_qr(UI.success.qr_card, 0, 0, 96, target, TEXT[STATE.language].qr_fallback)
end

local function show_success(ip)
  STATE.connected = true
  STATE.screen = "success"
  if looks_like_ip(ip) then STATE.last_ip = ip end
  local display_ip = looks_like_ip(STATE.last_ip) and STATE.last_ip or "--"
  safe_set_text(UI.success.ip, display_ip)
  local ssid = wifi_name()
  set_network_text(UI.success.wifi, ssid, ssid)
  local db = wifi_rssi()
  update_success_signal(db)
  if looks_like_ip(display_ip) then rebuild_success_qr(display_ip) end
  set_group_visible(UI.setup, false)
  set_group_visible(UI.serial, false)
  set_group_visible(UI.success, true)
  request_system_rssi(true)
end

show_serial = function()
  local t = TEXT[STATE.language]
  local mobile = STATE.mobile
  local zh = STATE.language == "zh"
  lv_obj_set_style_text_font(UI.serial.title, mobile and LV_FONT_MONTSERRAT_20 or FONT_TITLE, LV_PART_MAIN)
  lv_obj_set_style_text_font(UI.serial.eyebrow, mobile and LV_FONT_MONTSERRAT_12 or FONT_SMALL, LV_PART_MAIN)
  safe_set_text(UI.serial.eyebrow, mobile and "HoloCubic App" or t.serial_eyebrow)
  safe_set_text(UI.serial.title, mobile and "Bluetooth" or t.serial_title)
  safe_set_text(UI.serial.description, mobile and (zh and "设备已连接，请在应用中选择 WiFi 并发送密码" or
    "Phone connected. Choose WiFi in the app.") or t.serial_desc)
  safe_set_text(UI.serial.step1, mobile and (zh and "连接成功" or "Phone connected") or t.serial_step1)
  STATE.screen = "serial"
  set_group_visible(UI.setup, false)
  set_group_visible(UI.success, false)
  set_group_visible(UI.serial, true)
  update_serial_network_info()
  if not STATE.pending then
    set_serial_status(mobile and (zh and "等待操作" or "Waiting for phone") or t.serial_waiting, 0x34D399)
  end
end

local function rebuild_for_language(language)
  STATE.language = language
  lv_obj_clean(root)
  release_fonts()
  init_fonts()
  build_ui()
  if STATE.setup_active then
    show_serial()
  elseif STATE.connected then
    show_success(STATE.last_ip)
  else
    show_setup()
  end
end

-- Keep both original instruction lines visible on the setup and success screens.
local function render_ble()
  local bt = STATE.ble
  safe_set_hidden(UI.ble_dot, not (bt and (STATE.peer or bt.advertising())))
end

local function on_ble_change(peer, ended)
  STATE.peer = peer
  if ended and STATE.pending and STATE.pending.client == ended then
    stop_timer("uart_scan_timer")
    clear_uart_connection()
  end
  if ended and STATE.mobile == ended then
    STATE.mobile, STATE.setup_active = nil, false
  end
  if not STATE.closed then render_ble() end
end

local leave_app
local start_ble = ble and ble.gatts_register and safe_call(function()
  return dofile(APP_DIR .. "ble_setup.lua").start
end)

local function try_ble()
  if not start_ble then return end
  if STATE.ble_retry then
    STATE.ble_retry = STATE.ble_retry - 1
    if STATE.ble_retry > 0 then return end
    STATE.ble_retry = nil
  end
  local suffix = SETUP_SSID:match("(%x%x%x%x)$")
  if not suffix then return end
  local ok, bt, rc = pcall(start_ble, "HC-" .. suffix:upper(), json_decode, json_encode,
    handle_command, on_ble_change, leave_app)
  -- A Classic controller lease blocks BLE activation with MODULE_ERR_BAD_STATE.
  -- Reuse the 1.2 s foreground poll. Do not reset the controller or stop HIDPad.
  if ok and rc == -8 then
    STATE.ble_retry = 3
    return
  end
  start_ble = nil
  if ok then STATE.ble = bt end
end

local function check_state()
  if STATE.closed then return end
  if app.exiting and app.exiting() then leave_app(); return end
  try_ble()
  local language = selected_language()
  if language ~= STATE.language then rebuild_for_language(language) end
  render_ble()

  local connected, ip = wifi_connected()
  if STATE.setup_active then
    update_serial_network_info()
    if STATE.screen ~= "serial" then show_serial() end
    if STATE.waiting then
      STATE.uart_wifi_wait_ticks = (STATE.uart_wifi_wait_ticks or 0) + 1
      if STATE.uart_wifi_wait_ticks >= 3 and STATE.uart_connection_command_sent
          and STATE.uart_connection_seen and connected and looks_like_ip(ip) then
        uart_connection_success(ip)
      elseif STATE.uart_wifi_wait_ticks >= 75 then
        uart_connection_failed("wifi connect timeout")
      end
    end
    if STATE.setup_active then return end
  end

  if connected then
    if not STATE.connected or STATE.screen ~= "success" or (looks_like_ip(ip) and ip ~= STATE.last_ip) then
      show_success(ip)
    else
      local ssid = wifi_name()
      set_network_text(UI.success.wifi, ssid, ssid)
      local db = wifi_rssi()
      update_success_signal(db)
      request_system_rssi(false)
    end
  elseif STATE.connected or STATE.screen ~= "setup" then
    show_setup()
  else
    update_ap_identity()
    request_system_rssi(false)
  end
end

local PAD_SOURCE = "ble-main"
local PAD_SELECT, PAD_HOME = 4096, 32768

leave_app = function()
  if STATE.closed then return end
  STATE.closed = true
  if STATE.ble then STATE.ble.stop(); STATE.ble = nil end
  STATE.pending, STATE.waiting = nil, nil
  if controller and controller.on then controller.on(PAD_SOURCE, nil) end
  stop_timer("poll_timer")
  if STATE.uart_scan_timer then pcall(function() STATE.uart_scan_timer:unregister() end) end
  if STATE.uart_connection_timer then pcall(function() STATE.uart_connection_timer:unregister() end) end
  if STATE.uart_wifi_events_registered and wifi and wifi.sta and wifi.sta.on then
    pcall(function() wifi.sta.on("connected", nil) end)
    pcall(function() wifi.sta.on("got_ip", nil) end)
    pcall(function() wifi.sta.on("disconnected", nil) end)
  end
  release_fonts()
  pcall(function() key.off() end)
  pcall(function() if uart and uart.on then uart.on("data") end end)
  if app and app.exit and not (app.exiting and app.exiting()) then pcall(function() app.exit() end) end
end

STATE.language = selected_language()
init_fonts()
build_ui()
show_setup()
check_state()

STATE.poll_timer = tmr.create()
STATE.poll_timer:alarm(1200, tmr.ALARM_AUTO, check_state)

key.on(key.HOME, function(event_type)
  if event_type == key.SHORT or event_type == key.START then leave_app() end
end)

if controller and controller.on then
  controller.on(PAD_SOURCE, function(_, event)
    if (event.pressed & (PAD_HOME | PAD_SELECT)) ~= 0 then leave_app() end
  end)
end

-- Register before the first screen is presented, and show_setup() also
-- re-registers it whenever the app returns to the waiting page.
setup_uart()
