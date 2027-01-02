-- Equal masses, G=m=1. World coordinates are nine positions and nine velocities.
local M={}
local sqrt,cos,sin=math.sqrt,math.cos,math.sin
local c=1/(2-2^(1/3))
local count=192
-- Inclination, azimuth, roll, launch phase, trail sampling interval
local modes={
  space11={.84,.26,-.12,24,1},space34={1.08,.17,.02,12,.56},
  space43={1.10,-.14,.05,8,.55},eight={.5,.22,-.13,76,1},
  lagrange={1.03,.16,-.09,20,1.22},euler={1,.1,-.16,12,1.4},
  butterfly={.32,.18,-.21,12,1.35},yin={.86,-.26,.06,56,.9}
}
function M.valid(key) return modes[key]~=nil end

local function force(x,y,z)
  local d=x*x+y*y+z*z
  local k=1/(d*sqrt(d))
  return x*k,y*k,z*k
end

local function verlet(s,h)
  local half=h*.5
  for i=1,9 do s[i]=s[i]+half*s[i+9] end
  local ax,ay,az=force(s[4]-s[1],s[5]-s[2],s[6]-s[3])
  local bx,by,bz=force(s[7]-s[1],s[8]-s[2],s[9]-s[3])
  local cx,cy,cz=force(s[7]-s[4],s[8]-s[5],s[9]-s[6])
  s[10],s[11],s[12]=s[10]+h*(ax+bx),s[11]+h*(ay+by),s[12]+h*(az+bz)
  s[13],s[14],s[15]=s[13]+h*(cx-ax),s[14]+h*(cy-ay),s[15]+h*(cz-az)
  s[16],s[17],s[18]=s[16]-h*(bx+cx),s[17]-h*(by+cy),s[18]-h*(bz+cz)
  for i=1,9 do s[i]=s[i]+half*s[i+9] end
end

local function d2(s,i,j)
  local x,y,z=s[i]-s[j],s[i+1]-s[j+1],s[i+2]-s[j+2]
  return x*x+y*y+z*z
end
-- Shorten the fourth-order steps near flybys; do not soften the force.
function M.integrate(s,dt)
  while dt>1e-9 do
    local d=math.min(d2(s,1,4),d2(s,4,7),d2(s,7,1))
    local h=math.min(dt,.018,.032*sqrt(d*sqrt(d)))
    verlet(s,c*h);verlet(s,(1-2*c)*h);verlet(s,c*h)
    dt=dt-h
  end
end

local function anchor(s,n)
  s[1],s[2],s[3],s[4],s[5],s[6],s[7],s[8],s[9],
  s[10],s[11],s[12],s[13],s[14],s[15],s[16],s[17],s[18]=
    string.unpack('<ffffffffffffffffff',s.data,9+n*72)
end

function M.new(dir,key)
  local m=assert(modes[key])
  local raw=assert(file.getcontents(dir..'/'..key..'.orb'))
  assert(#raw==8+72*count)
  local period,radius=string.unpack('<ff',raw)
  local s={data=raw,m=m,period=period,radius=radius,phase=m[4],fraction=0,angle=0,
    history={},points={{},{},{}},pose={}}
  for n=0,count-1 do
    local a,b,c1,d,e,f,g,h,i=string.unpack('<fffffffff',raw,9+n*72)
    s.history[n]={a,b,c1,d,e,f,g,h,i}
  end
  anchor(s,s.phase)
  return s
end

local function advance(s,shift)
  while shift>1e-8 do
    local dx=math.min(1-s.fraction,shift)
    M.integrate(s,dx*s.period/count)
    s.fraction=s.fraction+dx
    shift=shift-dx
    if s.fraction>=.9999999 then
      s.fraction=0
      s.phase=(s.phase+1)%count
      -- Correct accumulated single-precision drift at a sparse set of states.
      if s.phase%4==0 then anchor(s,s.phase) end
      local a=s.history[s.phase]
      for i=1,9 do a[i]=s[i] end
    end
  end
end

-- Compose a perspective camera. Only the observer moves with the IMU.
local function camera(s,motion)
  local m=s.m
  local pitch=m[1]+.135*sin(s.angle)+motion.y
  local yaw=m[2]+.22*sin(s.angle)+motion.x
  local roll=m[3]+.05*sin(s.angle)+motion.spin
  local a,b=cos(yaw),sin(yaw)
  local d,e=cos(pitch),sin(pitch)
  local f,g=cos(roll),sin(roll)
  local r=s.pose
  -- Ry then Rx then Rz
  r[1],r[2],r[3]=f*a-g*e*b,-g*d,f*b+g*e*a
  r[4],r[5],r[6]=g*a+f*e*b,f*d,g*b-f*e*a
  r[7],r[8],r[9]=-d*b,e,d*a
  local far=3.2*s.radius
  r.far=far
  -- Use the whole orbit to frame the view, never just the current stars.
  -- Off-axis offset relative to the clock plane. Nearby points shift
  -- farther than background points, without changing the integration.
  r.px,r.py=23*sin(motion.x),-19*motion.y
  local scale=186/s.radius
  for j=0,count-1,2 do
    local a1=s.history[j]
    for k=1,7,3 do
      local x,y,z=a1[k],a1[k+1],a1[k+2]
      local depth=1-(r[7]*x+r[8]*y+r[9]*z)/far
      local u=math.abs(r[1]*x+r[2]*y+r[3]*z)
      local v=math.abs(r[4]*x+r[5]*y+r[6]*z)
      local margin=4*depth+7.5/depth
      local shift=math.abs(1-depth)
      local w=160*depth-margin-shift*math.abs(r.px)
      local h=120*depth-margin-shift*math.abs(r.py)
      if u*scale>w then scale=w/u end
      if v*scale>h then scale=h/v end
    end
  end
  r.scale=scale
end

local still={x=0,y=0,spin=0}
function M.update(s,seconds,cycle,motion)
  s.angle=(s.angle+seconds*.057)%(2*math.pi)
  advance(s,seconds*count/cycle)
  camera(s,motion or still)
  local r=s.pose
  for j=0,64 do
    local t=s.fraction-j*s.m[5]
    local index=math.floor(t)
    local prev=s.history[(s.phase+index)%count]
    local nextp=index>=0 and s or s.history[(s.phase+index+1)%count]
    local f=t-index
    if index==0 then f=j==0 and 1 or f/math.max(s.fraction,1e-8) end
    for k=1,3 do
      local i=k*3-2
      local x=prev[i]+(nextp[i]-prev[i])*f
      local y=prev[i+1]+(nextp[i+1]-prev[i+1])*f
      local z=prev[i+2]+(nextp[i+2]-prev[i+2])*f
      local mag=1/(1-(x*r[7]+y*r[8]+z*r[9])/r.far)
      local pts=s.points[k]
      pts[2*j+1]=160+(mag-1)*r.px+mag*r.scale*(r[1]*x+r[2]*y+r[3]*z)
      pts[2*j+2]=120+(mag-1)*r.py+mag*r.scale*(r[4]*x+r[5]*y+r[6]*z)
      if j==0 then pts.mag=mag end
      if j%8==0 then pts[-j//8]=mag end
    end
  end
  return s.points
end
return M
