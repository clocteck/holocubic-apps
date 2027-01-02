"""Procedural radiance maps, star field and original clock glyphs (no font files)."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
from math import pi
out=Path(__file__).resolve().parents[1]/'package'
rng=np.random.default_rng(9102)
def rgb(a):
    return np.clip(np.rint(a),0,255).astype('uint8')
def encode(a):
    r,g,b=rgb(a).astype('uint16').transpose(2,0,1)
    return (((r>>3)<<11)|((g>>2)<<5)|(b>>3)).astype('<u2').tobytes()
def sky():
    h,w=232,310
    y,x=np.mgrid[:h,:w]
    d=np.exp(-((y-174+.39*x-8*np.sin(x/42))/34)**2)
    f=np.zeros((h,w))
    for n in [3,7,16,30,60,123]:
        z=Image.fromarray(rng.normal(0,1,(n,n*2)).astype('float32'))
        f+=np.array(z.resize((w,h),Image.Resampling.BICUBIC))*(3/n)**.45
    v=d*(.4+np.abs(f+.2)**1.3)
    cloud=v[:,:,None]*np.array([2.4,4.6,6.8])
    field=cloud+np.array([1.,3.,7.])+rng.normal(0,1.55,(h,w,1))
    for i in range(600):
        a,b=rng.integers([0,0],[w,h])
        if i>168 and d[b,a]<.48:continue
        c=rng.uniform(25,110) if i<100 else rng.uniform(10,48)
        field[b,a]+=np.array([.78,.91,1])*c
        if i<9:
            field+=np.exp(-((x-a)**2+(y-b)**2)/3)[:,:,None]*[24,31,40]
    # A dark, feathered horizon on all sides of the movable sky.
    edge=np.minimum(np.minimum(x,w-1-x),np.minimum(y,h-1-y))
    field*=.57*np.clip(edge/16,0,1)[:,:,None]
    return encode(field)
def sun(col,radius):
    y,x=np.mgrid[-48:49,-48:49].astype(float)
    r=np.sqrt(x*x+y*y)
    a=np.arctan2(y,x)
    z=np.maximum(0,r-radius*.75)
    volume=1+.056*np.sin(14*a+r*.07)+.046*np.sin(31*a-r*.08)+.025*np.sin(62*a)
    irradiance=(.55*np.exp(-z/3)+.39*np.exp(-z/11)+.12*np.exp(-z/23))*volume
    irradiance+=.48*np.exp(-abs(y)*1.3-abs(x)/19)+.13*np.exp(-abs(x)*1.4-abs(y)/12)
    radiance=irradiance[:,:,None]*col
    mu=np.sqrt(np.clip(1-(r/radius)**2,0,1))
    disk=np.clip(radius+.5-r,0,1)[:,:,None]
    plasma=.80+mu*.26+rng.normal(0,.018,r.shape)
    core=plasma[:,:,None]*(np.array(col)*.30+np.array([209,211,210]))
    # Give each photosphere a small rim on its own texture; the distant
    # flare never needs to grow to the same extent as this surface.
    rim=np.exp(-np.maximum(0,r-radius)*.92)[:,:,None]
    surface=core*disk+np.array(col)*rim*(1-disk)*.74
    surface*=np.clip((14-r)/3,0,1)[:,:,None]
    radiance*=np.clip((48-r)/13,0,1)[:,:,None]
    return encode(radiance),encode(surface[34:63,34:63])
# The time uses a 28 x 50 drafting grid, straight stems and circular shoulders.
def digit(c,w,h,thick,color):
    k=8
    im=Image.new('L',(w*k,h*k))
    d=ImageDraw.Draw(im)
    def arc(x,y,r,a,b):
        return [(x+np.cos(t)*r,y+np.sin(t)*r) for t in np.linspace(a*pi/180,b*pi/180,46)]
    def draw(points):
        pts=[((x+3)*w*k/34,(y+3)*h*k/56) for x,y in points]
        d.line(pts,fill=255,width=round(k*thick),joint='curve')
    def bowl(y,r):
        return arc(14,y,r,0,360)
    if c=='0': draw(arc(14,14,14,180,360)+arc(14,36,14,0,180)+[(0,14)])
    if c=='1': draw([(4,11),(17,0),(17,50)])
    if c=='2': draw(arc(14,14,14,184,403)+[(0,50),(28,50)])
    if c=='3': draw([(1,0),(27,0),(11,22)]+arc(14,36,14,-90,158))
    if c=='4': draw([(19,0),(0,34),(29,34)]);draw([(22,16),(22,50)])
    if c=='5': draw([(27,0),(4,0),(2,24)]+arc(14,36,14,-129,158))
    if c=='6': draw([(21,0)]+arc(14,36,14,211,571))
    if c=='7': draw([(0,0),(28,0),(7,50)])
    if c=='8': draw(bowl(11,11));draw(bowl(36,14))
    if c=='9': draw([(7,50)]+arc(14,14,14,31,391))
    if c=='-': draw([(1,25),(27,25)])
    if c==':':
        for q in (16,34):
            x,y=w*k/2,(q+3)*h*k/56
            r=1.6*k
            d.ellipse((x-r,y-r,x+r,y+r),fill=255)
    if c=='.':d.ellipse((2*k,5*k,4*k,7*k),fill=255)
    if c in 'APM':
        if c=='A': draw([(0,50),(14,0),(28,50)]);draw([(6,32),(22,32)])
        if c=='M': draw([(0,50),(0,0),(14,27),(28,0),(28,50)])
        if c=='P': draw([(0,50),(0,0)]+arc(14,13,13,-90,90)+[(0,26)])
    # True black is the LVGL transparency key. An almost-black rim
    # around illuminated strokes preserves contrast during a transit.
    from PIL import ImageFilter
    mask=im.resize((w,h),Image.Resampling.LANCZOS)
    edge=np.asarray(mask.filter(ImageFilter.MaxFilter(3)))>95
    val=np.asarray(mask)
    ink=np.where(val[:,:,None]>14,val[:,:,None]/255*color,0)
    ink[edge & (val<=14)]=[1,5,10]
    return encode(ink)
if __name__=='__main__':
    (out/'sky.bin').write_bytes(sky())
    for i,(color,r) in enumerate([([255,148,60],6.4),([85,180,255],5.9),([239,201,165],5.6)]):
        halo,core=sun(color,r)
        (out/f'sun{i+1}.bin').write_bytes(halo)
        (out/f'core{i+1}.bin').write_bytes(core)
    (out/'time.bin').write_bytes(b''.join(digit(c,34,56,2.15,[218,238,248]) for c in '0123456789-:'))
    (out/'date.bin').write_bytes(b''.join(digit(c,8,12,1.12,[136,177,200]) for c in '0123456789-.APM'))
