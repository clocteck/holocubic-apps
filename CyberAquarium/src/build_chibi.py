"""Bake selected chibi art and species-specific animation into keyed RGB565 frames."""
from pathlib import Path
import math
from PIL import Image, ImageFilter, ImageOps
from build_espresso import bmp565

ROOT = Path(__file__).resolve().parent
ART = ROOT / "chibi-art"
DEST = ROOT.parent / "package" / "chibi"
FISH = [
    ("clown", 36, 28), ("ranchu", 40, 32), ("flying", 43, 31), ("moon", 34, 32),
    ("whale", 63, 37), ("koi", 54, 34), ("manta", 61, 40), ("sail", 64, 34),
]
SWIM = 13
sin, cos = math.sin, math.cos


def split_sheet(path):
    sheet = Image.open(path).convert("RGBA")
    w, h = sheet.size
    tiles = []
    for col in range(4):
        poses = []
        for row in range(3):
            cell = sheet.crop((round(w*col/4), round(h*row/3), round(w*(col+1)/4), round(h*(row+1)/3)))
            alpha = cell.getchannel("A")
            # Remove isolated generation speckles before taking the optical bounds.
            mask = alpha.point(lambda a: 255 if a > 145 else 0).filter(ImageFilter.MedianFilter(5))
            poses.append(cell.crop(mask.getbbox()))
        tiles.append(poses)
    return tiles


def ramp(value, start, end):
    k = max(0, min(1, (value-start)/(end-start)))
    return k*k*(3-2*k)


def fold_wing(distance, span, reach, phase, lag, closure, sweep):
    """Sample the open fin as its projected span shortens around the hinge."""
    tip = min(1, abs(distance)/span)
    beat = (1-cos(phase-lag*tip))/2
    fold = reach*beat
    return sweep*tip*fold, distance*(1/(1-closure*fold)-1)


def motion(name, u, v, t, height):
    """Inverse local motion in native pixels; u points towards the nose, v down."""
    tail = max(0, 1-u)**1.8
    stroke = sin(t-1.7*u)
    if name == "clown":
        return 1.65*tail*(1-cos(t)), 2.6*tail*stroke + .55*sin(t+.7)*(u-.55)
    if name == "ranchu":
        return 2.1*tail*(1-cos(t)), 3.0*tail*stroke + 1.0*(u-.3)*sin(t+.6)
    if name == "flying":
        # Upper and lower pectorals fold towards opposite sides of the body.
        upper = v-(.62-.23*u)
        lower = v-(.81-.27*u)
        dx = dy = 0
        if upper < 0:
            reach = ramp(u,.06,.17)*(1-ramp(u,.69,.80))
            dx,dy = fold_wing(upper*height,.51*height,reach,t,.32,.68,2.8)
        elif lower > 0:
            reach = ramp(u,.32,.47)*(1-ramp(u,.69,.81))
            dx,dy = fold_wing(lower*height,.33*height,reach,t-.32,.35,.66,2.1)
        return dx, dy+1.6*tail*stroke
    if name == "moon":
        bell = min(1, max(0, (.82-v)*2))
        skirt = max(0, v-.48)
        return 3.9*(u-.5)*bell*sin(t) + 2.5*skirt*sin(t-3*v), (v-.42)*3.7*sin(t-.5) + .6*cos(t)
    if name == "whale":
        return 2.8*tail*(1-cos(t)), 3.9*tail*sin(t-2.1*u) + .7*(u-.7)*sin(t)
    if name == "koi":
        return 2.4*tail*(1-cos(t)), 4.8*(1-u)**1.35*sin(t-3*u)
    if name == "manta":
        # The ray's back wing is visible beyond the face. Keep the eyes and
        # cephalic fins fixed between the two independently bending wings.
        near = u < .64
        reach = 1-ramp(u,.36,.53) if near else ramp(u,.76,.86)
        hinge = .70-.17*u if near else .55
        distance = min(0,v-hinge)*height
        dx,dy = fold_wing(distance,hinge*height,reach,t if near else t-.42,
                          .94,.71 if near else .65,-3.4 if near else 2.0)
        return dx, dy+1.8*tail*sin(t-2*u)
    # Bill and eye stay steady while the sail ripples and the fork pumps.
    sail = max(0, .5-v)*max(0, 1-abs(u-.45)*2.6)
    return 1.9*tail*(1-cos(t)), 3.5*tail*stroke + 2.5*sail*sin(t-3*u)


def swim_pose(base, name, t, box):
    # Pillow MESH takes source quadrilaterals for each destination rectangle.
    w, h = base.size
    x0, y0, sw, sh = box
    def sample(x,y):
        u, v = max(0,min(1,(x-x0)/sw)), max(0,min(1,(y-y0)/sh))
        dx, dy = motion(name,u,v,t,sh/3)
        return x+dx*3, y+dy*3
    mesh = []
    for y in range(0,h,9):
        for x in range(0,w,9):
            r,b=min(w,x+9),min(h,y+9)
            corners=[sample(x,y),sample(x,b),sample(r,b),sample(r,y)]
            mesh.append(((x,y,r,b),sum(corners,())))
    return base.transform((w,h),Image.Transform.MESH,mesh,Image.Resampling.BILINEAR)


def render_species(index, poses):
    name,w,h=FISH[index]
    base=Image.new("RGBA",(w*3,h*3))
    side=ImageOps.contain(poses[0],((w-6)*3,(h-6)*3),Image.Resampling.LANCZOS)
    sw,sh=side.size
    x,y=(w*3-sw)//2,(h*3-sh)//2
    base.paste(side,(x,y))
    frames=[swim_pose(base,name,i*math.tau/SWIM,(x,y,sw,sh)) for i in range(SWIM)]
    # Three headings per side. The near-front uses a biased front silhouette
    # with the near cheek leading; the center crossing shows the true face.
    flat=sw/3
    quarter_w, front_w = {
        "moon":(.96,.96), "manta":(.92,.83), "whale":(.82,.61), "sail":(.80,.48),
        "ranchu":(.83,.65), "koi":(.81,.56), "flying":(.82,.82), "clown":(.82,.62)
    }[name]
    for key,width,shift in [(1,quarter_w,.0),(2,front_w*1.08,.10),(2,front_w,0)]:
        art=poses[key].resize((round(flat*width*3),sh),Image.Resampling.LANCZOS)
        tile=Image.new("RGBA",base.size)
        center=tile.width//2
        if shift:
            # Swing the muzzle toward the new bearing while the tail is
            # still visible on the far side. A jelly instead banks its bell.
            if name == "moon":
                art=art.rotate(-8,Image.Resampling.BICUBIC,expand=True)
            else:
                profile=poses[1].resize((round(sw*.75),sh),Image.Resampling.LANCZOS)
                tail=profile.crop((0,0,round(profile.width*.39),sh))
                tile.paste(tail,(center-round(art.width*.5+tail.width*.22),(tile.height-sh)//2))
            art=art.transform(art.size,Image.Transform.AFFINE,(1,shift*1.7,-shift*art.height*.85,0,1,0),Image.Resampling.BICUBIC)
            center+=round(flat*.10*3)
        tile.alpha_composite(art,(center-art.width//2,(tile.height-art.height)//2))
        frames.append(tile)
    # The art direction comes from the master. Sample directly to the final
    # swim box; the device draws these frames at 1:1.
    reduced=[f.resize((w,h),Image.Resampling.LANCZOS) for f in frames]
    # Lock the palette across the entire animation to avoid shimmering colors.
    samples=[p[:3] for f in reduced for p in f.getdata() if p[3]>=150]
    strip=Image.new("RGB",(len(samples),1));strip.putdata(samples)
    colors=strip.quantize(colors=28,method=Image.Quantize.MEDIANCUT)
    palette=Image.new("P",(1,1)); entries=colors.getpalette()[:28*3]
    palette.putpalette(entries+entries[:3]*((768-len(entries))//3))
    result=[]
    for frame in reduced:
        pixel=frame.convert("RGB").quantize(palette=palette,dither=Image.Dither.NONE).convert("RGBA")
        pixel.putalpha(frame.getchannel("A").point(lambda a: 255 if a>=125 else 0))
        result.append(pixel)
    return result


def build():
    DEST.mkdir(exist_ok=True)
    picker=Image.new("RGBA",(8*64,40))
    tiles=split_sheet(ART/"small.png")+split_sheet(ART/"large.png")
    for i,poses in enumerate(tiles):
        frames=render_species(i,poses)
        for n,frame in enumerate(frames):
            bmp565(DEST/f"q{i+1}r{n}.bmp",frame)
            if n != SWIM+2:
                bmp565(DEST/f"q{i+1}l{n}.bmp",ImageOps.mirror(frame))
        face=frames[0]
        picker.paste(face,(i*64+(64-face.width)//2,(40-face.height)//2))
    picker.save(DEST/"choices.png",optimize=True)
    build_plant_beds()


def build_plant_beds():
    plants=Image.open(ART/"plants.png").convert("RGBA")
    tufts=[]
    for n in range(2):
        cell=plants.crop((plants.width*n//2,0,plants.width*(n+1)//2,plants.height))
        mask=cell.getchannel("A").point(lambda a: 255 if a>110 else 0).filter(ImageFilter.MedianFilter(5))
        tufts.append(cell.crop(mask.getbbox()))
    # Left edge, root baseline, bounding box and plant species. The first pair
    # reproduces the original two sprites at their original screen positions.
    layout=[(5,120,(69,43),0),(254,120,(61,59),1),
            (82,119,(42,36),1),(202,117,(47,30),0),
            (126,120,(36,22),0),(169,118,(29,27),1)]
    bed=Image.new("RGBA",(320,120))
    for count,(left,baseline,box,species) in enumerate(layout,1):
        tuft=ImageOps.contain(tufts[species],box,Image.Resampling.LANCZOS)
        bed.alpha_composite(tuft,(left+(box[0]-tuft.width)//2,baseline-tuft.height))
        if count in (2,4,6):
            bmp565(DEST/f"qbed{count}.bmp",bed)


if __name__=="__main__":
    build()
