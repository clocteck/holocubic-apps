-- 以 UTC 整数分钟计算，避免单精度浮点数在换分时提前跳字。
-- 设备仅需提供 time.get()，无需网络、系统时区或单独的字库。
local Clock = {}

local function leap(y)
  return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
end

local function sunday(day)
  return day + (3 - day) % 7 -- 1970 年 1 月 1 日为星期四
end

local function pacific(utc)
  -- 自 2007 年沿用的美国太平洋时间规则。
  -- 3 月第二个周日 10:00 UTC 开始，11 月首个周日 09:00 UTC 结束。
  local day, jan, year = utc // 1440, 0, 1970
  while true do
    local days = leap(year) and 366 or 365
    if day < jan + days then break end
    jan, year = jan + days, year + 1
  end
  local add = leap(year) and 1 or 0
  local first = sunday(jan + 59 + add + 7) * 1440 + 600
  local last = sunday(jan + 304 + add) * 1440 + 540
  return (utc >= first and utc < last) and -420 or -480
end

local function hhmm(m)
  m = m % 1440
  return string.format("%02d%02d", m // 60, m % 60)
end

function Clock.parts(epoch)
  if type(epoch) ~= "number" or epoch < 1577836800 then return 7, "----", "----" end
  local utc = math.floor(epoch) // 60
  return ((utc + 480) // 1440 + 4) % 7, hhmm(utc + 480), hhmm(utc + pacific(utc))
end

-- 小端 RGB565，纯黑为透明色。固定尺寸字形直接写入各自的画布。
-- 控件只在内容变化时重绘，分隔点的亮度独立更新。
local function atlas(fd, read)
  local function bank(w, h, keys)
    local images = {w = w, h = h}
    for i = 1, #keys do
      images[keys:sub(i,i)] = read(fd, w*h*2)
    end
    return images
  end
  local big = bank(34, 54, "0123456789-")
  local day = bank(53, 17, "01234567")
  local city = bank(49, 12, "S")
  local tiny = bank(7, 12, "0123456789-:")
  local dots = bank(14, 34, "0123456")
  return big, day, city, tiny, dots
end

local full = {full_rewrite = true}
local function display(layer, symbol)
  if layer.symbol == symbol then return end
  local data, id = layer.data, layer.id
  lv_canvas_frame_begin(id)
  local ok, result, err = pcall(lv_canvas_blit_rgb565, id, 0, 0, data.w, data.h,
                                 data[symbol], full)
  lv_canvas_frame_end(id)
  if not ok then error(result, 0) end
  if result == false or err then error(err or "字形写入失败", 0) end
  layer.symbol = symbol
end

function Clock.new(root, dir, read)
  local fd = assert(file.open(dir .. "glyphs.bin", "r"), "找不到时钟字形")
  local ok, big, day, city, tiny, dots = pcall(atlas, fd, read)
  fd:close()
  if not ok then error(big, 0) end
  local function layer(data, x, y)
    local id = lv_canvas_create(root, data.w, data.h, LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
    assert(id and id ~= 0, "无法创建时钟画布")
    lv_obj_set_pos(id, x, y)
    return {data = data, id = id}
  end
  local top = layer(day, 19, 66)
  local bj, sj = {}, {}
  for i, x in ipairs({19,57,109,147}) do bj[i] = layer(big, x, 93) end
  local separator = layer(dots, 96, 104)
  display(layer(city, 20, 188), "S")
  for i, x in ipairs({75,82,93,100}) do sj[i] = layer(tiny, x, 188) end
  display(layer(tiny, 88, 188), ":")
  local previous
  local wave = {"6","6","5","3","2","1","0","0","1","2","3","5"}
  return function(epoch, pulse)
    local minute = type(epoch) == "number" and math.floor(epoch) // 60 or -1
    if previous ~= minute then
      local w, a, b = Clock.parts(epoch)
      display(top, tostring(w))
      for i = 1, 4 do
        display(bj[i], a:sub(i,i))
        display(sj[i], b:sub(i,i))
      end
      previous = minute
    end
    display(separator, wave[pulse % 12 + 1])
  end
end

return Clock
