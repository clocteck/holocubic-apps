local m=dofile('package/motion.lua').new()
m:tilt(179,8)
for i=1,40 do
  m:raw(0,0,4096,0,0,35,60*i,i)
  m:tilt(179.3,8.5)
  m:update(.06,1)
end
assert(m.x==0 and m.y==0 and m.heading==0)
m:tilt(-165,28)
for i=41,50 do m:raw(0,0,4096,0,0,5795,60*i,i);m:update(.06,1) end
for i=1,6 do m:update(.04,1) end
assert(m.x< -1.4 and m.y>.32 and math.abs(m.heading-54)<.01)
m:raw(0,0,4096,0,0,5795,3000,50)
assert(m.samples==50)
m:raw(0,0,4096,0,0,5795,6000,51)
assert(math.abs(m.heading-54)<.01)
m:center()
for i=1,40 do m:update(.04,1) end
assert(math.abs(m.x)+math.abs(m.y)+math.abs(m.spin)<.00001)
print('PASS tilt, yaw, sensor duplicates, stale samples, deadband and centering')
