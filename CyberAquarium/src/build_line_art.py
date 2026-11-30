"""Build jellyfish swim frames and web previews. Requires Pillow and lupa (Lua 5.3)."""
import math
from pathlib import Path

from PIL import Image, ImageDraw
from lupa.lua53 import LuaRuntime

from build_espresso import bmp565


ROOT = Path(__file__).resolve().parents[1] / "package"
SCALE = 6
COLORS = [(0, (255, 160, 66)), (10, (255, 196, 101)), (16, (255, 216, 150)),
          (21, (201, 185, 224)), (28, (138, 188, 249)), (40, (221, 250, 255))]


def gradient(y):
    for (lo, a), (hi, b) in zip(COLORS, COLORS[1:]):
        if y <= hi:
            return tuple(round(x + (z-x)*(y-lo)/(hi-lo)) for x, z in zip(a, b))
    return COLORS[-1][1]


def jellyfish(phase):
    # A domed bell, scalloped edge and trailing arms follow the upstream
    # ASCII-Aquarium silhouette. Contraction narrows the bell and lifts the rim.
    w, h = 36, 42
    mask = Image.new("L", (w*SCALE, h*SCALE))
    pen = ImageDraw.Draw(mask)
    def stroke(points, width=1, opacity=255):
        pen.line([(round((18+x)*SCALE),round(y*SCALE)) for x,y in points],
                 fill=opacity, width=round(width*SCALE), joint="curve")

    beat=(1-math.cos(phase))/2
    radius=15-3*beat
    rim=14.5-1.3*beat
    crown=2.5+beat
    for origin, length, swing, offset in [(-.82,19,3.4,.4),(.82,21,3.2,2),(-.25,23,2.5,1.4),(.24,25,2.8,3.8)]:
        points=[]
        ribbon=[]
        for j in range(37):
            t=j/36
            x=radius*origin*(1-.18*t)+swing*math.sin(math.pi*t/2)*math.sin(8*t-phase+offset)+2.2*t*math.sin(phase-t*2)
            y=rim+length*t+1.2*t*math.cos(phase+offset)
            points.append((x,y))
            ribbon.append((x+(1-t)*3.3*math.sin(13*t+offset),y))
        stroke(points,1 if abs(origin)>.5 else 1.2)
        if abs(origin)<.5: stroke(ribbon,.8,205)

    for offset in (-.48,.48):
        points=[]
        for i in range(19):
            t=i/18
            points.append((offset*radius*math.sin(t*math.pi/2),crown+1+(rim-crown-2)*t**1.45))
        stroke(points,.75,145)
    stroke([(radius*math.cos(i*math.pi/48),rim-(rim-crown)*math.sin(i*math.pi/48)**.82) for i in range(49)],1.23)
    stroke([(-radius+2*radius*i/60,rim+1.65*abs(math.sin(i*math.pi/15))) for i in range(61)],1.0)
    stroke([(-radius*.68+i*radius*.03,rim-2.1-.7*math.sin(i*math.pi/26)) for i in range(27)],.62,168)
    alpha=mask.resize((w,h),Image.Resampling.LANCZOS)
    image=Image.new("RGBA",(w,h))
    for y in range(h):
        color=gradient(y)
        for x in range(w):image.putpixel((x,y),(*color,alpha.getpixel((x,y))))
    return image


def plant_preview(kind):
    im=Image.new("RGBA",(64*SCALE,48*SCALE))
    pen=ImageDraw.Draw(im)
    def polyline(canvas, coords, count, style):
        points=[(coords[i]*SCALE,coords[i+1]*SCALE) for i in range(1,count*2,2)]
        c=style["color"]
        pen.line(points,fill=(c>>16,(c>>8)&255,c&255,255),width=SCALE,joint="curve")
    lua=LuaRuntime()
    lua.globals().lv_canvas_draw_line=polyline
    draw=lua.execute((ROOT/"plants.lua").read_text(encoding="utf8"))
    height={"pennywort":23,"kelp":31,"feather":42}[kind]
    draw(0,kind,32,45,height,1.5)
    return im.resize((64,48),Image.Resampling.LANCZOS)


if __name__=="__main__":
    dest=ROOT/"line"
    dest.mkdir(exist_ok=True)
    sheet=Image.new("RGBA",(64*4,48))
    for frame in range(16):
        im=jellyfish(2*math.pi*frame/16)
        bmp565(dest/f"j{frame}.bmp",im)
        if frame==0:sheet.paste(im,(14,3))
    for i,kind in enumerate(("kelp","pennywort","feather"),1):
        sheet.paste(plant_preview(kind),(64*i,0))
    sheet.save(dest/"choices.png",optimize=True)
