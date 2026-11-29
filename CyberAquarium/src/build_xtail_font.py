"""Build the two compact LVGL v8 fish fonts (requires Pillow)."""
import struct
from pathlib import Path

from PIL import Image

# kGlyphs in orange-sy/holocubic-s3-flash, aquarium.cpp, GPL-3.0.
GLYPHS = {
    "X": [17, 17, 10, 4, 10, 17, 17],
    "x": [0, 0, 17, 10, 4, 10, 17],
    "<": [1, 2, 4, 8, 4, 2, 1],
    ">": [16, 8, 4, 2, 4, 8, 16],
    "(": [2, 4, 8, 8, 8, 4, 2],
    ")": [8, 4, 2, 2, 2, 4, 8],
    "/": [1, 1, 2, 4, 8, 16, 16],
    "\\": [16, 16, 8, 4, 2, 1, 1],
    "o": [0, 0, 14, 17, 17, 17, 14],
    "O": [14, 17, 17, 17, 17, 17, 14],
}


def section(name, data):
    data += bytes(-len(data) % 4)
    return struct.pack("<I4s", len(data) + 8, name) + data


def bitmap(mask):
    # Two signed 1-bit zero offsets followed by 4-bit width and height.
    if mask is None:
        return bytes(2)
    width, height = mask.size
    bits = f"00{width:04b}{height:04b}" + "".join(f"{round(p/85):02b}" for p in mask.tobytes())
    bits += "0" * (-len(bits) % 8)
    return int(bits, 2).to_bytes(len(bits) // 8, "big")


def build(masks, advance, height):
    head = struct.pack("<IHHHhHhHhhHH10BhH", 1, 3, height, height, 0, height, 0, 0,
                       0, height, advance, 16, 0, 0, 0, 2, 1, 4, 0, 0, 0, 0, 0, 0)
    first, last = min(map(ord, masks)), max(map(ord, masks))
    count = last - first + 1
    cmap = struct.pack("<IIIHHHBB", 1, 28, first, count, 1, count, 2, 0)
    glyphs = bytearray()
    offsets = [8]
    for code in range(first, last + 1):
        offsets.append(8 + len(glyphs))
        glyphs.extend(bitmap(masks.get(chr(code))))
    loca = struct.pack("<I", len(offsets)) + struct.pack(f"<{len(offsets)}H", *offsets)
    return section(b"head", head) + section(b"cmap", cmap) + section(b"loca", loca) + section(b"glyf", glyphs)


def compact_ascii(data):
    """Resample the packaged ASCII face on its original 8 x 16 cell and baseline."""
    loca = data.index(b"loca") - 4
    glyf = data.index(b"glyf") - 4
    masks = {}
    for code in range(32, 127):
        offset = struct.unpack_from("<H", data, loca + 12 + 2*(code - 31))[0]
        bits = "".join(f"{byte:08b}" for byte in data[glyf+offset:glyf+offset+70])
        x, y = int(bits[:5], 2), int(bits[5:10], 2)
        x, y = (x if x < 16 else x-32), (y if y < 16 else y-32)
        w, h = int(bits[10:14], 2), int(bits[14:18], 2)
        cell = Image.new("L", (8,16))
        if w and h:
            glyph = Image.new("L", (w,h))
            glyph.putdata([int(bits[i:i+2], 2)*85 for i in range(18, 18+2*w*h, 2)])
            cell.paste(glyph, (x, 12-y-h))
        masks[chr(code)] = cell.resize((6,12), Image.Resampling.LANCZOS)
    return masks


if __name__ == "__main__":
    package = Path(__file__).resolve().parents[1] / "package"
    masks = {}
    for char, rows in GLYPHS.items():
        source = Image.new("L", (5,7))
        source.putdata([255 if row & (16 >> x) else 0 for row in rows for x in range(5)])
        masks[char] = source.resize((8,11), Image.Resampling.NEAREST)
    (package / "x-tail.bin").write_bytes(build(masks, 9, 11))
    (package / "plume-small.bin").write_bytes(build(compact_ascii((package / "aquarium-ascii.bin").read_bytes()), 6, 12))
