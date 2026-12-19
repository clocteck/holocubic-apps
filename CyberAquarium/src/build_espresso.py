"""Build HoloCubic RGB565 scenery and swim frames from a local Aquarium_Espresso checkout.

Usage: python build_espresso.py path/to/Aquarium_Espresso
Source revision c2b3db372b70cb93794ef79084bbada369265553. Requires Pillow.
"""
import argparse
from pathlib import Path
import math
import shutil
import struct
from PIL import Image, ImageOps

# Width and height of the same swim boxes used by espresso.lua, including tail clearance.
FISH = [
    ("NEON", 28, 14), ("GUPPY1", 46, 28), ("BLACK", 38, 24), ("CORY", 40, 24),
    ("SHRIMP", 36, 16), ("HATCHET", 40, 22), ("TRANSLUCENT", 44, 20),
    ("MOLLY", 52, 32), ("PUFFER", 37, 19), ("PLATY", 38, 24),
    ("PANCHAX", 44, 19), ("LOACH", 48, 25), ("NOTHO", 36, 20),
    ("COWFISH", 60, 30)
]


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


def write_fish_pack(path, frames, *, shared_front=False):
    """AQF1: four one-byte geometry/count fields, then tight top-down LE RGB565.
    All right poses precede the left poses; chibi shares its final front view.
    """
    w,h=frames[0].size
    left=frames[:-1] if shared_front else frames
    with path.open("wb") as out:
        out.write(struct.pack("<4s4B",b"AQF1",w,h,len(frames),len(frames)+len(left)))
        for frame in frames:
            out.write(pixels565(frame))
        for frame in left:
            out.write(pixels565(ImageOps.mirror(frame)))


def bmp565(path, image, *, backdrop=False):
    w,h=image.size
    raw=pixels565(image,backdrop=backdrop)
    stride=(w*2+3)&~3
    pixels=bytearray(stride*h)
    for y in range(h):
        offset=(h-1-y)*stride
        pixels[offset:offset+w*2]=raw[y*w*2:(y+1)*w*2]
    if backdrop:
        # Rows are bottom-up. The canvas supplies the common black band, with
        # the built-in bitmap drawn at y=85. Reject any loss of RGB565 detail.
        h -= 85
        if h <= 0 or any(pixels[h*stride:]):
            raise ValueError(f"{path.name}: upper 85 rows must be entirely black")
        del pixels[h*stride:]
    header = struct.pack("<2sIHHI", b"BM", 66+len(pixels), 0, 0, 66)
    dib = struct.pack("<IiiHHIIiiIIIII", 40,w,h,1,16,3,len(pixels),0,0,0,0,0xf800,0x07e0,0x001f)
    path.write_bytes(header+dib+pixels)


def build(upstream, dest):
    dest.mkdir(exist_ok=True, parents=True)
    # Source numbers match upstream bg1..bg6 (device IDs 2..7); the original
    # first backdrop is intentionally excluded. Each ImageGen edit used its
    # corresponding unmodified 320x240 JPEG from bg_images.cpp as the reference.
    previews=Image.new("RGB",(6*160,120))
    for i in range(2,8):
        src=Path(__file__).with_name("espresso-scenes") / f"bg{i}.png"
        with Image.open(src) as photo:
            scene=frame_backdrop(photo.convert("RGB"))
        bmp565(dest/f"bg{i}.bmp",scene,backdrop=True)
        previews.paste(scene.resize((160,120),Image.Resampling.LANCZOS),((i-2)*160,0))
    previews.save(dest/"scenes.png",optimize=True)

    build_fish(dest)
    shutil.copyfile(upstream/"LICENSE",dest/"LICENSE.txt")


def build_fish(dest):
    thumbs=Image.new("RGBA",(64*len(FISH),36))
    atlas = Image.open(Path(__file__).with_name("espresso-fish-atlas.png")).convert("RGBA")
    for index,(name,w,h) in enumerate(FISH):
        # Saved IDs 14 and 15 mean custom image and empty slot.
        if name=="COWFISH":
            fish_id=16
            cell=Image.open(Path(__file__).with_name("espresso-cowfish.png")).convert("RGBA")
        else:
            fish_id=index+1
            col,row=index%4,index//4
            cell=atlas.crop((round(col*atlas.width/4),round(row*atlas.height/4),
                             round((col+1)*atlas.width/4),round((row+1)*atlas.height/4)))
        box=cell.getchannel("A").point(lambda a: 255 if a>=110 else 0).getbbox()
        if not box:
            raise ValueError(f"Empty atlas cell {index+1}")
        sprite=ImageOps.contain(cell.crop(box),((w-2)*3,(h-5)*3),Image.Resampling.LANCZOS)
        frames=[]
        for pose in range(10):
            phase=2*math.pi*pose/8
            tile=Image.new("RGBA",(w*3,h*3))
            for x in range(sprite.width):
                u=x/max(1,sprite.width-1)
                # The cowfish's rigid carapace stays still while its tail sweeps.
                flex=max(0,1-u/0.32)**1.5 if name=="COWFISH" else (1-u)**1.8
                dy=round(3*min(3.6,h*.12)*flex*math.sin(phase-1.25*u)) if pose<8 else 0
                tile.paste(sprite.crop((x,0,x+1,sprite.height)),((tile.width-sprite.width)//2+x,(tile.height-sprite.height)//2+dy))
            if pose>=8:
                turn_w=round(tile.width*(0.62 if pose==8 else 0.28))
                front=Image.new("RGBA",tile.size)
                front.paste(tile.resize((turn_w,tile.height),Image.Resampling.LANCZOS),((tile.width-turn_w)//2,0))
                tile=front
            tile=tile.resize((w,h),Image.Resampling.LANCZOS)
            frames.append(tile)
        write_fish_pack(dest/f"f{fish_id}.pak",frames)
        thumb=Image.frombytes("RGB",(w,h),bytes(pixels565(frames[0])),"raw","BGR;16").convert("RGBA")
        thumb.putalpha(thumb.convert("L").point(lambda v: 255 if v else 0))
        thumbs.paste(thumb,(index*64+(64-w)//2,(36-h)//2))
    thumbs.save(dest/"fish-picker.png",optimize=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("upstream",type=Path)
    build(parser.parse_args().upstream,Path(__file__).resolve().parents[1]/"package"/"espresso")
