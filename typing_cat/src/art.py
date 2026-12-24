"""Build original 320 x 240 HoloTypingCat vector artwork into a keyed RGB565 sprite bank."""
from pathlib import Path
import struct, math, json, colorsys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

base = Path(__file__).resolve().parents[1]
pack = base/'package'
pack.mkdir(exist_ok=True)
f = (pack/'art.bin').open('wb')
S = 5
parts = {}
ink = '#222432'
dark = '#161823'
lit = '#37384b'
cream = '#fffcef'
amber = '#ffb436'
def start(w,h, color=None):
    global im, d
    im = Image.new('RGBA',(w*S,h*S),color)
    d = ImageDraw.Draw(im)
def box(a): return tuple(round(x*S) for x in a)
def oval(a,c):
    d.ellipse(box(a),fill=c)
def line(points,w,c):
    d.line([box(p) for p in points],fill=c,width=round(w*S),joint='curve')
    for x,y in (points[0],points[-1]):
        oval((x-w/2,y-w/2,x+w/2,y+w/2),c)
def poly(points,c):
    d.polygon([box(p) for p in points], fill=c)
def path(start,*segs):
    pts=[start]
    for seg in segs:
        x,y=pts[-1]
        if len(seg)==2: pts.append(seg);continue
        a,b,c,e,u,v=seg
        for j in range(1,25):
            t=j/24; s=1-t
            pts.append((x*s**3+3*a*s*s*t+3*c*s*t*t+u*t**3,y*s**3+3*b*s*s*t+3*e*s*t*t+v*t**3))
    return pts
def finish(name, rim=None):
    out = im.resize((im.width//S,im.height//S), Image.Resampling.LANCZOS)
    if rim:
        contour=Image.new('RGBA',out.size,rim)
        contour.putalpha(out.getchannel('A').filter(ImageFilter.MaxFilter(3)))
        out=Image.alpha_composite(contour,out)
    parts[name]=out
    col = np.asarray(out,dtype=np.uint16)
    pix = (col[:,:,0]>>3)<<11 | (col[:,:,1]>>2)<<5 | (col[:,:,2]>>3)
    pix[col[:,:,3]<126] = 0
    w,h=out.size
    assert w%2==0
    data=pix.astype('<u2').tobytes()
    header=struct.pack('<2sIHHIIiiHHIIiiIIIII',b'BM',66+len(data),0,0,66,40,w,-h,1,16,3,len(data),0,0,0,0,0xf800,0x7e0,0x1f)
    (pack/(name+'.bmp')).write_bytes(header+data)

# The cat faces the keys. Each key is expressed in units of one regular keycap.
rows=[
    [(27,1)]+[(v,1) for v in [49,50,51,52,53,54,55,56,57,48,189,187]]+[(8,2)],
    [(9,1.5)]+[(ord(c),1) for c in 'QWERTYUIOP']+[(219,1),(221,1),(220,1.5)],
    [(20,1.75)]+[(ord(c),1) for c in 'ASDFGHJKL']+[(186,1),(222,1),(13,2.25)],
    [(160,2.25)]+[(ord(c),1) for c in 'ZXCVBNM']+[(188,1),(190,1),(191,1),(161,2.75)],
    [(162,1.25),(91,1.25),(164,1.25),(32,6.25),(165,1.25),(37,1.25),(38,1.25),(39,1.25)]]
def point(u,v):
    return (5+7*(1-v)+u*(204+14*v),4+v*38+u*1.5)
def keyshape(u,v,w,h,dy,c):
    def mapped(a,b):
        x,y=point(a,b);return x,y+dy
    pts=[]
    for dx,dyc,ang in [(u+w-.007,v+.034,270),(u+w-.007,v+h-.034,0),(u+.007,v+h-.034,90),(u+.007,v+.034,180)]:
        for i in range(7):
            a=math.radians(ang+15*i)
            pts.append(mapped(dx+.007*math.cos(a),dyc+.034*math.sin(a)))
    poly(pts,c)
start(230,52)
for delta,col in [(4,'#4c5062'),(3,dark),(0,'#35343e')]:
    keyshape(-.016,-.047,1.032,1.096,delta,col)
keys=[]
for r,row in enumerate(rows):
    col=0
    for k,width in row:
        u=1-(col+width)/15;v=(4-r)/5
        x,y=point(u+width/30,v+.1)
        keys.append((k,round(x)+65,round(y)+175,round(width*13),r))
        gold=k in (27,13)
        keyshape(u+.0025,v+.012,width/15-.005,.177,1.3,'#c5791a' if gold else '#a6a4a3')
        keyshape(u+.0025,v+.012,width/15-.005,.16,0,amber if gold else cream)
        if k in (70,74):
            line([(x-1.8,y-1),(x+1.8,y-1)],.75,'#aaa59c')
        col+=width
    assert col==15
finish("keys")
for model in range(1,5):
    start(230,52)
    case,deck,edge,top,special = [
        ('#1a1e30','#444965','#191b2a','#838aa5','#ff7952'),
        ('#865134','#ac744c','#936641','#ffebb8','#72afa6'),
        ('#42385f','#262a42','#101523','#30384f','#515370'),
        ('#929db1','#d7ddea','#a6adbf','#fafbff','#c1cadd')
    ][model-1]
    for dy,c in [(4,case),(1,deck)]:keyshape(-.016,-.047,1.032,1.096,dy,c)
    for r,row in enumerate(rows):
        col=0
        for k,width in row:
            u=1-(col+width)/15;v=(4-r)/5
            rgb=tuple(round(v*255) for v in colorsys.hsv_to_rgb((u*.82+r*.045)%1,.76,1))
            keyshape(u+.0025,v+.012,width/15-.005,.177,1.3,rgb if model==3 else edge)
            c=special if k in (27,13,32,8) else top
            if model==1 and r in (0,4) and c==top:c='#5c6486'
            if model==2 and (width>1 and k!=32):c='#d69a69'
            keyshape(u+.0035,v+.011,width/15-.007,.151,0,c)
            x,y=point(u+width/30,v+.1)
            if model in (1,3,4):line([(x-1,y-.6),(x+1,y-.6)],.85,rgb if model==3 else edge)
            col+=width
    finish('keys'+str(model))
start(34,42)
oval((2,4,31,41),'#4c5062');oval((1,1,31,39),ink)
oval((2,2,30,37),'#cdcfc9');oval((2,2,30,34),cream)
line([(3,18),(29,18)],1,'#d5d6ca')
line([(16,20),(16,34)],1,'#c7c7bd')
oval((13,17,19,27),'#dc922e')
oval((14,17,18,24),'#ffbd46')
finish("mouse")
f.write(bytes([len(keys)]))
for row in keys: f.write(struct.pack('<BHHBB',*row))
f.close()


# Short ears, rounded head and long seated body. Body patterns share the
# silhouette mask. Paired light and dark markings stay attached while moving.
white='#fff8e7'; grey='#918c82'; black='#2b2c36'; orange='#f5ad50'
eyes=['#a5d778','#ffd65a','#efc343','#91d9ff','#f9d84e','#badf6e','#64daf0','#ffd657','#ffcd48']
coats=[orange,black,white,'#f7eacf','#232430','#a0907b','#fffaf4','#8394ae','#34303a',
       '#fff1db','#657689','#fffaf0','#e1e4ea','#aba8a2']
feet=[white,white,white,'#473d40',coats[4],coats[5],coats[6],coats[7],coats[8],
      '#fffaf3',coats[10],white,'#fffafa','#f5e9da']
for i,col in enumerate(coats):
    start(112,114)
    for x in (25,87):
        oval((x-11,95,x+11,112),'#97939c' if i==4 else '#776452')
        oval((x-10,96,x+10,111),feet[i])
    poly(path((24,4),(15,21,3,54,4,76),(6,99,26,105,56,105),
        (83,105,105,99,108,77),(109,56,99,23,88,4)),col)
    mask=im.getchannel('A')
    if i==0:
        for j in range(3):
            for side in (0,1):
                x=4 if not side else 108;u=1 if not side else -1
                y=39+j*14
                poly([(x,y),(x+u*17,y+7),(x,y+8)],'#e18c38')
        oval((36,77,76,101),'#ffd28a')
    if i==2:
        oval((-4,25,28,78),orange);oval((81,34,127,77),black)
    if i==5:
        for j in range(3):
            y=42+j*14
            poly([(5,y),(19,y+7),(4,y+8)],'#796754')
            poly([(107,y),(93,y+7),(108,y+8)],'#796754')
    if i==8:
        oval((82,10,118,58),'#d99c54');oval((3,60,23,84),'#ae6842')
    if i==9:
        oval((13,14,99,100),'#fffaf3')
        for x in (5,107):oval((x-11,12,x+11,58),'#b79d90')
    if i==10:
        oval((29,61,83,99),'#8797aa')
    if i==11:
        oval((-15,8,47,74),ink);oval((81,47,131,102),ink)
        oval((38,80,51,93),ink)
    if i in (12,13):
        oval((29,24,83,102),'#fffafa' if i==12 else '#f5e9da')
        for j in range(3):
            for side in (-1,1):
                x=56+side*53;y=42+j*15
                line([(x,y),(x-side*17,y+6)],5,'#afb5c3' if i==12 else '#514c50')
    im.putalpha(mask)
    finish('body'+str(i+1),'#9198aa' if i in [1,4,8] else None)
    start(108,88)
    # Lower corners merge into the shoulder line.
    poly(path((12,36),(12,25,14,4,19,3),(23,1,32,11,39,17),
        (47,15,60,15,69,17),(77,11,84,1,89,3),(94,5,96,25,96,36),
        (108,60,98,85,54,86),(11,86,1,60,12,36)),col)
    mask=im.getchannel('A')
    if i==2:
        oval((1,1,54,64),orange);oval((67,6,109,55),black)
        poly(path((47,15),(49,25,57,46,65,56),(62,17)),white)
    if i==3:
        for x in (21,87): oval((x-17,0,x+17,24),'#52454a')
        oval((13,33,95,86),'#a48a7e');oval((20,38,88,85),'#796054');oval((28,44,80,82),'#594743')
    if i in (0,5):
        stripe='#dc8632' if not i else '#6d5d53'
        for x,dx,h in [(41,3,11),(54,0,16),(67,-3,11)]:
            poly(path((x-3,15),(x-4,23,x+dx-2,15+h,x+dx,15+h),(x+dx+2,14+h,x+4,23,x+3,15)),stripe)
    if i==8:
        poly(path((5,28),(23,12,43,16,49,28),(54,37,57,49,42,58),(33,65,15,60,5,49)),'#d48747')
        poly(path((69,14),(75,19,62,31,80,38),(94,43,105,39,106,24),(87,9)),'#e0a15c')
    if i==9:
        for x in (16,92):oval((x-25,-2,x+25,66),'#846d66')
        poly([(19,70),(54,24),(89,70),(60,91)],'#fffaf3')
    if i==10:
        oval((30,61,78,89),'#8797aa')
    if i==11:
        oval((-2,-7,49,53),ink);oval((68,-8,98,28),ink);oval((69,54,94,75),ink)
    if i in (12,13):
        stripe='#969eaf' if i==12 else '#514c50'
        for x in (18,90):oval((x-17,0,x+17,22),stripe)
        for x in (38,47,61,70):
            poly([(x-5,10),(x+5,10),(x+(54-x)*.25,30+(x in (47,61))*5)],stripe)
        for x,s in [(8,1),(100,-1)]:
            for y in [42,52]:line([(x,y),(x+s*13,y+5)],4,stripe)
    if i not in (0,1,4,5):
        for k in [1,-1]:
            def x(a):return 54+(a-54)*k
            poly(path((x(17),26),(x(17),17,x(18),8,x(20),8),(x(23),8,x(30),16,x(31),19)), '#dc9a8d' if i!=3 else '#392f32')
    im.putalpha(mask)
    if i==0: head=im.copy()
    finish('face'+str(i+1),'#9599a8' if i in (1,4,8) else None)
# Icon
start(120,120,'#000000')
im.alpha_composite(head,box((6,0)))
for x in (40,80):
    oval((x-12,39,x+12,64),eyes[0])
    oval((x-4,44,x+4,62),dark)
d.rounded_rectangle(box((17,87,103,110)),radius=5*S,fill=dark)
for i in range(8):
    for j in range(2):
        x=21+10*i;y=90+9*j
        d.rounded_rectangle(box((x,y,x+8,y+7)),radius=S*1.5,fill=amber if (i,j) in [(0,0),(7,1)] else cream)
im.resize((96,96),Image.Resampling.LANCZOS).save(pack/'main.png')

# Costume layers use the same coordinates in the device renderer and Web preview.
def rounded(coords,radius,c):
    d.rounded_rectangle(box(coords),radius*S,fill=c)

def star(x,y,r,c):
    poly([(x+math.sin(j*math.pi/5)*(r if not j%2 else r*.48),
           y-math.cos(j*math.pi/5)*(r if not j%2 else r*.48)) for j in range(10)],c)

gold='#ffc34b'; light='#ffea91'; coral='#fa6963'; shade='#bc474e'
teal='#47cfbb'; snow='#fffcf5'; blue='#5d65ca'; navy='#292d47'
for j in range(1,5):
    start(116,72)
    if j==1:
        poly([(35,12),(47,21),(58,7),(69,21),(81,12),(76,33),(40,33)],'#b87320')
        poly([(36,11),(47,19),(58,6),(69,19),(80,11),(75,29),(41,29)],gold)
        for x,y in [(36,12),(58,6),(80,12)]:oval((x-3,y-3,x+3,y+3),light)
        rounded((39,26,77,32),2,light)
        poly([(58,16),(62,21),(58,26),(54,21)],coral)
        for x in (46,70):oval((x-1,22,x+1,24),snow)
    elif j==2:
        poly(path((27,28),(50,4,66,0,84,9),(91,12,94,18,96,23),(84,19),(78,14),(87,31)),shade)
        poly(path((27,28),(48,4,63,4,80,9),(77,13,76,21,83,30)),coral)
        line([(28,29),(53,26),(83,29)],10,snow)
        oval((88,16,102,30),snow)
        line([(50,16),(60,11)],2,'#ff9f8e')
    elif j==3:
        rounded((35,7,81,34),11,'#ffc86c')
        rounded((39,10,77,16),3,'#ffe9a2')
        rounded((35,20,81,30),2,coral)
        oval((16,25,100,37),'#bd712c')
        oval((16,24,100,34),'#ffe191')
        for x in (23,32,41,50,59,68,77,86):line([(x,29),(x+3,29)],1.4,'#edb45a')
    else:
        for x in (24,92):
            poly([(x-12,20),(x-8,3),(x+9,12)],navy)
            poly([(x-8,16),(x-6,7),(x+4,12)],teal)
        for w,c in [(9,navy),(5,'#a8a0ff')]:
            line(path((9,52),(5,-7,111,-7,107,52)),w,c)
        for x in (9,107):
            rounded((x-8,38,x+8,69),7,navy)
            rounded((x-6,41,x+6,66),5,blue)
            line([(x-3,46),(x-3,58)],2,teal)
            line([(x+1,47),(x+1,54)],1.4,snow)
    finish('hat'+str(j))

for j in range(1,4):
    start(86,30)
    if j==1:
        line([(3,7),(83,7)],4,ink)
        for x in (25,61):
            rounded((x-16,4,x+16,27),10,ink)
            rounded((x-14,6,x+14,24),8,'#354565')
            line([(x-11,16),(x-4,9)],2,'#adcfef')
            line([(x-6,16),(x-1,11)],1.4,'#93aecf')
    elif j==2:
        for w,c in [(4,ink),(1.2,'#dbaa55')]:
            for a,b in [(1,10),(39,47),(76,85)]:line([(a,13),(b,13)],w,c)
            for x in (25,61):
                d.ellipse(box((x-15,0,x+15,29)),outline=c,width=round(w*S))
    else:
        for x in (6,46):
            poly([(x,6),(x+34,6),(x+34,18),(x+29,18),(x+29,23),(x+6,23),(x+6,18),(x,18)],'#10101c')
            for u,v in [(6,9),(10,13),(14,17),(15,9),(19,13)]:
                d.rectangle(box((x+u,v,x+u+4,v+4)),fill=snow)
        line([(1,7),(85,7)],4,'#10101c')
    finish('glasses'+str(j))

for j in range(1,5):
    start(72,36)
    line([(6,6),(23,11),(49,11),(66,6)],8,[coral,shade,'#167a80','#277fa3'][j-1])
    if j==1:
        oval((26,11,46,31),'#bb7121');oval((26,10,46,29),gold)
        line([(29,18),(43,18)],1.4,'#915421')
        oval((33,21,39,26),'#70392b');line([(36,25),(36,29)],1.6,'#70392b')
        oval((30,13,33,16),light)
    if j==2:
        for s in (-1,1):
            poly([(36,13),(36+19*s,3),(36+23*s,7),(36+22*s,23),(36+17*s,25),(36,17)],coral)
            line([(36+5*s,14),(36+16*s,14)],2.6,shade)
        rounded((30,9,42,21),4,'#ffad73')
    if j==3:
        line([(53,9),(62,29)],11,'#28a89f')
        line([(8,9),(24,13),(49,13),(64,8)],11,teal)
        for x in (20,32,44,56):line([(x,9),(x-2,16)],2,'#a0f3d4')
        line([(55,29),(65,24)],3,'#a0f3d4')
    if j==4:
        line([(36,11),(36,18)],3,light)
        poly([(26,20),(14,14),(16,28)],gold)
        oval((22,14,50,29),gold);oval((41,18,44,21),navy)
        line([(31,19),(36,22),(31,24)],2,'#d98228')
    finish('neck'+str(j))

for j in range(1,5):
    start(52,18)
    if j==1:
        for x in [13,26,39]:poly([(x-4,1),(x+4,1),(x+(26-x)*.28,16 if x==26 else 12)],'#654743')
    if j==2:
        for x,y,r in [(10,8,7),(19,10,5),(37,6,4),(44,10,3)]:oval((x-r,y-r,x+r,y+r), '#734d3d')
    if j==3:
        oval((16,1,26,10),coral);oval((25,1,35,10),coral)
        poly([(17,9),(34,9),(26,17)],coral)
    if j==4:
        star(25,9,9,'#f7982d');star(25,9,6,light)
    finish('pattern'+str(j))

start(60,46)
rounded((4,3,56,44),7,'#84899b');rounded((4,2,56,41),7,'#e8e9f0')
rounded((7,5,53,38),4,'#d1d5df')
line([(13,31),(47,31)],1,'#a2a8b8');line([(30,32),(30,38)],1,'#a2a8b8')
finish('desk1')
start(60,46)
for off,col in [(3,'#777d91'),(0,'#e9eaf8')]:
    poly([(x,y+off) for x,y in path((2,34),(3,8,10,1,20,6),(40,6),(50,1,57,8,58,34),
         (58,43,49,42,39,29),(21,29),(11,42,2,43,2,34))],col)
rounded((8,15,23,20),1,navy);rounded((13,10,18,25),1,navy)
for x,y,c in [(43,12,coral),(49,18,gold),(37,18,blue),(43,24,teal)]:oval((x-2.6,y-2.6,x+2.6,y+2.6),c)
for x in (26,34):line([(x-1,12),(x+1,12)],1.5,navy)
finish('desk2')

# One small PNG for the live preview. The firmware only loads selected BMPs.
atlas=Image.new('RGBA',(800,1200))
manifest={}
x=y=h=0
for name,part in parts.items():
    w,ph=part.size
    if x+w>atlas.width:x=0;y+=h+2;h=0
    atlas.alpha_composite(part,(x,y))
    manifest[name]=[x,y,w,ph]
    x+=w+2;h=max(h,ph)
assert y+h<=atlas.height
atlas.crop((0,0,atlas.width,y+h)).quantize(colors=256,method=Image.Quantize.FASTOCTREE).save(pack/'wardrobe.png',optimize=True)
(pack/'wardrobe.json').write_text(json.dumps(manifest,separators=(',',':')),encoding='ascii')
