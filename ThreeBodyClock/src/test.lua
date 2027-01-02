local orbit=dofile('package/orbit.lua')
file={getcontents=function(f) local fd=assert(io.open(f,'rb'));local s=fd:read('*a');fd:close();return s end}
for _,key in ipairs({'space11','space34','space43','eight','lagrange','euler','butterfly','yin'}) do
  local s=orbit.new('package',key)
  local low,high,bound,err=math.huge,-math.huge,0,0
  for j=0,191,4 do
    local a={string.unpack('<ffffffffffffffffff',s.data,9+72*j)}
    for k=1,4 do
      orbit.integrate(a,s.period/192)
      local ref=s.history[(j+k)%192]
      for i=1,9 do err=math.max(err,120*math.abs(a[i]-ref[i])/s.radius) end
    end
  end
  for frame=1,1200 do
    local q=frame*.02
    local p=orbit.update(s,.05,18,{x=1.1*math.sin(q),y=.6*math.sin(q*2),spin=.16*math.cos(q*.7)})
    for _,a in ipairs(p) do
      low=math.min(low,a[2]);high=math.max(high,a[2]);bound=math.max(bound,math.abs(a[1]-160))
      local radius=6.4*a.mag*a.mag
      assert(a[1]>=radius and a[1]<=320-radius and a[2]>=radius and a[2]<=240-radius,key)
      assert(a.mag>.72 and a.mag<1.5)
    end
  end
  print(key,string.format('max checkpoint %.5f px, y %.1f..%.1f |x| %.1f',err,low,high,bound))
  assert(err<.3 and low>2 and high<238 and bound<158)
end
