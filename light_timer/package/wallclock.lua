local WallClock={}
WallClock.__index=WallClock
local glyphs={
  ["0"]={14,17,19,21,25,17,14},["1"]={4,12,4,4,4,4,14},
  ["2"]={14,17,1,2,4,8,31},["3"]={30,1,1,14,1,1,30},
  ["4"]={2,6,10,18,31,2,2},["5"]={31,16,16,30,1,1,30},
  ["6"]={14,16,16,30,17,17,14},["7"]={31,1,2,4,8,8,8},
  ["8"]={14,17,17,14,17,17,14},["9"]={14,17,17,15,1,1,14},
  [":"]={0,0,1,0,1,0,0},["-"]={0,0,0,14,0,0,0}}
local function ink(n) return string.char(n & 255,n >> 8) end
local clear=ink(0)
local edge,teal,spark=ink(0x1493),ink(0x36FC),ink(0xDFFF)
local tiles={clear..edge..edge..clear,edge..spark..teal..edge,
             edge..teal..teal..edge,clear..edge..edge..clear}
local empty=clear:rep(4)
local WIDTH,HEIGHT=100,28
local function paint(id,text)
  local rows={}
  for y=1,7 do
    for sub=1,4 do
      local row={}
      for i=1,5 do
        local bits=glyphs[text:sub(i,i)][y]
        for bit=(i==3 and 0 or 4),0,-1 do
          row[#row+1]=(bits & (1 << bit))~=0 and tiles[sub] or empty
        end
        if i<5 then row[#row+1]=empty end
      end
      rows[#rows+1]=table.concat(row)
    end
  end
  local bytes=table.concat(rows)
  local ok,err=lv_canvas_blit_rgb565(id,0,0,WIDTH,HEIGHT,bytes,{full_rewrite=true})
  if ok==false or err then error(err or "花园时钟绘制失败") end
end
function WallClock.new(root)
  local id=assert(lv_canvas_create(root,WIDTH,HEIGHT,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED))
  lv_obj_set_pos(id,(320-WIDTH)//2,9)
  lv_obj_add_flag(id,LV_OBJ_FLAG_HIDDEN)
  return setmetatable({id=id,shown=false},WallClock)
end
function WallClock:update(visible,now)
  if not visible then
    if self.shown then lv_obj_add_flag(self.id,LV_OBJ_FLAG_HIDDEN);self.shown=false end
    return
  end
  if self.shown and now<self.next_check then return end
  local epoch=time and time.get and time.get()
  local text="--:--"
  if type(epoch)=="number" and epoch>=1577836800 then
    -- 固件的浮点除法只有单精度。先在整数域取一天内的秒，避免显示提前一两分钟。
    local day_seconds=math.floor(epoch)%86400
    local minutes=(day_seconds//60+480)%1440
    text=string.format("%02d:%02d",minutes//60,minutes%60)
  end
  self.next_check=now+1000
  if self.text~=text then
    lv_canvas_frame_begin(self.id)
    local ok,err=pcall(paint,self.id,text)
    lv_canvas_frame_end(self.id)
    if not ok then error(err,0) end
    self.text=text
  end
  if not self.shown then lv_obj_clear_flag(self.id,LV_OBJ_FLAG_HIDDEN);self.shown=true end
end
function WallClock:close()
  if self.id then lv_obj_del(self.id);self.id=nil end
  self.shown=false
end
return WallClock
