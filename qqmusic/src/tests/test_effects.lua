local E=dofile(ROOT..'/package/effects.lua')
local defaults=dofile(ROOT..'/package/settings.lua')
assert(E.validate(defaults,defaults))
assert(E.validate(defaults,{eq_db={8,8,-6,0,0,0,0,0,6}}))
local tuned=assert(E.validate(defaults,{eq_db={16,15,0,0,-3.7,-3.8,-2.5,0,-0.8},vbass_mix=.25,vbass_drive=4}))
assert(not E.validate(defaults,{eq_db={16.1,12.5,0,0,0,0,0,0,0}}))
assert(not E.validate(defaults,{eq_db={16,15.1,0,0,0,0,0,0,0}}))
assert(not E.validate(defaults,{eq_db={0,0,6.1,0,0,0,0,0,0}}))
assert(not E.validate(defaults,{eq_db={0,0,0,0,0}}))
assert(not E.validate(defaults,{volume='100'}))
assert(not E.validate(defaults,{vbass_mix=1}))
assert(not E.validate(defaults,{vbass_low_hpf=200,vbass_low_lpf=100}))
local legacy=assert(E.load(defaults,{eq_db={1,2,3,4,5},hpf_hz=99}))
local expected={1,2,0,0,3,0,4,0,5}
for i,v in ipairs(expected)do assert(legacy.eq_db[i]==v)end
assert(legacy.hpf_hz==99)
local old=assert(E.load(defaults,{eq_db={1,2,3,4,5,6,-1}}))
for i,v in ipairs({1,2,3,0,4,5,6,0,-1})do assert(old.eq_db[i]==v)end
local c=assert(E.load(defaults,{volume=35,eq_db={6,3.6,-1.4,-1,.5}}))
assert(defaults.volume==25 and c.volume==35)
local args
local audio={effects=function(...)args={...};return true end,volume=function(v)assert(v==35)end}
assert(E.apply(audio,c))
expected={160,125,26,-20,-40,-37,-22,-32,-32,160,true,250,4000,80,200,180,520}
assert(#args==#expected)
for i,v in ipairs(expected)do assert(args[i]==v)end
tuned.volume=35
assert(E.apply(audio,tuned))
assert(args[1]==160 and args[2]==150 and args[3]==0 and args[7]==-25 and args[9]==-8)
assert(args[12]==250 and args[13]==4000)
