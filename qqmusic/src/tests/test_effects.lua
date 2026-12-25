local E=dofile(ROOT..'/package/effects.lua')
local defaults=dofile(ROOT..'/package/settings.lua')
assert(E.validate(defaults,defaults))
assert(E.validate(defaults,{eq_db={8,8,-6,0,0,0,6}}))
assert(not E.validate(defaults,{eq_db={7,8.1,0,0,0,0,0}}))
assert(not E.validate(defaults,{eq_db={0,0,6.1,0,0,0,0}}))
assert(not E.validate(defaults,{eq_db={0,0,0,0,0}}))
assert(not E.validate(defaults,{volume='100'}))
assert(not E.validate(defaults,{vbass_mix=1}))
assert(not E.validate(defaults,{vbass_low_hpf=200,vbass_low_lpf=100}))
local legacy=assert(E.load(defaults,{eq_db={1,2,3,4,5},hpf_hz=99}))
local expected={1,2,0,3,0,4,5}
for i,v in ipairs(expected)do assert(legacy.eq_db[i]==v)end
assert(legacy.hpf_hz==99)
local c=assert(E.load(defaults,{volume=35,eq_db={6,3.6,-1.4,-1,.5}}))
assert(defaults.volume==25 and c.volume==35)
local args
local audio={effects=function(...)args={...};return true end,volume=function(v)assert(v==35)end}
assert(E.apply(audio,c))
expected={70,80,-20,-37,-30,-13,2,180,true,250,3500,50,180,180,600}
assert(#args==#expected)
for i,v in ipairs(expected)do assert(args[i]==v)end
