local M={}
-- Only migrate saved settings. Two new bands are neutral when migrating user presets.
function M.load(defaults,config)
  local g=config.eq_db
  if type(g)=='table'and #g==5 then
    if g[1]==6 and g[2]==3.6 and g[3]==-1.4 and g[4]==-1 and g[5]==0.5 then
      config.eq_db=defaults.eq_db
    else
      config.eq_db={g[1],g[2],0,0,g[3],0,g[4],0,g[5]}
    end
  elseif type(g)=='table'and #g==7 then
    config.eq_db={g[1],g[2],g[3],0,g[4],g[5],g[6],0,g[7]}
  end
  return M.validate(defaults,config)
end
function M.validate(base,patch)
  if type(patch)~='table'then return nil,'无效设置'end
  local c={};for k,v in pairs(base)do c[k]=v end
  if patch.play_mode~=nil then
    if patch.play_mode~='sequence'and patch.play_mode~='random'and patch.play_mode~='single'then return nil,'无效播放模式'end
    c.play_mode=patch.play_mode
  end
  local bounds={volume={0,100},hpf_hz={0,300},vbass_mix={0,0.25},vbass_drive={1,4},
    vbass_low_hpf={20,299},vbass_low_lpf={21,300},vbass_out_hpf={50,1199},vbass_out_lpf={51,1200}}
  for k,range in pairs(bounds)do
    if patch[k]~=nil then
      local n=patch[k]
      if type(n)~='number'or n~=n or n<range[1]or n>range[2]then return nil,'参数超出范围: '..k end
      c[k]=n
    end
  end
  for _,k in ipairs({'volume','hpf_hz','vbass_low_hpf','vbass_low_lpf','vbass_out_hpf','vbass_out_lpf'})do c[k]=math.floor(c[k])end
  if patch.vbass~=nil then if type(patch.vbass)~='boolean'then return nil,'低音开关无效'end;c.vbass=patch.vbass end
  if patch.eq_db~=nil then
    if type(patch.eq_db)~='table'or #patch.eq_db~=9 then return nil,'需要九段 EQ'end
    c.eq_db={}
    for i=1,9 do
      local n,max_db=patch.eq_db[i],i==1 and 16 or i==2 and 15 or 6
      if type(n)~='number'or n~=n or n< -6 or n>max_db then return nil,'EQ 范围为 -6 到 +'..max_db..' dB'end
      c.eq_db[i]=math.floor(n*10+0.5)/10
    end
  end
  if c.vbass_low_hpf>=c.vbass_low_lpf or c.vbass_out_hpf>=c.vbass_out_lpf then return nil,'高通频率必须小于低通频率'end
  return c
end
function M.apply(audio,c)
  local function gain(i)return math.floor(c.eq_db[i]*10+0.5)end
  local ok,e=audio.effects(gain(1),gain(2),gain(3),gain(4),gain(5),gain(6),gain(7),gain(8),gain(9),c.hpf_hz,c.vbass,
    math.floor(c.vbass_mix*1000+0.5),math.floor(c.vbass_drive*1000+0.5),
    c.vbass_low_hpf,c.vbass_low_lpf,c.vbass_out_hpf,c.vbass_out_lpf)
  if ok then audio.volume(c.volume)end
  return ok,e
end
return M
