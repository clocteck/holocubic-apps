"""Build HoloCubic RGB565 scenery and swim frames from a local Aquarium_Espresso checkout.

Usage: python build_espresso.py path/to/Aquarium_Espresso or --fish-only
Source revision c2b3db372b70cb93794ef79084bbada369265553. Requires Pillow and NumPy.
"""
import argparse
from pathlib import Path
import shutil
import struct
import zlib
from PIL import Image, ImageOps

# Width and height of the same swim boxes used by espresso.lua, including tail clearance.
FISH = [
    ("NEON", 32, 16), ("GUPPY1", 46, 30), ("BLACK", 38, 24), ("CORY", 40, 24),
    ("SHRIMP", 36, 16), ("HATCHET", 40, 22), ("TRANSLUCENT", 44, 20),
    ("MOLLY", 52, 32), ("PUFFER", 37, 19), ("PLATY", 40, 24),
    ("PANCHAX", 44, 19), ("LOACH", 48, 25), ("NOTHO", 36, 20),
    ("COWFISH", 60, 30), ("ORANDA", 56, 44), ("KOI", 68, 30),
    ("BETTA", 60, 48), ("ANGEL", 48, 46), ("DISCUS", 52, 46),
    ("ZEBRA", 38, 18), ("DALMATIAN", 42, 26), ("OSCAR", 60, 38), ("PARROT", 54, 36)
]
ORNAMENTALS = ["ORANDA", "KOI", "GUPPY1", "BETTA", "ANGEL", "DISCUS", "NEON", "ZEBRA",
               "DALMATIAN", "PLATY", "OSCAR", "PARROT"]
FRONTS = ORNAMENTALS + ["COWFISH", "BLACK", "CORY", "MOLLY"]
# Face-on bounds include the spread pectoral fins. Flat-bodied species
# such as the discus stay tall and narrow even with both fins extended.
FRONT_SIZES = [(28,35),(23,22),(16,21),(26,39), (18,40),(18,40),(10,11),(11,12),
               (15,19),(15,18),(24,31),(24,29), (28,24),(13,19),(17,18),(19,25)]


def black_fraction(image):
    # Count exactly what the RGB565 panel can display; this never changes pixels.
    return sum(r < 8 and g < 4 and b < 8 for r,g,b in struct.iter_unpack("BBB",image.tobytes())) / (image.width*image.height)


def frame_backdrop(photo):
    # The edited source already contains complete, lower, more sparsely planted
    # groups. Leave all leaf, wood and stone colours alone. If extra open water
    # is needed, zoom out the whole composition and extend the substrate edges.
    for percent in range(100,44,-2):
        w,h=round(320*percent/100),round(240*percent/100)
        foreground=photo.resize((w,h),Image.Resampling.LANCZOS)
        scene=Image.new("RGB",(320,240))
        x,y=(320-w)//2,240-h
        scene.paste(foreground,(x,y))
        if x:
            scene.paste(ImageOps.mirror(foreground.crop((0,0,x,h))),(0,y))
        right=320-w-x
        if right:
            scene.paste(ImageOps.mirror(foreground.crop((w-right,0,w,h))),(x+w,y))
        if black_fraction(scene)>=0.66:
            return scene
    raise ValueError("Edited backdrop needs more open water")


def pixels565(image, *, backdrop=False):
    im = image.convert("RGBA")
    w, h = im.size
    pixels = bytearray(w*h*2)
    for y in range(h):
        for x in range(w):
            r,g,b,a = im.getpixel((x,y))
            if not backdrop and a<255:
                # The native keyed blitter has no per-pixel alpha: composite the
                # antialiased edge towards dark water instead of leaving a light matte.
                opacity = a / 255
                r,g,b = round(r*opacity),round(g*opacity),round(b*opacity)
            word = ((r>>3)<<11) | ((g>>2)<<5) | (b>>3)
            # The HoloCubic canvas uses RGB565 black as its transparency key.
            struct.pack_into("<H", pixels, (y*w+x)*2, word if backdrop else ((word or 0x20) if a >= 50 else 0))
    return pixels


def write_fish_pack(path, frames):
    """AQF2 stores one direction and a shared front. Offsets include the header."""
    w,h=frames[0].size
    header=struct.pack("<4s4B",b"AQF2",w,h,len(frames),0)
    streams=[zlib.compress(pixels565(frame),9) for frame in frames]
    offsets=[len(header)+4*(len(streams)+1)]
    for stream in streams:
        offsets.append(offsets[-1]+len(stream))
    path.write_bytes(header+struct.pack(f"<{len(offsets)}I",*offsets)+b"".join(streams))


def bmp565(path, image, *, backdrop=False, skip_top=0):
    w,h=image.size
    raw=pixels565(image,backdrop=backdrop)
    stride=(w*2+3)&~3
    pixels=bytearray(stride*h)
    for y in range(h):
        offset=(h-1-y)*stride
        pixels[offset:offset+w*2]=raw[y*w*2:(y+1)*w*2]
    if skip_top:
        # Rows are bottom-up. Omit only rows already black on the canvas.
        h -= skip_top
        if h <= 0 or any(pixels[h*stride:]):
            raise ValueError(f"{path.name}: upper {skip_top} rows must be entirely black")
        del pixels[h*stride:]
    header = struct.pack("<2sIHHI", b"BM", 66+len(pixels), 0, 0, 66)
    dib = struct.pack("<IiiHHIIiiIIIII", 40,w,h,1,16,3,len(pixels),0,0,0,0,0xf800,0x07e0,0x001f)
    path.write_bytes(header+dib+pixels)


def build_scenes(dest):
    dest.mkdir(exist_ok=True, parents=True)
    # Source numbers match upstream bg1..bg6 (device IDs 2..7); the original
    # first backdrop is intentionally excluded. Each ImageGen edit used its
    # corresponding unmodified 320x240 JPEG from bg_images.cpp as the reference.
    previews=Image.new("RGB",(6*160,120))
    # Match scene_top in espresso.lua.
    for i,top in enumerate((114,127,106,98,99,85),2):
        src=Path(__file__).with_name("espresso-scenes") / f"bg{i}.png"
        with Image.open(src) as photo:
            scene=frame_backdrop(photo.convert("RGB"))
        bmp565(dest/f"bg{i}.bmp",scene,backdrop=True,skip_top=top)
        previews.paste(scene.resize((160,120),Image.Resampling.LANCZOS),((i-2)*160,0))
    previews.save(dest/"scenes.png",optimize=True)

def atlas_cell(sheet, index, rows, cols=4):
    col,row=index%cols,index//cols
    cell=sheet.crop((round(col*sheet.width/cols),round(row*sheet.height/rows),
                     round((col+1)*sheet.width/cols),round((row+1)*sheet.height/rows)))
    box=cell.getchannel("A").point(lambda a: 255 if a>=110 else 0).getbbox()
    if not box:
        raise ValueError(f"Empty atlas cell {index+1}")
    return cell.crop(box)


def build_fish(dest):
    from espresso_swim import bake
    thumbs=Image.new("RGBA",(64*len(FISH),36))
    atlas = Image.open(Path(__file__).with_name("espresso-fish-atlas.png")).convert("RGBA")
    sheet = Image.open(Path(__file__).with_name("espresso-ornamentals.png")).convert("RGBA")
    fronts = Image.open(Path(__file__).with_name("espresso-fronts.png")).convert("RGBA")
    for index,(name,w,h) in enumerate(FISH):
        # Saved IDs 14 and 15 mean custom image and empty slot.
        fish_id=index+1 if index<13 else index+3
        if name=="COWFISH":
            cell=atlas_cell(Image.open(Path(__file__).with_name("espresso-cowfish.png")).convert("RGBA"),0,1,1)
        else:
            source,rows,n=(sheet,3,ORNAMENTALS.index(name)) if name in ORNAMENTALS else (atlas,4,index)
            cell=atlas_cell(source,n,rows)
            if name=="GUPPY1":
                cell=ImageOps.mirror(cell)
        frames=bake(cell,name,w,h,front_view=name not in FRONTS)
        if name in FRONTS:
            j=FRONTS.index(name)
            front=atlas_cell(fronts,j,4).resize(FRONT_SIZES[j],Image.Resampling.LANCZOS)
            frames.append(Image.new("RGBA",(w,h)))
            frames[-1].paste(front,((w-front.width)//2,(h-front.height)//2))
        write_fish_pack(dest/f"f{fish_id}.pak",frames)
        thumb=Image.frombytes("RGB",(w,h),bytes(pixels565(frames[0])),"raw","BGR;16").convert("RGBA")
        thumb.putalpha(thumb.convert("L").point(lambda v: 255 if v else 0))
        thumb.thumbnail((62,34),Image.Resampling.LANCZOS)
        thumbs.paste(thumb,(index*64+(64-thumb.width)//2,(36-thumb.height)//2))
    thumbs.save(dest/"fish-picker.png",optimize=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    mode=parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("upstream",type=Path,nargs="?")
    mode.add_argument("--fish-only",action="store_true")
    args=parser.parse_args()
    dest=Path(__file__).resolve().parents[1]/"package"/"espresso"
    if not args.fish_only:
        build_scenes(dest)
        shutil.copyfile(args.upstream/"LICENSE",dest/"LICENSE.txt")
    build_fish(dest)
