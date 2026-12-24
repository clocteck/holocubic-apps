-- Holo Typing Cat | 320 x 240, HoloCubic Lua
local root = lv_scr_act()
lv_obj_clean(root)
local floor, sin, min, max = math.floor, math.sin, math.min, math.max
local function px(n) return floor(n+.5) end
local function clamp(n,lo,hi) return max(lo,min(hi,n)) end
local dark, ivory = 0x15151c, 0xfffcef
local showKeys, port = true, 31907
local dir=assert(app.current().entry:match("^(.*/)"))
local imageDir=dir:gsub("^/sd/","S:/")
-- coat, tail, paws, iris, creases, whiskers, optional light rim
local coats={
  {0xf5ad50,0xf5ad50,0xfff8e7,0x96d274,0xb77632,0xe6d4af},
  {0x2b2c36,0x2b2c36,0xfff8e7,0xffd65a,0x686879,0xdadce0,0x9198aa},
  {0xfff8e7,0x43404a,0xfff8e7,0xe5b340,0xc1a783,0x888584},
  {0xf7eacf,0x473d40,0x473d40,0x91d9ff,0xb59d86,0xd4c8bf},
  {0x232430,0x232430,0x232430,0xf9d84e,0x646474,0xdadce0,0x9198aa},
  {0xa0907b,0x887863,0xa0907b,0xadd775,0x605345,0x625b52},
  {0xfffaf4,0xfffaf4,0xfffaf4,0x64d5eb,0xcac3c0,0x948e89},
  {0x8394ae,0x8394ae,0x8394ae,0xffd657,0x536883,0xd7dee3},
  {0x34303a,0x34303a,0x34303a,0xffcd48,0x766563,0xe1ddd6,0x9198aa},
  {0xfff1db,0x846d66,0xfffaf3,0x63c1fa,0xb79d90,0xb8a899},
  {0x657689,0x657689,0x657689,0xffb348,0x414f66,0xdde1eb},
  {0xfffaf0,0x222432,0xfff8e7,0xace588,0xbda793,0xaa9a90},
  {0xe1e4ea,0x969eaf,0xfffafa,0x52d6b5,0x999eab,0x979db2},
  {0xaba8a2,0x514c50,0xf5e9da,0xd2e571,0x625b52,0x716865}
}
local sprites={}
local function sprite(name)
  if not sprites[name] then
    local id=lv_img_load_bmp565(imageDir..name..".bmp")
    assert(id>0,name)
    sprites[name]={handle=id}
  end
  return sprites[name]
end
local keyboard,mouse,gear,look
local body,face,ear,color,skin,background,accent
local defaults={skin=1,fur=-1,eye=-1,eyeR=-1,bg=0,accent=0xa5e834,labels=1,
                name="",hat=0,glasses=0,neck=0,pattern=0,keyboard=0,desk=0,mouse=-1}
local web=dofile(dir.."web.lua")(dir,defaults)
local function word(c)
  return string.pack("<I2",((c>>8)&0xf800)|((c>>5)&0x7e0)|((c>>3)&31))
end
-- Build keyed layers once on appearance changes, never in the frame loop.
local function tinted(name,source,fur,fold)
  local fd=assert(file.open(dir..name..".bmp","r"))
  local h=fd:read(66)
  local w,height=string.unpack("<i4i4",h,19)
  height=-height
  local raw=fd:read(w*height*2)
  fd:close()
  if fur>=0 then
    local replace={}
    local fill=word(word(fur)==word(0) and 0x101018 or fur)
    local cr,cg,cb=source>>16,(source>>8)&255,source&255
    for r=cr-16,cr+16,8 do
      for g=cg-12,cg+12,4 do
        for b=cb-16,cb+16,8 do
          if r<=255 and g<=255 and b<=255 then
            replace[word((r<<16)|(g<<8)|b)]=fill
          end
        end
      end
    end
    raw=raw:gsub("..",replace)
  end
  if fold then
    -- Bend one ear outwards, keeping its fur, markings and the other ear still.
    local rows={}
    for y=0,29 do
      local d=px((30-y)*.42)
      local j=(y-d)*2*w
      local side=y<d and string.rep("\0",w) or raw:sub(j+2*d+1,j+w+2*d)
      rows[y+1]=side..raw:sub(y*w*2+w+1,(y+1)*w*2)
    end
    raw=table.concat(rows)..raw:sub(60*w+1)
  end
  local temp=lv_canvas_create(root,w,height,LV_IMG_CF_TRUE_COLOR_CHROMA_KEYED)
  lv_obj_add_flag(temp,LV_OBJ_FLAG_HIDDEN)
  lv_canvas_frame_begin(temp)
  lv_canvas_blit_rgb565(temp,0,0,w,height,raw,{full=true})
  lv_canvas_frame_end(temp)
  local id=assert(lv_snapshot_take(temp,LV_IMG_CF_TRUE_COLOR_ALPHA))
  lv_obj_del(temp)
  return {handle=id,tint=true}
end
local function releaseTint()
  if body and body.tint then
    lv_snapshot_free(body.handle)
    lv_snapshot_free(face.handle)
  end
  if ear then lv_snapshot_free(ear.handle) end
end
function web.apply(c)
  local n=c.skin
  local base=coats[n]
  local fur=c.fur
  if fur>=0 and word(fur)==word(0) then fur=0x101018 end
  if n~=skin or c.fur~=web.current.fur then
    local b,h
    if fur<0 then
      b,h=sprite("body"..n),sprite("face"..n)
    else
      b,h=tinted("body"..n,base[1],fur),tinted("face"..n,base[1],fur)
    end
    local twitch=tinted("face"..n,base[1],fur,true)
    releaseTint()
    body,face,ear=b,h,twitch
  end
  if not look or c.mouse~=look.mouse then
    if mouse and mouse.tint then lv_snapshot_free(mouse.handle) end
    mouse=c.mouse<0 and sprite("mouse") or tinted("mouse",ivory,c.mouse)
  end
  keyboard=sprite(c.keyboard==0 and "keys" or "keys"..c.keyboard)
  look,gear=c,{}
  for _,key in ipairs({"pattern","glasses","hat","neck","desk"}) do
    if c[key]>0 then gear[key]=sprite(key..c[key]) end
  end
  for key,img in pairs(sprites) do
    if img~=body and img~=face and img~=mouse and img~=keyboard and img~=gear.pattern and
       img~=gear.hat and img~=gear.glasses and img~=gear.neck and img~=gear.desk then
      lv_img_free_handle(img.handle)
      sprites[key]=nil
    end
  end
  color={}
  for i,v in ipairs(base) do color[i]=(fur>=0 and i<=3 and v==base[1]) and fur or v end
  color.right=c.eyeR>=0 and c.eyeR or base[4]
  if c.eye>=0 then color[4]=c.eye end
  skin,showKeys,background,accent=n,c.labels==1,c.bg,c.accent
end
web.apply(web.current)
local function choose(n)
  if n~=skin then web.change({skin=n}) end
end
-- The keyboard art and the paw targets use the same projection.
local art=assert(file.open(dir.."art.bin","r"))
local labels = {[8]="Bk",[9]="Tab",[13]="Ent",[20]="Cap",[27]="Esc",[32]="Sp",
  [37]="<",[38]="Up",[39]=">",[40]="Dn",[91]="Win",[92]="Win",[93]="Menu",
  [160]="Sh",[161]="Sh",[162]="Ctrl",[163]="Ctrl",[164]="Alt",[165]="Alt",
  [186]=";",[187]="=",[188]=",",[189]="-",[190]=".",[191]="/",[192]="~",
  [219]="[",[220]="\\",[221]="]",[222]="'",[46]="Del",[36]="Home",[35]="End",
  [33]="PgU",[34]="PgD",[45]="Ins",[144]="Num",[106]="*",[107]="+",[109]="-",[110]=".",[111]="/"}
local keys = {}
for i=1,art:read(1):byte() do
  local k,x,y,w,row = string.unpack("<I1I2I2I1I1",art:read(7))
  keys[k]={x=x,y=y,w=w,label=labels[k] or string.char(k)}
end
art:close()
local function alias(code,target,label)
  local t=keys[target]
  keys[code]={x=t.x,y=t.y,w=t.w,label=label or labels[code] or t.label}
end
for n=0,9 do alias(96+n,48+n) end
for n=1,12 do alias(111+n,n==1 and 27 or (n==12 and 189 or 48+(n-1)%10),"F"..n) end
for k,v in pairs({[40]=38,[46]=8,[36]=37,[35]=39,[33]=38,[34]=38,[45]=8,[92]=91,[93]=165,
  [163]=162,[192]=27,[144]=20,[106]=56,[107]=187,[109]=189,[110]=190,[111]=191}) do alias(k,v) end
local cv=lv_canvas_create(root,320,240,LV_IMG_CF_TRUE_COLOR)
lv_obj_set_pos(cv,0,0)
local rd={}
local function rect(x,y,w,h,c,r,opacity)
  rd.bg_color,rd.bg_opa,rd.radius=c,opacity or 255,r or 0
  lv_canvas_draw_rect(cv,px(x),px(y),w,h,rd)
end
local function dot(x,y,r,color)
  rect(x-r,y-r,2*r+1,2*r+1,color,r)
end
local function line(x,y,xx,yy,w,c)
  lv_canvas_draw_line(cv,px(x),px(y),px(xx),px(yy),c,255,w)
end
local function draw(img,x,y) lv_canvas_draw_img(cv,px(x),px(y),img) end
local td={align=LV_TEXT_ALIGN_CENTER}
local function text(x,y,w,s,size,color,a)
  td.color,td.font_size,td.opa=color,size,a or 255
  lv_canvas_draw_text(cv,px(x-w/2),px(y),w,s,td)
end
local start=millis()
local last,move,contact=start,-9999,-9999
local cx,cy,button,link=0,0,0,""
local notice=start
local anonLeft=false
local demoIndex=0
local gazeX,gazeY,sway,bob,tailPhase=0,0,0,0,0
local stopped=false
local arms={{x=126,y=135,side=-1,curve={}},{x=190,y=135,side=1,curve={}}}
local bubbles={}
local demo,tempo=nil,0
local privateUntil=0
local beats,level,drive={},0,0
local bounce,bv,nod,nv,rock,rv=0,0,0,0,0,0
local whip,whipAt=nil,0
-- Analytic damped spring. Time is in seconds and impulses are in pixels/s.
local function spring(x,v,t,w,a)
  local e,c,s=math.exp(-a*t),math.cos(w*t),sin(w*t)/w
  return e*(x*c+(v+a*x)*s),e*(v*c-((a*a+w*w)*x+a*v)*s)
end
local function protect(now)
  if privateUntil<=now then
    bubbles,beats={},{}
    arms[1].k,arms[2].k,whip,demo=nil,nil,nil,nil
    button,move,tempo,level,drive=0,-9999,0,0,0
    bounce,bv,nod,nv,rock,rv=0,0,0,0,0,0
  end
  last,privateUntil=now,now+2900
end
local function tap(k,now,mask)
  local target=keys[k]
  if not target or now<privateUntil then return end
  local gap=now-(beats[#beats] or -9999)
  while #beats>0 and (now-beats[1]>1150 or #beats>=12) do table.remove(beats,1) end
  beats[#beats+1]=now
  level=(#beats>=8 and gap<275) and 2 or (#beats>=3 and gap<430) and 1 or 0
  last=now
  local mouseBusy=now-move<450
  local left=mouseBusy or (arms[1].k and now<arms[1].untilMs)
  local right=arms[2].k and now<arms[2].untilMs
  local enter=k==13 and #beats>=3 and gap<450
  if enter or (left and right and (not whip or now-whipAt>220)) then
    whip,whipAt=target,now
    rv=rv+50
  else
    local i=target.x<181 and 1 or 2
    if i==1 and left and (not right or mouseBusy) then i=2
    elseif i==2 and right and not left then i=1 end
    local a=arms[i]
    a.k,a.untilMs=target,now+165-level*12
    a.y=max(98,a.y-10)
    rv=clamp(rv+a.side*(48+level*23),-150,150)
  end
  bv=min(280,bv+154+level*20)
  nv=min(315,nv+128+level*29)
  tempo=1
  if not showKeys then return end
  local bx=target.x
  if #bubbles>0 and now-bubbles[#bubbles].at<180 and math.abs(bx-bubbles[#bubbles].x)<32 then
    bx=bx+(bx>184 and -32 or 32)
  end
  if #bubbles>=5 then table.remove(bubbles,1) end
  bubbles[#bubbles+1]={x=clamp(bx,34,286),y=target.y-45,label=mask and "*" or target.label,at=now}
end
local function moveMouse(x,y,b,now)
  cx,cy,button=(x-128)/128,(y-128)/128,b
  move,last=now,now
end

-- A short independent sequence for testing without a computer.
local notes={83,72,79,76,79,32,67,65,84,32,67,85,66,73,67,13}
local times={0,340,655,920,1140,1320,1460,1570,1670,1760,1840,1920,2000,2080,2160,2260}
local function runDemo()
  if millis()<privateUntil then return end
  demo,demoIndex=millis(),0
end
local function receive(p,mode)
  local now=millis()
  if p=="TC1?" then
    if mode~=link or now-contact>2600 then notice=now end
    contact,link=now,mode
    return true
  end
  if p=="TC1P1" then protect(now); return end
  if p=="TC1P0" then privateUntil,last=0,now;return end
  if now<privateUntil then return end
  if p=="TC1D" then runDemo();return end
  local n=p:match("^TC1C([1-9]%d?)$")
  if n and tonumber(n)>#coats then return end
  if n then choose(tonumber(n)); return end
  local k=p:match("^TC1K(%d%d?%d?)$")
  if k then
    if demo then bubbles={} end
    demo=nil
    tap(tonumber(k),now,false)
  elseif p=="TC1A" then
    demo=nil
    -- Never leave a previous ordinary key on screen after focus becomes private.
    if #bubbles>0 and bubbles[#bubbles].label~="*" then bubbles={} end
    anonLeft=not anonLeft
    tap(anonLeft and 74 or 83,now,true)
  else
    local x,y,b=p:match("^TC1M(%d+),(%d+),([0123])$")
    if x then
      if demo then bubbles={} end
      demo=nil
      moveMouse(min(tonumber(x),255),min(tonumber(y),255),tonumber(b),now)
    end
  end
end

-- All points use screen space. The endpoints follow a moving target while the
-- elbow travels on a quadratic curve between the shoulder and the paw.
local function eye(x,y,side,blink)
  local iris=side<0 and color[4] or color.right
  if blink then
    local c=color[7] and iris or 0x50443a
    line(x-9,y-1,x,y+2,2,c);line(x,y+2,x+9,y-1,2,c)
    return
  end
  local width=px(22-side*gazeX*3+drive)
  local h=px(23-5*min(drive,1)+8*max(0,drive-1))
  rect(x-width*.5,y-h*.5,width,h,iris,11)
  local pupil=px(7+tempo*2+max(0,drive-1)*5)
  x,y=x+gazeX*4-side*1.2,y+gazeY*4
  rect(x-pupil*.5,y-7,pupil,15,dark,6)
  dot(x-2,y-5,1,ivory)
  if drive>1.45 then dot(x+3,y+4,1,ivory) end
end
local tailPoints={}
local function tail(bx,dt,now)
  tailPhase=tailPhase+dt*(.0023+tempo*.002+drive*.002)
  local v=sin(tailPhase)
  local w=sin(tailPhase+.95)
  local reach,lift=0,0
  if whip then
    local age=now-whipAt
    reach=clamp(min((age-25)/93,(360-age)/170),0,1)
    reach=reach*reach*(3-2*reach)
    lift=18*sin(math.pi*min(1,age/85))
    if age>=90 and age<210 then rect(whip.x-floor(whip.w/2),whip.y-4,whip.w,8,accent,2) end
  end
  for i=0,12 do
    local t=i/12
    local x=bx+38+84*t+v*8*t*t
    local y=144+5*sin(t*6)-38*t*t*(3-2*t)+w*17*t*t
    if whip then
      local u=1-t
      local ax=u*u*(bx+38)+2*t*u*(bx+129)+t*t*whip.x
      local ay=u*u*144+2*t*u*177+t*t*whip.y
      x=x+(ax-x)*reach
      y=y+(ay-y)*reach-lift*t*t
    end
    tailPoints[2*i+1]=px(x)
    tailPoints[2*i+2]=px(y)
  end
  if color[7] or skin==3 or skin==4 or whip then
    lv_canvas_draw_line(cv,tailPoints,13,color[7] or 0x807982,255,15)
  end
  lv_canvas_draw_line(cv,tailPoints,13,color[2],255,13)
  if whip and reach>.92 then dot(tailPoints[25],tailPoints[26],7,color[2]) end
end
local function paw(a,sx,sy,tx,ty,f,down)
  a.x=a.x+(tx-a.x)*f
  a.y=a.y+(ty-a.y)*f
  local x,y=a.x,a.y
  local ex=(sx+x)*.5+a.side*(down and 2 or 10)
  local ey=(sy+y)*.5+(down and -6 or 5)
  local points=a.curve
  for i=0,5 do
    local t=i/5
    local u=1-t
    points[2*i+1]=px(u*u*sx+2*t*u*ex+t*t*x)
    points[2*i+2]=px(u*u*sy+2*t*u*ey+t*t*y)
  end
  local lineColor=color[7] or color[5]
  lv_canvas_draw_line(cv,points,6,lineColor,255,19)
  lv_canvas_draw_line(cv,points,6,color[1],255,17)
  dot(x,y,10,lineColor)
  dot(x,y,9,color[3])
  line(sx,sy,points[9],points[10],17,color[1])
  dot(sx,sy,10,color[1])
end
local function badge(t,now)
  local dt=now-t.at
  local w=max(26,12+#t.label*9)
  local alpha=clamp(px((800-dt)*1.2),0,255)
  local x,y=t.x,t.y-dt*.056
  rect(x-w/2,y,w,25,dark,7,alpha)
  rect(x-w/2+2,y+2,w-4,20,ivory,5,alpha)
  text(x,y+3,w,t.label,#t.label>1 and 12 or 16,dark,alpha)
end
local function ease(n)
  n=clamp(n,0,1)
  return n*n*(3-2*n)
end
local function gesture(t,start,duration)
  return ease(min(t-start,start+duration-t)/330)
end
local function drawDesk(mx,my)
  draw(keyboard,65,175)
  if gear.desk then
    draw(gear.desk,3,174)
    if look.desk==1 then
      dot(mx,my,3,accent)
      if button~=0 then rect(button==1 and 12 or 34,206,18,5,accent,2) end
    elseif button~=0 then dot(button==1 and 46 or 18,192,4,accent) end
  else
    draw(mouse,mx-16,my-20+(button~=0 and 2 or 0))
    if button&1~=0 then rect(mx+2,my+1,10,12,0xfab53c,5) end
    if button&2~=0 then rect(mx-11,my+1,10,12,0xfab53c,5) end
  end
end
local lastFrame,frames=-1000,0
local function animate()
  if stopped or app.exiting() then return end
  local now=millis()
  if demo then
    local elapsed=now-demo
    while times[demoIndex+1] and elapsed>=times[demoIndex+1] do
      demoIndex=demoIndex+1
      tap(notes[demoIndex],now,false)
    end
    if elapsed>2770 then demo=nil end
  end
  local covered=now<privateUntil
  local idle=covered and 0 or (now-last)%48000
  local asleep=idle>27000
  if (asleep or covered) and now-lastFrame<70 then return end
  local dt=clamp(now-lastFrame,10,120)
  lastFrame=now
  if whip and now-whipAt>=360 then whip=nil end
  tempo=max(0,tempo-dt/315)
  if not beats[1] or now-beats[#beats]>520 then level=0 end
  drive=drive+(level-drive)*(1-math.exp(-dt/115))
  bounce,bv=spring(bounce,bv,dt*.001,24,10)
  nod,nv=spring(nod,nv,dt*.001,18,8)
  rock,rv=spring(rock,rv,dt*.001,19,9)
  local lick=gesture(idle,4300,2470)
  local wash=gesture(idle,7260,2640)
  local knead=gesture(idle,10900,3670)
  local stretch=gesture(idle,15900,2830)
  local yawn=gesture(idle,20200,2850)
  local flick=idle%9400
  local earUp=flick>2830 and flick<2980 or flick>3070 and flick<3210
  local blink=covered or asleep or wash>.4 or stretch>.5 or yawn>.2 or
      (lick>.2 and sin(idle*.011)>-.5) or (now-start)%4340>4220
  local active=not covered and now-move<1900
  if not active then button=0 end
  local mx,my=39+cx*10,196+cy*9
  if look.desk==1 then mx,my=33+cx*18,193+cy*10 end
  if look.desk==2 then mx,my=button==1 and 46 or 18,192 end
  local aimX,aimY=sin(now*.00125)*.32,.25+sin(now*.0019)*.22
  if active then aimX,aimY=cx,cy end
  local lean=active and -14 or 0
  for _,a in ipairs(arms) do
    if a.k and now<a.untilMs then
      aimX,aimY=(a.k.x-158)/148,.85
      lean=lean+aimX*8
    else a.k=nil end
  end
  if whip then aimX,aimY=(whip.x-158)/148,.92 end
  if covered then aimX,aimY=0,0 end
  local soft=1-math.exp(-dt/86)
  gazeX,gazeY=gazeX+(aimX-gazeX)*soft,gazeY+(aimY-gazeY)*soft
  sway=sway+(lean-sway)*soft
  local breath=sin(now*.0029)
  local bend=lick*(4+sin(idle*.011)*2)+wash*4+knead*3-stretch*7-yawn*4
  bob=bob+((asleep and 9 or covered and 4 or bend+drive*1.5)+breath*1.35-bob)*soft
  local bx=158+sway*.38+rock*.42
  local hx=158+sway+gazeX*6+rock+wash*5-lick*4+knead*sin(idle*.01)*3
  local hy=max(look.hat>0 and 45 or 40,49+bob+gazeY*4+nod)
  local by=59+bob*.26+bounce*.76
  local fx,fy=hx+gazeX*10,hy+7+gazeY*6
  lv_canvas_frame_begin(cv)
  lv_canvas_fill_bg(cv,background,255)
  if not whip then tail(bx,dt,now) end
  draw(body,bx-56,by)
  drawDesk(mx,my)
  draw(earUp and ear or face,hx-54,hy-39)
  for side=-1,1,2 do
    eye(fx+side*18,fy+side*gazeX*2,side,blink)
    for j=0,2 do
      local x=hx+gazeX*9+side*(23+j)
      local y=hy+22+gazeY*4+j*4
      line(x,y,x+side*13,y+2*j-1,1,color[6])
    end
  end
  if yawn>.04 then
    local r=max(1,px(yawn*9))
    dot(hx,hy+29,r,0x582e40)
    if r>4 then rect(hx-r+3,hy+31,2*r-6,px(r*.5),0xff958e,4) end
  elseif lick>.1 then
    rect(hx-8,hy+27,9,px(6+lick*(5+sin(idle*.016)*4)),0xf7838a,4)
  end
  if gear.hat then draw(gear.hat,hx-58,hy-49) end
  if gear.pattern then draw(gear.pattern,hx-26+gazeX*6,hy-(gear.hat and 20 or 23)) end
  if gear.glasses and not covered then draw(gear.glasses,fx-43,fy-15) end
  if gear.neck then draw(gear.neck,bx-36,hy+40) end
  for i,a in ipairs(arms) do
    local side=a.side
    local tx,ty=bx+side*29,131+bob*.42+sin(now*.004+i)*2
    local down=false
    if covered then
      tx,ty=fx+side*17,fy+1
    elseif a.k then
      tx,ty=a.k.x,a.k.y
      rect(tx-floor(a.k.w/2),ty-4,a.k.w,8,accent,2)
      down=true
    elseif i==1 and active then
      tx,ty=mx,my-3+(button~=0 and 5 or 0)
      down=true
    elseif lick>0 and i==1 then
      tx=tx+(hx-10-tx)*lick
      ty=ty+(hy+42+sin(idle*.011)*3-ty)*lick
    elseif wash>0 and i==2 then
      tx=tx+(fx+16+sin(idle*.007)*6-tx)*wash
      ty=ty+(fy+4+sin(idle*.009)*19-ty)*wash
    elseif stretch>0 then
      tx=tx+side*48*stretch
      ty=ty-97*stretch
    elseif knead>0 then
      tx=tx-side*11*knead
      ty=ty+knead*(14+side*12*sin(idle*.011))
    end
    local rate=down and 33-drive*5 or covered and 35 or 55
    paw(a,bx+side*31,by+41,tx,ty,1-math.exp(-dt/rate),down)
    if covered or stretch>.65 then
      dot(a.x,a.y,13,color[7] or color[5])
      dot(a.x,a.y,12,color[3])
      dot(a.x,a.y+3,4,0xf39591)
      for j=-1,1 do dot(a.x+j*5,a.y-5+2*math.abs(j),2,0xf9a5a4) end
    end
    if drive>1.4 and not covered then
      local z=sin(now*.023+i)*4
      line(hx+side*51,hy+z,hx+side*60,hy-9+z,2,0xffc049)
      line(hx+side*54,hy+7+z,hx+side*65,hy+4+z,2,0xffe497)
    end
  end
  if whip then tail(bx,dt,now) end
  if asleep then
    text(220,39+sin(now*.002)*3,18,"z",14,0xadb1c6)
    text(239,22+sin(now*.002)*3,22,"Z",20,0xadb1c6)
  end
  if look.name~="" then
    local _,len=look.name:gsub("[^\128-\191]","")
    local w=len*12+14
    rect(6,38,w,22,0x293245,9)
    text(6+w*.5,41,w,look.name,12,ivory)
  end
  for i=#bubbles,1,-1 do
    if now-bubbles[i].at>=800 then table.remove(bubbles,i) end
  end
  if showKeys then for _,t in ipairs(bubbles) do badge(t,now) end end
  local live=now-contact<2600
  if not covered and (demo or now-notice<2000) then
    dot(16,16,3,live and 0x98e8a8 or 0x889795)
    text(43,10,41,demo and "TEST" or live and link or "IDLE",10,0xadb1c6)
  end
  lv_canvas_frame_end(cv)
  frames=frames+1
end

local sock,usbActive
local usbProbe,usbProbeAt
local received,serialActions,netActions=0,0,0
local function network()
  sock=net.createUDPSocket()
  sock:on("receive",function(s,p,remotePort,ip)
    if stopped or #p>=32 then return end
    if p:sub(1,4)=="TC1U" then
      -- An echoed probe confirms that this USB port belongs to the selected LAN device.
      if usbProbe and p:sub(5)==usbProbe and millis()-usbProbeAt<2300 then
        s:send(remotePort,ip,p)
      end
    elseif p=="TC1I" then
      local renders=lv_lvgl_monitor_get()
      s:send(remotePort,ip,table.concat({"TC1",millis(),frames,renders,skin,received,serialActions,netActions},"/"))
    elseif receive(p,"LAN") then s:send(remotePort,ip,"TC1!")
    else netActions=netActions+1 end
  end)
  sock:listen(port)
end
local function serial()
  uart.setup(0,115200,8,0,1,0)
  uart.on("data","\n",function(line)
    if stopped or #line>=34 then return end
    received=received+1
    line=line:gsub("[\r\n]+$","")
    local probe=line:match("^TC1H(%x+)$")
    if probe and #probe==12 then
      usbProbe,usbProbeAt=probe,millis()
      uart.write(0,"@TC1!"..probe..","..(wifi.sta.getip() or "").."\n")
    elseif not receive(line,"USB") then
      serialActions=serialActions+1
    end
  end)
  usbActive=true
end
local timer=tmr.create()
local function stop()
  if stopped then return end
  stopped=true
  timer:unregister()
  web.close()
  key.off()
  if sock then sock:on("receive",nil); sock:close() end
  if usbActive then uart.on("data") end
  releaseTint()
  if mouse and mouse.tint then lv_snapshot_free(mouse.handle) end
  for _,src in pairs(sprites) do lv_img_free_handle(src.handle) end
end
key.on(key.LEFT,function(e)
  if e==key.SHORT then choose(skin%#coats+1)
  elseif e==key.LONG_START then web.change({labels=showKeys and 0 or 1}); bubbles={} end
end)
key.on(key.RIGHT,function(e) if e==key.SHORT then runDemo() end end)
local function exitCat()
  stop()
  app.exit()
end
key.on(key.HOME,function(e) if e==key.SHORT then exitCat() end end)

-- Use the same SELECT / HOME mapping as the other HID Pad apps. Ignore a
-- button held when the app starts or a controller reconnects.
local padButtons
local function frame()
  if stopped or app.exiting() then return end
  local pad=controller and controller.state and controller.state("ble-main")
  if type(pad)=="table" and pad.connected~=false then
    local buttons=math.floor(tonumber(pad.buttons) or 0)
    local pressed=buttons & ~(padButtons or buttons)
    padButtons=buttons
    if pressed & (4096 | 32768)~=0 then return exitCat() end
  else
    padButtons=nil
  end
  animate()
end
animate()
local lanOk,lanErr=pcall(network)
if not lanOk then print("Typing Cat UDP",lanErr) end
local usbOk,usbErr=pcall(serial)
if not usbOk then print("Typing Cat USB",usbErr) end
timer:alarm(30,tmr.ALARM_AUTO,frame)
web.start(function() return millis()-contact<2600 and link or "IDLE" end,
          runDemo)
